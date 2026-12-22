import UIKit

enum CameraMode { case photo, video }

/// La pillola Foto / Video in alto.
final class CameraModeToggle: UIView {
    var onSelect: ((CameraMode) -> Void)?
    private lazy var photoButton = makeButton(title: "Foto".loc, symbol: "camera.fill", mode: .photo)
    private lazy var videoButton = makeButton(title: "Video".loc, symbol: "video.fill", mode: .video)
    private let selection = UIView()
    private var selectionConstraints: [NSLayoutConstraint] = []

    init() {
        super.init(frame: CGRect(x: 0, y: 0, width: 192, height: CameraLayout.modePillHeight))
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.12)
        layer.cornerRadius = 26
        layer.borderWidth = 1
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = CGSize(width: 0, height: 8)
        layer.shadowRadius = 18
        layer.shadowOpacity = 0.26
        insertCameraBlur(radius: 26)

        selection.translatesAutoresizingMaskIntoConstraints = false
        selection.isUserInteractionEnabled = false
        selection.layer.cornerRadius = 19
        selection.layer.borderWidth = 1
        selection.layer.shadowColor = UIColor.black.cgColor
        selection.layer.shadowOffset = CGSize(width: 0, height: 5)
        selection.layer.shadowRadius = 10
        selection.layer.shadowOpacity = 0.16
        addSubview(selection)

        let divider = UIView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.backgroundColor = UIColor.white.withAlphaComponent(0.10)
        [divider, photoButton, videoButton].forEach(addSubview)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 192),
            heightAnchor.constraint(equalToConstant: CameraLayout.modePillHeight),
            photoButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            photoButton.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            photoButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            photoButton.widthAnchor.constraint(equalToConstant: 82),
            videoButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            videoButton.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            videoButton.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
            videoButton.widthAnchor.constraint(equalToConstant: 88),
            divider.centerXAnchor.constraint(equalTo: centerXAnchor),
            divider.centerYAnchor.constraint(equalTo: centerYAnchor),
            divider.widthAnchor.constraint(equalToConstant: 1),
            divider.heightAnchor.constraint(equalToConstant: 18),
            selection.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            selection.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])
        setMode(.photo, animated: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    func setMode(_ mode: CameraMode, animated: Bool = true) {
        let isVideo = mode == .video
        let active = isVideo ? videoButton : photoButton
        NSLayoutConstraint.deactivate(selectionConstraints)
        selectionConstraints = [
            selection.leadingAnchor.constraint(equalTo: active.leadingAnchor, constant: -2),
            selection.trailingAnchor.constraint(equalTo: active.trailingAnchor, constant: 2)
        ]
        NSLayoutConstraint.activate(selectionConstraints)

        for (button, isActive) in [(photoButton, !isVideo), (videoButton, isVideo)] {
            button.alpha = isActive ? 1 : 0.56
            button.accessibilityTraits = isActive ? [.button, .selected] : .button
        }
        let update = {
            // Marrone caldo per la foto, rosso per il video
            self.selection.backgroundColor = isVideo ? UIColor(red: 0.69, green: 0.22, blue: 0.19, alpha: 0.95)
                                                     : UIColor(red: 0.55, green: 0.44, blue: 0.33, alpha: 0.95)
            self.selection.layer.borderColor = (isVideo ? UIColor(red: 1.0, green: 0.57, blue: 0.53, alpha: 0.45)
                                                        : UIColor(red: 0.96, green: 0.83, blue: 0.64, alpha: 0.40)).cgColor
            self.layer.borderColor = (isVideo ? UIColor(red: 1.0, green: 0.52, blue: 0.48, alpha: 0.24)
                                              : UIColor.white.withAlphaComponent(0.14)).cgColor
            self.layoutIfNeeded()
        }
        guard animated else { return update() }
        UIView.animate(withDuration: 0.28, delay: 0, usingSpringWithDamping: 0.82, initialSpringVelocity: 0.6,
                       options: .allowUserInteraction, animations: update)
    }

    private func makeButton(title: String, symbol: String, mode: CameraMode) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold))
        configuration.imagePadding = 6
        configuration.contentInsets = .zero
        // Dynamic Type con tetto: la pillola ha larghezza fissa
        let font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13, weight: .semibold), maximumPointSize: 17)
        configuration.attributedTitle = AttributedString(title, attributes: AttributeContainer([.font: font]))
        configuration.titleLineBreakMode = .byTruncatingTail
        configuration.baseForegroundColor = .white
        let button = UIButton(configuration: configuration, primaryAction: UIAction { [weak self] _ in self?.onSelect?(mode) })
        button.translatesAutoresizingMaskIntoConstraints = false
        button.accessibilityLabel = title
        return button
    }
}
