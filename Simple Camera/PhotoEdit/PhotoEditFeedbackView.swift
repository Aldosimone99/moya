import UIKit

/// Messaggi sopra la foto dell'editor: didascalia, attesa del salvataggio, conferma.
/// Lascia passare i tocchi, tranne mentre salva.
final class PhotoEditFeedbackView: UIView {
    private let caption = PaddedLabel()
    private let progress = UIView()

    /// - Parameter captionTop: distanza della didascalia dal bordo alto della safe area
    init(captionTop: CGFloat) {
        super.init(frame: .zero)

        caption.font = .systemFont(ofSize: 14, weight: .semibold)
        caption.textColor = .white
        caption.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        caption.layer.cornerRadius = 15
        caption.layer.masksToBounds = true
        caption.textAlignment = .center
        caption.adjustsFontSizeToFitWidth = true
        caption.minimumScaleFactor = 0.8
        caption.alpha = 0
        caption.translatesAutoresizingMaskIntoConstraints = false
        addSubview(caption)

        progress.backgroundColor = UIColor.black.withAlphaComponent(0.25)
        progress.alpha = 0
        progress.translatesAutoresizingMaskIntoConstraints = false
        addSubview(progress)
        let spinner = UIActivityIndicatorView(style: .large)
        spinner.color = .white
        spinner.startAnimating()
        spinner.translatesAutoresizingMaskIntoConstraints = false
        progress.addSubview(spinner)

        NSLayoutConstraint.activate([
            caption.centerXAnchor.constraint(equalTo: centerXAnchor),
            caption.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: captionTop),
            caption.heightAnchor.constraint(equalToConstant: 30),
            caption.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -40),
            progress.topAnchor.constraint(equalTo: topAnchor),
            progress.bottomAnchor.constraint(equalTo: bottomAnchor),
            progress.leadingAnchor.constraint(equalTo: leadingAnchor),
            progress.trailingAnchor.constraint(equalTo: trailingAnchor),
            spinner.centerXAnchor.constraint(equalTo: progress.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: progress.centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    /// Mentre si salva l'editor non si tocca
    var isBusy = false {
        didSet { UIView.animate(withDuration: 0.15) { self.progress.alpha = self.isBusy ? 1 : 0 } }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { isBusy }

    // MARK: - Didascalia

    /// - Parameter duration: `nil` resta finché non si chiama `hideCaption()`
    func showCaption(_ text: String, for duration: TimeInterval? = 2.2) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hideCaption), object: nil)
        caption.text = text
        UIAccessibility.post(notification: .announcement, argument: text)
        UIView.animate(withDuration: 0.2, delay: 0, options: .beginFromCurrentState) { self.caption.alpha = 1 }
        if let duration { perform(#selector(hideCaption), with: nil, afterDelay: duration) }
    }

    @objc func hideCaption() {
        UIView.animate(withDuration: 0.3, delay: 0, options: .beginFromCurrentState) { self.caption.alpha = 0 }
    }

    // MARK: - Conferma

    /// Cerchio con il segno di spunta; `completion` quando è sparito.
    func showSuccess(completion: @escaping () -> Void) {
        let badge = UIImageView(image: UIImage(systemName: "checkmark",
                                               withConfiguration: UIImage.SymbolConfiguration(pointSize: 38, weight: .bold)))
        badge.contentMode = .center
        badge.tintColor = MOYAColors.uiElements
        badge.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.92)
        badge.layer.cornerRadius = 55
        badge.bounds = CGRect(x: 0, y: 0, width: 110, height: 110)
        badge.center = CGPoint(x: bounds.midX, y: bounds.midY)
        badge.alpha = 0
        badge.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)
        addSubview(badge)

        UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 0.78, initialSpringVelocity: 0.45) {
            badge.alpha = 1
            badge.transform = .identity
        } completion: { _ in
            UIView.animate(withDuration: 0.22, delay: 0.5) {
                badge.alpha = 0
            } completion: { _ in
                badge.removeFromSuperview()
                completion()
            }
        }
    }
}

/// Etichetta con margini interni
private final class PaddedLabel: UILabel {
    private let insets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + insets.left + insets.right, height: size.height)
    }
}
