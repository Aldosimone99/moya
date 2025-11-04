//
//  FilmGrainProcessor.swift
//  Simple Camera
//
//  Created by FilmGrain System on 04/11/2024.
//

import Foundation
import CoreImage
import CoreGraphics

#if canImport(UIKit)
import UIKit

#if canImport(MetalKit)
import MetalKit
#endif

// MARK: - Film Grain Error

/// Errori specifici del sistema Film Grain
public enum FilmGrainError: Error, LocalizedError {
    case processingFailed
    case invalidConfiguration
    case textureLoadingFailed
    case metalDeviceUnavailable
    
    public var errorDescription: String? {
        switch self {
        case .processingFailed:
            return "Film Grain processing failed"
        case .invalidConfiguration:
            return "Invalid Film Grain configuration"
        case .textureLoadingFailed:
            return "Failed to load grain textures"
        case .metalDeviceUnavailable:
            return "Metal device unavailable for processing"
        }
    }
}

// MARK: - Film Grain Protocol

/// Protocollo per l'applicazione della grana cinematografica
public protocol FilmGrainApplying {
    /// Applica l'effetto grana a un'immagine con la configurazione specificata
    func apply(to image: UIImage, config: FilmGrainConfig) -> UIImage?
}

// MARK: - Film Grain Processor

/// Implementazione principale del processore di grana cinematografica
/// Utilizza Core Image per performance ottimali e supporta Metal quando disponibile
public final class FilmGrainProcessor: FilmGrainApplying {
    
    // MARK: - Singleton
    
    public static let shared = FilmGrainProcessor()
    
    // MARK: - Core Image Context
    
    /// Context GPU condiviso per performance ottimali
    private let ciContext: CIContext = {
        let options: [CIContextOption: Any] = [
            .useSoftwareRenderer: false,
            .priorityRequestLow: false,
            .cacheIntermediates: true,
            .allowLowPower: false,
            .workingFormat: CIFormat.RGBA8,
            .outputColorSpace: CGColorSpaceCreateDeviceRGB(),
            .workingColorSpace: CGColorSpaceCreateDeviceRGB()
        ]
        return CIContext(options: options)
    }()
    
    /// Context per preview leggere (8-bit)
    private lazy var previewContext: CIContext = {
        let options: [CIContextOption: Any] = [
            .useSoftwareRenderer: false,
            .cacheIntermediates: true,
            .priorityRequestLow: false,
            .workingFormat: CIFormat.RGBA8
        ]
        return CIContext(options: options)
    }()
    
    // MARK: - Caches
    
    /// Cache delle texture di grana convertite in CIImage
    private var grainTextureCache: [GrainTextureType: CIImage] = [:]
    
    /// Cache delle texture scalate e pronte per il tiling
    private struct ScaledGrainKey: Hashable {
        let textureType: GrainTextureType
        let width: Int
        let height: Int
        let uvScale: CGFloat
        
        func hash(into hasher: inout Hasher) {
            hasher.combine(textureType)
            hasher.combine(width)
            hasher.combine(height)
            hasher.combine(uvScale)
        }
        
        static func == (lhs: ScaledGrainKey, rhs: ScaledGrainKey) -> Bool {
            return lhs.textureType == rhs.textureType &&
                   lhs.width == rhs.width &&
                   lhs.height == rhs.height &&
                   lhs.uvScale == rhs.uvScale
        }
    }
    private var scaledGrainCache: [ScaledGrainKey: CIImage] = [:]
    
    // MARK: - Queue
    
    /// Coda dedicata per l'elaborazione in background
    private let processingQueue = DispatchQueue(label: "com.moya.filmgrain.processing", qos: .userInitiated)
    
    // MARK: - Metal Support
    
    #if canImport(MetalKit)
    /// Dispositivo Metal per performance estreme
    private let metalDevice: MTLDevice? = MTLCreateSystemDefaultDevice()
    #endif
    
    // MARK: - Initialization
    
    private init() {
        preloadTextures()
    }
    
    // MARK: - Public API
    
