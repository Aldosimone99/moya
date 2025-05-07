import UIKit

class LaunchScreenViewController: UIViewController {
    
    private var backgroundImage: UIImageView!
    
    // Colori della palette MOYA definiti direttamente per evitare conflitti
    private struct Colors {
        static let background = hexToColor(hex: "E5D8C7") // Beige chiaro aggiornato
        static let uiElements = hexToColor(hex: "7A5C50") // Marrone caldo
        static let mainText = hexToColor(hex: "1D1D1D") // Nero vintage
    }
    
    // Helper per convertire codici hex in UIColor senza usare un'estensione
    private static func hexToColor(hex: String) -> UIColor {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int = UInt64()
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: CGFloat
        
        switch hex.count {
        case 3: // RGB (12-bit)
            r = CGFloat((int >> 8) * 17) / 255.0
            g = CGFloat((int >> 4 & 0xF) * 17) / 255.0
            b = CGFloat((int & 0xF) * 17) / 255.0
        case 6: // RGB (24-bit)
            r = CGFloat(int >> 16) / 255.0
            g = CGFloat(int >> 8 & 0xFF) / 255.0
            b = CGFloat(int & 0xFF) / 255.0
        default:
            return UIColor.gray
        }
        
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
    }
    
    // Aggiungi una flag per evitare doppie transizioni
    private var isTransitioning = false
    // Flag statica per tenere traccia se lo splash è già stato mostrato
    static var hasTransitionedToHome = false
    
    override func viewDidLoad() {
        super.viewDidLoad()
        // Imposta solo il background senza altri elementi UI
        setupBackground()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        // Passa alla schermata principale dopo un breve ritardo
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            if !self.isTransitioning {
                self.transitionToHomeScreen()
            }
        }
    }
    
    // Separa la configurazione dello sfondo per assicurarsi che sia visibile immediatamente
    private func setupBackground() {
        // Sfondo beige chiaro (come fallback)
        view.backgroundColor = Colors.background
        
        // Sfondo immagine logo - renderlo immediatamente visibile
        backgroundImage = UIImageView(image: UIImage(named: "logoBackground"))
        backgroundImage.contentMode = .scaleAspectFill
        backgroundImage.frame = view.bounds
        backgroundImage.alpha = 1.0 // Esplicitamente impostato a visibile
        view.addSubview(backgroundImage)
        
        // Aggiungi texture di grana film sopra lo sfondo
        addFilmGrainTexture()
    }
    
    // Metodo per aggiungere una sottile texture di grana pellicola
    private func addFilmGrainTexture() {
        let textureView = UIView(frame: view.bounds)
        textureView.backgroundColor = UIColor.clear
        textureView.isUserInteractionEnabled = false
        
        // Pattern puntinato per simulare la grana fotografica
        let pattern = UIImageView(frame: view.bounds)
        pattern.image = generateNoisePattern(size: view.bounds.size)
        pattern.contentMode = .scaleToFill
        pattern.alpha = 0.06 // Molto leggero per non disturbare
        
        textureView.addSubview(pattern)
        view.addSubview(textureView)
        
        // Metti la texture appena sopra lo sfondo ma sotto gli altri elementi
        if let backgroundImage = self.backgroundImage {
            view.insertSubview(textureView, aboveSubview: backgroundImage)
        } else {
            view.sendSubviewToBack(textureView)
        }
    }
    
    // Genera un pattern di rumore/grana
    private func generateNoisePattern(size: CGSize) -> UIImage? {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            // Crea un pattern di punti casuale
            for _ in 0..<3000 {
                let x = CGFloat.random(in: 0..<size.width)
                let y = CGFloat.random(in: 0..<size.height)
                let dotSize = CGFloat.random(in: 0.5...1.0)
                
                ctx.cgContext.setFillColor(UIColor.black.withAlphaComponent(0.3).cgColor)
                ctx.cgContext.addEllipse(in: CGRect(x: x, y: y, width: dotSize, height: dotSize))
                ctx.cgContext.fillPath()
            }
        }
    }
    
    private func transitionToHomeScreen() {
        // Imposta il flag per evitare chiamate multiple
        isTransitioning = true
        // Imposta il flag statico per evitare cicli futuri
        LaunchScreenViewController.hasTransitionedToHome = true
        
        // Verifica se siamo stati aggiunti come controller figlio di HomeViewController
        if let homeVC = self.parent as? HomeViewController {
            // Prepara la HomeViewController per il fade in
            // Nascondiamo l'UI della HomeViewController per farla apparire dopo
            homeVC.prepareForFadeIn()
            
            // Animazione di dissolvenza più lunga e fluida
            UIView.animate(withDuration: 1.2, delay: 0, options: [.curveEaseInOut]) {
                self.view.alpha = 0
            } completion: { _ in
                // Rimuovi completamente il launch screen dalla gerarchia delle view
                self.willMove(toParent: nil)
                self.view.removeFromSuperview()
                self.removeFromParent()
                
                // Inizializza l'interfaccia di HomeViewController se esiste il metodo
                if homeVC.responds(to: #selector(HomeViewController.fadeInUI)) {
                    homeVC.perform(#selector(HomeViewController.fadeInUI))
                }
            }
        } else {
            // Comportamento standard se non siamo un controller figlio
            // Animazione di dissolvenza più fluida
            UIView.animate(withDuration: 0.8, delay: 0, options: [.curveEaseOut]) {
                self.view.alpha = 0
            } completion: { _ in
                self.presentHomeScreen()
            }
        }
    }
    
    // Nuovo metodo separato per presentare la HomeViewController
    private func presentHomeScreen() {
        // Usa un approccio più diretto e sicuro
        let homeVC = HomeViewController()
        homeVC.modalPresentationStyle = .fullScreen
        homeVC.modalTransitionStyle = .crossDissolve
        
        // Presentalo in modo sicuro
        if let sceneDelegate = UIApplication.shared.connectedScenes.first?.delegate as? SceneDelegate {
            sceneDelegate.window?.rootViewController = homeVC
            sceneDelegate.window?.makeKeyAndVisible()
        } else if let appDelegate = UIApplication.shared.delegate as? AppDelegate {
            appDelegate.window?.rootViewController = homeVC
            appDelegate.window?.makeKeyAndVisible()
        } else {
            // Fallback se non riusciamo ad accedere alle delegate
            self.present(homeVC, animated: true, completion: {
                // Assicurati di rilasciare il riferimento circolare
                self.presentingViewController?.dismiss(animated: false, completion: nil)
            })
        }
    }
}
