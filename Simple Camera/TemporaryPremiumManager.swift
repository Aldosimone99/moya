import Foundation

// MARK: - Temporary Premium Manager
// Questo file permette di attivare temporaneamente il premium per tutti gli utenti
// Utile per TestFlight, sviluppatori, demo e testing

class TemporaryPremiumManager {
    
    // MARK: - Configurazione Premium Temporaneo
    
    /// Attiva il premium temporaneo per TUTTI gli utenti (non solo TestFlight)
    /// ATTENZIONE: Impostare su false prima del rilascio in App Store!
    static let ENABLE_TEMPORARY_PREMIUM_FOR_ALL = true
    
    /// Durata del premium temporaneo in giorni
    static let TEMPORARY_PREMIUM_DURATION_DAYS = 30
    
    /// Descrizione del motivo del premium temporaneo (per debug)
    static let TEMPORARY_PREMIUM_REASON = "Accesso sviluppatori TestFlight"
    
    // MARK: - Keys UserDefaults
    private static let TEMP_PREMIUM_GRANTED_KEY = "temporaryPremiumGranted"
    private static let TEMP_PREMIUM_EXPIRY_KEY = "temporaryPremiumExpiry"
    private static let TEMP_PREMIUM_REASON_KEY = "temporaryPremiumReason"
    
    // MARK: - Public Methods
    
    /// Controlla e attiva il premium temporaneo se abilitato
    static func setupTemporaryPremiumIfEnabled() {
        guard ENABLE_TEMPORARY_PREMIUM_FOR_ALL else {
            print("🚫 Temporary Premium: Disabilitato nella configurazione")
            return
        }
        
        // Controlla se è già attivo e valido
        if isTemporaryPremiumActive() {
            print("✅ Temporary Premium: Già attivo e valido")
            activatePremiumStatus()
            return
        }
        
        // Attiva nuovo premium temporaneo
        let currentTime = Date().timeIntervalSince1970
        let expiryTime = currentTime + Double(TEMPORARY_PREMIUM_DURATION_DAYS * 24 * 60 * 60)
        
        UserDefaults.standard.set(currentTime, forKey: TEMP_PREMIUM_GRANTED_KEY)
        UserDefaults.standard.set(expiryTime, forKey: TEMP_PREMIUM_EXPIRY_KEY)
        UserDefaults.standard.set(TEMPORARY_PREMIUM_REASON, forKey: TEMP_PREMIUM_REASON_KEY)
        
        activatePremiumStatus()
        
        let expiryDate = Date(timeIntervalSince1970: expiryTime)
        print("🎁 Temporary Premium: Attivato per \(TEMPORARY_PREMIUM_DURATION_DAYS) giorni")
        print("🗓️ Scadenza: \(DateFormatter.localizedString(from: expiryDate, dateStyle: .medium, timeStyle: .short))")
        print("📝 Motivo: \(TEMPORARY_PREMIUM_REASON)")
    }
    
    /// Verifica se il premium temporaneo è attivo e valido
    static func isTemporaryPremiumActive() -> Bool {
        guard ENABLE_TEMPORARY_PREMIUM_FOR_ALL else { return false }
        
        let currentTime = Date().timeIntervalSince1970
        let expiryTime = UserDefaults.standard.double(forKey: TEMP_PREMIUM_EXPIRY_KEY)
        
        // Se non c'è data di scadenza, non è attivo
        if expiryTime == 0 { return false }
        
        // Controlla se è scaduto
        let isActive = currentTime < expiryTime
        
        if !isActive {
            print("🕒 Temporary Premium: Scaduto, rimuovendo...")
            removeTemporaryPremium()
        }
        
        return isActive
    }
    
    /// Rimuove il premium temporaneo
    static func removeTemporaryPremium() {
        UserDefaults.standard.removeObject(forKey: TEMP_PREMIUM_GRANTED_KEY)
        UserDefaults.standard.removeObject(forKey: TEMP_PREMIUM_EXPIRY_KEY)
        UserDefaults.standard.removeObject(forKey: TEMP_PREMIUM_REASON_KEY)
        
        // Rimuovi anche lo status premium se era solo temporaneo
        if !hasOtherPremiumSources() {
            UserDefaults.standard.set(false, forKey: "isPremiumUser")
            print("🚫 Temporary Premium: Rimosso e status premium disattivato")
        } else {
            print("🚫 Temporary Premium: Rimosso ma altre fonti premium attive")
        }
    }
    
    /// Forza l'attivazione di un nuovo premium temporaneo
    static func forceActivateTemporaryPremium(days: Int = TEMPORARY_PREMIUM_DURATION_DAYS, reason: String = TEMPORARY_PREMIUM_REASON) {
        let currentTime = Date().timeIntervalSince1970
        let expiryTime = currentTime + Double(days * 24 * 60 * 60)
        
        UserDefaults.standard.set(currentTime, forKey: TEMP_PREMIUM_GRANTED_KEY)
        UserDefaults.standard.set(expiryTime, forKey: TEMP_PREMIUM_EXPIRY_KEY)
        UserDefaults.standard.set(reason, forKey: TEMP_PREMIUM_REASON_KEY)
        
        activatePremiumStatus()
        
        let expiryDate = Date(timeIntervalSince1970: expiryTime)
        print("🎁 Temporary Premium: Forzato per \(days) giorni")
        print("🗓️ Scadenza: \(DateFormatter.localizedString(from: expiryDate, dateStyle: .medium, timeStyle: .short))")
        print("📝 Motivo: \(reason)")
    }
    
