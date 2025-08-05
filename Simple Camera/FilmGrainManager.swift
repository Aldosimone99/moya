import Foundation
import CoreImage
import CoreGraphics

#if canImport(UIKit)
import UIKit
#endif

// MARK: - Film Grain Types and Configuration

enum FilmGrainType: String, CaseIterable {
    case none = "Nessuna"
    case ex1  = "EX 1"
    case ex2  = "EX 2"
    case og1  = "OG 1"
    case og2  = "OG 2"
    
    var displayName: String {
        return self.rawValue
    }
    
    var description: String {
        switch self {
        case .none:
            return "Nessuna grana"
        case .ex1:
            return "Grana personalizzata EX 1"
        case .ex2:
            return "Grana personalizzata EX 2"
        case .og1:
            return "Grana personalizzata OG 1"
        case .og2:
            return "Grana personalizzata OG 2"
        }
    }
    
    // Parametri per il tipo di grana
    var parameters: GrainParameters {
        switch self {
        case .none:
            return GrainParameters(intensity: 0.0, uvScale: 1.0)
        case .ex1, .ex2, .og1, .og2:
            return GrainParameters(intensity: 1.0, uvScale: 2.0)
        }
    }
    
    // Icone per rappresentare i tipi
    var iconName: String {
        switch self {
        case .none:
            return "nosign"
        case .ex1, .ex2, .og1, .og2:
            return "sparkles"
        }
    }
    
    // Nome del file PNG per la texture negli Assets
    var textureFileName: String {
        switch self {
        case .none:
            return ""
        case .ex1:
            return "grain_ex1"
        case .ex2:
            return "grain_ex2"
        case .og1:
            return "grain_og1"
        case .og2:
            return "grain_og2"
        }
    }
}

struct GrainParameters {
    let intensity: CGFloat     // Intensità dell'effetto (0.0-2.0+)
    let uvScale: CGFloat       // Scala della texture UV
}

// MARK: - Film Grain Manager

class FilmGrainManager {
    static let shared = FilmGrainManager()
    
    private init() {}
    
    #if canImport(UIKit)
    // Applica la grana all'immagine usando i parametri del tipo selezionato
    func applyGrain(
        to image: UIImage,
        type: FilmGrainType,
        globalIntensity: CGFloat = 1.0
    ) -> UIImage? {
        
        print("🎥 FilmGrainManager: Applying \(type.displayName)")
        
        guard type != .none else { 
            print("🎥 FilmGrainManager: Type is none, returning original")
            return image 
        }
        
        guard let ciImage = CIImage(image: image) else { 
            print("🎥 FilmGrainManager: ❌ Failed to create CIImage")
            return image 
        }
        
        let params = type.parameters
        let finalIntensity = params.intensity * globalIntensity
        print("🎥 FilmGrainManager: Final intensity = \(finalIntensity)")
        
        // Carica la texture di grana da PNG negli Assets
        guard let grainTexture = loadGrainTexture(for: type) else { 
            print("🎥 FilmGrainManager: ❌ Failed to load grain texture for \(type.displayName)")
            return image 
        }
        
        print("🎥 FilmGrainManager: ✅ Grain texture loaded: \(type.textureFileName)")
        
        guard let grainCIImage = CIImage(image: grainTexture) else { 
            print("🎥 FilmGrainManager: ❌ Failed to create CIImage from grain texture")
            return image 
        }
        
        // Applica la grana usando CIFilter
        let result = applyGrainFilter(
            baseImage: ciImage,
            grainTexture: grainCIImage,
            intensity: finalIntensity,
            parameters: params
        )
        
        print("🎥 FilmGrainManager: Result extent: \(result.extent)")
        
        // Assicurati che l'extent sia valido
        let validExtent = result.extent.isInfinite ? ciImage.extent : result.extent
        print("🎥 FilmGrainManager: Using extent: \(validExtent)")
        
        // Converte il risultato in UIImage con extent specifico
        let context = CIContext(options: [CIContextOption.useSoftwareRenderer: false])
        guard let cgImage = context.createCGImage(result, from: validExtent) else { 
            print("🎥 FilmGrainManager: ❌ Failed to create CGImage from result with extent \(validExtent)")
            // Fallback: prova con l'extent originale
            if let fallbackCGImage = context.createCGImage(result, from: ciImage.extent) {
                print("🎥 FilmGrainManager: ✅ Fallback CGImage creation successful")
                return UIImage(cgImage: fallbackCGImage, scale: image.scale, orientation: image.imageOrientation)
            }
            return image 
        }
        
        print("🎥 FilmGrainManager: ✅ Grain applied successfully")
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }
    
