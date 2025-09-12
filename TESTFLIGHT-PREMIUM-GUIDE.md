# TestFlight Premium Access - Guida Implementazione

## Panoramica
Sistema automatico per abilitare l'accesso premium agli sviluppatori e tester TestFlight senza richiedere acquisti reali.

## Come Funziona

### 1. Rilevamento Automatico Environment

Il sistema rileva automaticamente:
- **TestFlight**: App distribuita tramite TestFlight
- **Simulatore Debug**: Simulatore iOS in modalità debug  
- **App Creator**: Sviluppatore identificato tramite Apple ID

### 2. Abilitazione Premium Automatica

Quando uno di questi ambienti viene rilevato:
1. Imposta `isPremiumUser = true` in UserDefaults
2. Salva timestamp in `testFlightPremiumGranted`
3. Salta tutti i controlli App Store
4. Abilita tutte le funzioni premium

### 3. Priorità Controlli

```swift
checkPremiumOnLaunch() {
    1. TestFlight/Sviluppatori → Premium automatico
    2. App Creator → Premium automatico  
    3. Controlli App Store → Abbonamenti reali
}
```

## Implementazione

### StoreKitManager.swift
- `checkTestFlightPremium()`: Verifica environment e abilita premium
- `isTestFlightEnvironment()`: Rileva ambiente TestFlight
- Integrato in `checkPremiumOnLaunch()`

### StoreKitDebugHelper.swift  
- `shouldHaveTestFlightPremium()`: Logica decisionale
- `enableTestFlightPremium()`: Abilita premium per test
- `removeTestFlightPremium()`: Rimuove premium test (per debug)

## Metodi di Rilevamento

### TestFlight
```swift
// Controlla presenza profilo provisioning embedded
Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil
```

### Simulatore Debug
```swift
#if targetEnvironment(simulator) && DEBUG
return true
#endif
```

### App Creator
```swift
// Controlla Apple ID salvato vs email creator
UserDefaults.standard.string(forKey: "userAppleID") == "aldosimone1999@icloud.com"
```

## Utilizzo

### Abilitazione Automatica
Il premium viene abilitato automaticamente all'avvio dell'app per:
- ✅ Build TestFlight
- ✅ Simulatore in Debug  
- ✅ Account sviluppatore

### Debug Manuale
```swift
// Forza abilitazione premium
StoreKitDebugHelper.enableTestFlightPremium()

// Verifica stato
StoreKitDebugHelper.shouldHaveTestFlightPremium()

// Rimuovi premium test
StoreKitDebugHelper.removeTestFlightPremium()

// Info debug
StoreKitDebugHelper.printDebugInfo()
```

## Vantaggi

### Per Sviluppatori
- 🚀 **Testing Completo**: Accesso a tutte le funzioni premium
- 🔧 **No Setup**: Abilitazione automatica senza configurazione
- 🎯 **Sviluppo Rapido**: Test immediate delle funzioni premium

### Per Tester TestFlight
- ✅ **Esperienza Completa**: Possono testare l'app completa
- 🆓 **Nessun Pagamento**: Non servono abbonamenti reali
- 📱 **Feedback Accurato**: Test di funzioni premium reali

### Per QA
- 🧪 **Environment Isolation**: Separazione ambienti test/produzione
- 📊 **Metrics Accurate**: Dati non inquinati da account test
- 🔍 **Bug Detection**: Test completi pre-release

## Sicurezza

### Produzione
- ❌ **No Impact**: Non influenza utenti production
- 🔒 **Environment-Specific**: Solo ambienti autorizzati
- 🛡️ **Fallback Safe**: Controlli App Store normali per utenti reali

### Privacy
- 📝 **Logging Controlled**: Log dettagliati solo in debug
- 🔐 **Data Isolation**: Dati test separati da utenti reali
- 🗑️ **Clean Removal**: Reset facile per testing

## Monitoraggio

### Log Chiave
```
🧪 TestFlight detected - enabling premium access
👨‍💻 App creator detected - enabling premium access  
🔧 Simulator + Debug - enabling premium access
🧪 Premium abilitato per: [Reason]
```

### UserDefaults Keys
- `isPremiumUser`: Boolean premium status
- `testFlightPremiumGranted`: Timestamp abilitazione test
- `userAppleID`: Apple ID per controllo creator

## Best Practices

### Development
1. **Test Both Modes**: Premium e non-premium
2. **Environment Aware**: Verifica comportamento per environment
3. **Clean State**: Reset tra test quando necessario

### Release
1. **Verify Production**: Controlli App Store funzionanti
2. **TestFlight Ready**: Premium automatico per tester
3. **Metrics Clean**: Separazione dati test/produzione

## Troubleshooting

### Premium Non Abilitato
1. Verifica environment con `printDebugInfo()`
2. Controlla log per motivo mancata abilitazione  
3. Verifica Apple ID per controllo creator

### Premium Non Rimosso
1. Usa `removeTestFlightPremium()` 
2. Verifica UserDefaults cleanup
3. Restart app per refresh stato

## Future Improvements

- [ ] Integrazione con Analytics per tracking usage
- [ ] UI debug panel per toggle premium manuale
- [ ] Automatic expiration per premium test (sicurezza extra)
- [ ] Webhook notification per team quando tester accedono
