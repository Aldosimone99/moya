import UIKit

/// Splash: logo con un velo di grana, poi dissolvenza verso la Home.
final class LaunchScreenViewController: UIViewController {
    private static let minimumDuration: TimeInterval = 0.6
    private static let fadeDuration: TimeInterval = 0.4
    private var didStart = false

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var shouldAutorotate: Bool { false }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0xE5 / 255, green: 0xD8 / 255, blue: 0xC7 / 255, alpha: 1)
        let logo = UIImageView(image: UIImage(named: "logoBackground"))
        logo.contentMode = .scaleAspectFill
        logo.frame = view.bounds
        view.addSubview(logo)
        addTexture()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didStart else { return }
        didStart = true
        let start = CACurrentMediaTime()
        // La Home si crea mentre lo splash è fermo, non durante la dissolvenza. Al prossimo giro del
        // run loop lo splash è già a schermo.
        DispatchQueue.main.async {
            let home = HomeViewController()
            home.loadViewIfNeeded()
            let remaining = max(0, Self.minimumDuration - (CACurrentMediaTime() - start))
            DispatchQueue.main.asyncAfter(deadline: .now() + remaining) { self.fade(to: home) }
        }
    }

    private func fade(to home: HomeViewController) {
        guard let window = view.window else { return }
        home.view.alpha = 0
        home.view.frame = window.bounds
        window.addSubview(home.view)
        UIView.animate(withDuration: Self.fadeDuration, delay: 0, options: .curveEaseInOut, animations: {
            self.view.alpha = 0
            home.view.alpha = 1
        }) { _ in
            window.rootViewController = home
        }
    }

    /// Puntini sparsi, disegnati in background.
    private func addTexture() {
        let texture = UIImageView(frame: view.bounds)
        texture.alpha = 0.06
        view.addSubview(texture)
        let size = view.bounds.size
        DispatchQueue.global(qos: .userInitiated).async { [weak texture] in
            let image = UIGraphicsImageRenderer(size: size).image { context in
                context.cgContext.setFillColor(UIColor.black.withAlphaComponent(0.3).cgColor)
                for _ in 0..<3000 {
                    let side = CGFloat.random(in: 0.5...1)
                    context.cgContext.fillEllipse(in: CGRect(x: .random(in: 0..<size.width), y: .random(in: 0..<size.height),
                                                             width: side, height: side))
                }
            }
            DispatchQueue.main.async { texture?.image = image }
        }
    }
}
