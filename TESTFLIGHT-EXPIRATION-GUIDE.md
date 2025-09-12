# Gestione Scadenza Premium TestFlight

## Problema Risolto
Quando le beta TestFlight scadono (90 giorni) o si aggiorna a una nuova build, il premium rimane attivo in UserDefaults. Ora il sistema rimuove automaticamente il premium scaduto.

## Come Funziona

### 1. Controlli di Validità
Il sistema verifica:
- **Data Scadenza**: 90 giorni dalla concessione (durata standard TestFlight)
- **Ambiente TestFlight**: L'app è ancora in TestFlight  
- **Build Number**: È la stessa build che ha ricevuto il premium

### 2. Rimozione Automatica
Se uno di questi controlli fallisce:
```swift
// Premium automatically removed
UserDefaults.standard.removeObject(forKey: "testFlightPremiumGranted")
UserDefaults.standard.removeObject(forKey: "testFlightPremiumBuildNumber") 
UserDefaults.standard.set(false, forKey: "isPremiumUser")
```

### 3. Controlli Multipli
- **All'avvio dell'app**: `checkPremiumOnLaunch()`
- **Quando app diventa attiva**: `checkTestFlightPremiumExpiration()`
- **Prima di abilitare nuovo premium**: `setupTestFlightPremiumIfNeeded()`

## Implementazione

### AppDelegate.swift (iOS 12+)
```swift
class AppDelegate: UIResponder, UIApplicationDelegate {
    
    func applicationDidBecomeActive(_ application: UIApplication) {
        // Controlla se premium TestFlight è scaduto
        if #available(iOS 15.0, *) {
            StoreKitManager.shared.checkTestFlightPremiumExpiration()
        }
    }
}
```

### SceneDelegate.swift (iOS 13+)
```swift
class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    
    func sceneDidBecomeActive(_ scene: UIScene) {
        // Controlla se premium TestFlight è scaduto
        if #available(iOS 15.0, *) {
            StoreKitManager.shared.checkTestFlightPremiumExpiration()
        }
    }
}
```

### Controllo Manuale
```swift
// Forza controllo scadenza
if #available(iOS 15.0, *) {
    StoreKitManager.shared.checkTestFlightPremiumExpiration()
}

// Verifica validità senza rimuovere
let isValid = StoreKitDebugHelper.isTestFlightPremiumStillValid()
```

## Scenari di Scadenza

### 1. Beta Expires (90 giorni)
```
🕒 TestFlight premium scaduto:
   - Data concessione: 2024-06-01 10:00:00
   - Data scadenza: 2024-08-30 10:00:00  
   - Ancora in TestFlight: true
   - Stessa build: true
🧹 Rimosso premium TestFlight scaduto
```

### 2. Nuova Build TestFlight
```
🕒 TestFlight premium scaduto:
   - Data concessione: 2024-08-01 10:00:00
   - Data scadenza: 2024-10-30 10:00:00
   - Ancora in TestFlight: true
   - Stessa build: false (124 vs 125)
🧹 Rimosso premium TestFlight scaduto
✅ Premium access granted for TestFlight/Developer (nuova build)
```

### 3. App Store Release
```
🕒 TestFlight premium scaduto:
   - Data concessione: 2024-08-01 10:00:00
   - Data scadenza: 2024-10-30 10:00:00
   - Ancora in TestFlight: false
   - Stessa build: true
🧹 Rimosso premium TestFlight scaduto
📋 Controllo abbonamenti App Store...
```

## UserDefaults Keys

### Chiavi Premium TestFlight
- `testFlightPremiumGranted`: Timestamp abilitazione (TimeInterval)
- `testFlightPremiumBuildNumber`: Build number quando abilitato (String)
- `isPremiumUser`: Stato premium generale (Bool)

### Esempio Dati
```swift
// Quando premium abilitato
UserDefaults.standard.set(1693910400.0, forKey: "testFlightPremiumGranted") // 05 Sep 2023
UserDefaults.standard.set("124", forKey: "testFlightPremiumBuildNumber")
UserDefaults.standard.set(true, forKey: "isPremiumUser")

// Quando premium scade
// Tutte le chiavi vengono rimosse automaticamente
```

## Debug e Monitoring

### Log Scadenza
```
🕒 Premium TestFlight non più valido - rimuovendo
🔄 Premium TestFlight scaduto rilevato - aggiornando stato
🧹 Rimosso premium TestFlight scaduto
```

### Status Report
```swift
StoreKitDebugHelper.printPremiumStatusReport()

// Output esempio:
=== PREMIUM STATUS REPORT ===
TestFlight premium granted at: 2024-08-01 10:00:00 +0000
TestFlight premium expires at: 2024-10-30 10:00:00 +0000  
TestFlight premium valid: false
Premium build: 124, Current build: 125
============================
```

## Vantaggi

### Sicurezza
- 🔒 **Automatic Cleanup**: Premium rimosso automaticamente quando non valido
- 🕒 **Time-Limited**: Premium non rimane attivo indefinitamente
- 📱 **Build-Specific**: Ogni build ha il suo premium separato

### User Experience  
- 🔄 **Seamless Transition**: Da TestFlight ad App Store senza problemi
- ✅ **Fresh Premium**: Ogni nuova beta riceve premium fresco
- 🧹 **Clean State**: Nessun residuo da versioni precedenti

### Development
- 🐛 **Clear Debugging**: Log dettagliati per troubleshooting
- 📊 **Accurate Testing**: Dati premium sempre accurati
- 🚀 **Automatic Management**: Nessuna gestione manuale richiesta

## Migration da Versione Precedente

Se hai già utenti con premium TestFlight dalla versione precedente:

```swift
// Il sistema rileva automaticamente premium senza buildNumber
// e lo rimuove se non è più in TestFlight o è scaduto
if UserDefaults.standard.object(forKey: "testFlightPremiumGranted") != nil {
    if UserDefaults.standard.string(forKey: "testFlightPremiumBuildNumber") == nil {
        // Vecchio formato - applica regole di scadenza
        print("🔄 Migrating old TestFlight premium format")
    }
}
```

Il sistema è **backward compatible** e gestisce automaticamente la migrazione!