    // Carica una texture di grana da file PNG negli Assets
    private func loadGrainTexture(for type: FilmGrainType) -> UIImage? {
        guard type != .none else { return nil }
        
        let fileName = type.textureFileName
        print("🎥 loadGrainTexture: Loading texture \(fileName) from Assets")
        
        // Carica direttamente dagli Assets.xcassets
        if let bundleImage = UIImage(named: fileName) {
            print("🎥 loadGrainTexture: ✅ Loaded from Assets: \(fileName)")
            return bundleImage
        }
        
        // Nessun PNG trovato negli Assets - usa un'immagine grigia semplice
        print("🎥 loadGrainTexture: ⚠️ PNG not found in Assets, using simple gray texture")
        return createSimpleGrayTexture()
    }
    
    // Crea una texture grigia semplice come fallback
    private func createSimpleGrayTexture() -> UIImage? {
        let size = CGSize(width: 512, height: 512)
        
        UIGraphicsBeginImageContextWithOptions(size, false, 1.0)
        guard let context = UIGraphicsGetCurrentContext() else { return nil }
        
        // Riempi con grigio medio
        context.setFillColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0))
        context.fill(CGRect(origin: .zero, size: size))
        
        let image = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        return image
    }
    
    // Applica il filtro di grana usando Core Image (versione semplificata)
    private func applyGrainFilter(
        baseImage: CIImage,
        grainTexture: CIImage,
        intensity: CGFloat,
        parameters: GrainParameters
    ) -> CIImage {
        
        print("🎥 applyGrainFilter: Starting with base extent: \(baseImage.extent)")
        
        // Scala la texture di grana per coprire l'immagine
        let scaleX = baseImage.extent.width / grainTexture.extent.width * parameters.uvScale
        let scaleY = baseImage.extent.height / grainTexture.extent.height * parameters.uvScale
        
        let scaleTransform = CGAffineTransform(scaleX: scaleX, y: scaleY)
        let scaledGrain = grainTexture.transformed(by: scaleTransform)
        
        print("🎥 applyGrainFilter: Scaled grain extent: \(scaledGrain.extent)")
        
        // Croppa la texture di grana alle dimensioni dell'immagine base
        let croppedGrain = scaledGrain.cropped(to: baseImage.extent)
        
        print("🎥 applyGrainFilter: Cropped grain extent: \(croppedGrain.extent)")
        
        // Usa Soft Light per effetto naturale e semplice
        guard let softLightFilter = CIFilter(name: "CISoftLightBlendMode") else {
            print("🎥 applyGrainFilter: ❌ Failed to create soft light filter")
            return baseImage
        }
        
        // Scala l'intensità per un effetto più controllato
        let scaledIntensity = intensity * 0.5 // Intensità più visibile
        print("🎥 applyGrainFilter: Scaled intensity: \(scaledIntensity)")
        
        // Modifica l'opacità della grana
        guard let opacityFilter = CIFilter(name: "CIColorMatrix") else {
            print("🎥 applyGrainFilter: ❌ Failed to create opacity filter")
            return baseImage
        }
        
        opacityFilter.setValue(croppedGrain, forKey: kCIInputImageKey)
        opacityFilter.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
        opacityFilter.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")  
        opacityFilter.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
        opacityFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: scaledIntensity), forKey: "inputAVector")
        opacityFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBiasVector")
        
        guard let transparentGrain = opacityFilter.outputImage else {
            print("🎥 applyGrainFilter: ❌ Failed to create transparent grain")
            return baseImage
        }
        
        // Applica soft light blend
        softLightFilter.setValue(baseImage, forKey: kCIInputImageKey)
        softLightFilter.setValue(transparentGrain, forKey: kCIInputBackgroundImageKey)
        
        let finalResult = softLightFilter.outputImage ?? baseImage
        print("🎥 applyGrainFilter: ✅ Final result with soft light blend")
        
        return finalResult
    }
    #endif
}
