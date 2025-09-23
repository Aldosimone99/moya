import Foundation
import StoreKit

// IMPORTANTE: Questa versione è ottimizzata per App Store
// - Rimossi tutti i controlli del creatore/testing che causavano richieste password in loop
// - Rimossi i bypass automatici per TestFlight e ambienti di sviluppo  
// - Rimosso AppStore.sync() automatico che causava richieste password
// - Il premium funziona SOLO tramite acquisti reali StoreKit

@available(iOS 15.0, *)
class StoreKitManager: NSObject, ObservableObject {
    static let shared = StoreKitManager()
    
    // Product IDs - devono corrispondere a quelli configurati in App Store Connect
    private let monthlyProductID = "com.moya.premium.monthly.subscription"
    private let yearlyProductID = "com.moya.premium.yearly.subscription"
    
    @Published var isLoading = false
    @Published var products: [Product] = []
    @Published var isPremiumUser = false
    
    private var updateListenerTask: Task<Void, Error>?
    
    override init() {
        super.init()
        
        checkPremiumStatus()
        startTransactionListener()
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
        isLoading = true
        
        do {
            let result = try await product.purchase()
            
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    setPremiumStatus(true)
                    print("✅ Acquisto completato: \(transaction.productID)")
                    
                    // Notifica successo acquisto
                    NotificationCenter.default.post(
                        name: .purchaseSuccessful,
                        object: nil,
                        userInfo: ["productID": transaction.productID]
                    )
                    
                    // Notifica acquisto completato (compatibility)
                    NotificationCenter.default.post(
                        name: .purchaseCompleted,
                        object: nil,
                        userInfo: ["productID": transaction.productID]
                    )
                    
                case .unverified:
                    print("❌ Transazione non verificata")
                }
            case .userCancelled:
                print("❌ Acquisto cancellato dall'utente")
            case .pending:
                print("⏳ Acquisto in attesa")
            @unknown default:
                print("❓ Risultato acquisto sconosciuto")
            }
        } catch {
            print("❌ Errore durante l'acquisto: \(error)")
            
            // Notifica errore acquisto
            NotificationCenter.default.post(
                name: .purchaseFailed,
                object: nil,
                userInfo: ["error": error.localizedDescription]
            )
        }
        
        isLoading = false
    }
    
    // MARK: - Restore Purchases
    @MainActor
    func restorePurchases() async -> Bool {
        print("🔄 Inizio ripristino acquisti...")
        
        var foundPremium = false
        var transactionCount = 0
        
        for await result in Transaction.currentEntitlements {
            transactionCount += 1
            
            if case .verified(let transaction) = result {
                print("📋 Transazione verificata trovata: \(transaction.productID)")
                
                if transaction.productID == monthlyProductID || transaction.productID == yearlyProductID {
                    if let expirationDate = transaction.expirationDate {
                        if expirationDate > Date() {
                            foundPremium = true
                            print("✅ Abbonamento attivo ripristinato: \(transaction.productID)")
                            break
                        } else {
                            print("❌ Abbonamento scaduto: \(transaction.productID)")
                        }
                    } else {
                        // Abbonamento attivo senza scadenza
                        foundPremium = true
                        print("✅ Abbonamento attivo ripristinato: \(transaction.productID)")
                        break
                    }
                }
            }
        }
        
        if foundPremium {
            setPremiumStatus(true)
            print("🎉 Premium ripristinato con successo!")
            return true
        } else {
            print("😔 Nessun acquisto premium trovato (transazioni controllate: \(transactionCount))")
            setPremiumStatus(false)
            return false
        }
    }
    
    // MARK: - Premium Status Management
    
    /// Controlla lo stato premium corrente
    private func checkPremiumStatus() {
        print("🔍 Controllo stato premium locale...")
        
        // Controlla se l'utente ha già acquistato premium
        isPremiumUser = UserDefaults.standard.bool(forKey: "isPremiumUser")
        
        // Verifica anche le transazioni attive
        Task {
            await checkActiveSubscriptions()
        }
    }
    
    @MainActor
    private func checkActiveSubscriptions() async {
        print("🔍 Controllo abbonamenti attivi...")
        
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
        await checkActiveSubscriptions()
    }
    
    /// Verifica se l'utente corrente è il creatore dell'app
    func isAppCreator() -> Bool {
        return false // Sempre falso per App Store
    }
    
    /// Verifica se ci sono entitlements premium attivi
    func hasPremiumEntitlements() async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                if transaction.productID == monthlyProductID || transaction.productID == yearlyProductID {
                    // Verifica se l'abbonamento è ancora valido
                    if let expirationDate = transaction.expirationDate {
                        if expirationDate > Date() {
                            return true
                        }
                    } else {
                        // Abbonamento attivo senza scadenza
                        return true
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
    
    func getMonthlyPrice() -> String {
        return getFormattedPrice(for: monthlyProductID)
    }
    
    func getYearlyPrice() -> String {
        return getFormattedPrice(for: yearlyProductID)
    }
}

// MARK: - Notification Names
extension Notification.Name {
    static let purchaseSuccessful = Notification.Name("PurchaseSuccessful")
    static let purchaseCompleted = Notification.Name("PurchaseCompleted")
    static let purchaseFailed = Notification.Name("PurchaseFailed")
    static let premiumStatusChanged = Notification.Name("PremiumStatusChanged")
}
