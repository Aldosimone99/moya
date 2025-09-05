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
        print("========================")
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
