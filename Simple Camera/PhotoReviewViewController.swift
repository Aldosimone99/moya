import UIKit

/// Anteprima a tutto schermo della foto appena scattata: zoom a pizzico e doppio tap,
/// "Scarta" e "Salva". Tutta in Auto Layout con safe area.
final class PhotoReviewViewController: UIViewController, UIScrollViewDelegate {

    var onSave: (() -> Void)?
    var onDiscard: (() -> Void)?

    private let image: UIImage
    private let scrollView = UIScrollView()
    private let imageView = UIImageView()

    init(image: UIImage) {
        self.image = image
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non supportato") }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var prefersStatusBarHidden: Bool { false }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let guide = view.safeAreaLayoutGuide

        // Etichetta con le dimensioni reali dello scatto
        let pixelWidth = Int(image.size.width * image.scale)
        let pixelHeight = Int(image.size.height * image.scale)
        let megapixels = Double(pixelWidth * pixelHeight) / 1_000_000
        let infoLabel = PaddedLabel()
        infoLabel.translatesAutoresizingMaskIntoConstraints = false
        infoLabel.text = String(format: "%d × %d  ·  %.0f MP", pixelWidth, pixelHeight, megapixels.rounded())
        infoLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        infoLabel.textColor = UIColor.white.withAlphaComponent(0.8)
        infoLabel.backgroundColor = UIColor.white.withAlphaComponent(0.12)
        infoLabel.layer.cornerRadius = 14
        infoLabel.clipsToBounds = true
        infoLabel.isAccessibilityElement = false
        view.addSubview(infoLabel)

        // Zona dell'immagine: tutto lo spazio tra etichetta e pulsanti
        let stage = UIView()
        stage.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stage)
        stage.setContentHuggingPriority(.defaultLow, for: .vertical)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.delegate = self
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 4
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.layer.cornerRadius = 24
        scrollView.layer.cornerCurve = .continuous
        scrollView.clipsToBounds = true
        stage.addSubview(scrollView)

        imageView.image = image
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.isAccessibilityElement = true
        imageView.accessibilityLabel = "Foto scattata".loc
        scrollView.addSubview(imageView)

        let discard = makeButton(title: "Scarta".loc, icon: "xmark", prominent: false, action: #selector(discardTapped))
        let save = makeButton(title: "Salva".loc, icon: "checkmark", prominent: true, action: #selector(saveTapped))
        let buttons = UIStackView(arrangedSubviews: [discard, save])
        buttons.translatesAutoresizingMaskIntoConstraints = false
        buttons.axis = .horizontal
        buttons.spacing = 72
        buttons.alignment = .top
        buttons.distribution = .equalCentering
        view.addSubview(buttons)
        buttons.setContentHuggingPriority(.required, for: .vertical)
        buttons.setContentCompressionResistancePriority(.required, for: .vertical)

        let aspect = image.size.width / max(image.size.height, 1)
        // L'immagine riempie la zona: i vincoli "fit" (≤) vincono su quelli "fill" (priorità bassa)
        let fillWidth = scrollView.widthAnchor.constraint(equalTo: stage.widthAnchor)
        fillWidth.priority = .defaultHigh
        let fillHeight = scrollView.heightAnchor.constraint(equalTo: stage.heightAnchor)
        fillHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            infoLabel.topAnchor.constraint(equalTo: guide.topAnchor, constant: 10),
            infoLabel.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            infoLabel.heightAnchor.constraint(equalToConstant: 28),

            stage.topAnchor.constraint(equalTo: infoLabel.bottomAnchor, constant: 12),
            stage.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),
            stage.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -12),
            stage.bottomAnchor.constraint(equalTo: buttons.topAnchor, constant: -16),

            scrollView.centerXAnchor.constraint(equalTo: stage.centerXAnchor),
            scrollView.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
            scrollView.widthAnchor.constraint(lessThanOrEqualTo: stage.widthAnchor),
            scrollView.heightAnchor.constraint(lessThanOrEqualTo: stage.heightAnchor),
            fillWidth, fillHeight,
            scrollView.widthAnchor.constraint(equalTo: scrollView.heightAnchor, multiplier: aspect),

            imageView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),

            buttons.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            // Altezza esplicita: senza, lo stack si allunga e i pulsanti restano sotto la foto
            buttons.heightAnchor.constraint(equalToConstant: 108),
            buttons.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -12)
        ])

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
    }

    /// Pulsante tondo (72 pt) con la didascalia sotto; "Salva" è pieno, in accento.
    private func makeButton(title: String, icon: String, prominent: Bool, action: Selector) -> UIView {
        let size: CGFloat = 72
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = prominent ? MOYAColors.cameraAccent : UIColor.white.withAlphaComponent(0.14)
        button.layer.cornerRadius = size / 2
        button.layer.borderWidth = prominent ? 0 : 1
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.22).cgColor
        button.setImage(UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 26, weight: .semibold)), for: .normal)
        button.tintColor = prominent ? .black : .white
        button.accessibilityLabel = title
        button.addTarget(self, action: action, for: .touchUpInside)
        button.widthAnchor.constraint(equalToConstant: size).isActive = true
        button.heightAnchor.constraint(equalToConstant: size).isActive = true

        let caption = UILabel()
        caption.text = title
        caption.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13, weight: .medium), maximumPointSize: 18)
        caption.textColor = prominent ? MOYAColors.cameraAccent : UIColor.white.withAlphaComponent(0.8)
        caption.adjustsFontForContentSizeCategory = true
        caption.isAccessibilityElement = false

        let column = UIStackView(arrangedSubviews: [button, caption])
        column.axis = .vertical
        column.alignment = .center
        column.spacing = 8
        return column
    }

    @objc private func discardTapped() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onDiscard?()
    }

    @objc private func saveTapped() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onSave?()
    }

    @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > 1 {
            scrollView.setZoomScale(1, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            let size = CGSize(width: scrollView.bounds.width / 2.5, height: scrollView.bounds.height / 2.5)
            scrollView.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                       width: size.width, height: size.height), animated: true)
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
}


/// Etichetta con margini interni, per le "chip" informative.
private final class PaddedLabel: UILabel {
    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)))
    }
    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + 24, height: size.height)
    }
}
