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
        // Se l'utente è premium, accesso sempre garantito
        if UserDefaults.standard.bool(forKey: "isPremiumUser") {
            return true
        }
        
        let unlockTimestamp = UserDefaults.standard.double(forKey: GLOBAL_UNLOCK_KEY)
        
        // Se non c'è timestamp, non è sbloccato
        guard unlockTimestamp > 0 else {
            return false
        }
        
        let currentTime = Date().timeIntervalSince1970
        let timeElapsed = currentTime - unlockTimestamp
        
        let isValid = timeElapsed < UNLOCK_DURATION_SECONDS
        
        if isValid {
            let remainingTime = Int(UNLOCK_DURATION_SECONDS - timeElapsed)
            print("✅ GLOBAL PREMIUM: Ancora valido per \(remainingTime) secondi")
        } else {
            print("⏰ GLOBAL PREMIUM: Scaduto, rimuovo timestamp")
            removeExpiredUnlock()
        }
        
        return isValid
    }
    
    /// Pulisce lo sblocco scaduto
    static func cleanupExpiredUnlocks() {
        let unlockTimestamp = UserDefaults.standard.double(forKey: GLOBAL_UNLOCK_KEY)
        
        guard unlockTimestamp > 0 else { return }
        
        let currentTime = Date().timeIntervalSince1970
        let timeElapsed = currentTime - unlockTimestamp
        
        if timeElapsed >= UNLOCK_DURATION_SECONDS {
            removeExpiredUnlock()
        }
    }
    
    /// Ottiene il tempo rimanente di sblocco in secondi
    static func getRemainingUnlockTime() -> Int {
        let unlockTimestamp = UserDefaults.standard.double(forKey: GLOBAL_UNLOCK_KEY)
        
        guard unlockTimestamp > 0 else { return 0 }
        
        let currentTime = Date().timeIntervalSince1970
        let timeElapsed = currentTime - unlockTimestamp
        let remainingTime = UNLOCK_DURATION_SECONDS - timeElapsed
        
        return max(0, Int(remainingTime))
    }
    
    /// Forza la rimozione dello sblocco premium (per testing)
    static func forceRemoveUnlock() {
        UserDefaults.standard.removeObject(forKey: GLOBAL_UNLOCK_KEY)
        UserDefaults.standard.synchronize()
        print("🗑️ GLOBAL PREMIUM: Sblocco forzatamente rimosso")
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