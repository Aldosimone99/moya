import UIKit
import GoogleMobileAds

/// Manager per gestire le pubblicità AdMob nell'app
class AdManager: NSObject {
    static let shared = AdManager()
    
    // MARK: - Configuration
    // Il tuo vero Ad Unit ID per produzione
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
        print("🔧 [AdManager] Configurazione AdMob...")
        print("🚀 [AdManager] Modalità PRODUCTION - usando vero Ad Unit ID")
        print("🚀 [AdManager] Prod Ad Unit ID: ca-app-pub-5553284182829289/9377393920")
        
        // Configura test devices (per debug)
        MobileAds.shared.requestConfiguration.testDeviceIdentifiers = [
            "2077ef9a63d2b398840261c8221a0c9b" // Il tuo device ID per testing
        ]
        
        // Inizializza MobileAds SDK
        MobileAds.shared.start { [weak self] _ in
            print("✅ [AdManager] AdMob SDK inizializzato con successo")
            self?.loadRewardedAd()
        }
    }
    
    // MARK: - Rewarded Ad Methods
    func loadRewardedAd() {
        print("🔄 [AdManager] Tentativo di caricamento ad con ID: \(rewardedAdUnitID)")
        let request = Request()
        
        RewardedAd.load(with: rewardedAdUnitID, request: request) { [weak self] ad, error in
            DispatchQueue.main.async {
                if let error = error {
                    print("❌ [AdManager] ERRORE caricamento ad: \(error.localizedDescription)")
                    print("❌ [AdManager] Codice errore: \(error)")
                    print("❌ [AdManager] Ad Unit ID usato: \(self?.rewardedAdUnitID ?? "nil")")
                    self?.onAdFailedCallback?(error)
                    return
                }
                
                guard let ad = ad else {
                    print("❌ [AdManager] Ad caricato ma è nil")
                    return
                }
                
                self?.rewardedAd = ad
                self?.rewardedAd?.fullScreenContentDelegate = self
                print("✅ [AdManager] Rewarded ad caricato con successo!")
                self?.onAdLoadedCallback?()
            }
        }
    }
    
    func showRewardedAd(from viewController: UIViewController, 
                       onAdLoaded: (() -> Void)? = nil,
                       onAdFailed: ((Error) -> Void)? = nil,
                       onRewardEarned: @escaping () -> Void) {
        
        print("🎬 [AdManager] Richiesta visualizzazione ad")
        
        self.onAdLoadedCallback = onAdLoaded
        self.onAdFailedCallback = onAdFailed
        self.onRewardEarnedCallback = onRewardEarned
        
        guard let rewardedAd = rewardedAd else {
            print("⚠️ [AdManager] Nessun ad pronto, tentativo ricaricamento...")
            loadRewardedAd()
            let error = NSError(domain: "AdManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Ad non pronto, ricaricamento in corso"])
            onAdFailed?(error)
            return
        }
        
        print("🚀 [AdManager] Presentazione ad in corso...")
        rewardedAd.present(from: viewController) { [weak self] in
            print("🏆 [AdManager] Utente ha guadagnato la ricompensa!")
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
        print("🎭 [AdManager] Ad inizierà a mostrare contenuto full screen")
    }
    
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        print("🚪 [AdManager] Ad chiuso - contenuto full screen rimosso")
        // Precarica il prossimo ad
        loadRewardedAd()
    }
    
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        print("💥 [AdManager] ERRORE presentazione ad: \(error.localizedDescription)")
        print("💥 [AdManager] Dettagli errore: \(error)")
        onAdFailedCallback?(error)
        // Riprova a caricare un nuovo ad
        loadRewardedAd()
    }
}
