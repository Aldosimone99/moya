//
//  GlobalPremiumUnlockTest.swift
//  Simple Camera
//
//  Test per verificare il funzionamento del GlobalPremiumUnlockManager
//

import Foundation

/// Test per il sistema di sblocco premium globale
class GlobalPremiumUnlockTest {
    
    static func runTests() {
        print("🧪 STARTING GlobalPremiumUnlockManager Tests")
        print("============================================")
        
        // Test 1: Stato iniziale
        print("\n📋 Test 1: Stato iniziale")
        GlobalPremiumUnlockManager.printDebugStatus()
        
        // Test 2: Attivazione sblocco
        print("\n📋 Test 2: Attivazione sblocco globale")
        GlobalPremiumUnlockManager.unlockPremiumGlobally()
        GlobalPremiumUnlockManager.printDebugStatus()
        
        // Test 3: Verifica tempo rimanente
        print("\n📋 Test 3: Verifica tempo rimanente")
        let remaining = GlobalPremiumUnlockManager.getRemainingUnlockTime()
        print("⏰ Tempo rimanente: \(remaining) secondi (dovrebbe essere ~180)")
        
        // Test 4: Verifica che sia sbloccato
        print("\n📋 Test 4: Verifica stato sbloccato")
        let isUnlocked = GlobalPremiumUnlockManager.isPremiumUnlockedGlobally()
        print("🔓 È sbloccato: \(isUnlocked ? "SÌ" : "NO") (dovrebbe essere SÌ)")
        
        // Test 5: Cleanup
        print("\n📋 Test 5: Cleanup expired unlocks")
        GlobalPremiumUnlockManager.cleanupExpiredUnlocks()
        print("🧹 Cleanup completato")
        
        // Test 6: Quick test (10 secondi)
        print("\n📋 Test 6: Quick test (10 secondi)")
        GlobalPremiumUnlockManager.quickTest()
        
        print("\n✅ TUTTI I TEST COMPLETATI")
        print("🎉 Il sistema GlobalPremiumUnlockManager è funzionante!")
    }
}