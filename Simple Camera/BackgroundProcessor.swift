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
            
            // Ottieni predizioni smart con validazione
            let predictedIntensities = SmartCacheManager.shared.getPredictedIntensities(limit: 6)
            let predictedFilters = SmartCacheManager.shared.getPredictedFilters(limit: 3)
            
            // Validazione dati di predizione
            guard !predictedFilters.isEmpty && !predictedIntensities.isEmpty else {
                print("⚠️ BACKGROUND: Nessuna predizione valida disponibile")
                return
            }
            
            print("🎯 BACKGROUND: Processing \(predictedFilters.count) filtri e \(predictedIntensities.count) intensità")
            
            // Pre-elabora combinazioni più probabili
            for filterIndex in predictedFilters {
                // Verifica che il filterIndex sia valido
                guard filterIndex >= 0 else {
                    print("⚠️ BACKGROUND: Skipping invalid filterIndex: \(filterIndex)")
                    continue
                }
                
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
        // Validazione parametri di ingresso
        guard filterIndex >= 0 else {
            print("⚠️ BACKGROUND PROCESSOR: filterIndex non valido: \(filterIndex)")
            return
        }
        
        // Controlla se già in cache con protezione sicura
        let cacheKey = "\(filterIndex)_\(intensity)"
        
        // Protezione aggiuntiva per accesso sicuro al dictionary
        guard let preloadedDict = preloader.preloadedIntensitiesCIImage as? [String: CIImage] else {
            print("⚠️ BACKGROUND PROCESSOR: preloadedIntensitiesCIImage non è un dictionary valido")
            return
        }
        
        if preloadedDict[cacheKey] != nil {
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
            
            // Salva in cache thread-safe con protezione
            DispatchQueue.main.async {
                // Verifica che il preloader sia ancora valido e il dictionary sia corretto
                guard var preloadedDict = preloader.preloadedIntensitiesCIImage as? [String: CIImage] else {
                    print("⚠️ BACKGROUND PROCESSOR: Impossibile salvare in cache, dictionary non valido")
                    return
                }
                
                preloadedDict[cacheKey] = finalImage
                preloader.preloadedIntensitiesCIImage = preloadedDict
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
