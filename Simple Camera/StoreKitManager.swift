import Foundation
import StoreKit

@available(iOS 15.0, *)
class StoreKitManager: NSObject, ObservableObject {
    static let shared = StoreKitManager()
    
    // Product IDs - devono corrispondere a quelli configurati in App Store Connect
    private let monthlyProductID = "com.moya.premium.monthly.subscription"
    private let yearlyProductID = "com.moya.premium.yearly.subscription"
    
    // Bypass per il creatore dell'app
    private let creatorAppleID = "aldosimone1999@icloud.com" // Il tuo Apple ID
    
    @Published var isLoading = false
    @Published var products: [Product] = []
    @Published var isPremiumUser = false
    
    private var updateListenerTask: Task<Void, Error>?
    
    override init() {
        super.init()
        checkPremiumStatus()
        startTransactionListener()
        
        // Verifica automaticamente lo stato premium all'avvio
        Task {
            await checkPremiumOnLaunch()
        }
    }
    
    deinit {
        updateListenerTask?.cancel()
    }
    
    // MARK: - Transaction Listener
    private func startTransactionListener() {
        updateListenerTask = Task.detached {
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await self.handleTransaction(transaction)
                }
            }
        }
    }
    
    @MainActor
    private func handleTransaction(_ transaction: Transaction) async {
        switch transaction.productType {
        case .autoRenewable:
            // Sblocca premium per abbonamenti
            await transaction.finish()
            setPremiumStatus(true)
        default:
            break
        }
    }
    
    // MARK: - Product Loading
    @MainActor
    func loadProducts() async {
        guard !isLoading else { return }
        
        isLoading = true
        
        do {
            let productIDs = [monthlyProductID, yearlyProductID]
            let storeProducts = try await Product.products(for: productIDs)
            self.products = storeProducts
            
            print("Prodotti caricati: \(storeProducts.count)")
            for product in storeProducts {
                print("Prodotto: \(product.id) - Prezzo: \(product.displayPrice)")
            }
        } catch {
            print("Errore nel caricamento prodotti: \(error)")
        }
        
        isLoading = false
    }
    
    // MARK: - Purchase Methods
    @MainActor
    func purchaseMonthly() async {
        guard let monthlyProduct = products.first(where: { $0.id == monthlyProductID }) else {
            print("Prodotto mensile non trovato")
            return
        }
        await purchase(product: monthlyProduct)
    }
    
    @MainActor
    func purchaseYearly() async {
        guard let yearlyProduct = products.first(where: { $0.id == yearlyProductID }) else {
            print("Prodotto annuale non trovato")
            return
        }
        await purchase(product: yearlyProduct)
    }
    
    @MainActor
    private func purchase(product: Product) async {
        do {
            let result = try await product.purchase()
            
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    // Transazione verificata con successo
                    setPremiumStatus(true)
                    await transaction.finish()
                    
                    // Notifica successo
                    NotificationCenter.default.post(
                        name: .purchaseCompleted,
                        object: nil,
                        userInfo: ["productID": product.id]
                    )
                    
                case .unverified:
                    print("Transazione non verificata")
                }
                
            case .userCancelled:
                print("Acquisto annullato dall'utente")
                
            case .pending:
                print("Acquisto in sospeso")
                
            @unknown default:
                break
            }
        } catch {
            print("Errore nell'acquisto: \(error)")
            
            // Notifica errore
            NotificationCenter.default.post(
                name: .purchaseFailed,
                object: nil,
                userInfo: ["error": error.localizedDescription]
            )
        }
    }
    
    // MARK: - Restore Purchases
    @MainActor
    func restorePurchases() async -> Bool {
        print("🔄 Inizio ripristino acquisti...")
        
        // Prima controlla se è il creatore
        if isCreator() {
            print("👑 Creatore rilevato - Premium automatico ripristinato")
            setPremiumStatus(true)
            return true
        }
        
        do {
            // Sincronizza con App Store
            try await AppStore.sync()
            print("✅ Sincronizzazione completata")
            
            var foundPremium = false
            var transactionCount = 0
            
            // Controlla tutte le transazioni dell'utente
            for await result in Transaction.currentEntitlements {
                transactionCount += 1
                
                if case .verified(let transaction) = result {
                    print("📋 Transazione verificata:")
                    print("   - Prodotto: \(transaction.productID)")
                    print("   - Data acquisto: \(transaction.purchaseDate)")
                    print("   - Scadenza: \(transaction.expirationDate?.description ?? "Mai")")
                    
                    if transaction.productID == monthlyProductID || transaction.productID == yearlyProductID {
                        // Verifica validità abbonamento
                        if let expirationDate = transaction.expirationDate {
                            if expirationDate > Date() {
                                print("✅ Abbonamento valido ripristinato!")
                                setPremiumStatus(true)
                                foundPremium = true
                                break
                            } else {
                                print("❌ Abbonamento scaduto, non ripristinato")
                            }
                        } else {
                            print("✅ Abbonamento senza scadenza ripristinato!")
                            setPremiumStatus(true)
                            foundPremium = true
                            break
                        }
                    }
                } else {
                    print("⚠️ Transazione non verificata trovata")
                }
            }
            
            print("📊 Totale transazioni controllate: \(transactionCount)")
            
            if !foundPremium {
                print("❌ Nessun acquisto premium valido trovato")
                // Non rimuoviamo il premium esistente, lasciamo che sia l'utente a decidere
            }
            
            return foundPremium
            
        } catch {
            print("❌ Errore nel ripristino: \(error)")
            return false
        }
    }
    
    // MARK: - Premium Status
    
    /// Controlla se l'utente corrente è il creatore dell'app
    private func isCreator() -> Bool {
        // Controlla se il bundle identifier indica un ambiente di sviluppo
        if Bundle.main.bundleIdentifier?.contains("debug") == true ||
           Bundle.main.bundleIdentifier?.contains("dev") == true {
            print("🔧 Ambiente di sviluppo rilevato - Premium automatico per creatore")
            return true
        }
        
        // Controlla altri indicatori di sviluppo
        #if DEBUG
        print("🔧 Build DEBUG rilevata - Premium automatico per creatore")
        return true
        #endif
        
        // In produzione, potresti controllare l'Apple ID se necessario
        // Ma per sicurezza, il bypass principale è solo per build di sviluppo
        return false
    }
    
    private func checkPremiumStatus() {
        // Controlla se l'utente ha già acquistato premium
        isPremiumUser = UserDefaults.standard.bool(forKey: "isPremiumUser")
        
        // Verifica anche le transazioni attive
        Task {
            await checkActiveSubscriptions()
        }
    }
    
    @MainActor
    private func checkPremiumOnLaunch() async {
        print("🔍 Verificando stato premium all'avvio...")
        
        // Prima controlla se è il creatore
        if isCreator() {
            print("👑 Creatore rilevato - Premium automatico attivato")
            setPremiumStatus(true)
            return
        }
        
        // Prima sincronizza con App Store per ottenere le ultime transazioni
        do {
            try await AppStore.sync()
            print("✅ Sincronizzazione App Store completata")
        } catch {
            print("⚠️ Errore sincronizzazione App Store: \(error)")
        }
        
        // Controlla le transazioni correnti
        var hasActivePremium = false
        
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                print("📋 Transazione trovata: \(transaction.productID)")
                print("   - Data acquisto: \(transaction.purchaseDate)")
                print("   - Expires: \(transaction.expirationDate?.description ?? "Mai")")
                print("   - Apple ID: \(transaction.appAccountToken?.description ?? "N/A")")
                
                if transaction.productID == monthlyProductID || transaction.productID == yearlyProductID {
                    // Verifica se l'abbonamento è ancora valido
                    if let expirationDate = transaction.expirationDate {
                        if expirationDate > Date() {
                            print("✅ Abbonamento valido fino al: \(expirationDate)")
                            hasActivePremium = true
                        } else {
                            print("❌ Abbonamento scaduto il: \(expirationDate)")
                        }
                    } else {
                        // Abbonamento senza scadenza (non dovrebbe succedere per gli abbonamenti)
                        print("✅ Abbonamento attivo senza scadenza")
                        hasActivePremium = true
                    }
                }
            }
        }
        
        if hasActivePremium {
            print("🌟 Premium ATTIVO - Aggiornamento stato utente")
            setPremiumStatus(true)
        } else {
            print("📱 Nessun abbonamento premium attivo trovato")
            // Non rimuoviamo il premium qui, potrebbe essere stato acquistato offline
            // Lo lasciamo al restore purchases per gestire questa situazione
        }
    }
    
    @MainActor
    private func checkActiveSubscriptions() async {
        print("🔍 Controllo abbonamenti attivi...")
        
        // Prima controlla se è il creatore
        if isCreator() {
            print("👑 Creatore rilevato - Premium automatico confermato")
            setPremiumStatus(true)
            return
        }
        
        var foundActiveSubscription = false
        
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                if transaction.productID == monthlyProductID || transaction.productID == yearlyProductID {
                    // Verifica se l'abbonamento è ancora valido
                    if let expirationDate = transaction.expirationDate {
                        if expirationDate > Date() {
                            print("✅ Abbonamento attivo trovato: \(transaction.productID)")
                            foundActiveSubscription = true
                            setPremiumStatus(true)
                            break
                        } else {
                            print("❌ Abbonamento scaduto: \(transaction.productID)")
                        }
                    } else {
                        // Abbonamento attivo senza scadenza
                        print("✅ Abbonamento attivo trovato: \(transaction.productID)")
                        foundActiveSubscription = true
                        setPremiumStatus(true)
                        break
                    }
                }
            }
        }
        
        if !foundActiveSubscription {
            print("📱 Nessun abbonamento attivo trovato in checkActiveSubscriptions")
        }
    }
    
    private func setPremiumStatus(_ isPremium: Bool) {
        DispatchQueue.main.async {
            self.isPremiumUser = isPremium
            UserDefaults.standard.set(isPremium, forKey: "isPremiumUser")
            UserDefaults.standard.synchronize()
            
            print("🌟 Stato Premium aggiornato: \(isPremium ? "ATTIVO" : "INATTIVO")")
            
            // Notifica il cambiamento di stato
            NotificationCenter.default.post(name: .premiumStatusChanged, object: nil)
        }
    }
    
    // MARK: - Public Methods
    
    /// Forza la verifica dello stato premium
    @MainActor
    func refreshPremiumStatus() async {
        print("🔄 Aggiornamento forzato stato premium...")
        await checkPremiumOnLaunch()
    }
    
    /// Verifica se l'utente corrente è il creatore dell'app
    func isAppCreator() -> Bool {
        return isCreator()
    }
    
    /// Verifica se l'utente ha acquisti premium validi
    @MainActor
    func hasPremiumEntitlements() async -> Bool {
        // Prima controlla se è il creatore
        if isCreator() {
            return true
        }
        
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                if transaction.productID == monthlyProductID || transaction.productID == yearlyProductID {
                    if let expirationDate = transaction.expirationDate {
                        return expirationDate > Date()
                    } else {
                        return true // Nessuna scadenza = valido
                    }
                }
            }
        }
        return false
    }
    
    // MARK: - Price Formatting
    func getFormattedPrice(for productID: String) -> String {
        guard let product = products.first(where: { $0.id == productID }) else {
            // Prezzi di fallback per testing
            return productID == monthlyProductID ? "€0,99" : "€9,99"
        }
        
        return product.displayPrice
    }
}

// MARK: - Notification Names
extension Notification.Name {
    static let premiumStatusChanged = Notification.Name("premiumStatusChanged")
    static let purchaseCompleted = Notification.Name("purchaseCompleted")
    static let purchaseFailed = Notification.Name("purchaseFailed")
}
