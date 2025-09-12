import Foundation
import StoreKit

// MARK: - Debug Helper per testare StoreKit in sviluppo
class StoreKitDebugHelper {
    
    // MARK: - TestFlight Premium Access
    
    /// Controlla se l'app è in modalità TestFlight
    static func isTestFlightEnvironment() -> Bool {
        // Controlla se siamo in ambiente sandbox (TestFlight)
        #if targetEnvironment(simulator)
        // Simulatore non è mai TestFlight
        return false
        #else
        
        // METODO 1: Controlla se esiste embedded.mobileprovision (indica TestFlight o Development)
        let hasEmbeddedProvision = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil
        
        // METODO 2: Controlla il receipt - TestFlight ha sandbox receipt, App Store ha production receipt
        guard let receiptURL = Bundle.main.appStoreReceiptURL else {
            return false
        }
        
        // Se non esiste receipt, probabilmente è App Store con receipt non ancora scaricato
        guard FileManager.default.fileExists(atPath: receiptURL.path) else {
            print("🏪 No receipt found - likely App Store fresh install")
            return false
        }
        
        // METODO 3: Verifica il nome del receipt
        let isSandboxReceipt = receiptURL.lastPathComponent == "sandboxReceipt"
        
        // METODO 4: Controlla se siamo in un Bundle ID di development/TestFlight
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        let isProductionBundleID = !bundleID.contains(".debug") && !bundleID.contains(".dev")
        
        // TestFlight = embedded provision + sandbox receipt + production bundle ID
        let isTestFlight = hasEmbeddedProvision && isSandboxReceipt && isProductionBundleID
        
        print("🔍 Environment check:")
        print("   - Embedded provision: \(hasEmbeddedProvision)")
        print("   - Sandbox receipt: \(isSandboxReceipt)")
        print("   - Production bundle: \(isProductionBundleID)")
        print("   - Conclusion: \(isTestFlight ? "TestFlight" : "App Store/Development")")
        
        return isTestFlight
        #endif
    }
    
    /// Controlla se l'utente dovrebbe avere accesso premium automatico
    static func shouldHaveTestFlightPremium() -> Bool {
        // Attiva premium per TestFlight
        if isTestFlightEnvironment() {
            print("🧪 TestFlight detected - enabling premium access")
            return true
        }
        
        // Attiva premium per simulatore in debug
        #if targetEnvironment(simulator) && DEBUG
        print("🔧 Simulator + Debug - enabling premium access")
        return true
        #endif
        
        // Controlla se è un creator dell'app tramite email salvata
        let creatorEmail = "aldosimone1999@icloud.com"
        if let savedEmail = UserDefaults.standard.string(forKey: "userAppleID"),
           savedEmail.lowercased() == creatorEmail.lowercased() {
            print("👨‍💻 App creator detected - enabling premium access")
            return true
        }
        
        return false
    }
    
