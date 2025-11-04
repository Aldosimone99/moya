//
//  FilmGrainAssets.swift
//  Simple Camera
//
//  Created by FilmGrain System on 04/11/2024.
//

import Foundation
import CoreImage

#if canImport(UIKit)
import UIKit
#endif

// MARK: - Film Grain Configuration

/// Configurazione completa per l'effetto Film Grain in stile VSCO
public struct FilmGrainConfig {
    /// Intensità della grana (0.0 = invisibile, 1.0 = massima)
    public var intensity: CGFloat
    
    /// Dimensione della grana (0.5 = fine, 2.5 = grossolana)
    public var size: CGFloat
    
    /// Modalità di blending per combinare la texture con l'immagine
    public var blendMode: FilmGrainBlendMode
    
    /// Aggiungi rumore dinamico per rendere la grana "viva"
    public var addDynamicNoise: Bool
    
    /// Configurazione predefinita VSCO-style
    public static let `default` = FilmGrainConfig(
        intensity: 0.35,
        size: 1.0,
        blendMode: .overlay,
        addDynamicNoise: true
    )
    
    public init(intensity: CGFloat = 0.35, 
                size: CGFloat = 1.0, 
                blendMode: FilmGrainBlendMode = .overlay, 
                addDynamicNoise: Bool = true) {
        self.intensity = max(0.0, min(1.0, intensity))
        self.size = max(0.5, min(2.5, size))
        self.blendMode = blendMode
        self.addDynamicNoise = addDynamicNoise
    }
}

// MARK: - Blend Modes

/// Modalità di blending supportate per la grana
public enum FilmGrainBlendMode: String, CaseIterable {
    case overlay = "overlay"
    case softLight = "softLight"
    
    /// Nome del filtro Core Image corrispondente
    var ciFilterName: String {
        switch self {
        case .overlay:
            return "CIOverlayBlendMode"
        case .softLight:
            return "CISoftLightBlendMode"
        }
    }
    
    /// Nome display per UI
    var displayName: String {
        switch self {
        case .overlay:
            return "Overlay"
        case .softLight:
            return "Soft Light"
        }
    }
}

// MARK: - Texture Mapping

/// Mappa la dimensione alle texture disponibili (usando le texture esistenti)
internal enum GrainTextureType: String, CaseIterable {
    case fine = "grain_og1"      // < 0.9 → texture fine (OG 1)
    case medium = "grain_og2"    // 0.9-1.4 → texture media (OG 2)  
    case coarse = "grain_ex1"    // 1.4-2.0 → texture grossa (EX 1)
    case strong = "grain_ex2"    // 2.0+ → texture molto grossa (EX 2)
    
    /// Determina il tipo di texture in base alla dimensione
    static func from(size: CGFloat) -> GrainTextureType {
        switch size {
        case ..<0.9:
            return .fine
        case 0.9..<1.4:
            return .medium
        case 1.4..<2.0:
            return .coarse
        default:
            return .strong
        }
    }
    
    /// Intensità base per questo tipo di texture
    var baseIntensity: CGFloat {
        switch self {
        case .fine:
            return 0.8      // Texture fine → intensità ridotta
        case .medium:
            return 1.0      // Texture media → intensità normale
        case .coarse:
            return 1.1      // Texture grossa → intensità aumentata
        case .strong:
            return 1.2      // Texture molto grossa → intensità massima
        }
    }
    
    /// Scala UV per questo tipo di texture
    var uvScale: CGFloat {
        switch self {
        case .fine:
            return 1.8      // Texture fine → pattern più denso
        case .medium:
            return 1.5      // Texture media → scala normale
        case .coarse:
            return 1.2      // Texture grossa → pattern più largo
        case .strong:
            return 1.0      // Texture molto grossa → scala minima
        }
    }
}

// MARK: - Asset Loading Helper

#if canImport(UIKit)
/// Helper per caricare le texture di grana dagli Assets
internal struct GrainAssetLoader {
    
    /// Cache delle texture caricate per evitare ricaricamenti
    private static var textureCache: [GrainTextureType: UIImage] = [:]
    
    /// Carica una texture di grana dagli Assets con caching
    static func loadTexture(type: GrainTextureType) -> UIImage? {
        // Controlla la cache prima
        if let cached = textureCache[type] {
            return cached
        }
        
        // Carica dagli Assets
        guard let image = UIImage(named: type.rawValue) else {
            print("⚠️ [FilmGrain] Texture '\(type.rawValue)' not found in Assets")
            return createFallbackTexture()
        }
        
        // Salva in cache e restituisci
        textureCache[type] = image
        print("✅ [FilmGrain] Loaded texture '\(type.rawValue)' (\(Int(image.size.width))×\(Int(image.size.height)))")
        return image
    }
    
    /// Pulisce la cache delle texture (da chiamare in caso di memoria bassa)
    static func clearCache() {
        textureCache.removeAll()
        print("🗑️ [FilmGrain] Texture cache cleared")
    }
    
    /// Crea una texture di fallback procedurale in caso di asset mancanti
    private static func createFallbackTexture() -> UIImage {
        let size = CGSize(width: 1024, height: 1024)
        let renderer = UIGraphicsImageRenderer(size: size)
        
        return renderer.image { context in
            let cgContext = context.cgContext
            
            // Sfondo grigio neutro
            cgContext.setFillColor(CGColor(gray: 0.5, alpha: 1.0))
            cgContext.fill(CGRect(origin: .zero, size: size))
            
            // Aggiungi pattern di rumore semplice
            cgContext.setBlendMode(.overlay)
            
            for _ in 0..<5000 {
                let x = CGFloat.random(in: 0...size.width)
                let y = CGFloat.random(in: 0...size.height)
                let intensity = CGFloat.random(in: 0.3...0.7)
                
                cgContext.setFillColor(CGColor(gray: intensity, alpha: 0.8))
                cgContext.fillEllipse(in: CGRect(x: x, y: y, width: 2, height: 2))
            }
        }
    }
    
    /// Pre-carica tutte le texture per prestazioni ottimali
    static func preloadAllTextures() {
        print("📦 [FilmGrain] Preloading all grain textures...")
        
        for textureType in GrainTextureType.allCases {
            _ = loadTexture(type: textureType)
        }
        
        print("✅ [FilmGrain] All textures preloaded (\(textureCache.count)/\(GrainTextureType.allCases.count))")
    }
}
#endif