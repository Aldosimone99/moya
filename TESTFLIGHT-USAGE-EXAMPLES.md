# Esempio Utilizzo TestFlight Premium

## Setup Automatico (Raccomandato)

Il sistema si attiva automaticamente all'avvio dell'app. Non serve configurazione aggiuntiva.

### In AppDelegate.swift o SceneDelegate.swift
```swift
// Il premium viene abilitato automaticamente in StoreKitManager.init()
// tramite checkPremiumOnLaunch() → checkTestFlightPremium()
```

## Testing Manuale (Solo per Debug)

### Verifica Stato Attuale
```swift
#if DEBUG
// Stampa report completo
StoreKitDebugHelper.printPremiumStatusReport()

// Info base sistema
StoreKitDebugHelper.printDebugInfo()
#endif
```

### Toggle Premium Manuale
```swift
#if DEBUG
// Toggle manuale premium on/off
StoreKitDebugHelper.debugToggleTestFlightPremium()
#endif
```

### Controlli Specifici
```swift
// Verifica se dovrebbe avere premium
let shouldHave = StoreKitDebugHelper.shouldHaveTestFlightPremium()

// Verifica se premium corrente è da TestFlight
let isFromTestFlight = StoreKitDebugHelper.isCurrentPremiumFromTestFlight()

// Verifica ambiente TestFlight
let isTestFlight = StoreKitDebugHelper.isTestFlightEnvironment()
```

## Integrazione con UI Debug

### Settings Debug Panel
```swift
#if DEBUG
class DebugSettingsViewController: UIViewController {
    
    @IBAction func togglePremium() {
        StoreKitDebugHelper.debugToggleTestFlightPremium()
        updateUI()
    }
    
    @IBAction func printStatus() {
        StoreKitDebugHelper.printPremiumStatusReport()
    }
    
    private func updateUI() {
        let isPremium = UserDefaults.standard.bool(forKey: "isPremiumUser")
        let isFromTestFlight = StoreKitDebugHelper.isCurrentPremiumFromTestFlight()
        
        premiumStatusLabel.text = isPremium ? "Premium Attivo" : "Premium Disattivo"
        sourceLabel.text = isFromTestFlight ? "TestFlight" : "App Store"
    }
}
#endif
```

### Console Debug Commands
```swift
#if DEBUG
// In qualsiasi view controller
override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
    if motion == .motionShake {
        let alert = UIAlertController(title: "Debug", message: "Azioni debug", preferredStyle: .actionSheet)
        
        alert.addAction(UIAlertAction(title: "Toggle Premium", style: .default) { _ in
            StoreKitDebugHelper.debugToggleTestFlightPremium()
        })
        
        alert.addAction(UIAlertAction(title: "Status Report", style: .default) { _ in
            StoreKitDebugHelper.printPremiumStatusReport()
        })
        
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        
        present(alert, animated: true)
    }
}
#endif
```

## Log Output Esempi

### TestFlight Environment
```
🧪 TestFlight detected - enabling premium access
✅ Premium access granted for TestFlight/Developer
🧪 Premium abilitato per: TestFlight
🧪 Premium attivo da TestFlight - saltando controlli App Store
```

### Simulator Debug
```
🔧 Simulator + Debug - enabling premium access
✅ Premium access granted for TestFlight/Developer  
🧪 Premium abilitato per: Simulator + Debug
```

### App Creator
```
👨‍💻 App creator detected - enabling premium access
✅ Premium access granted for TestFlight/Developer
🧪 Premium abilitato per: App Creator
```

### Production User
```
🔍 Verificando stato premium all'avvio...
✅ Sincronizzazione App Store completata
📋 Transazione trovata: com.moya.premium.yearly.subscription
✅ Abbonamento valido fino al: 2024-09-12 10:30:00 +0000
```

## Testing Scenari

### 1. TestFlight Install
1. Build app per TestFlight
2. Distribuisci a tester
3. Launch app → Premium automaticamente attivo
4. Verificare tutte le funzioni premium disponibili

### 2. Development Build
1. Run in simulatore (Debug mode)
2. Launch app → Premium automaticamente attivo
3. Test funzioni premium
4. Verifica log per conferma

### 3. Production Simulation
1. Usa `removeTestFlightPremium()` per pulire stato
2. Test senza premium per simulare utente free
3. Test flow di acquisto
4. Ripristina premium con `enableTestFlightPremium()`

### 4. Creator Account
1. Set Apple ID: `UserDefaults.standard.set("aldosimone1999@icloud.com", forKey: "userAppleID")`
2. Restart app → Premium automaticamente attivo
3. Verifica bypass controlli App Store

## Troubleshooting

### Premium Non Attivato
```swift
// Debug check
StoreKitDebugHelper.printPremiumStatusReport()

// Output atteso per TestFlight:
// TestFlight: true
// Should have premium: true
// Se "false", verificare build/environment
```

### Premium Non Disattivato
```swift
// Force reset
StoreKitDebugHelper.removeTestFlightPremium()

// Verify
let isPremium = UserDefaults.standard.bool(forKey: "isPremiumUser")
print("Premium after reset: \(isPremium)") // Should be false
```

### Environment Check
```swift
// Verify environment detection
print("TestFlight: \(StoreKitDebugHelper.isTestFlightEnvironment())")
print("Should have: \(StoreKitDebugHelper.shouldHaveTestFlightPremium())")

#if targetEnvironment(simulator)
print("Running in simulator")
#endif

#if DEBUG
print("Debug build")
#endif
```
