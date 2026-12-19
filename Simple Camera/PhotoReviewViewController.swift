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

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.delegate = self
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 4
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.layer.cornerRadius = 20
        scrollView.clipsToBounds = true
        scrollView.layer.borderWidth = 2
        scrollView.layer.borderColor = UIColor.white.withAlphaComponent(0.3).cgColor
        view.addSubview(scrollView)

        imageView.image = image
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.isAccessibilityElement = true
        imageView.accessibilityLabel = "Foto scattata".loc
        scrollView.addSubview(imageView)

        let discard = makeButton(icon: "xmark", label: "Scarta".loc, action: #selector(discardTapped))
        let save = makeButton(icon: "checkmark", label: "Salva".loc, action: #selector(saveTapped))
        view.addSubview(discard)
        view.addSubview(save)

        let aspect = image.size.width / max(image.size.height, 1)
        let guide = view.safeAreaLayoutGuide

        // L'immagine occupa il più possibile senza uscire dall'area sopra i pulsanti
        let wide = scrollView.widthAnchor.constraint(equalTo: guide.widthAnchor, multiplier: 0.94)
        wide.priority = .defaultHigh
        let maxHeight = scrollView.heightAnchor.constraint(lessThanOrEqualTo: guide.heightAnchor, constant: -150)
        NSLayoutConstraint.activate([
            scrollView.centerXAnchor.constraint(equalTo: guide.centerXAnchor),
            scrollView.topAnchor.constraint(greaterThanOrEqualTo: guide.topAnchor, constant: 8),
            scrollView.centerYAnchor.constraint(equalTo: guide.centerYAnchor, constant: -60),
            scrollView.widthAnchor.constraint(lessThanOrEqualTo: guide.widthAnchor, multiplier: 0.94),
            wide, maxHeight,
            scrollView.widthAnchor.constraint(equalTo: scrollView.heightAnchor, multiplier: aspect),

            imageView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            imageView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor),

            discard.centerXAnchor.constraint(equalTo: guide.centerXAnchor, constant: -90),
            save.centerXAnchor.constraint(equalTo: guide.centerXAnchor, constant: 90),
            discard.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -24),
            save.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -24)
        ])

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
    }

    private func makeButton(icon: String, label: String, action: Selector) -> UIButton {
        let size: CGFloat = 80
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        button.layer.cornerRadius = size / 2
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        button.setImage(UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)), for: .normal)
        button.tintColor = .white
        button.accessibilityLabel = label
        button.addTarget(self, action: action, for: .touchUpInside)
        button.widthAnchor.constraint(equalToConstant: size).isActive = true
        button.heightAnchor.constraint(equalToConstant: size).isActive = true
        return button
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
