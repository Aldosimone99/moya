import UIKit

class HomeViewController: UIViewController {
    
    // Colori della palette MOYA
    private struct MOYAColors {
        static let background = UIColor(hex: "F4E2CF") // Beige chiaro
        static let uiElements = UIColor(hex: "7A5C50") // Marrone caldo
        static let buttons = UIColor(hex: "D7A7A0")    // Rosa polvere
        static let mainText = UIColor(hex: "1D1D1D")   // Nero vintage
        static let texture = UIColor(hex: "EFEDE9")    // Grana pellicola
    }
    
    // Flag per tenere traccia se l'UI è già stata configurata
    private var hasSetupUI = false
    private var backgroundImageView: UIImageView?
    
    // Riferimenti per le animazioni
    private var cameraButton: UIButton?
    private var filmCameraButton: UIButton?
    private var creditsLabel: UILabel?
    private var backgroundContainer: UIView?
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        // Inizializza la vista con un colore neutro/invisibile
        view.backgroundColor = .clear
        
        // Verifica se LaunchScreenViewController è già stato mostrato
        if !LaunchScreenViewController.hasTransitionedToHome {
            // Mostra il LaunchScreen programmaticamente
            let launchVC = LaunchScreenViewController()
            launchVC.view.frame = self.view.bounds
            self.addChild(launchVC)
            self.view.addSubview(launchVC.view)
            launchVC.didMove(toParent: self)
            
            // Il resto del setup verrà fatto dopo l'animazione del launch screen
            // NON chiamare setupUI qui - verrà chiamato dal LaunchScreenViewController
        } else {
            // Se lo splash è già stato mostrato, configura l'UI direttamente
            setupUI()
        }
    }
    
    // Aggiungi @objc per esporre il metodo al runtime Objective-C
    @objc func setupUI() {
        // Evita setup multipli
        if hasSetupUI {
            return
        }
        hasSetupUI = true
        
        // Creiamo un contenitore per lo sfondo che possiamo animare
        let backgroundContainer = UIView(frame: view.bounds)
        backgroundContainer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.backgroundContainer = backgroundContainer
        view.addSubview(backgroundContainer)
        
        // Sfondo beige chiaro come base
        backgroundContainer.backgroundColor = MOYAColors.background
        
        // Aggiungiamo l'immagine di sfondo al contenitore
        setupBackground(in: backgroundContainer)
        
        // Aggiungi texture di grana pellicola
        addFilmGrainTexture(to: backgroundContainer)
        
        // Pulsante fotocamera standard
        let cameraButton = UIButton(type: .system)
        cameraButton.setTitle("Fotocamera Standard", for: .normal)
        cameraButton.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        cameraButton.backgroundColor = MOYAColors.buttons
        cameraButton.setTitleColor(MOYAColors.mainText, for: .normal)
        cameraButton.layer.cornerRadius = 12
        cameraButton.translatesAutoresizingMaskIntoConstraints = false
        cameraButton.addTarget(self, action: #selector(openCamera), for: .touchUpInside)
        view.addSubview(cameraButton)
        self.cameraButton = cameraButton
        
        // Pulsante fotocamera con filtri
        let filmCameraButton = UIButton(type: .system)
        filmCameraButton.setTitle("Filtri Analogici", for: .normal)
        filmCameraButton.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        filmCameraButton.backgroundColor = MOYAColors.uiElements
        filmCameraButton.setTitleColor(MOYAColors.texture, for: .normal)
        filmCameraButton.layer.cornerRadius = 12
        filmCameraButton.translatesAutoresizingMaskIntoConstraints = false
        filmCameraButton.addTarget(self, action: #selector(openFilmCamera), for: .touchUpInside)
        view.addSubview(filmCameraButton)
        self.filmCameraButton = filmCameraButton
        
        // Crediti
        let creditsLabel = UILabel()
        creditsLabel.text = "MOYA v1.0 - Sviluppata da Aldosimone"  
        creditsLabel.textColor = MOYAColors.uiElements
        creditsLabel.font = UIFont.systemFont(ofSize: 12)
        creditsLabel.textAlignment = .center
        creditsLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(creditsLabel)
        self.creditsLabel = creditsLabel
        
        // Layout constraints - aggiornati senza il logo e il titolo
        NSLayoutConstraint.activate([
            // Bottoni - posizionati più in alto nella vista dato che non c'è più logo/titolo
            cameraButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            cameraButton.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -40), // Centrato ma leggermente più in alto
            cameraButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            cameraButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40),
            cameraButton.heightAnchor.constraint(equalToConstant: 55),
            
            filmCameraButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            filmCameraButton.topAnchor.constraint(equalTo: cameraButton.bottomAnchor, constant: 20),
            filmCameraButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            filmCameraButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40),
            filmCameraButton.heightAnchor.constraint(equalToConstant: 55),
            
            // Credits
            creditsLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            creditsLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20)
        ])
        
        // Imposta l'opacità iniziale a zero per tutti gli elementi prima dell'animazione
        cameraButton.alpha = 0
        filmCameraButton.alpha = 0
        creditsLabel.alpha = 0
        
        // Sposta leggermente i bottoni fuori posizione per l'animazione
        cameraButton.transform = CGAffineTransform(translationX: 0, y: 40)
        filmCameraButton.transform = CGAffineTransform(translationX: 0, y: 40)
        
        // Avvia l'animazione con un piccolo ritardo per garantire che tutto sia caricato
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.animateUIElements()
        }
    }
    
    // Prepara lo schermo per il fade in nascondendo tutti gli elementi
    @objc func prepareForFadeIn() {
        // Assicurati che l'UI sia stata impostata
        if !hasSetupUI {
            setupUI()
        }
        
        // Nascondi tutti gli elementi
        backgroundContainer?.alpha = 0
        cameraButton?.alpha = 0
        filmCameraButton?.alpha = 0
        creditsLabel?.alpha = 0
        
        // Prepara i pulsanti per l'animazione
        cameraButton?.transform = CGAffineTransform(translationX: 0, y: 40).scaledBy(x: 0.95, y: 0.95)
        filmCameraButton?.transform = CGAffineTransform(translationX: 0, y: 40).scaledBy(x: 0.95, y: 0.95)
    }
    
    // Nuovo metodo per eseguire l'animazione di fade in coordinata
    @objc func fadeInUI() {
        // Prima mostra lo sfondo con una dissolvenza
        UIView.animate(withDuration: 0.8, delay: 0.1, options: .curveEaseIn) {
            self.backgroundContainer?.alpha = 1
        } completion: { _ in
            // Poi anima l'ingresso degli elementi UI
            self.animateUIElements()
        }
    }
    
    // Nuovo metodo per configurare lo sfondo
    private func setupBackground(in container: UIView) {
        // Crea un'immagine di sfondo
        let backgroundImage = UIImageView(image: UIImage(named: "homeBackground"))
        backgroundImage.contentMode = .scaleAspectFill
        backgroundImage.frame = container.bounds
        backgroundImage.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(backgroundImage)
        self.backgroundImageView = backgroundImage
    }
    
    // Metodo aggiornato per aggiungere la texture alla vista specificata
    private func addFilmGrainTexture(to container: UIView) {
        let textureView = UIView(frame: container.bounds)
        textureView.backgroundColor = UIColor.clear
        textureView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        textureView.isUserInteractionEnabled = false
        
        // Pattern puntinato per simulare la grana fotografica
        let pattern = UIImageView(frame: container.bounds)
        pattern.image = generateNoisePattern(size: container.bounds.size)
        pattern.contentMode = .scaleToFill
        pattern.alpha = 0.06 // Molto leggero per non disturbare
        pattern.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        
        textureView.addSubview(pattern)
        container.addSubview(textureView)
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
    
    @objc private func openCamera() {
        let cameraVC = CameraViewController()
        cameraVC.modalPresentationStyle = .fullScreen
        present(cameraVC, animated: true)
    }
    
    @objc private func openFilmCamera() {
        let cameraVC = CameraViewController()
        cameraVC.startWithFilmFilter = true
        cameraVC.modalPresentationStyle = .fullScreen
        present(cameraVC, animated: true)
    }
    
    // Nuova funzione per animare gli elementi UI
    private func animateUIElements() {
        // Animazione per il pulsante fotocamera standard
        UIView.animate(withDuration: 0.7, delay: 0.1, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.5, options: .curveEaseOut) {
            self.cameraButton?.alpha = 1
            self.cameraButton?.transform = .identity
        }
        
        // Animazione per il pulsante filtri analogici
        UIView.animate(withDuration: 0.7, delay: 0.25, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.5, options: .curveEaseOut) {
            self.filmCameraButton?.alpha = 1
            self.filmCameraButton?.transform = .identity
        }
        
        // Animazione per i credits
        UIView.animate(withDuration: 0.6, delay: 0.4, options: .curveEaseInOut) {
            self.creditsLabel?.alpha = 1
        }
    }
}

// Estensione di UIColor per supportare codici esadecimali
extension UIColor {
    convenience init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int = UInt64()
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: CGFloat(a) / 255)
    }
}
