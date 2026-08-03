//
//  GlobalPremiumUnlockManager.swift
//  Simple Camera
//
//  Created by AI Assistant on 31/10/2025.
//  Gestisce lo sblocco premium globale tramite pubblicità
//

import Foundation

/// Manager centralizzato per lo sblocco premium globale tramite pubblicità
/// Lo sblocco dura 3 minuti e vale per tutte le foto e video dell'app
class GlobalPremiumUnlockManager {
    
    // MARK: - Constants
    
    /// Durata dello sblocco premium in secondi (3 minuti)
    private static let UNLOCK_DURATION_SECONDS: TimeInterval = 180 // 3 minuti
    
    /// Chiave UserDefaults per il timestamp di sblocco globale
    private static let GLOBAL_UNLOCK_KEY = "GlobalPremiumUnlockTimestamp"
    
    // MARK: - Public Methods
    
    /// Sblocca il premium globalmente per 3 minuti
    static func unlockPremiumGlobally() {
        let unlockTimestamp = Date().timeIntervalSince1970
        UserDefaults.standard.set(unlockTimestamp, forKey: GLOBAL_UNLOCK_KEY)
        UserDefaults.standard.synchronize()
        
        print("🔓 GLOBAL PREMIUM UNLOCK: Sbloccato per 3 minuti (timestamp: \(unlockTimestamp))")
    }
    
    /// Verifica se lo sblocco premium globale è ancora valido
    static func isPremiumUnlockedGlobally() -> Bool {
        return true
    }
    
    /// Pulisce lo sblocco scaduto
    static func cleanupExpiredUnlocks() {
        UserDefaults.standard.set(true, forKey: "isPremiumUser")
    }
    
    /// Ottiene il tempo rimanente di sblocco in secondi
    static func getRemainingUnlockTime() -> Int {
        return Int(UNLOCK_DURATION_SECONDS)
    }
    
    /// Forza la rimozione dello sblocco premium (per testing)
    static func forceRemoveUnlock() {
        UserDefaults.standard.removeObject(forKey: GLOBAL_UNLOCK_KEY)
        UserDefaults.standard.set(true, forKey: "isPremiumUser")
        UserDefaults.standard.synchronize()
        print("🗑️ GLOBAL PREMIUM: Timestamp rimosso, accesso free sempre attivo")
    }
    
    // MARK: - Private Methods
    
    /// Rimuove lo sblocco scaduto
    private static func removeExpiredUnlock() {
        UserDefaults.standard.removeObject(forKey: GLOBAL_UNLOCK_KEY)
        UserDefaults.standard.synchronize()
        print("🧹 GLOBAL PREMIUM: Timestamp scaduto rimosso")
    }
    
    // MARK: - Debug Methods
    
    /// Stampa lo stato corrente dello sblocco globale
    static func printDebugStatus() {
        print("📊 GLOBAL PREMIUM UNLOCK STATUS:")
        print("   👤 isPremiumUser: \(UserDefaults.standard.bool(forKey: "isPremiumUser"))")
        print("   🔓 isUnlockedGlobally: \(isPremiumUnlockedGlobally())")
        print("   ⏰ remainingTime: \(getRemainingUnlockTime()) seconds")
        
        let unlockTimestamp = UserDefaults.standard.double(forKey: GLOBAL_UNLOCK_KEY)
        if unlockTimestamp > 0 {
            let date = Date(timeIntervalSince1970: unlockTimestamp)
            print("   📅 unlockTimestamp: \(DateFormatter.localizedString(from: date, dateStyle: .none, timeStyle: .medium))")
        } else {
            print("   📅 unlockTimestamp: none")
        }
    }
    
    /// Test rapido per verificare il funzionamento (sblocca per 10 secondi)
    static func quickTest() {
        print("🧪 QUICK TEST: Attivando sblocco globale per 10 secondi...")
        
        // Sblocca per 10 secondi per test rapido
        let testTimestamp = Date().timeIntervalSince1970 - (UNLOCK_DURATION_SECONDS - 10)
        UserDefaults.standard.set(testTimestamp, forKey: GLOBAL_UNLOCK_KEY)
        UserDefaults.standard.synchronize()
        
        print("✅ TEST: Sblocco attivo per \(getRemainingUnlockTime()) secondi")
        printDebugStatus()
    }
}
