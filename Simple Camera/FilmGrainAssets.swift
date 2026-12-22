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
    public var intensity: CGFloat   // 0...1.0 (suggerito 0.35)
    
    /// Dimensione della grana. Più è piccolo il valore, più il rumore viene ingrandito
    /// (0.75 = più fine, 0.38 = più grossa). Lo slider dell'editor è invertito
    /// (`1.13 - size`) così a destra la grana è più grossa.
    public var size: CGFloat        // 0.38...0.75
    
    /// Rapporto tra i pixel dell'immagine e quelli dell'anteprima su cui `size` è tarata.
    /// 1.0 = anteprima; 2.0 = immagine con il doppio dei pixel per lato (4 volte
    /// i pixel totali). Serve a far apparire la grana della stessa dimensione relativa
    /// anche in esportazione. Non viene limitato: il limite di `size` vale solo per l'utente.
    public var pixelScale: CGFloat
    
    /// Quanto viene ingrandito il rumore in pixel dell'immagine.
    public var noiseScale: CGFloat {
        pixelScale / max(size, 0.01)
    }
    
    /// Dimensione predefinita (la più fine). Coincide con il comportamento storico:
    /// il vecchio default 1.0 veniva limitato a 0.75.
    public static let defaultSize: CGFloat = 0.75
    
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
                blend: GrainBlendMode = .softLight,
                pixelScale: CGFloat = 1.0) {
        self.intensity = max(0.0, min(1.0, intensity))  // Limitato a 1.0 massimo
        self.size = max(0.38, min(0.75, size))          // Range invertito: 0.38...0.75
        self.shadowBias = max(0.0, min(1.0, shadowBias))
        self.blend = blend
        self.pixelScale = max(1.0, pixelScale)
    }
    
    // Preset VSCO-style
    public static let subtleFine: CleanGrainConfig = .init(intensity: 0.25, size: 0.38, shadowBias: 0.25, blend: .softLight)
    public static let mediumSoft: CleanGrainConfig = .init(intensity: 0.35, size: 0.5, shadowBias: 0.35, blend: .softLight)
    public static let strongOverlay: CleanGrainConfig = .init(intensity: 0.45, size: 0.65, shadowBias: 0.45, blend: .overlay)
    public static let maxGrain: CleanGrainConfig = .init(intensity: 0.6, size: 0.75, shadowBias: 0.5, blend: .overlay)
}

/// Processore per la grana pulita VSCO-style
public final class CleanGrainProcessor {
    public static let shared = CleanGrainProcessor()

    // CIContext ottimizzato per la massima qualità delle foto con grana
    private let context = CIContext(options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!,
        .outputColorSpace: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!,
        .cacheIntermediates: false, // Evita artefatti di compressione
        .useSoftwareRenderer: false, // Hardware rendering per qualità superiore
        .workingFormat: CIFormat.RGBAh // Formato high-precision per dettagli migliori
    ])

    private init() {}

    public func apply(to image: UIImage, config: CleanGrainConfig) -> UIImage? {
        guard let input = CIImage(image: image) else { return nil }

        // 🚀 MEMORY & QUALITY FIX: Use autoreleasepool and preserve image scale
        return autoreleasepool {
            let mixed = grainedImage(from: input, config: config)

            // Render con massima qualità preservando proprietà originali
            guard let cg = context.createCGImage(mixed, from: input.extent) else {
                print("❌ [VSCO Clean] Fallback all'immagine originale - render fallito")
                return image
            }

            // Preserva scala e orientamento originali per qualità massima
            return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
        }
    }

    /// Il grafo della grana senza render: da usare per i frame live, dove l'immagine
    /// resta in `CIImage` fino alla fine. Working space atteso: Display P3, come `context`.
    /// - Parameter colorSpace: spazio colore dei colori costanti del grafo. `nil` = sRGB (default
    ///   di `CIColor`, giusto per un contesto P3). Chi inserisce il grafo in un contesto con working
    ///   space lineare passa quel working space, così i valori restano quelli tarati in P3.
    /// - Parameter noiseOffset: sposta il disegno del rumore. `CIRandomGenerator` dà sempre lo stesso:
    ///   nei video va cambiato a ogni fotogramma, o la grana resta ferma sopra le immagini.
    public func grainedImage(from input: CIImage, config: CleanGrainConfig, colorSpace: CGColorSpace? = nil,
                             noiseOffset: CGPoint = .zero) -> CIImage {
        func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CIColor {
            if let colorSpace, let c = CIColor(red: r, green: g, blue: b, colorSpace: colorSpace) { return c }
            return CIColor(red: r, green: g, blue: b)
        }
        let inputSize = input.extent
        
        // 1) Rumore bianco [0,1] e controllo "Dimensione"
        //    Riduciamo o aumentiamo la frequenza con una trasformazione.
        //    size=1 -> base; size>1 -> grana più grossa; size<1 -> più fine.
        let baseNoise = CIFilter(name: "CIRandomGenerator")!.outputImage!
            .transformed(by: CGAffineTransform(translationX: noiseOffset.x, y: noiseOffset.y))
        let noiseScale = config.noiseScale
        let scaleT = CGAffineTransform(scaleX: noiseScale, y: noiseScale)
        var noise = baseNoise.transformed(by: scaleT)

        // 2) Band-limit: leggero blur per evitare "pixel noise" digitale
        //    (più grande la grana, appena più blur per pulizia)
        let blurRadius = (max(0.0, (config.size - 1.0) * 0.6) + 0.15) * config.pixelScale
        noise = noise.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: blurRadius])

        // 3) Correzione colore per grana neutra e qualità preservata
        //    Neutralizzazione cromatica + controllo ampiezza filmico ottimizzato
        //    🔥 INTENSITÀ MAGGIORE: Aumentata baseAmp per mantenere intensità visibile
        let baseAmp: CGFloat = 0.95  // AUMENTATO da 0.65 per intensità più forte
        let amp = baseAmp * config.intensity  // Scala l'ampiezza con intensity (0.0-1.0)
        let bias = 0.5 - 0.5 * amp
        
        
        let mono = noise
            .applyingFilter("CIColorMonochrome", parameters: [
                kCIInputColorKey: color(0.5, 0.5, 0.5),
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
        
        // 5) Film-like softness per grana grossa - RIDOTTO per preservare intensità
        let softened: CIImage = {
            if config.size > 2.5 { // Soglia molto più alta per applicare blur
                return tiled.applyingFilter("CIGaussianBlur", parameters: [
                    kCIInputRadiusKey: 0.08 // RIDOTTO ulteriormente per preservare intensità grana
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
                return CIImage(color: color(1, 1, 1))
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
        let mixed: CIImage = {
            // Intensità normale (0.0-1.0): usa sempre il metodo standard
            return CIFilter(name: "CIBlendWithAlphaMask", parameters: [
                kCIInputImageKey: blended,
                kCIInputBackgroundImageKey: input,
                kCIInputMaskImageKey: finalMask.applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: config.intensity, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: config.intensity, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: config.intensity, w: 0)
                ])
            ])!.outputImage!
        }()
        return mixed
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