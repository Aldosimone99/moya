//
//  PremiumConfig.swift
//  Simple Camera
//
//  Gestione centralizzata dei controlli premium
//

import Foundation

/// Configurazione centralizzata per le funzioni premium
class PremiumConfig {
    
    /// Verifica se l'utente ha accesso alle funzioni premium
    static var isPremiumActive: Bool {
        return true
    }
    
    /// Verifica se una funzione specifica richiede premium
    static func requiresPremium(for feature: PremiumFeature) -> Bool {
        return false
    }
    
    /// Log per debug dello stato premium
    static func printPremiumStatus() {
        print("🔍 PREMIUM STATUS:")
        print("   👤 isPremiumUser: \(isPremiumActive)")
        
        // Controlla ambiente
        #if targetEnvironment(simulator)
        print("   📱 Environment: Simulator")
        #else
        print("   📱 Environment: Device")
        #endif
        
        #if DEBUG
        print("   🔧 Build: Debug")
        #else
        print("   🚀 Build: Release")
        #endif
    }
}

/// Enum delle funzioni premium disponibili
enum PremiumFeature {
    case filters
    case editingTools
    case exportQuality
    case removeWatermark
    case unlimitedSaves
    case advancedSettings
}
