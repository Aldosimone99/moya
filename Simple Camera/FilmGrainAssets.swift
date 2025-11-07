//
//  FilmGrainAssets.swift
//  Simple Camera
//
//  Created by FilmGrain System on 04/11/2024.
//

import Foundation
import CoreImage
import UIKit

#if canImport(UIKit)
import UIKit
#endif

// MARK: - Clean VSCO Grain System

/// Modalità di blending per la grana pulita VSCO-style
public enum GrainBlendMode: String, CaseIterable {
    case softLight = "softLight"
    case overlay = "overlay"
    
    /// Nome del filtro Core Image corrispondente
    var ciFilterName: String {
        switch self {
        case .softLight:
            return "CISoftLightBlendMode"
        case .overlay:
            return "CIOverlayBlendMode"
        }
    }
    
    /// Nome display per UI
    var displayName: String {
        switch self {
        case .softLight:
            return "Soft Light"
        case .overlay:
            return "Overlay"
        }
    }
}

/// Configurazione per la grana pulita VSCO-style
public struct CleanGrainConfig {
    /// Intensità della grana (0.0 = invisibile, 1.0 = massima)
    public var intensity: CGFloat   // 0...1 (suggerito 0.35)
    
    /// Dimensione della grana (0.5 = fine, 3.0 = grossa)
    public var size: CGFloat        // 0.5...3.0 (1.0 default)
    
    /// Bias verso le ombre (0 = uniforme, 0.35 tipico VSCO)
    public var shadowBias: CGFloat  // 0...1 (0.35 tipico VSCO)
    
    /// Modalità di blending
    public var blend: GrainBlendMode

    /// Configurazione predefinita VSCO-style
    public static let `default` = CleanGrainConfig(
        intensity: 0.35,
        size: 1.0,
        shadowBias: 0.35,
        blend: .softLight
    )

    public init(intensity: CGFloat = 0.35,
                size: CGFloat = 1.0,
                shadowBias: CGFloat = 0.35,
                blend: GrainBlendMode = .softLight) {
        self.intensity = max(0.0, min(1.0, intensity))
        self.size = max(0.5, min(3.0, size))
        self.shadowBias = max(0.0, min(1.0, shadowBias))
        self.blend = blend
    }
    
    // Preset VSCO-style
    public static let subtleFine: CleanGrainConfig = .init(intensity: 0.25, size: 0.8, shadowBias: 0.25, blend: .softLight)
    public static let mediumSoft: CleanGrainConfig = .init(intensity: 0.35, size: 1.2, shadowBias: 0.35, blend: .softLight)
    public static let strongOverlay: CleanGrainConfig = .init(intensity: 0.45, size: 1.8, shadowBias: 0.45, blend: .overlay)
    public static let maxGrain: CleanGrainConfig = .init(intensity: 0.6, size: 2.0, shadowBias: 0.5, blend: .overlay)
}

/// Processore per la grana pulita VSCO-style
public final class CleanGrainProcessor {
    public static let shared = CleanGrainProcessor()

