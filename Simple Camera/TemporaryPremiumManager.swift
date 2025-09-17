//
//  TemporaryPremiumManager.swift
//  Simple Camera
//
//  Created by AI Assistant on 12/09/2025.
//  Sistema premium automatico senza StoreKit - Controllabile via flag boolean
//

import Foundation

/// Manager per il sistema premium automatico
/// USAGE: Cambia ENABLE_AUTO_PREMIUM per controllare il comportamento
class TemporaryPremiumManager {
    
    // 🎛️ CONTROLLO PRINCIPALE - Cambia questo per abilitare/disabilitare
    // PER APP STORE: false = utenti devono abbonarsi, true = premium automatico per tutti
    private static let ENABLE_AUTO_PREMIUM = false  // DISABILITATO per App Store - solo abbonamenti
    
    // Chiavi UserDefaults
    private static let autoPremiumKey = "autoPremiumGranted"
    private static let autoPremiumExpiryKey = "autoPremiumExpiry"
    
    /// Inizializza il premium automatico se abilitato
    /// Da chiamare in AppDelegate prima di StoreKit
    static func initializeIfNeeded() {
        guard ENABLE_AUTO_PREMIUM else {
            print("🚫 Auto-Premium DISABILITATO via flag")
            return
        }
        
        // Imposta premium automatico
        UserDefaults.standard.set(true, forKey: autoPremiumKey)
        UserDefaults.standard.set(true, forKey: "isPremiumUser")
        
        // Expiry in 90 giorni (opzionale)
        let expiryDate = Calendar.current.date(byAdding: .day, value: 90, to: Date()) ?? Date()
        UserDefaults.standard.set(expiryDate, forKey: autoPremiumExpiryKey)
        
        print("🎁 Premium automatico ATTIVO - Expiry: \(expiryDate)")
        printStatus()
    }
    
    /// Verifica se il premium automatico è attivo
    static func isAutoPremiumActive() -> Bool {
        guard ENABLE_AUTO_PREMIUM else { return false }
        
        let isGranted = UserDefaults.standard.bool(forKey: autoPremiumKey)
        
        // Controlla expiry (opzionale)
        if let expiryDate = UserDefaults.standard.object(forKey: autoPremiumExpiryKey) as? Date {
            if Date() > expiryDate {
                print("⏰ Premium automatico SCADUTO")
                removeAutoPremium()
                return false
            }
        }
        
        return isGranted
    }
    
    /// Rimuove il premium automatico
    static func removeAutoPremium() {
        UserDefaults.standard.removeObject(forKey: autoPremiumKey)
        UserDefaults.standard.removeObject(forKey: autoPremiumExpiryKey)
        UserDefaults.standard.set(false, forKey: "isPremiumUser")
        print("🗑️ Premium automatico RIMOSSO")
    }
    
    /// Debug status
    static func printStatus() {
        print("📊 TemporaryPremiumManager Status:")
        print("   🎛️ ENABLE_AUTO_PREMIUM: \(ENABLE_AUTO_PREMIUM)")
        print("   🎁 Premium Granted: \(UserDefaults.standard.bool(forKey: autoPremiumKey))")
        print("   👤 isPremiumUser: \(UserDefaults.standard.bool(forKey: "isPremiumUser"))")
        
        if let expiry = UserDefaults.standard.object(forKey: autoPremiumExpiryKey) as? Date {
            print("   ⏰ Expiry: \(expiry)")
        }
    }
}