    /// Applica l'effetto Film Grain a un'immagine
    public func apply(to image: UIImage, config: FilmGrainConfig) -> UIImage? {
        guard config.intensity > 0.0 else {
            return image
        }
        
        // Converti in CIImage
        guard let ciImage = CIImage(image: image) else {
            print("❌ [FilmGrain] Impossibile creare CIImage dall'immagine input")
            return image
        }
        
        // Applica l'effetto
        guard let processedCIImage = applyCoreImageEffect(to: ciImage, config: config) else {
            print("❌ [FilmGrain] Errore nell'applicazione dell'effetto")
            return image
        }
        
        // Converti di nuovo in UIImage mantenendo metadati originali
        guard let cgImage = ciContext.createCGImage(processedCIImage, from: processedCIImage.extent) else {
            print("❌ [FilmGrain] Errore nella conversione finale")
            return image
        }
        
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }
    
    /// Versione asincrona per performance migliori
    public func applyAsync(to image: UIImage, config: FilmGrainConfig, completion: @escaping (UIImage?) -> Void) {
        processingQueue.async { [weak self] in
            let result = self?.apply(to: image, config: config)
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }
    
    /// Applica l'effetto Film Grain direttamente a CIImage (sincrono)
    public func applySync(grain config: FilmGrainConfig, to ciImage: CIImage) throws -> CIImage {
        guard config.intensity > 0.0 else {
            return ciImage
        }
        
        guard let processedImage = applyCoreImageEffect(to: ciImage, config: config) else {
            throw FilmGrainError.processingFailed
        }
        
        return processedImage
    }
    
    /// Versione asincrona con CIImage e completion handler con Result
    public func apply(grain config: FilmGrainConfig, to ciImage: CIImage, completion: @escaping (Result<CIImage, FilmGrainError>) -> Void) {
        processingQueue.async { [weak self] in
            guard let self = self else {
                DispatchQueue.main.async {
                    completion(.failure(.processingFailed))
                }
                return
            }
            
            do {
                let result = try self.applySync(grain: config, to: ciImage)
                DispatchQueue.main.async {
                    completion(.success(result))
                }
            } catch let error as FilmGrainError {
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
            } catch {
                DispatchQueue.main.async {
                    completion(.failure(.processingFailed))
                }
            }
        }
    }
    
    // MARK: - Core Image Implementation
    
    /// Applica l'effetto usando Core Image
    private func applyCoreImageEffect(to ciImage: CIImage, config: FilmGrainConfig) -> CIImage? {
        let extent = ciImage.extent
        
        // 1. Ottieni la texture appropriata in base alla dimensione
        guard let grainTexture = texture(for: config.size) else {
            print("❌ [FilmGrain] Impossibile ottenere texture per size \(config.size)")
            return ciImage
        }
        
        // 2. Scala e tile la texture per coprire l'intera immagine
        let textureType = GrainTextureType.from(size: config.size)
        let scaledTexture = scaledAndTiled(grainTexture, to: extent, scale: config.size, textureType: textureType)
        
        // 3. Aggiungi rumore dinamico se richiesto
        let finalTexture: CIImage
        if config.addDynamicNoise {
            finalTexture = addDynamicNoise(over: scaledTexture, amount: 0.08)
        } else {
            finalTexture = scaledTexture
        }
        
        // 4. Applica blending
        guard let blendedImage = blend(input: ciImage, texture: finalTexture, mode: config.blendMode) else {
            return ciImage
        }
        
        // 5. Miscela con l'originale in base all'intensità
        return mix(original: ciImage, blended: blendedImage, intensity: config.intensity)
    }
    
    // MARK: - Private Helper Methods
    
    /// Ottiene la texture appropriata in base alla dimensione richiesta
    private func texture(for size: CGFloat) -> CIImage? {
        let textureType = GrainTextureType.from(size: size)
        
        // Controlla la cache prima
        if let cached = grainTextureCache[textureType] {
            return cached
        }
        
        // Carica la texture dagli Assets
        guard let uiImage = GrainAssetLoader.loadTexture(type: textureType) else {
            return nil
        }
        
        // Converti in CIImage e applica correzione colore se necessario
        var ciImage = CIImage(image: uiImage)
        
        // Applica leggera correzione di contrasto per texture più naturali
        if let colorFilter = CIFilter(name: "CIColorControls") {
            colorFilter.setValue(ciImage, forKey: kCIInputImageKey)
            colorFilter.setValue(1.02, forKey: kCIInputContrastKey) // Leggero aumento contrasto
            colorFilter.setValue(0.95, forKey: kCIInputSaturationKey) // Leggera desaturazione
            ciImage = colorFilter.outputImage ?? ciImage
        }
        
        // Salva in cache
        grainTextureCache[textureType] = ciImage
        return ciImage
    }
    
    /// Scala e replica la texture per coprire l'intera area dell'immagine
    private func scaledAndTiled(_ texture: CIImage, to extent: CGRect, scale: CGFloat, textureType: GrainTextureType) -> CIImage {
        let cacheKey = ScaledGrainKey(
            textureType: textureType,
            width: Int(extent.width.rounded()),
            height: Int(extent.height.rounded()),
            uvScale: scale
        )
        
        // Controlla la cache
        if let cached = scaledGrainCache[cacheKey] {
            return cached
        }
        
        // Calcola la scala tenendo conto delle caratteristiche del tipo di texture
        let baseScale = textureType.uvScale
        let finalScale = baseScale * scale
        
        // Calcola quanto scalare la texture per coprire l'area richiesta
        let textureSize = texture.extent.size
        let scaleX = (extent.width / textureSize.width) * finalScale
        let scaleY = (extent.height / textureSize.height) * finalScale
        
        // Applica trasformazione di scala
        let transform = CGAffineTransform(scaleX: scaleX, y: scaleY)
        let scaledTexture = texture.transformed(by: transform)
        
        // Applica tiling per riempire l'area
        let tiledTexture: CIImage
        if let tileFilter = CIFilter(name: "CIAffineTile") {
            tileFilter.setValue(scaledTexture, forKey: kCIInputImageKey)
            tileFilter.setValue(CGAffineTransform.identity, forKey: kCIInputTransformKey)
            tiledTexture = tileFilter.outputImage?.cropped(to: extent) ?? scaledTexture.cropped(to: extent)
        } else {
            tiledTexture = scaledTexture.cropped(to: extent)
        }
        
        // Salva in cache
        scaledGrainCache[cacheKey] = tiledTexture
        return tiledTexture
    }
    
    /// Applica blending tra immagine e texture
    private func blend(input: CIImage, texture: CIImage, mode: FilmGrainBlendMode) -> CIImage? {
        guard let blendFilter = CIFilter(name: mode.ciFilterName) else {
            print("❌ [FilmGrain] Filtro blend '\(mode.ciFilterName)' non disponibile")
            return input
        }
        
        blendFilter.setValue(input, forKey: kCIInputImageKey)
        blendFilter.setValue(texture, forKey: kCIInputBackgroundImageKey)
        
        return blendFilter.outputImage
    }
    
    /// Miscela l'immagine blended con l'originale in base all'intensità
    private func mix(original: CIImage, blended: CIImage, intensity: CGFloat) -> CIImage {
        // Clamp dell'intensità
        let clampedIntensity = max(0.0, min(1.0, intensity))
        
        // Se intensità è 0, restituisci l'originale
        guard clampedIntensity > 0.0 else {
            return original
        }
        
        // Se intensità è 1, restituisci il blended
        guard clampedIntensity < 1.0 else {
            return blended
        }
        
        // Usa CIBlendWithAlphaMask per controllo fine dell'intensità
        guard let maskFilter = CIFilter(name: "CIConstantColorGenerator") else {
            return blended
        }
        
        // Crea una maschera uniforme con l'intensità desiderata
        let maskColor = CIColor(red: clampedIntensity, green: clampedIntensity, blue: clampedIntensity, alpha: 1.0)
        maskFilter.setValue(maskColor, forKey: kCIInputColorKey)
        
        guard let mask = maskFilter.outputImage?.cropped(to: original.extent),
              let blendWithMaskFilter = CIFilter(name: "CIBlendWithAlphaMask") else {
            return blended
        }
        
        blendWithMaskFilter.setValue(original, forKey: kCIInputImageKey)
        blendWithMaskFilter.setValue(blended, forKey: kCIInputBackgroundImageKey)
        blendWithMaskFilter.setValue(mask, forKey: kCIInputMaskImageKey)
        
        return blendWithMaskFilter.outputImage ?? blended
    }
    
    /// Aggiunge rumore dinamico leggero per rendere la grana "viva"
    private func addDynamicNoise(over texture: CIImage, amount: CGFloat) -> CIImage {
        guard amount > 0.0 else { return texture }
        
        // Genera rumore casuale
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator") else {
            return texture
        }
        
        guard let noise = noiseFilter.outputImage?.cropped(to: texture.extent) else {
            return texture
        }
        
        // Scala il rumore per renderlo sottile
        guard let scaleFilter = CIFilter(name: "CIColorMatrix") else {
            return texture
        }
        
        let scale = amount // Molto sottile
        scaleFilter.setValue(noise, forKey: kCIInputImageKey)
        scaleFilter.setValue(CIVector(x: scale, y: 0, z: 0, w: 0), forKey: "inputRVector")
        scaleFilter.setValue(CIVector(x: 0, y: scale, z: 0, w: 0), forKey: "inputGVector")
        scaleFilter.setValue(CIVector(x: 0, y: 0, z: scale, w: 0), forKey: "inputBVector")
        scaleFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        scaleFilter.setValue(CIVector(x: 0.5, y: 0.5, z: 0.5, w: 0), forKey: "inputBiasVector")
        
        guard let scaledNoise = scaleFilter.outputImage else {
            return texture
        }
        
        // Miscela il rumore con la texture esistente usando Overlay
        guard let overlayFilter = CIFilter(name: "CIOverlayBlendMode") else {
            return texture
        }
        
        overlayFilter.setValue(texture, forKey: kCIInputImageKey)
        overlayFilter.setValue(scaledNoise, forKey: kCIInputBackgroundImageKey)
        
        return overlayFilter.outputImage ?? texture
    }
    
