import UIKit

/// Lo stile comune dei controlli sopra l'anteprima: vetro scuro, bordo chiaro, ombra leggera.
extension UIView {
    func applyCameraShadow() {
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.shadowRadius = 4
        layer.shadowOpacity = 0.25
    }

    /// Mette un materiale dietro al contenuto, ritagliato con lo stesso raggio.
    @discardableResult
    func insertCameraBlur(radius: CGFloat, style: UIBlurEffect.Style = .systemThinMaterial) -> UIVisualEffectView {
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: style))
        blur.clipsToBounds = true
        blur.layer.cornerRadius = radius
        blur.isUserInteractionEnabled = false
        blur.frame = bounds
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        insertSubview(blur, at: 0)
        return blur
    }
}

/// Pulsante tondo della fotocamera (chiudi, menu, filtri, grana, cambio lato).
final class CameraRoundButton: UIButton {
    enum Appearance { case normal, highlighted, open, dimmed }

    init(symbol: String, pointSize: CGFloat, diameter: CGFloat, accessibilityLabel: String) {
        super.init(frame: CGRect(x: 0, y: 0, width: diameter, height: diameter))
        translatesAutoresizingMaskIntoConstraints = false
        setSymbol(symbol, pointSize: pointSize)
        self.accessibilityLabel = accessibilityLabel
        layer.cornerRadius = diameter / 2
        layer.borderWidth = 1
        applyCameraShadow()
        insertCameraBlur(radius: diameter / 2)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: diameter),
            heightAnchor.constraint(equalToConstant: diameter)
        ])
        setAppearance(.normal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let imageView { bringSubviewToFront(imageView) }
    }

    func setSymbol(_ symbol: String, pointSize: CGFloat) {
        setImage(UIImage(systemName: symbol,
                         withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)), for: .normal)
    }

    func setAppearance(_ appearance: Appearance) {
        let border: UIColor
        switch appearance {
        case .normal:
            backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.3)
            tintColor = .white
            border = .white.withAlphaComponent(0.25)
        case .highlighted:
            backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.5)
            tintColor = MOYAColors.cameraAccent
            border = .white.withAlphaComponent(0.25)
        case .open:
            backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.45)
            tintColor = MOYAColors.cameraAccent
            border = MOYAColors.cameraAccent.withAlphaComponent(0.5)
        case .dimmed:
            backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.1)
            tintColor = .white.withAlphaComponent(0.3)
            border = .white.withAlphaComponent(0.1)
        }
        layer.borderColor = border.cgColor
    }
}

/// Sfumatura nera verso trasparente, non interattiva.
final class GradientScrimView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    init(fromTop: Bool) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        let colors = [UIColor.black.withAlphaComponent(0.5).cgColor, UIColor.black.withAlphaComponent(0).cgColor]
        (layer as? CAGradientLayer)?.colors = fromTop ? colors : colors.reversed()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }
}

/// Griglia dei terzi.
final class GridOverlayView: UIView {
    override class var layerClass: AnyClass { CAShapeLayer.self }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        (layer as? CAShapeLayer)?.fillColor = UIColor.white.withAlphaComponent(0.5).cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let path = CGMutablePath()
        for i in 1...2 {
            path.addRect(CGRect(x: bounds.width * CGFloat(i) / 3, y: 0, width: 1, height: bounds.height))
            path.addRect(CGRect(x: 0, y: bounds.height * CGFloat(i) / 3, width: bounds.width, height: 1))
        }
        (layer as? CAShapeLayer)?.path = path
    }
}

/// Riepilogo delle impostazioni attive, sopra l'anteprima.
final class CameraStatusChip: UIView {
    private let label = UILabel()

    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor.black.withAlphaComponent(0.45)
        layer.cornerRadius = 12
        isUserInteractionEnabled = false
        isHidden = true
        label.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: .systemFont(ofSize: 11, weight: .semibold))
        label.adjustsFontForContentSizeCategory = true
        label.textColor = MOYAColors.cameraAccent
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    func show(_ parts: [String]) {
        isHidden = parts.isEmpty
        label.text = parts.joined(separator: "  ·  ")
        label.accessibilityLabel = parts.joined(separator: ", ")
    }
}

/// Tempo di registrazione.
final class RecordingTimeView: UIView {
    private let label = UILabel()
    private var timer: Timer?

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 70, height: 32))
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.15)
        layer.cornerRadius = 16
        layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        layer.borderWidth = 1
        applyCameraShadow()
        insertCameraBlur(radius: 16)
        isHidden = true

        label.font = .monospacedDigitSystemFont(ofSize: 16, weight: .bold)
        label.textColor = .white
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 70),
            heightAnchor.constraint(equalToConstant: 32),
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    func start() {
        let start = Date()
        label.text = "00:00"
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            let seconds = Int(Date().timeIntervalSince(start).rounded())
            self?.label.text = String(format: "%02d:%02d", seconds / 60, seconds % 60)
        }
        isHidden = false
        alpha = 0
        transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.5) {
            self.alpha = 1
            self.transform = .identity
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        UIView.animate(withDuration: 0.3, animations: { self.alpha = 0 }, completion: { _ in
            self.isHidden = self.timer == nil
        })
    }
}
