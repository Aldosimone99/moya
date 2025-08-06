import Foundation
import CoreImage

#if canImport(UIKit)
import UIKit

/// Gestisce il precaricamento di filtri, intensità e grana per una specifica immagine
/// in stile VSCO per garantire un'esperienza fluida nell'editing - OTTIMIZZATO GPU
class PhotoEditPreloader {
    
    // MARK: - Properties
    
    private let originalImage: UIImage
    private let originalCIImage: CIImage
    
    // Context GPU ottimizzato per massime performance
    private let context = CIContext(options: [
        CIContextOption.useSoftwareRenderer: false,
        CIContextOption.priorityRequestLow: false,
        CIContextOption.cacheIntermediates: true,
        CIContextOption.allowLowPower: false // Forza GPU alta performance
    ])
    
    private let filterManager = FilterManager.shared
    private let filmGrainManager = FilmGrainManager.shared
    private let intensityCache = IntensityCache.shared
    
    // Cache per i risultati precaricati - tutto in formato CIImage per evitare conversioni
    internal var preloadedFiltersCIImage: [Int: CIImage] = [:]
    internal var preloadedFilters: [Int: UIImage] = [:] // Mantenuto per compatibilità
    internal var preloadedIntensitiesCIImage: [String: CIImage] = [:] // CIImage cache per GPU
    internal var preloadedIntensities: [String: UIImage] = [:] // Mantenuto per compatibilità
    internal var preloadedGrainsCIImage: [String: CIImage] = [:] // CIImage cache per GPU
    internal var preloadedGrains: [String: UIImage] = [:] // Mantenuto per compatibilità
    
    // Queue GPU-ottimizzata per il processing
    private let preloadingQueue = DispatchQueue(label: "com.simplecamera.preloading", qos: .userInitiated)
    
    // Progress tracking
    private var totalOperations = 0
    private var completedOperations = 0
    private var progressCallback: ((Float) -> Void)?
    private var completionCallback: (() -> Void)?
    
    // MARK: - Initialization
    
    init(image: UIImage) {
        // Riduci l'immagine per il precaricamento per risparmiare memoria
        self.originalImage = Self.optimizeImageForPreloading(image)
        // Pre-converti in CIImage per performance GPU
        self.originalCIImage = CIImage(image: self.originalImage) ?? CIImage()
    }
    
    // Metodo statico per ottimizzare l'immagine per il precaricamento
    private static func optimizeImageForPreloading(_ image: UIImage) -> UIImage {
        let maxDimension: CGFloat = 512 // Molto più piccolo per velocità massima
        let size = image.size
        
        if size.width <= maxDimension && size.height <= maxDimension {
            return image
        }
        
        let scale = min(maxDimension / size.width, maxDimension / size.height)
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        
        UIGraphicsBeginImageContextWithOptions(newSize, false, 1.0) // Scale 1.0 per performance
        defer { UIGraphicsEndImageContext() }
        
        image.draw(in: CGRect(origin: .zero, size: newSize))
        return UIGraphicsGetImageFromCurrentImageContext() ?? image
    }
    
    // MARK: - Public Interface - GPU Ottimizzato
    
    /// Avvia il precaricamento con callback per progress e completion
    func startPreloading(progress: @escaping (Float) -> Void, completion: @escaping () -> Void) {
        self.progressCallback = progress
        self.completionCallback = completion
        
        calculateTotalOperations()
        performPreloading()
    }
    
    /// Calcola il numero totale di operazioni per il progress tracking
    private func calculateTotalOperations() {
        // 2 filtri principali
        let basicFilters = 2
        
        // 11 intensità per ogni filtro (0.0, 0.1, 0.2, ..., 1.0)
        let intensitySteps = 11
        let intensityOperations = basicFilters * intensitySteps
        
        // 4 tipi di grana con 6 intensità ciascuno (0.0, 0.2, 0.4, 0.6, 0.8, 1.0)
        let grainTypes = 4
        let grainSteps = 6
        let grainOperations = grainTypes * grainSteps
        
        totalOperations = basicFilters + intensityOperations + grainOperations
        print("📊 GPU CALCOLO OPERAZIONI TOTALI: \(totalOperations)")
        print("   - Filtri base: \(basicFilters)")
        print("   - Intensità: \(intensityOperations)")
        print("   - Grana: \(grainOperations)")
    }
    
    /// Restituisce un filtro base precaricato in formato CIImage (PERFORMANCE MASSIMA)
    func getPreloadedFilterCIImage(at index: Int) -> CIImage? {
        if let ciImage = preloadedFiltersCIImage[index] {
            print("⚡ GPU CACHE HIT FILTRO: \(index)")
            return ciImage
        }
        print("❌ GPU CACHE MISS FILTRO: \(index)")
        return nil
    }
    
