import UIKit

/// Manager per gestire le pubblicità AdMob nell'app
class AdManager: NSObject {
    static let shared = AdManager()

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
        print("🎁 [AdManager] Pubblicità disattivate: accesso completo gratuito")
    }
    
    // MARK: - Rewarded Ad Methods
    func loadRewardedAd() {
        print("🎁 [AdManager] Nessun annuncio da caricare")
        onAdLoadedCallback?()
    }
    
    func showRewardedAd(from viewController: UIViewController, 
                       onAdLoaded: (() -> Void)? = nil,
                       onAdFailed: ((Error) -> Void)? = nil,
                       onRewardEarned: @escaping () -> Void) {
        
        print("🎁 [AdManager] Annuncio saltato: ricompensa concessa automaticamente")
        
        self.onAdLoadedCallback = onAdLoaded
        self.onAdFailedCallback = onAdFailed
        self.onRewardEarnedCallback = onRewardEarned

        DispatchQueue.main.async { [weak self] in
            onAdLoaded?()
            self?.onRewardEarnedCallback?()
        }
    }
    
    func isAdReady() -> Bool {
        return true
    }
    
    func preloadNextAd() {
        if !isAdReady() {
            loadRewardedAd()
        }
    }
}
