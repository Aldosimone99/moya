#if canImport(UIKit)
import UIKit
import CoreImage

/// Sistema di pre-processing intelligente in background
class BackgroundProcessor {
    static let shared = BackgroundProcessor()
    
    private let backgroundQueue = DispatchQueue(label: "com.background.processor", qos: .background)
    private let gpuContext = CIContext(options: [
        CIContextOption.useSoftwareRenderer: false,
        CIContextOption.priorityRequestLow: true, // Background priority
        CIContextOption.allowLowPower: true // Risparmia batteria
    ])
    
    private var isProcessing = false
    private var pendingTasks: [(CIImage, Int, [CGFloat])] = []
    
    private init() {}
    
    // MARK: - Background Processing
    
    /// Avvia pre-processing intelligente in background
    func startIntelligentPreprocessing(for image: CIImage, preloader: PhotoEditPreloader) {
        guard !isProcessing else { return }
        
        backgroundQueue.async { [weak self] in
            guard let self = self else { return }
            self.isProcessing = true
            
            print("🔄 BACKGROUND: Avvio pre-processing intelligente...")
            
            // Ottieni predizioni smart
            let predictedIntensities = SmartCacheManager.shared.getPredictedIntensities(limit: 6)
            let predictedFilters = SmartCacheManager.shared.getPredictedFilters(limit: 3)
            
            // Pre-elabora combinazioni più probabili
            for filterIndex in predictedFilters {
                for intensity in predictedIntensities {
                    autoreleasepool {
                        self.preprocessFilterCombination(
                            image: image,
                            filterIndex: filterIndex,
                            intensity: intensity,
                            preloader: preloader
                        )
                    }
                    
                    // Controllo thread-safe se il processing deve continuare
                    if !self.isProcessing {
                        print("🔄 BACKGROUND: Processing fermato, interrompo")
                        break
                    }
                }
            }
            
            self.isProcessing = false
            print("✅ BACKGROUND: Pre-processing completato")
        }
    }
    
    private func preprocessFilterCombination(image: CIImage, filterIndex: Int, intensity: CGFloat, preloader: PhotoEditPreloader) {
        // Controlla se già in cache
        let cacheKey = "\(filterIndex)_\(intensity)"
        if preloader.preloadedIntensitiesCIImage[cacheKey] != nil {
            return // Già in cache
        }
        
        // Pre-elabora con priorità bassa
        if let filterName = FilterManager.shared.filters[safe: filterIndex],
           let filteredImage = FilterManager.shared.applyCIFilter(named: filterName, to: image, context: gpuContext) {
            
            let finalImage: CIImage
            if intensity == 1.0 {
                finalImage = filteredImage
            } else if intensity == 0.0 {
                finalImage = image
            } else {
                // Blend con intensità
                finalImage = blendImages(original: image, filtered: filteredImage, intensity: intensity)
            }
            
            // Salva in cache thread-safe
            DispatchQueue.main.async {
                preloader.preloadedIntensitiesCIImage[cacheKey] = finalImage
                print("💾 BACKGROUND: Cached \(cacheKey)")
            }
        }
    }
    
    private func blendImages(original: CIImage, filtered: CIImage, intensity: CGFloat) -> CIImage {
        guard let blendFilter = CIFilter(name: "CIBlendWithMask") else { return filtered }
        
        // Crea mask uniforme per l'intensità
        let maskImage = CIImage(color: CIColor(red: intensity, green: intensity, blue: intensity, alpha: 1.0))
            .cropped(to: original.extent)
        
        // CORREZIONE: CIBlendWithMask = background * (1 - mask) + foreground * mask
        // Per intensità 0 -> mostra originale, per intensità 1 -> mostra filtrato
        blendFilter.setValue(filtered, forKey: kCIInputImageKey)            // Filtrato come foreground
        blendFilter.setValue(original, forKey: kCIInputBackgroundImageKey)  // Originale come background
        blendFilter.setValue(maskImage, forKey: kCIInputMaskImageKey)
        
        return blendFilter.outputImage ?? filtered
    }
    
    /// Ferma il processing se necessario
    func stopProcessing() {
        isProcessing = false
        pendingTasks.removeAll()
        print("🛑 BACKGROUND: Processing fermato")
    }
}

#endif
