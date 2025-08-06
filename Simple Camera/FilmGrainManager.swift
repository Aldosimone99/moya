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
    
    // Context GPU condiviso per performance ottimali
    private let gpuContext = CIContext(options: [
        CIContextOption.useSoftwareRenderer: false,
        CIContextOption.priorityRequestLow: false,
        CIContextOption.cacheIntermediates: true
    ])
    
    // Cache delle texture di grana pre-convertite in CIImage per GPU
    private var grainTextureCache: [FilmGrainType: CIImage] = [:]
    
    private init() {
        #if canImport(UIKit)
        // Pre-carica tutte le texture di grana all'inizializzazione
        preloadGrainTextures()
        #endif
    }
    
    #if canImport(UIKit)
    /// Pre-carica tutte le texture di grana in formato CIImage per massimizzare le performance GPU
    private func preloadGrainTextures() {
        for grainType in FilmGrainType.allCases {
            if grainType != .none, let texture = loadGrainTexture(for: grainType) {
                grainTextureCache[grainType] = CIImage(image: texture)
                print("🎥 GPU: Texture pre-caricata per \(grainType.displayName)")
            }
        }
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
    
    /// Versione GPU-ottimizzata che lavora direttamente con CIImage (RACCOMANDATO)
    func applyGrainGPUOptimized(
        to ciImage: CIImage,
        type: FilmGrainType,
        globalIntensity: CGFloat = 1.0,
        sharedContext: CIContext? = nil
    ) -> CIImage? {
        
        guard type != .none, globalIntensity > 0.0 else { 
            return ciImage 
        }
        
        // Usa il context condiviso se fornito, altrimenti quello interno
        let context = sharedContext ?? gpuContext
        
        // Recupera la texture dalla cache pre-caricata
        guard let grainTexture = grainTextureCache[type] else {
            print("🎥 GPU: ❌ Texture non trovata in cache per \(type.displayName)")
            return ciImage
        }
        
        let params = type.parameters
        let finalIntensity = params.intensity * globalIntensity
        
        // Tutto il processing rimane su GPU senza conversioni intermedie
        return applyGrainFilterGPU(
            baseImage: ciImage,
            grainTexture: grainTexture,
            intensity: finalIntensity,
            parameters: params
        )
    }
    
    /// Versione GPU ottimizzata del filtro di grana che evita conversioni CPU
    private func applyGrainFilterGPU(
        baseImage: CIImage,
        grainTexture: CIImage,
        intensity: CGFloat,
        parameters: GrainParameters
    ) -> CIImage {
        
        // Scale della texture usando operazioni GPU
        let scaleX = baseImage.extent.width / grainTexture.extent.width * parameters.uvScale
        let scaleY = baseImage.extent.height / grainTexture.extent.height * parameters.uvScale
        
        let scaleTransform = CGAffineTransform(scaleX: scaleX, y: scaleY)
        let scaledGrain = grainTexture.transformed(by: scaleTransform)
        let croppedGrain = scaledGrain.cropped(to: baseImage.extent)
        
        // Usa CIBlendWithMask per un controllo preciso dell'intensità su GPU
        guard let blendFilter = CIFilter(name: "CIBlendWithMask") else {
            print("🎥 GPU: ❌ Fallback a Soft Light")
            return applySoftLightGPU(baseImage: baseImage, grainTexture: croppedGrain, intensity: intensity)
        }
        
        // Crea maschera uniforme per l'intensità
        guard let maskGenerator = CIFilter(name: "CIConstantColorGenerator") else {
            return applySoftLightGPU(baseImage: baseImage, grainTexture: croppedGrain, intensity: intensity)
        }
        
        let scaledIntensity = intensity * 0.7 // Intensità ottimizzata
        maskGenerator.setValue(CIColor(red: scaledIntensity, green: scaledIntensity, blue: scaledIntensity, alpha: 1.0), forKey: kCIInputColorKey)
        
        guard let maskImage = maskGenerator.outputImage else {
            return applySoftLightGPU(baseImage: baseImage, grainTexture: croppedGrain, intensity: intensity)
        }
        
        // Applica blend con maschera per controllo preciso dell'intensità
        blendFilter.setValue(croppedGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(baseImage, forKey: kCIInputBackgroundImageKey)
        blendFilter.setValue(maskImage, forKey: kCIInputMaskImageKey)
        
        return blendFilter.outputImage ?? baseImage
    }
    
    /// Fallback Soft Light ottimizzato per GPU
    private func applySoftLightGPU(baseImage: CIImage, grainTexture: CIImage, intensity: CGFloat) -> CIImage {
        guard let softLightFilter = CIFilter(name: "CISoftLightBlendMode"),
              let opacityFilter = CIFilter(name: "CIColorMatrix") else {
            return baseImage
        }
        
        let scaledIntensity = intensity * 0.5
        
        // Modifica opacità su GPU
        opacityFilter.setValue(grainTexture, forKey: kCIInputImageKey)
        opacityFilter.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
        opacityFilter.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
        opacityFilter.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
        opacityFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: scaledIntensity), forKey: "inputAVector")
        opacityFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBiasVector")
        
        guard let transparentGrain = opacityFilter.outputImage else { return baseImage }
        
        softLightFilter.setValue(baseImage, forKey: kCIInputImageKey)
        softLightFilter.setValue(transparentGrain, forKey: kCIInputBackgroundImageKey)
        
        return softLightFilter.outputImage ?? baseImage
    }
    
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
        
        // Usa il context condiviso se fornito, altrimenti quello interno
        let context = gpuContext
        
        // Usa la versione GPU ottimizzata se disponibile
        if let grainedCIImage = applyGrainGPUOptimized(to: ciImage, type: type, globalIntensity: globalIntensity, sharedContext: context) {
            if let cgImage = context.createCGImage(grainedCIImage, from: grainedCIImage.extent) {
                return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
            }
        }
        
        // Fallback al metodo legacy se necessario
        return image
    }
    #endif
}
