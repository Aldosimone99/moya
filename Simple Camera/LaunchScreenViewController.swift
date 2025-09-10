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
    
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .portrait
    }

    override var shouldAutorotate: Bool {
        return false
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        // Imposta solo il background senza altri elementi UI
        setupBackground()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        // Riduci il tempo di splash screen per startup più veloce
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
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
    
    // Metodo per aggiungere una sottile texture di grana pellicola (corretto per Main Thread)
    private func addFilmGrainTexture() {
        // Cattura le dimensioni della view sul main thread
        let viewBounds = self.view.bounds
        
        // Sposta SOLO la generazione dell'immagine in background
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            // Genera solo il pattern dell'immagine in background
            let patternImage = self.generateNoisePattern(size: viewBounds.size)
            
            // Torna sul main thread per qualsiasi operazione UI
            DispatchQueue.main.async {
                let textureView = UIView(frame: viewBounds)
                textureView.backgroundColor = UIColor.clear
                textureView.isUserInteractionEnabled = false
                
                // Pattern puntinato per simulare la grana fotografica
                let pattern = UIImageView(frame: viewBounds)
                pattern.image = patternImage
                pattern.contentMode = .scaleToFill
                pattern.alpha = 0.06 // Molto leggero per non disturbare
                
                textureView.addSubview(pattern)
                self.view.addSubview(textureView)
                
                // Metti la texture appena sopra lo sfondo ma sotto gli altri elementi
                if let backgroundImage = self.backgroundImage {
                    self.view.insertSubview(textureView, aboveSubview: backgroundImage)
                } else {
                    self.view.sendSubviewToBack(textureView)
                }
            }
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
            // Dissolvenza simultanea
            UIView.animate(withDuration: 0.8, delay: 0, options: [.curveEaseInOut], animations: {
                self.view.alpha = 0
            }) { _ in
                // Rimuovi completamente il launch screen dalla gerarchia delle view
                self.willMove(toParent: nil)
                self.view.removeFromSuperview()
                self.removeFromParent()
            }
        } else {
            // Comportamento standard con transizione simultanea
            self.presentHomeScreenWithSimultaneousFade()
        }
    }
    
    // Nuovo metodo per dissolvenza simultanea
    private func presentHomeScreenWithSimultaneousFade() {
        // Pre-carica la HomeViewController
        let homeVC = HomeViewController()
        homeVC.modalPresentationStyle = .fullScreen
        
        // Trova la window corrente
        var targetWindow: UIWindow? = nil
        
        if let sceneDelegate = UIApplication.shared.connectedScenes.first?.delegate as? SceneDelegate {
            targetWindow = sceneDelegate.window
        } else if let appDelegate = UIApplication.shared.delegate as? AppDelegate {
            targetWindow = appDelegate.window
        } else {
            // Cerca la prima window disponibile
            targetWindow = UIApplication.shared.windows.first
        }
        
        guard let window = targetWindow else {
            // Fallback con presentazione standard
            self.present(homeVC, animated: true, completion: {
                self.presentingViewController?.dismiss(animated: false, completion: nil)
            })
            return
        }
        
        // Imposta alpha 0 per la home view
        homeVC.view.alpha = 0.0
        
        // Aggiungi la home view sopra tutto
        window.addSubview(homeVC.view)
        homeVC.view.frame = window.bounds
        
        // Ora anima simultaneamente: launch screen fade-out e home screen fade-in
        UIView.animate(withDuration: 0.8, delay: 0, options: [.curveEaseInOut], animations: {
            self.view.alpha = 0.0          // Launch screen scompare
            homeVC.view.alpha = 1.0        // Home screen appare
        }) { _ in
            // Solo DOPO l'animazione, cambia il root view controller
            window.rootViewController = homeVC
            window.makeKeyAndVisible()
        }
    }
}