    // MARK: - Cache Management
    
    /// Pulisce tutte le cache (da chiamare in caso di memoria bassa)
    public func clearCaches() {
        grainTextureCache.removeAll()
        scaledGrainCache.removeAll()
        GrainAssetLoader.clearCache()
        print("🗑️ [FilmGrain] Tutte le cache pulite")
    }
    
    /// Pre-carica tutte le texture per prestazioni ottimali
    private func preloadTextures() {
        GrainAssetLoader.preloadAllTextures()
        
        // Pre-carica anche le CIImage
        for _ in GrainTextureType.allCases {
            _ = texture(for: 1.0) // Carica usando size standard
        }
    }
}

// MARK: - Live Session Support

extension FilmGrainProcessor {
    
    /// Sessione per anteprime live ultra-fluide (equivalente a GrainRenderSession)
    public final class LiveSession {
        private let processor: FilmGrainProcessor
        private let baseImage: CIImage
        private let config: FilmGrainConfig
        private let context: CIContext
        
        public init?(processor: FilmGrainProcessor = .shared, image: UIImage, baseConfig: FilmGrainConfig) {
            guard let ciImage = CIImage(image: image) else { return nil }
            
            self.processor = processor
            self.baseImage = ciImage
            self.config = baseConfig
            self.context = processor.previewContext
        }
        
        /// Render sincrono con variazione solo dell'intensità
        public func render(intensity: CGFloat) -> UIImage? {
            var modifiedConfig = config
            modifiedConfig.intensity = intensity
            
            guard let processedCI = processor.applyCoreImageEffect(to: baseImage, config: modifiedConfig),
                  let cgImage = context.createCGImage(processedCI, from: processedCI.extent) else {
                return nil
            }
            
            return UIImage(cgImage: cgImage)
        }
        
        /// Render asincrono per performance ottimali
        public func renderAsync(intensity: CGFloat, completion: @escaping (UIImage?) -> Void) {
            processor.processingQueue.async { [weak self] in
                let result = self?.render(intensity: intensity)
                DispatchQueue.main.async {
                    completion(result)
                }
            }
        }
    }
    
    /// Crea una sessione live per anteprime fluide
    public func makeLiveSession(for image: UIImage, config: FilmGrainConfig) -> LiveSession? {
        return LiveSession(processor: self, image: image, baseConfig: config)
    }
}

#endif