    /// Abilita premium per TestFlight e sviluppatori
    static func enableTestFlightPremium() {
        if shouldHaveTestFlightPremium() {
            UserDefaults.standard.set(true, forKey: "isPremiumUser")
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "testFlightPremiumGranted")
            
            // IMPORTANTE: Salva anche la versione build corrente per verificare scadenza
            if let buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String {
                UserDefaults.standard.set(buildNumber, forKey: "testFlightPremiumBuildNumber")
            }
            
            print("✅ Premium access granted for TestFlight/Developer")
        }
    }
    
    /// Verifica se il premium TestFlight è ancora valido (non scaduto)
    static func isTestFlightPremiumStillValid() -> Bool {
        // Controlla se esiste il timestamp di abilitazione
        guard let grantedTimestamp = UserDefaults.standard.object(forKey: "testFlightPremiumGranted") as? TimeInterval else {
            return false
        }
        
        let grantedDate = Date(timeIntervalSince1970: grantedTimestamp)
        let currentDate = Date()
        
        // TestFlight builds scadono dopo 90 giorni
        let expirationDate = grantedDate.addingTimeInterval(90 * 24 * 60 * 60) // 90 giorni
        
        // Controlla se siamo ancora nell'ambiente TestFlight
        let stillInTestFlight = isTestFlightEnvironment()
        
        // Controlla se è la stessa build
        let currentBuildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let premiumBuildNumber = UserDefaults.standard.string(forKey: "testFlightPremiumBuildNumber") ?? ""
        let sameBuild = currentBuildNumber == premiumBuildNumber
        
        let isValid = currentDate < expirationDate && stillInTestFlight && sameBuild
        
        if !isValid {
            print("🕒 TestFlight premium scaduto:")
            print("   - Data concessione: \(grantedDate)")
            print("   - Data scadenza: \(expirationDate)")
            print("   - Ancora in TestFlight: \(stillInTestFlight)")
            print("   - Stessa build: \(sameBuild) (\(premiumBuildNumber) vs \(currentBuildNumber))")
            
            // Rimuovi automaticamente il premium scaduto
            removeTestFlightPremium()
        }
        
        return isValid
    }
    
    /// Verifica e pulisce premium TestFlight scaduto
    static func checkAndCleanExpiredTestFlightPremium() {
        if UserDefaults.standard.object(forKey: "testFlightPremiumGranted") != nil {
            if !isTestFlightPremiumStillValid() {
                print("🧹 Rimosso premium TestFlight scaduto")
            }
        }
    }
    
    /// IMPORTANTE: Pulisce premium TestFlight se ora siamo in App Store 
    /// (scenario: utente installa App Store sopra beta scaduta)
    static func cleanTestFlightPremiumIfAppStore() {
        // Se abbiamo premium TestFlight salvato nei UserDefaults
        if UserDefaults.standard.object(forKey: "testFlightPremiumGranted") != nil {
            // Ma ora NON siamo più in ambiente TestFlight
            if !isTestFlightEnvironment() {
                print("🏪 App Store environment detected with TestFlight premium data")
                print("🧹 Removing TestFlight premium (user likely installed App Store over expired beta)")
                
                // Rimuovi completamente il premium TestFlight
                UserDefaults.standard.removeObject(forKey: "testFlightPremiumGranted")
                UserDefaults.standard.removeObject(forKey: "testFlightPremiumBuildNumber")
                UserDefaults.standard.set(false, forKey: "isPremiumUser")
                
                print("✅ TestFlight premium cleaned - user must purchase real subscription")
            }
        }
    }
    
    static func printDebugInfo() {
        print("=== STOREKIT DEBUG INFO ===")
        print("Current environment: \(getCurrentEnvironment())")
        print("TestFlight environment: \(isTestFlightEnvironment() ? "YES" : "NO")")
        print("Should have premium: \(shouldHaveTestFlightPremium() ? "YES" : "NO")")
        print("Product IDs to test:")
        print("- Monthly: com.moya.premium.monthly.subscription")
        print("- Yearly: com.moya.premium.yearly.subscription")
        print("Creator check: Based on saved Apple ID")
        print("========================")
    }
    
    @available(iOS 15.0, *)
    static func printCurrentEntitlements() async {
        print("=== CURRENT ENTITLEMENTS ===")
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                print("✅ Product ID: \(transaction.productID)")
                print("   Expiration: \(transaction.expirationDate?.description ?? "None")")
                print("   Original ID: \(transaction.originalID)")
            }
        }
        print("============================")
    }
    
    static func testPremiumStatus() {
        Task {
            if #available(iOS 15.0, *) {
                print("🔍 Testing premium status...")
                await printCurrentEntitlements()
            } else {
                print("⚠️ iOS 15.0+ required for entitlements check")
            }
        }
    }
    
    /// Verifica e configura automaticamente lo stato premium per TestFlight
    static func setupTestFlightPremiumIfNeeded() {
        // PRIORITÀ 1: Se non siamo in TestFlight ma abbiamo premium TestFlight, pulisci
        cleanTestFlightPremiumIfAppStore()
        
        // PRIORITÀ 2: Pulisci eventuali premium scaduti
        checkAndCleanExpiredTestFlightPremium()
        
        // PRIORITÀ 3: Controlla se dovremmo abilitare premium automaticamente
        if shouldHaveTestFlightPremium() {
            // Verifica se il premium esistente è ancora valido
            if let _ = UserDefaults.standard.object(forKey: "testFlightPremiumGranted"),
               isTestFlightPremiumStillValid() {
                print("🧪 Premium TestFlight già attivo e valido")
                return
            }
            
            // Abilita premium fresco
            enableTestFlightPremium()
            
            // Stampa info per debug
            print("🧪 TESTFLIGHT PREMIUM SETUP:")
            print("   Environment: \(getCurrentEnvironment())")
            print("   TestFlight: \(isTestFlightEnvironment())")
            print("   Premium enabled: YES")
        } else {
            print("🔒 Premium not auto-enabled for this environment")
        }
    }
    
    /// Rimuove lo stato premium di TestFlight (per testing)
    static func removeTestFlightPremium() {
        UserDefaults.standard.removeObject(forKey: "testFlightPremiumGranted")
        UserDefaults.standard.removeObject(forKey: "testFlightPremiumBuildNumber")
        UserDefaults.standard.set(false, forKey: "isPremiumUser")
        print("🗑️ TestFlight premium access removed")
    }
    
    /// Controlla se il premium corrente è da TestFlight E ancora valido
    static func isCurrentPremiumFromTestFlight() -> Bool {
        return UserDefaults.standard.object(forKey: "testFlightPremiumGranted") != nil && isTestFlightPremiumStillValid()
    }
    
    /// Metodo di utilità per testare manualmente il sistema (solo DEBUG)
    #if DEBUG
    static func debugToggleTestFlightPremium() {
        if isCurrentPremiumFromTestFlight() {
            removeTestFlightPremium()
            print("🔄 TestFlight premium disabilitato manualmente")
        } else {
            enableTestFlightPremium()
            print("🔄 TestFlight premium abilitato manualmente")
        }
    }
    
    /// Stampa report completo stato premium
    static func printPremiumStatusReport() {
        print("=== PREMIUM STATUS REPORT ===")
        print("Environment: \(getCurrentEnvironment())")
        print("TestFlight: \(isTestFlightEnvironment())")
        print("Should have premium: \(shouldHaveTestFlightPremium())")
        print("Current premium from TestFlight: \(isCurrentPremiumFromTestFlight())")
        print("UserDefaults isPremiumUser: \(UserDefaults.standard.bool(forKey: "isPremiumUser"))")
        
        if let timestamp = UserDefaults.standard.object(forKey: "testFlightPremiumGranted") as? TimeInterval {
            let grantedDate = Date(timeIntervalSince1970: timestamp)
            let expirationDate = grantedDate.addingTimeInterval(90 * 24 * 60 * 60)
            let isValid = isTestFlightPremiumStillValid()
            
            print("TestFlight premium granted at: \(grantedDate)")
            print("TestFlight premium expires at: \(expirationDate)")
            print("TestFlight premium valid: \(isValid)")
            
            if let buildNumber = UserDefaults.standard.string(forKey: "testFlightPremiumBuildNumber") {
                let currentBuild = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
                print("Premium build: \(buildNumber), Current build: \(currentBuild)")
            }
        }
        print("============================")
    }
    #endif
    
    private static func getCurrentEnvironment() -> String {
        #if targetEnvironment(simulator)
        return "Simulator (no StoreKit)"
        #else
            #if DEBUG
            return "Development (Sandbox)"
            #else
            return "Production"
            #endif
        #endif
    }
}