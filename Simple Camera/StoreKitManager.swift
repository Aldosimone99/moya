import Foundation
import StoreKit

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
        do {
            try await AppStore.sync()
            
            var foundPremium = false
            
            // Controlla transazioni esistenti
            for await result in Transaction.currentEntitlements {
                if case .verified(let transaction) = result {
                    if transaction.productID == monthlyProductID || transaction.productID == yearlyProductID {
                        setPremiumStatus(true)
                        foundPremium = true
                        break
                    }
                }
            }
            
            return foundPremium
        } catch {
            print("Errore nel ripristino: \(error)")
            return false
        }
    }
    
    // MARK: - Premium Status
    private func checkPremiumStatus() {
        // Controlla se l'utente ha già acquistato premium
        isPremiumUser = UserDefaults.standard.bool(forKey: "isPremiumUser")
        
        // Verifica anche le transazioni attive
        Task {
            await checkActiveSubscriptions()
        }
    }
    
    @MainActor
    private func checkActiveSubscriptions() async {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result {
                if transaction.productID == monthlyProductID || transaction.productID == yearlyProductID {
                    setPremiumStatus(true)
                    return
                }
            }
        }
    }
    
    private func setPremiumStatus(_ isPremium: Bool) {
        DispatchQueue.main.async {
            self.isPremiumUser = isPremium
            UserDefaults.standard.set(isPremium, forKey: "isPremiumUser")
            UserDefaults.standard.synchronize()
            
            // Notifica il cambiamento di stato
            NotificationCenter.default.post(name: .premiumStatusChanged, object: nil)
        }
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
