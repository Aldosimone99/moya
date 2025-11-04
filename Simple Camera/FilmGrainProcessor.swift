//
//  FilmGrainProcessor.swift
//  Simple Camera
//
//  Clean VSCO Grain System - Procedural Noise Generation
//

import UIKit
import CoreImage
import Foundation

// MARK: - FilmGrainApplying Protocol
protocol FilmGrainApplying {
    func apply(to image: UIImage, config: FilmGrainConfig) -> UIImage?
}

// MARK: - FilmGrainProcessor
class FilmGrainProcessor: ObservableObject, FilmGrainApplying {
    
    static let shared = FilmGrainProcessor()
    
    private init() {}
    
    // MARK: - Grain Application Methods
    
    func applyGrainToImage(_ originalImage: UIImage, 
                          intensity: Float, 
                          size: Float, 
                          blendMode: FilmGrainBlendMode) -> UIImage {
        return applyCoreImageEffect(to: originalImage, 
                                  intensity: intensity, 
                                  size: size, 
                                  blendMode: blendMode)
    }
    
    // Core Image implementation using new Clean Grain system
    private func applyCoreImageEffect(to image: UIImage, 
                                    intensity: Float, 
                                    size: Float, 
                                    blendMode: FilmGrainBlendMode) -> UIImage {
        guard intensity > 0 else {
            return image
        }
        
        // Convert old blend mode to new one
        let cleanBlendMode: GrainBlendMode = (blendMode == .overlay) ? .overlay : .softLight
        
        // Create clean grain config (note: no blendMode parameter in CleanGrainConfig)
        let config = CleanGrainConfig(
            intensity: CGFloat(intensity),
            size: CGFloat(size),
            shadowBias: 0.7 // Default value for clean VSCO-style grain
        )
        
        // Apply clean grain using procedural noise generation directly to UIImage
        guard let outputImage = CleanGrainProcessor.shared.apply(to: image, config: config) else {
            return image
        }
        
        return outputImage
    }
    
    // MARK: - Cache Management
    
    func clearCache() {
        // No cache management needed for procedural grain
        // The clean grain system generates procedural noise on demand
    }
    
    func preloadGrainTextures() {
        // No preloading needed for procedural grain
        // The clean grain system generates procedural noise on demand
    }
    
    // MARK: - Legacy API Support
    
    // Legacy method signatures for backward compatibility
    func apply(to image: UIImage, config: FilmGrainConfig) -> UIImage? {
        return applyGrainToImage(image, 
                               intensity: Float(config.intensity), 
                               size: Float(config.size), 
                               blendMode: config.blendMode)
    }
    
    // Async version for legacy compatibility
    func applyAsync(to image: UIImage, config: FilmGrainConfig, completion: @escaping (UIImage?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = self?.apply(to: image, config: config)
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }
    
    // Sync version with CIImage for legacy compatibility
    func applySync(grain config: FilmGrainConfig, to ciImage: CIImage) throws -> CIImage {
        // Convert CIImage to UIImage temporarily
        let context = CIContext()
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else {
            throw NSError(domain: "FilmGrainProcessor", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to convert CIImage to CGImage"])
        }
        
        let uiImage = UIImage(cgImage: cgImage)
        
        // Apply grain using new system
        guard let resultUIImage = apply(to: uiImage, config: config) else {
            throw NSError(domain: "FilmGrainProcessor", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to apply grain"])
        }
        
        // Convert back to CIImage
        guard let resultCIImage = CIImage(image: resultUIImage) else {
            throw NSError(domain: "FilmGrainProcessor", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to convert result to CIImage"])
        }
        
        return resultCIImage
    }
    
    // Legacy async version with Result and CIImage
    func apply(grain config: FilmGrainConfig, to ciImage: CIImage, completion: @escaping (Result<CIImage, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            do {
                let result = try self?.applySync(grain: config, to: ciImage)
                DispatchQueue.main.async {
                    if let result = result {
                        completion(.success(result))
                    } else {
                        completion(.failure(NSError(domain: "FilmGrainProcessor", code: 4, userInfo: [NSLocalizedDescriptionKey: "Processor unavailable"])))
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
            }
        }
    }
    
    func clearCaches() {
        clearCache()
    }
}

// MARK: - Live Session Support
extension FilmGrainProcessor {
    
    /// Sessione per anteprime live ultra-fluide
    class LiveSession {
        private let processor: FilmGrainProcessor
        private let baseImage: UIImage
        private let config: FilmGrainConfig
        
        init?(processor: FilmGrainProcessor = .shared, image: UIImage, baseConfig: FilmGrainConfig) {
            self.processor = processor
            self.baseImage = image
            self.config = baseConfig
        }
        
        /// Render sincrono con variazione solo dell'intensità
        func render(intensity: CGFloat) -> UIImage? {
            var modifiedConfig = config
            modifiedConfig.intensity = intensity
            
            return processor.apply(to: baseImage, config: modifiedConfig)
        }
        
        /// Render asincrono per performance ottimali
        func renderAsync(intensity: CGFloat, completion: @escaping (UIImage?) -> Void) {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let result = self?.render(intensity: intensity)
                DispatchQueue.main.async {
                    completion(result)
                }
            }
        }
    }
    
    /// Crea una sessione live per anteprime fluide
    func makeLiveSession(for image: UIImage, config: FilmGrainConfig) -> LiveSession? {
        return LiveSession(processor: self, image: image, baseConfig: config)
    }
}