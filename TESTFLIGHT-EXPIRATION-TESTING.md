# Test Scadenza Premium TestFlight

## Setup per Testing

### 1. Simula Premium Scaduto (Data)
```swift
#if DEBUG
// Simula premium abilitato 100 giorni fa (scaduto)
let expiredDate = Date().addingTimeInterval(-100 * 24 * 60 * 60) // 100 giorni fa
UserDefaults.standard.set(expiredDate.timeIntervalSince1970, forKey: "testFlightPremiumGranted")
UserDefaults.standard.set("123", forKey: "testFlightPremiumBuildNumber")
UserDefaults.standard.set(true, forKey: "isPremiumUser")

// Controlla scadenza
let isValid = StoreKitDebugHelper.isTestFlightPremiumStillValid()
print("Premium valido: \(isValid)") // Dovrebbe essere false

// Output atteso:
// 🕒 TestFlight premium scaduto:
//    - Data concessione: [100 giorni fa]
//    - Data scadenza: [10 giorni fa] 
//    - Ancora in TestFlight: true
//    - Stessa build: true
// 🧹 Rimosso premium TestFlight scaduto
#endif
```

### 2. Simula Cambio Build
```swift
#if DEBUG
// Simula premium per build precedente
UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "testFlightPremiumGranted")
UserDefaults.standard.set("122", forKey: "testFlightPremiumBuildNumber") // Build precedente
UserDefaults.standard.set(true, forKey: "isPremiumUser")

// Current build è 123, dovrebbe rimuovere premium
let isValid = StoreKitDebugHelper.isTestFlightPremiumStillValid()
print("Premium valido: \(isValid)") // Dovrebbe essere false

// Output atteso:
// 🕒 TestFlight premium scaduto:
//    - Stessa build: false (122 vs 123)
// 🧹 Rimosso premium TestFlight scaduto
#endif
```

### 3. Test Completo App Lifecycle
```swift
#if DEBUG
class TestFlightExpirationTests {
    
    static func testExpiredPremium() {
        print("🧪 Testing expired premium...")
        
        // Setup: Premium scaduto
        let expiredDate = Date().addingTimeInterval(-100 * 24 * 60 * 60)
        UserDefaults.standard.set(expiredDate.timeIntervalSince1970, forKey: "testFlightPremiumGranted")
        UserDefaults.standard.set("123", forKey: "testFlightPremiumBuildNumber")
        UserDefaults.standard.set(true, forKey: "isPremiumUser")
        
        print("Before: isPremiumUser = \(UserDefaults.standard.bool(forKey: "isPremiumUser"))")
        
        // Test: Controlla scadenza
        StoreKitDebugHelper.checkAndCleanExpiredTestFlightPremium()
        
        print("After: isPremiumUser = \(UserDefaults.standard.bool(forKey: "isPremiumUser"))")
        print("✅ Test completed")
    }
    
    static func testValidPremium() {
        print("🧪 Testing valid premium...")
        
        // Setup: Premium valido
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "testFlightPremiumGranted")
        let currentBuild = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "123"
        UserDefaults.standard.set(currentBuild, forKey: "testFlightPremiumBuildNumber")
        UserDefaults.standard.set(true, forKey: "isPremiumUser")
        
        print("Before: isPremiumUser = \(UserDefaults.standard.bool(forKey: "isPremiumUser"))")
        
        // Test: Controlla validità
        let isValid = StoreKitDebugHelper.isTestFlightPremiumStillValid()
        
        print("Valid: \(isValid)")
        print("After: isPremiumUser = \(UserDefaults.standard.bool(forKey: "isPremiumUser"))")
        print("✅ Test completed")
    }
    
    static func runAllTests() {
        testExpiredPremium()
        print("")
        testValidPremium()
    }
}

// Run tests
TestFlightExpirationTests.runAllTests()
#endif
```

## Testing Scenari Reali

### 1. Aggiornamento Beta TestFlight

**Before Update (Build 123)**:
```
🧪 TestFlight detected - enabling premium access
✅ Premium access granted for TestFlight/Developer
testFlightPremiumGranted: 1693910400.0
testFlightPremiumBuildNumber: "123"
isPremiumUser: true
```

**After Update (Build 124)**:
```
🔍 Verificando stato premium all'avvio...
🧪 TESTFLIGHT PREMIUM SETUP:
🕒 TestFlight premium scaduto:
   - Stessa build: false (123 vs 124)
🧹 Rimosso premium TestFlight scaduto
🧪 TestFlight detected - enabling premium access
✅ Premium access granted for TestFlight/Developer
testFlightPremiumBuildNumber: "124"
```

### 2. Beta Scadenza (90 giorni)

**Day 1 (Beta Install)**:
```
🧪 Premium abilitato per: TestFlight
testFlightPremiumGranted: 1693910400.0 (01 Sep 2023)
```

**Day 91 (Post Expiration)**:
```
🕒 TestFlight premium scaduto:
   - Data concessione: 2023-09-01 10:00:00
   - Data scadenza: 2023-11-30 10:00:00
   - Ancora in TestFlight: true
   - Stessa build: true
🧹 Rimosso premium TestFlight scaduto
📋 Controllo abbonamenti App Store...
```

### 3. Passaggio da TestFlight ad App Store

**TestFlight Version**:
```
🧪 Premium abilitato per: TestFlight
isPremiumUser: true (from TestFlight)
```

**App Store Version (stesso utente)**:
```
🕒 TestFlight premium scaduto:
   - Ancora in TestFlight: false
🧹 Rimosso premium TestFlight scaduto
📋 Transazione trovata: com.moya.premium.yearly.subscription
✅ Abbonamento valido fino al: 2024-09-01 10:00:00
isPremiumUser: true (from App Store)
```

## Debug Commands

### In Developer Console o Debug Panel
```swift
// Status check
StoreKitDebugHelper.printPremiumStatusReport()

// Force expiration check
StoreKitDebugHelper.checkAndCleanExpiredTestFlightPremium()

// Manual premium management
StoreKitDebugHelper.removeTestFlightPremium()
StoreKitDebugHelper.enableTestFlightPremium()

// Simulate different scenarios
UserDefaults.standard.set(Date().addingTimeInterval(-100*24*60*60).timeIntervalSince1970, forKey: "testFlightPremiumGranted")
```

### Xcode Console Monitoring
```
// Watch for these logs during testing:
🧪 TestFlight detected
🕒 TestFlight premium scaduto
🧹 Rimosso premium TestFlight scaduto  
🔄 Premium TestFlight scaduto rilevato - aggiornando stato
📱 App became active - checked TestFlight premium expiration
```

## Production Monitoring

### Key Metrics to Monitor
1. **Auto-renewal Rate**: % utenti che passano da TestFlight a abbonamento reale
2. **TestFlight Duration**: Quanto tempo gli utenti restano in beta
3. **Conversion Timing**: Quando avviene la conversione (pre/post scadenza)

### Analytics Events
```swift
// Quando premium TestFlight scade
Analytics.log("testflight_premium_expired", parameters: [
    "days_since_granted": daysSinceGranted,
    "build_number": buildNumber,
    "converted_to_appstore": hasAppStoreSubscription
])

// Quando utente converte a App Store
Analytics.log("premium_conversion", parameters: [
    "source": "testflight",
    "days_in_beta": daysInBeta
])
```

Il sistema ora gestisce automaticamente la scadenza del premium TestFlight in tutti gli scenari reali! 🚀
