#if canImport(UIKit)
import UIKit
import CoreImage

/// Sistema di cache intelligente che predice e precarica le intensità più probabili
class SmartCacheManager {
    static let shared = SmartCacheManager()
    
    // Analytics per predire patterns di utilizzo
    private var intensityUsageHistory: [CGFloat: Int] = [:]
    private var filterUsageHistory: [Int: Int] = [:]
    private var recentSessions: [[CGFloat]] = []
    
    // Cache predittiva
    private var predictiveCacheQueue = DispatchQueue(label: "com.smartcache.predictive", qos: .utility)
    private var isLearningEnabled = true
    
    private init() {}
    
    // MARK: - Learning System
    
    /// Registra l'uso di un'intensità per apprendimento
    func recordIntensityUsage(_ intensity: CGFloat) {
        let roundedIntensity = round(intensity * 20) / 20 // Arrotonda a step di 0.05
        intensityUsageHistory[roundedIntensity, default: 0] += 1
        
        // Mantieni storia delle ultime 10 sessioni
        if recentSessions.count >= 10 {
            recentSessions.removeFirst()
        }
        recentSessions.append([roundedIntensity])
        
        print("📊 SMART CACHE: Intensity \(roundedIntensity) usata \(intensityUsageHistory[roundedIntensity]!) volte")
    }
    
    /// Registra l'uso di un filtro
    func recordFilterUsage(_ filterIndex: Int) {
        filterUsageHistory[filterIndex, default: 0] += 1
        print("📊 SMART CACHE: Filter \(filterIndex) usato \(filterUsageHistory[filterIndex]!) volte")
    }
    
    // MARK: - Predictive Caching
    
    /// Restituisce le intensità più probabili da precaricare
    func getPredictedIntensities(limit: Int = 8) -> [CGFloat] {
        // Combina usage history + patterns comuni
        let commonIntensities: [CGFloat] = [0.0, 0.25, 0.5, 0.75, 1.0]
        let frequentIntensities = intensityUsageHistory
            .sorted { $0.value > $1.value }
            .prefix(5)
            .map { $0.key }
        
        // Merge e rimuovi duplicati
        var predicted = Set(commonIntensities + frequentIntensities)
        
        // Aggiungi valori interpolati vicini ai più usati
        for intensity in frequentIntensities.prefix(3) {
            predicted.insert(max(0.0, intensity - 0.1))
            predicted.insert(min(1.0, intensity + 0.1))
        }
        
        return Array(predicted).sorted().prefix(limit).map { $0 }
    }
    
    /// Restituisce i filtri più probabili da precaricare
    func getPredictedFilters(limit: Int = 5) -> [Int] {
        return filterUsageHistory
            .sorted { $0.value > $1.value }
            .prefix(limit)
            .map { $0.key }
    }
    
    /// Restituisce le intensità meno usate per cleanup intelligente
    func getLeastUsedIntensities(limit: Int = 10) -> [CGFloat] {
        return intensityUsageHistory
            .sorted { $0.value < $1.value } // Meno usate prima
            .prefix(limit)
            .map { $0.key }
    }
    
    /// Restituisce i filtri meno usati per cleanup intelligente
    func getLeastUsedFilters(limit: Int = 5) -> [Int] {
        return filterUsageHistory
            .sorted { $0.value < $1.value } // Meno usati prima
            .prefix(limit)
            .map { $0.key }
    }
    
    // MARK: - Analytics
    
    func printAnalytics() {
        print("🧠 SMART CACHE ANALYTICS:")
        print("📊 Top intensità:")
        for (intensity, count) in intensityUsageHistory.sorted(by: { $0.value > $1.value }).prefix(5) {
            print("   \(intensity): \(count) volte")
        }
        
        print("📊 Top filtri:")
        for (filter, count) in filterUsageHistory.sorted(by: { $0.value > $1.value }).prefix(5) {
            print("   Filter \(filter): \(count) volte")
        }
        
        let predicted = getPredictedIntensities()
        print("🔮 Intensità predette per preload: \(predicted)")
    }
}

#endif