    /// Ottieni informazioni sul premium temporaneo
    static func getTemporaryPremiumInfo() -> (isActive: Bool, expiryDate: Date?, reason: String?, daysRemaining: Int?) {
        let expiryTime = UserDefaults.standard.double(forKey: TEMP_PREMIUM_EXPIRY_KEY)
        let reason = UserDefaults.standard.string(forKey: TEMP_PREMIUM_REASON_KEY)
        
        guard expiryTime > 0 else {
            return (isActive: false, expiryDate: nil, reason: nil, daysRemaining: nil)
        }
        
        let expiryDate = Date(timeIntervalSince1970: expiryTime)
        let currentTime = Date().timeIntervalSince1970
        let isActive = currentTime < expiryTime && ENABLE_TEMPORARY_PREMIUM_FOR_ALL
        
        let daysRemaining = isActive ? Int(ceil((expiryTime - currentTime) / (24 * 60 * 60))) : 0
        
        return (isActive: isActive, expiryDate: expiryDate, reason: reason, daysRemaining: daysRemaining)
    }
    
    // MARK: - Debug Methods
    
    /// Stampa lo stato corrente del premium temporaneo
    static func printTemporaryPremiumStatus() {
        print("\n🔍 TEMPORARY PREMIUM STATUS:")
        print("💾 Configurazione: \(ENABLE_TEMPORARY_PREMIUM_FOR_ALL ? "ABILITATO" : "DISABILITATO")")
        
        if ENABLE_TEMPORARY_PREMIUM_FOR_ALL {
            let info = getTemporaryPremiumInfo()
            
            if info.isActive {
                print("✅ Status: ATTIVO")
                print("🗓️ Scadenza: \(DateFormatter.localizedString(from: info.expiryDate!, dateStyle: .medium, timeStyle: .short))")
                print("⏰ Giorni rimanenti: \(info.daysRemaining ?? 0)")
                print("📝 Motivo: \(info.reason ?? "Non specificato")")
            } else if info.expiryDate != nil {
                print("🕒 Status: SCADUTO")
                print("🗓️ Era scaduto il: \(DateFormatter.localizedString(from: info.expiryDate!, dateStyle: .medium, timeStyle: .short))")
            } else {
                print("❌ Status: NON ATTIVATO")
            }
        }
        
        print("👤 Premium User Status: \(UserDefaults.standard.bool(forKey: "isPremiumUser") ? "ATTIVO" : "NON ATTIVO")")
        print("🧪 TestFlight Premium: \(UserDefaults.standard.object(forKey: "testFlightPremiumGranted") != nil ? "PRESENTE" : "ASSENTE")")
        print("📱 Environment: \(isTestFlightEnvironmentLocal() ? "TestFlight" : "App Store/Development")\n")
    }
    
    // MARK: - Private Methods
    
    /// Attiva lo status premium nei UserDefaults
    private static func activatePremiumStatus() {
        UserDefaults.standard.set(true, forKey: "isPremiumUser")
    }
    
    /// Controlla se ci sono altre fonti di premium attive
    private static func hasOtherPremiumSources() -> Bool {
        // Controlla TestFlight premium
        if UserDefaults.standard.object(forKey: "testFlightPremiumGranted") != nil {
            // Verifica se TestFlight premium è ancora valido
            if #available(iOS 15.0, *) {
                if NSClassFromString("StoreKitManager") != nil {
                    // Non possiamo chiamare direttamente per evitare inizializzazione
                    // Assumiamo che se esiste la key, potrebbe essere valido
                    return true
                }
            }
        }
        
        // Qui potresti aggiungere controlli per altre fonti premium
        // (acquisti App Store, codici promozionali, etc.)
        
        return false
    }
    
    /// Rilevamento TestFlight locale per evitare dipendenze
    private static func isTestFlightEnvironmentLocal() -> Bool {
        // Metodo 1: Verifica embedded.mobileprovision per TestFlight
        if let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") {
            if let data = NSData(contentsOfFile: path) {
                if let string = String(data: data as Data, encoding: .ascii) {
                    if string.contains("ProvisionedDevices") {
                        return true
                    }
                }
            }
        }
        
        // Metodo 2: Verifica bundle ID per TestFlight
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        if bundleID.contains("beta") || bundleID.contains("testflight") {
            return true
        }
        
        // Metodo 3: Path dell'app per TestFlight
        let appPath = Bundle.main.bundlePath
        if appPath.contains("TestFlight") || appPath.contains("/private/var/containers/Bundle/Application/") {
            return true
        }
        
        return false
    }
}

// MARK: - Extension for Easy Integration

extension TemporaryPremiumManager {
    
    /// Metodo di convenienza per integrare facilmente con AppDelegate
    static func initializeIfNeeded() {
        setupTemporaryPremiumIfEnabled()
    }
    
    /// Controlla e aggiorna lo stato durante il ciclo di vita dell'app
    static func checkAndUpdateStatus() {
        if ENABLE_TEMPORARY_PREMIUM_FOR_ALL {
            if !isTemporaryPremiumActive() && !hasOtherPremiumSources() {
                UserDefaults.standard.set(false, forKey: "isPremiumUser")
            }
        }
    }
}
