import Foundation
import CoreImage

#if canImport(UIKit)
import UIKit
#endif

/// Sistema di cache per l'interpolazione di intensità dei filtri
/// Ottimizzato per operazioni GPU pure
class IntensityCache {
    static let shared = IntensityCache()
    
    // Context GPU condiviso
    private let context = CIContext(options: [
        CIContextOption.useSoftwareRenderer: false,
        CIContextOption.priorityRequestLow: false,
        CIContextOption.cacheIntermediates: true
    ])
    
    // Cache per interpolazioni complesse
    private var interpolationCache: [String: CIImage] = [:]
    
    private init() {}
    
    /// Ottiene intensità interpolata usando fallback legacy (compatibilità)
    #if canImport(UIKit)
    func getInterpolatedIntensity(
        filterName: String,
        targetIntensity: CGFloat,
        baseImage: UIImage,
        filterManager: FilterManager
    ) -> UIImage? {
        
        let cacheKey = "\(filterName)_\(String(format: "%.2f", targetIntensity))"
        
        // Controlla cache
        if let cached = interpolationCache[cacheKey] {
            if let cgImage = context.createCGImage(cached, from: cached.extent) {
                return UIImage(cgImage: cgImage)
            }
        }
        
        // Applica filtro al volo usando il metodo GPU-ottimizzato
        guard let ciImage = CIImage(image: baseImage),
              let filteredCIImage = filterManager.applyCIFilter(named: filterName, to: ciImage, context: context) else {
            return nil
        }
        
        // Applica intensità con blend
        let blendedImage = applyIntensityBlend(
            original: ciImage,
            filtered: filteredCIImage,
            intensity: targetIntensity
        )
        
        // Cache risultato
        interpolationCache[cacheKey] = blendedImage
        
        // Converti a UIImage
        if let cgImage = context.createCGImage(blendedImage, from: blendedImage.extent) {
            return UIImage(cgImage: cgImage)
        }
        
        return nil
    }
    #endif
    
    /// Applica intensità con blend GPU ottimizzato
    private func applyIntensityBlend(original: CIImage, filtered: CIImage, intensity: CGFloat) -> CIImage {
        if intensity == 0.0 { return original }
        if intensity == 1.0 { return filtered }
        
        // Usa CIBlendWithMask per controllo preciso
        guard let blendFilter = CIFilter(name: "CIBlendWithMask"),
              let maskFilter = CIFilter(name: "CIConstantColorGenerator") else {
            return filtered
        }
        
        maskFilter.setValue(CIColor(red: intensity, green: intensity, blue: intensity, alpha: 1.0), forKey: kCIInputColorKey)
        
        guard let maskImage = maskFilter.outputImage else { return filtered }
        
        blendFilter.setValue(filtered, forKey: kCIInputImageKey)
        blendFilter.setValue(original, forKey: kCIInputBackgroundImageKey)
        blendFilter.setValue(maskImage, forKey: kCIInputMaskImageKey)
        
        return blendFilter.outputImage ?? filtered
    }
    
    /// Pulisce la cache
    func clearCache() {
        interpolationCache.removeAll()
        print("🗑️ IntensityCache pulita")
    }
}
