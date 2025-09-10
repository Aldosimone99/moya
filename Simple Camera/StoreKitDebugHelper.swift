import Foundation
import StoreKit

// MARK: - Debug Helper per testare StoreKit in sviluppo
class StoreKitDebugHelper {
    
    static func printDebugInfo() {
        print("=== STOREKIT DEBUG INFO ===")
        print("Current environment: \(getCurrentEnvironment())")
        print("Product IDs to test:")
        print("- Monthly: com.moya.premium.monthly.subscription")
        print("- Yearly: com.moya.premium.yearly.subscription")
        if #available(iOS 15.0, *) {
            print("Creator status: \(StoreKitManager.shared.isAppCreator() ? "YES" : "NO")")
        }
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