    private let context = CIContext(options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
    ])

    private init() {}

    public func apply(to image: UIImage, config: CleanGrainConfig) -> UIImage? {
        guard let input = CIImage(image: image) else { return nil }
        
        print("🎞️ [VSCO Clean] Applicando grana procedurale - intensity: \(config.intensity), size: \(config.size)")

        // 🚀 MEMORY FIX: Use autoreleasepool to prevent memory buildup
        return autoreleasepool {
            // DETERMINISTIC GRAIN: Genera sempre lo stesso pattern per consistenza
            let inputSize = input.extent
            let grainSize = CGSize(width: max(inputSize.width, 2048), height: max(inputSize.height, 2048))
            
            // 1) Genera rumore deterministico usando una funzione basata su coordinate
            let baseNoise = generateDeterministicNoise(size: grainSize, grainConfig: config)
            let freqScale = max(config.size, 0.01)
            let scaleT = CGAffineTransform(scaleX: 1.0/freqScale, y: 1.0/freqScale)
            var noise = baseNoise.transformed(by: scaleT)

        // 2) Band-limit: leggero blur per evitare "pixel noise" digitale
        //    (più grande la grana, appena più blur per pulizia)
        let blurRadius = max(0.0, (config.size - 1.0) * 0.6) + 0.15
        noise = noise.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: blurRadius])

        // 3) Correzione colore per grana neutra (niente tinta verde)
        //    Neutralizzazione cromatica + controllo ampiezza filmico
        let amp: CGFloat = 0.55
        let bias = 0.5 - 0.5 * amp
        let mono = noise
            .applyingFilter("CIColorMonochrome", parameters: [
                kCIInputColorKey: CIColor(red: 0.5, green: 0.5, blue: 0.5),
                kCIInputIntensityKey: 1.0
            ])
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: amp, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: amp, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: amp, w: 0),
                "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0)
            ])
        
        // 4) Copertura intera + crop
        let tiled = mono
            .applyingFilter("CIAffineTile", parameters: [kCIInputTransformKey: CGAffineTransform.identity])
            .cropped(to: input.extent)
        
        // 5) Film-like softness per grana grossa (opzionale)
        let softened: CIImage = {
            if config.size > 1.5 {
                return tiled.applyingFilter("CIGaussianBlur", parameters: [
                    kCIInputRadiusKey: 0.25
                ])
            } else {
                return tiled
            }
        }()

        // 6) Blend pulito tipo VSCO
        let blended: CIImage = {
            let key = config.blend.ciFilterName
            return CIFilter(name: key, parameters: [
                kCIInputImageKey: softened,
                kCIInputBackgroundImageKey: input
            ])!.outputImage!
        }()

                // 8) Applica mask e ritorna
        let finalMask: CIImage = {
            guard config.shadowBias > 0.0001 else {
                // Maschera bianca (applica ovunque)
                return CIImage(color: .init(red: 1, green: 1, blue: 1, alpha: 1))
                    .cropped(to: input.extent)
            }
            // Luminanza dell'input → invertita → curva di potenza per controllare la caduta
            let luma = CIFilter(name: "CIColorMatrix", parameters: [
                kCIInputImageKey: input,
                "inputRVector": CIVector(x: 0.2126, y: 0.2126, z: 0.2126, w: 0),
                "inputGVector": CIVector(x: 0.7152, y: 0.7152, z: 0.7152, w: 0),
                "inputBVector": CIVector(x: 0.0722, y: 0.0722, z: 0.0722, w: 0),
            ])!.outputImage!
            let inv = luma.applyingFilter("CIColorInvert")
            // Potenza: più alto → più selettivo nelle ombre
            let gamma = 1.0 + config.shadowBias * 1.6
            return inv.applyingFilter("CIGammaAdjust", parameters: ["inputPower": gamma])
                      .cropped(to: input.extent)
        }()

        // 7) Intensità utente (mix finale tra originale e blended)
        //    intensity controlla quanto dell'immagine blended teniamo.
        let mixed = CIFilter(name: "CIBlendWithAlphaMask", parameters: [
            kCIInputImageKey: blended,
            kCIInputBackgroundImageKey: input,
            kCIInputMaskImageKey: finalMask.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: config.intensity, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: config.intensity, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: config.intensity, w: 0)
            ])
        ])!.outputImage!

            guard let cg = context.createCGImage(mixed, from: input.extent) else { return nil }
            let result = UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
            
            print("✅ [VSCO Clean] Grana procedurale applicata con successo")
            return result
        }
    }
    
    /// Genera rumore deterministico per garantire consistenza tra preview e salvataggio
    private func generateDeterministicNoise(size: CGSize, grainConfig: CleanGrainConfig) -> CIImage {
        // Usa CICheckerboardGenerator per generare un pattern base deterministico
        let checkerboard = CIFilter(name: "CICheckerboardGenerator")!
        checkerboard.setValue(CIVector(x: 0, y: 0), forKey: "inputCenter")
        checkerboard.setValue(CIColor(red: 1, green: 1, blue: 1), forKey: "inputColor0")
        checkerboard.setValue(CIColor(red: 0, green: 0, blue: 0), forKey: "inputColor1")
        checkerboard.setValue(min(grainConfig.size * 8, 32), forKey: "inputWidth")
        
        let pattern = checkerboard.outputImage!
        
        // Applica trasformazioni per renderlo più simile a rumore
        let noisePattern = pattern
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: grainConfig.size * 2])
            .applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 0.0, // Monocromatico
                kCIInputContrastKey: 1.5 + grainConfig.intensity
            ])
            .cropped(to: CGRect(origin: .zero, size: size))
        
        return noisePattern
    }
}

public extension UIImage {
    func withCleanVSCOGrain(_ config: CleanGrainConfig = .init()) -> UIImage? {
        CleanGrainProcessor.shared.apply(to: self, config: config)
    }
}

// MARK: - Backward Compatibility

/// Compatibilità per il vecchio sistema
public struct FilmGrainConfig {
    public var intensity: CGFloat
    public var size: CGFloat
    public var blendMode: FilmGrainBlendMode
    public var addDynamicNoise: Bool
    
    public static let `default` = FilmGrainConfig(
        intensity: 0.35,
        size: 1.0,
        blendMode: .softLight,
        addDynamicNoise: true
    )
    
    public init(intensity: CGFloat = 0.35, size: CGFloat = 1.0, blendMode: FilmGrainBlendMode = .softLight, addDynamicNoise: Bool = true) {
        self.intensity = intensity
        self.size = size
        self.blendMode = blendMode
        self.addDynamicNoise = addDynamicNoise
    }
}

/// Compatibilità per vecchie blend mode
public enum FilmGrainBlendMode: String, CaseIterable {
    case overlay = "overlay"
    case softLight = "softLight"
    case screen = "screen"
    case multiply = "multiply"
    
    var ciFilterName: String {
        switch self {
        case .overlay: return "CIOverlayBlendMode"
        case .softLight: return "CISoftLightBlendMode"
        case .screen: return "CIScreenBlendMode"
        case .multiply: return "CIMultiplyBlendMode"
        }
    }
    
    var displayName: String {
        switch self {
        case .overlay: return "Overlay"
        case .softLight: return "Soft Light"
        case .screen: return "Screen"
        case .multiply: return "Multiply"
        }
    }
}