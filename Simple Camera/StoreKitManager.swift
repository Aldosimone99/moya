import Foundation
import StoreKit

// Accesso completo gratuito: StoreKit resta come compatibilita' per le call esistenti.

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
        
        setPremiumStatus(true)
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
        products = []
        isLoading = false
        setPremiumStatus(true)
        print("StoreKit disattivato: accesso completo gratuito")
    }
    
    // MARK: - Purchase Methods
    @MainActor
    func purchaseMonthly() async {
        setPremiumStatus(true)
        NotificationCenter.default.post(name: .purchaseCompleted, object: nil, userInfo: ["productID": monthlyProductID])
    }
    
    @MainActor
    func purchaseYearly() async {
        setPremiumStatus(true)
        NotificationCenter.default.post(name: .purchaseCompleted, object: nil, userInfo: ["productID": yearlyProductID])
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
        setPremiumStatus(true)
        print("Accesso completo gratuito: nessun acquisto da ripristinare")
        return true
    }
    
    // MARK: - Premium Status Management
    
    /// Controlla lo stato premium corrente
    private func checkPremiumStatus() {
        setPremiumStatus(true)
    }
    
    @MainActor
    private func checkActiveSubscriptions() async {
        setPremiumStatus(true)
    }
    
    private func setPremiumStatus(_ isPremium: Bool) {
        DispatchQueue.main.async {
            self.isPremiumUser = true
            UserDefaults.standard.set(true, forKey: "isPremiumUser")
            UserDefaults.standard.synchronize()
            
            print("🌟 Accesso completo gratuito ATTIVO")
            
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
        return true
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
