import AVFoundation
import UIKit

/// Schermata dopo uno scatto o una registrazione: il contenuto a tutto schermo, "Scarta" e "Salva".
/// Tutta in Auto Layout con safe area.
class CaptureReviewViewController: UIViewController {
    var onDiscard: (() -> Void)?

    private let content: UIView
    private let aspect: CGFloat
    private let info: String

    /// - Parameters:
    ///   - aspect: larghezza / altezza del contenuto.
    ///   - info: testo dell'etichetta in alto.
    init(content: UIView, aspect: CGFloat, info: String) {
        self.content = content
        self.aspect = aspect
        self.info = info
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .fullScreen
        overrideUserInterfaceStyle = .dark
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non supportato") }

    /// "Salva": lo definiscono le sottoclassi.
    func save(from button: UIButton) {}

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var prefersStatusBarHidden: Bool { false }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let guide = view.safeAreaLayoutGuide

        let infoLabel = PaddedLabel()
        infoLabel.translatesAutoresizingMaskIntoConstraints = false
        infoLabel.text = info
        infoLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        infoLabel.textColor = UIColor.white.withAlphaComponent(0.8)
        infoLabel.backgroundColor = UIColor.white.withAlphaComponent(0.12)
        infoLabel.layer.cornerRadius = 14
        infoLabel.clipsToBounds = true
        infoLabel.isAccessibilityElement = false
        view.addSubview(infoLabel)

        // Zona del contenuto: tutto lo spazio tra etichetta e pulsanti
        let stage = UIView()
        stage.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stage)
        stage.setContentHuggingPriority(.defaultLow, for: .vertical)

        content.translatesAutoresizingMaskIntoConstraints = false
        content.layer.cornerRadius = 24
        content.layer.cornerCurve = .continuous
        content.clipsToBounds = true
        stage.addSubview(content)

        let discard = makeButton(title: "Scarta".loc, icon: "xmark", prominent: false, action: #selector(discardTapped))
        let save = makeButton(title: "Salva".loc, icon: "checkmark", prominent: true, action: #selector(saveTapped(_:)))
        let buttons = UIStackView(arrangedSubviews: [discard, save])
        buttons.translatesAutoresizingMaskIntoConstraints = false
        buttons.axis = .horizontal
        buttons.spacing = 72
        buttons.alignment = .top
        buttons.distribution = .equalCentering
        view.addSubview(buttons)
        buttons.setContentHuggingPriority(.required, for: .vertical)
        buttons.setContentCompressionResistancePriority(.required, for: .vertical)

        // Il contenuto riempie la zona: i vincoli "fit" (≤) vincono su quelli "fill" (priorità bassa)
        let fillWidth = content.widthAnchor.constraint(equalTo: stage.widthAnchor)
        fillWidth.priority = .defaultHigh
        let fillHeight = content.heightAnchor.constraint(equalTo: stage.heightAnchor)
        fillHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            infoLabel.topAnchor.constraint(equalTo: guide.topAnchor, constant: 10),
            infoLabel.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            infoLabel.heightAnchor.constraint(equalToConstant: 28),

            stage.topAnchor.constraint(equalTo: infoLabel.bottomAnchor, constant: 12),
            stage.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 12),
            stage.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -12),
            stage.bottomAnchor.constraint(equalTo: buttons.topAnchor, constant: -16),

            content.centerXAnchor.constraint(equalTo: stage.centerXAnchor),
            content.centerYAnchor.constraint(equalTo: stage.centerYAnchor),
            content.widthAnchor.constraint(lessThanOrEqualTo: stage.widthAnchor),
            content.heightAnchor.constraint(lessThanOrEqualTo: stage.heightAnchor),
            fillWidth, fillHeight,
            content.widthAnchor.constraint(equalTo: content.heightAnchor, multiplier: aspect),

            buttons.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            // Altezza esplicita: senza, lo stack si allunga e i pulsanti restano sotto la foto
            buttons.heightAnchor.constraint(equalToConstant: 108),
            buttons.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -12)
        ])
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

    @objc private func saveTapped(_ button: UIButton) { save(from: button) }
}

/// La foto appena scattata, con zoom a pizzico e doppio tocco.
final class PhotoReviewViewController: CaptureReviewViewController, UIScrollViewDelegate {
    var onSave: (() -> Void)?
    private let scrollView = UIScrollView()
    private let imageView = UIImageView()

    init(image: UIImage) {
        // Le dimensioni reali dello scatto
        let width = Int(image.size.width * image.scale), height = Int(image.size.height * image.scale)
        super.init(content: scrollView, aspect: image.size.width / max(image.size.height, 1),
                   info: String(format: "%d × %d  ·  %.0f MP", width, height, (Double(width * height) / 1_000_000).rounded()))
        imageView.image = image
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non supportato") }

    override func viewDidLoad() {
        super.viewDidLoad()
        scrollView.delegate = self
        scrollView.maximumZoomScale = 4
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false

        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.isAccessibilityElement = true
        imageView.accessibilityLabel = "Foto scattata".loc
        scrollView.addSubview(imageView)
        let area = scrollView.contentLayoutGuide
        NSLayoutConstraint.activate([
            imageView.leadingAnchor.constraint(equalTo: area.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: area.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: area.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: area.bottomAnchor),
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
        ])

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
    }

    override func save(from button: UIButton) {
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

/// Il video appena registrato: un tocco lo riproduce, poi si sceglie dove salvarlo.
final class VideoReviewViewController: CaptureReviewViewController {
    var onSave: ((CapturedVideo.Destination) -> Void)?
    private let playerView: VideoEditPlayerView
    private let playIcon = UIImageView(image: UIImage(systemName: "play.circle.fill"))

    init(video: CapturedVideo) {
        playerView = VideoEditPlayerView(asset: AVAsset(url: video.url))
        let seconds = Int(video.duration.rounded())
        super.init(content: playerView, aspect: video.size.width / max(video.size.height, 1),
                   info: String(format: "%.0f × %.0f  ·  %d:%02d", video.size.width, video.size.height, seconds / 60, seconds % 60))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non supportato") }

    override func viewDidLoad() {
        super.viewDidLoad()
        playIcon.tintColor = .white
        playIcon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 60, weight: .medium)
        playIcon.applyCameraShadow()
        playIcon.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(playIcon)
        NSLayoutConstraint.activate([
            playIcon.centerXAnchor.constraint(equalTo: playerView.centerXAnchor),
            playIcon.centerYAnchor.constraint(equalTo: playerView.centerYAnchor)
        ])
        playerView.isAccessibilityElement = true
        playerView.accessibilityLabel = "Video".loc
        playerView.accessibilityTraits = [.button, .startsMediaSession]
        playerView.onPlaybackChange = { [weak self] isPlaying in
            UIView.animate(withDuration: 0.25) { self?.playIcon.alpha = isPlaying ? 0 : 1 }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        playerView.pause()
    }

    override func save(from button: UIButton) {
        playerView.pause()
        let sheet = UIAlertController(title: "Salva Video".loc, message: "Dove vuoi salvare il video?".loc, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Salva in Galleria".loc, style: .default) { [weak self] _ in self?.onSave?(.photoLibrary) })
        sheet.addAction(UIAlertAction(title: "Salva in App".loc, style: .default) { [weak self] _ in self?.onSave?(.app) })
        sheet.addAction(UIAlertAction(title: "Annulla".loc, style: .cancel))
        sheet.popoverPresentationController?.sourceView = button
        sheet.popoverPresentationController?.sourceRect = button.bounds
        present(sheet, animated: true)
    }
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
