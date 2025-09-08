import UIKit
import GoogleMobileAds

/// Manager per gestire le pubblicità AdMob nell'app
class AdManager: NSObject {
    static let shared = AdManager()
    
    // MARK: - Configuration
    private let rewardedAdUnitID = "ca-app-pub-5553284182829289/9377393920"
    private var rewardedAd: RewardedAd?
    
    // Callbacks
    private var onAdLoadedCallback: (() -> Void)?
    private var onAdFailedCallback: ((Error) -> Void)?
    private var onRewardEarnedCallback: (() -> Void)?
    
    override init() {
        super.init()
        setupAdMob()
    }
    
    // MARK: - Setup
    private func setupAdMob() {
        // Configura test devices (per debug)
        MobileAds.shared.requestConfiguration.testDeviceIdentifiers = [
            "2077ef9a63d2b398840261c8221a0c9b" // Il tuo device ID per testing
        ]
        
        // Inizializza MobileAds SDK
        MobileAds.shared.start { [weak self] _ in
            print("AdMob SDK inizializzato")
            self?.loadRewardedAd()
        }
    }
    
    // MARK: - Rewarded Ad Methods
    func loadRewardedAd() {
        let request = Request()
        
        RewardedAd.load(with: rewardedAdUnitID, request: request) { [weak self] ad, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("Failed to load rewarded ad with error: \(error.localizedDescription)")
                    self?.onAdFailedCallback?(error)
                    return
                }
                
                self?.rewardedAd = ad
                self?.rewardedAd?.fullScreenContentDelegate = self
                print("Rewarded ad loaded successfully")
                self?.onAdLoadedCallback?()
            }
        }
    }
    
    func showRewardedAd(from viewController: UIViewController, 
                       onAdLoaded: (() -> Void)? = nil,
                       onAdFailed: ((Error) -> Void)? = nil,
                       onRewardEarned: @escaping () -> Void) {
        
        self.onAdLoadedCallback = onAdLoaded
        self.onAdFailedCallback = onAdFailed
        self.onRewardEarnedCallback = onRewardEarned
        
        guard let rewardedAd = rewardedAd else {
            loadRewardedAd()
            let error = NSError(domain: "AdManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Ad not ready"])
            onAdFailed?(error)
            return
        }
        
        rewardedAd.present(from: viewController) { [weak self] in
            print("User earned reward!")
            self?.onRewardEarnedCallback?()
            // Precarica il prossimo ad
            self?.loadRewardedAd()
        }
    }
    
    func isAdReady() -> Bool {
        return rewardedAd != nil
    }
    
    func preloadNextAd() {
        if !isAdReady() {
            loadRewardedAd()
        }
    }
}

// MARK: - GADFullScreenContentDelegate
extension AdManager: FullScreenContentDelegate {
    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) {
        print("Rewarded ad will present full screen content.")
    }
    
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        print("Rewarded ad dismissed full screen content.")
        // Precarica il prossimo ad
        loadRewardedAd()
    }
    
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        print("Rewarded ad failed to present full screen content with error: \(error.localizedDescription)")
        onAdFailedCallback?(error)
        // Riprova a caricare un nuovo ad
        loadRewardedAd()
    }
}
