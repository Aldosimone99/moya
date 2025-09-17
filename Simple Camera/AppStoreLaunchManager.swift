//
//  AppStoreLaunchManager.swift
//  Simple Camera
//
//  Created by AI Assistant on 17/09/2025.
//  Gestisce il lancio App Store con premium gratuito iniziale
//

import Foundation

/// Manager per il lancio iniziale dell'app su App Store
/// Fornisce premium gratuito iniziale, poi passa agli abbonamenti
class AppStoreLaunchManager {
    
    // 🎯 CONFIGURAZIONE LANCIO APP STORE
    private static let LAUNCH_FREE_PREMIUM_ENABLED = false // DISABILITATO - utenti devono abbonarsi
    private static let LAUNCH_FREE_PREMIUM_DURATION_DAYS = 0 // Non utilizzato
    
    // Chiavi UserDefaults
    private static let launchPremiumKey = "appStoreLaunchPremiumGranted"
    private static let launchPremiumExpiryKey = "appStoreLaunchPremiumExpiry"
    private static let launchPremiumVersionKey = "appStoreLaunchPremiumVersion"
    
    /// Inizializza il premium gratuito per il lancio App Store
    static func initializeLaunchPremiumIfNeeded() {
        guard LAUNCH_FREE_PREMIUM_ENABLED else {
            print("🚫 Launch Premium DISABILITATO - usando abbonamenti")
            return
        }
        
        // Verifica se già concesso per questa versione
        let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let grantedVersion = UserDefaults.standard.string(forKey: launchPremiumVersionKey)
        
        if grantedVersion == currentVersion && UserDefaults.standard.bool(forKey: launchPremiumKey) {
            print("🎁 Launch Premium già attivo per v\(currentVersion)")
            return
        }
        
        // Concedi premium gratuito per il lancio
        let expiryDate = Calendar.current.date(byAdding: .day, value: LAUNCH_FREE_PREMIUM_DURATION_DAYS, to: Date()) ?? Date()
        
        UserDefaults.standard.set(true, forKey: launchPremiumKey)
        UserDefaults.standard.set(true, forKey: "isPremiumUser")
        UserDefaults.standard.set(expiryDate, forKey: launchPremiumExpiryKey)
        UserDefaults.standard.set(currentVersion, forKey: launchPremiumVersionKey)
        UserDefaults.standard.synchronize()
        
        print("🎉 LAUNCH PREMIUM ATTIVATO per v\(currentVersion)")
        print("   📅 Scadenza: \(DateFormatter.localizedString(from: expiryDate, dateStyle: .medium, timeStyle: .short))")
        print("   ⏰ Durata: \(LAUNCH_FREE_PREMIUM_DURATION_DAYS) giorni")
    }
    
    /// Verifica se il premium di lancio è ancora attivo
    static func isLaunchPremiumActive() -> Bool {
        guard LAUNCH_FREE_PREMIUM_ENABLED else { return false }
        
        let isGranted = UserDefaults.standard.bool(forKey: launchPremiumKey)
        guard isGranted else { return false }
        
        // Controlla scadenza
        if let expiryDate = UserDefaults.standard.object(forKey: launchPremiumExpiryKey) as? Date {
            if Date() > expiryDate {
                print("⏰ Launch Premium SCADUTO")
                removeLaunchPremium()
                return false
            }
        }
        
        return true
    }
    
    /// Rimuove il premium di lancio (per transizione ad abbonamenti)
    static func removeLaunchPremium() {
        UserDefaults.standard.removeObject(forKey: launchPremiumKey)
        UserDefaults.standard.removeObject(forKey: launchPremiumExpiryKey)
        UserDefaults.standard.removeObject(forKey: launchPremiumVersionKey)
        
        // NON impostare isPremiumUser = false qui, lascia che StoreKit lo gestisca
        print("🗑️ Launch Premium RIMOSSO - transizione ad abbonamenti")
    }
    
    /// Info sul launch premium per debug
    static func getLaunchPremiumInfo() -> (isActive: Bool, daysRemaining: Int?, expiryDate: Date?) {
        let isActive = isLaunchPremiumActive()
        
        var daysRemaining: Int? = nil
        var expiryDate: Date? = nil
        
        if let expiry = UserDefaults.standard.object(forKey: launchPremiumExpiryKey) as? Date {
            expiryDate = expiry
            let timeInterval = expiry.timeIntervalSinceNow
            if timeInterval > 0 {
                daysRemaining = Int(timeInterval / (24 * 60 * 60))
            }
        }
        
        return (isActive: isActive, daysRemaining: daysRemaining, expiryDate: expiryDate)
    }
    
    /// Debug status completo
    static func printLaunchPremiumStatus() {
        print("🔍 LAUNCH PREMIUM STATUS:")
        print("   💾 Configurazione: \(LAUNCH_FREE_PREMIUM_ENABLED ? "ABILITATO" : "DISABILITATO")")
        
        let info = getLaunchPremiumInfo()
        print("   ✅ Status: \(info.isActive ? "ATTIVO" : "INATTIVO")")
        
        if let expiry = info.expiryDate {
            print("   🗓️ Scadenza: \(DateFormatter.localizedString(from: expiry, dateStyle: .medium, timeStyle: .short))")
        }
        
        if let days = info.daysRemaining {
            print("   ⏰ Giorni rimanenti: \(days)")
        }
        
        let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let grantedVersion = UserDefaults.standard.string(forKey: launchPremiumVersionKey) ?? "N/A"
        print("   📱 Versione corrente: \(currentVersion)")
        print("   📦 Versione premium: \(grantedVersion)")
        print("   👤 isPremiumUser: \(UserDefaults.standard.bool(forKey: "isPremiumUser"))")
    }
    
    /// Forza disattivazione per iniziare con gli abbonamenti
    static func disableLaunchPremiumAndStartSubscriptions() {
        print("🔄 TRANSIZIONE: Disattivando Launch Premium, attivando abbonamenti...")
        
        // Rimuovi launch premium
        removeLaunchPremium()
        
        // Reset premium status (StoreKit lo riattiverà se ci sono acquisti validi)
        UserDefaults.standard.set(false, forKey: "isPremiumUser")
        UserDefaults.standard.synchronize()
        
        print("✅ Transizione completata - ora app usa solo abbonamenti StoreKit")
    }
}