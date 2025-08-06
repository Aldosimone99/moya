#if canImport(UIKit)
import UIKit
import CoreImage

/// Manager avanzato per gestione memoria intelligente
class AdvancedMemoryManager {
    static let shared = AdvancedMemoryManager()
    
    private let memoryWarningThreshold: Int = 100 * 1024 * 1024 // 100MB
    private let aggressiveCleanupThreshold: Int = 150 * 1024 * 1024 // 150MB
    
    private var currentMemoryUsage: Int = 0
    private var cacheReferences: [String: WeakCacheReference] = [:]
    private let memoryQueue = DispatchQueue(label: "com.memory.manager", qos: .utility)
    
    private init() {
        // Monitor memoria
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(memoryWarningReceived),
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )
        
        // Timer per pulizia periodica
        Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            self?.periodicMemoryCleanup()
        }
    }
    
    // MARK: - Memory Monitoring
    
    func registerCacheUsage(_ size: Int, identifier: String, cleaner: @escaping () -> Void) {
        memoryQueue.async { [weak self] in
            guard let self = self else { return }
            
            self.currentMemoryUsage += size
            self.cacheReferences[identifier] = WeakCacheReference(cleaner: cleaner)
            
            print("💾 MEMORY: Registrato cache \(identifier) - \(size/1024/1024)MB (Total: \(self.currentMemoryUsage/1024/1024)MB)")
            
            // Check se necessaria pulizia
            if self.currentMemoryUsage > self.memoryWarningThreshold {
                self.performIntelligentCleanup()
            }
        }
    }
    
    func unregisterCacheUsage(_ size: Int, identifier: String) {
        memoryQueue.async { [weak self] in
            guard let self = self else { return }
            
            self.currentMemoryUsage -= size
            self.cacheReferences.removeValue(forKey: identifier)
            
            print("🗑️ MEMORY: Rimosso cache \(identifier) - \(size/1024/1024)MB (Total: \(self.currentMemoryUsage/1024/1024)MB)")
        }
    }
    
    // MARK: - Intelligent Cleanup
    
    private func performIntelligentCleanup() {
        print("🧹 MEMORY: Avvio pulizia intelligente...")
        
        // Priority 1: Rimuovi cache meno usate
        let sortedCaches = SmartCacheManager.shared.intensityUsageHistory
            .sorted { $0.value < $1.value } // Meno usate prima
        
        var freedMemory = 0
        let targetFree = currentMemoryUsage - memoryWarningThreshold
        
        for (intensity, _) in sortedCaches {
            if freedMemory >= targetFree { break }
            
            // Rimuovi cache per questa intensità
            let cacheKey = "intensity_\(intensity)"
            if let reference = cacheReferences[cacheKey] {
                reference.cleaner()
                freedMemory += 5 * 1024 * 1024 // Stima 5MB per cache
                cacheReferences.removeValue(forKey: cacheKey)
            }
        }
        
        print("🧹 MEMORY: Liberati \(freedMemory/1024/1024)MB")
    }
    
    @objc private func memoryWarningReceived() {
        print("⚠️ MEMORY WARNING: Pulizia aggressiva...")
        
        memoryQueue.async { [weak self] in
            guard let self = self else { return }
            
            // Pulizia aggressiva - rimuovi tutto tranne i più recenti
            let recentCaches = Array(self.cacheReferences.keys.suffix(3))
            
            for (key, reference) in self.cacheReferences {
                if !recentCaches.contains(key) {
                    reference.cleaner()
                }
            }
            
            self.cacheReferences.removeAll()
            self.currentMemoryUsage = 0
            
            print("🧹 MEMORY: Pulizia aggressiva completata")
        }
    }
    
    private func periodicMemoryCleanup() {
        memoryQueue.async { [weak self] in
            guard let self = self else { return }
            
            // Rimuovi riferimenti morti
            self.cacheReferences = self.cacheReferences.compactMapValues { ref in
                ref.isAlive ? ref : nil
            }
            
            if self.currentMemoryUsage > self.aggressiveCleanupThreshold {
                self.performIntelligentCleanup()
            }
        }
    }
    
    // MARK: - Memory Info
    
    func getMemoryInfo() -> (used: Int, threshold: Int, caches: Int) {
        return (currentMemoryUsage, memoryWarningThreshold, cacheReferences.count)
    }
    
    func printMemoryReport() {
        let info = getMemoryInfo()
        print("📊 MEMORY REPORT:")
        print("   💾 Used: \(info.used/1024/1024)MB")
        print("   ⚠️ Threshold: \(info.threshold/1024/1024)MB")
        print("   📦 Active caches: \(info.caches)")
        print("   🚦 Status: \(info.used > info.threshold ? "⚠️ High" : "✅ Normal")")
    }
}

// MARK: - Weak Reference Helper

private class WeakCacheReference {
    let cleaner: () -> Void
    private weak var marker: NSObject?
    
    init(cleaner: @escaping () -> Void) {
        self.cleaner = cleaner
        self.marker = NSObject()
    }
    
    var isAlive: Bool {
        return marker != nil
    }
}

#endif