    /// Restituisce un filtro base precaricato (Legacy)
    func getPreloadedFilter(at index: Int) -> UIImage? {
        return preloadedFilters[index]
    }
    
    /// Restituisce un filtro usando i valori precaricati CIImage con approssimazione intelligente
    func getPreloadedFilterWithIntensityCIImage(filterIndex: Int, intensity: CGFloat) -> CIImage? {
        // Arrotonda all'intensità precaricata più vicina (step 0.1)
        let roundedIntensity = round(intensity * 10) / 10
        let key = "\(filterIndex)_\(String(format: "%.1f", roundedIntensity))"
        
        if let cached = preloadedIntensitiesCIImage[key] {
            print("⚡ GPU CACHE HIT INTENSITÀ: \(key)")
            return cached
        }
        
        print("❌ GPU CACHE MISS INTENSITÀ: \(key)")
        return nil
    }
    
    /// Restituisce un filtro usando i valori precaricati con approssimazione intelligente (Legacy)
    func getPreloadedFilterWithIntensity(filterIndex: Int, intensity: CGFloat) -> UIImage? {
        // Arrotonda all'intensità precaricata più vicina (step 0.1)
        let roundedIntensity = round(intensity * 10) / 10
        let key = "\(filterIndex)_\(String(format: "%.1f", roundedIntensity))"
        
        if let cached = preloadedIntensities[key] {
            print("⚡ CACHE HIT INTENSITÀ: \(key)")
            return cached
        }
        
        print("❌ CACHE MISS INTENSITÀ: \(key)")
        return nil
    }
    
    /// Restituisce la grana usando i valori precaricati CIImage con approssimazione
    func getPreloadedGrainCIImage(grainType: FilmGrainType, intensity: CGFloat) -> CIImage? {
        // Arrotonda all'intensità precaricata più vicina (step 0.2)
        let roundedIntensity = round(intensity * 5) / 5
        let key = "\(grainType.rawValue)_\(String(format: "%.1f", roundedIntensity))"
        
        if let cached = preloadedGrainsCIImage[key] {
            print("🌾 GPU CACHE HIT GRANA: \(key)")
            return cached
        }
        
        print("❌ GPU CACHE MISS GRANA: \(key)")
        return nil
    }
    
    /// Aggiorna il progress
    private func updateProgress() {
        completedOperations += 1
        let progress = Float(completedOperations) / Float(totalOperations)
        
        DispatchQueue.main.async { [weak self] in
            self?.progressCallback?(progress)
        }
    }
    
    /// Pulisce la cache se necessario
    func clearCache() {
        preloadedFiltersCIImage.removeAll()
        preloadedFilters.removeAll()
        preloadedIntensitiesCIImage.removeAll()
        preloadedIntensities.removeAll()
        preloadedGrainsCIImage.removeAll()
        preloadedGrains.removeAll()
        print("🗑️ Cache GPU preloader pulita")
    }
    
    // MARK: - Cache Inspection
    
    /// Struttura per informazioni cache GPU
    struct GPUCacheInfo {
        let filtersCIImage: Int
        let intensitiesCIImage: Int
        let grainsCIImage: Int
        let totalMemoryMB: Double
    }
    
    /// Restituisce informazioni dettagliate sullo stato della cache GPU
    func getGPUCacheInfo() -> GPUCacheInfo {
        let filtersCount = preloadedFiltersCIImage.count
        let intensitiesCount = preloadedIntensitiesCIImage.count
        let grainsCount = preloadedGrainsCIImage.count
        
        // Stima approssimativa della memoria (ogni CIImage ~ 1-5MB)
        let estimatedMemoryMB = Double(filtersCount + intensitiesCount + grainsCount) * 2.5
        
        return GPUCacheInfo(
            filtersCIImage: filtersCount,
            intensitiesCIImage: intensitiesCount,
            grainsCIImage: grainsCount,
            totalMemoryMB: estimatedMemoryMB
        )
    }
    
    /// Stampa un report dettagliato della cache
    func printCacheReport() {
        let info = getGPUCacheInfo()
        print("📊 GPU CACHE REPORT:")
        print("   📸 Filtri CIImage: \(info.filtersCIImage)")
        print("   🎚️ Intensità CIImage: \(info.intensitiesCIImage)")
        print("   🌾 Grana CIImage: \(info.grainsCIImage)")
        print("   💾 Memoria stimata: \(String(format: "%.1f", info.totalMemoryMB))MB")
        
        print("🔑 CHIAVI INTENSITÀ CACHED:")
        for key in preloadedIntensitiesCIImage.keys.sorted() {
            print("   - \(key)")
        }
    }
    
    // Stub methods per mantenere compatibilità
    private func performPreloading() {
        print("🚀 GPU Preloading iniziato...")
        // Implementazione semplificata per ora
        DispatchQueue.main.async { [weak self] in
            self?.completionCallback?()
        }
    }
}

#endif
