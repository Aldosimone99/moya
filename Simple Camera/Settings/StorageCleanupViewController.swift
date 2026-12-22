import UIKit

/// Il popup di "Ottimizza Spazio": spiega le due pulizie e ne avvia una.
final class StorageCleanupViewController: UIViewController {
    /// Chiamata a popup già chiuso.
    var onStart: ((StorageCleaner.Mode) -> Void)?

    init() {
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.accessibilityViewIsModal = true

        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterialDark))
        blur.frame = view.bounds
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(blur)

        let container = UIView()
        container.backgroundColor = ThemeManager.shared.isDarkMode ? MOYAColors.texture : .white
        container.layer.cornerRadius = 24
        container.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(container)

        let titleLabel = makeLabel("Ottimizzazione Spazio".loc, font: .systemFont(ofSize: 24, weight: .bold))
        titleLabel.textAlignment = .center
        titleLabel.accessibilityTraits = .header

        let separator = UIView()
        separator.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.2)
        separator.heightAnchor.constraint(equalToConstant: 1).isActive = true

        let cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla".loc, for: .normal)
        cancelButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        cancelButton.setTitleColor(MOYAColors.uiElements.withAlphaComponent(0.7), for: .normal)
        cancelButton.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [
            titleLabel,
            makeOption(.standard, title: "Pulizia Standard".loc,
                       description: "• Elimina i file temporanei\n• Svuota le miniature (si ricreano da sole)\n• Rimuove i file orfani\n• Sicura e veloce".loc,
                       buttonTitle: "Avvia Pulizia Standard".loc, color: MOYAColors.buttons),
            separator,
            makeOption(.aggressive, title: "Pulizia Aggressiva".loc,
                       description: "• Tutto quello della pulizia standard\n• Ricomprimi foto con qualità ridotta (60%)\n• Pulizia cache sistema profonda\n• Massimo risparmio spazio".loc,
                       buttonTitle: "Avvia Pulizia Aggressiva".loc, color: .systemOrange),
            cancelButton
        ])
        stack.axis = .vertical
        stack.spacing = 16
        stack.setCustomSpacing(24, after: titleLabel)

        // Con testi grandi o schermi piccoli il contenuto scorre
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(scrollView)
        scrollView.addSubview(stack)

        let fullWidth = container.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -40)
        fullWidth.priority = .defaultHigh
        let fitHeight = scrollView.heightAnchor.constraint(equalTo: scrollView.contentLayoutGuide.heightAnchor)
        fitHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            container.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            container.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            container.widthAnchor.constraint(lessThanOrEqualToConstant: 380),
            fullWidth,
            container.topAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),

            scrollView.topAnchor.constraint(equalTo: container.topAnchor, constant: 24),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -20),
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            fitHeight,

            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
    }

    private func makeOption(_ mode: StorageCleaner.Mode, title: String, description: String,
                            buttonTitle: String, color: UIColor) -> UIView {
        let descriptionLabel = makeLabel(description, font: .systemFont(ofSize: 14, weight: .medium))
        descriptionLabel.textColor = MOYAColors.uiElements.withAlphaComponent(0.8)

        let button = UIButton(type: .system)
        button.setTitle(buttonTitle, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = color
        button.layer.cornerRadius = 12
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.addAction(UIAction { [weak self] _ in
            self?.dismiss(animated: true) { self?.onStart?(mode) }
        }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [
            makeLabel(title, font: .systemFont(ofSize: 18, weight: .semibold)), descriptionLabel, button
        ])
        stack.axis = .vertical
        stack.spacing = 12
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
        stack.backgroundColor = MOYAColors.texture.withAlphaComponent(0.3)
        stack.layer.cornerRadius = 16
        stack.layer.borderWidth = 1
        stack.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.1).cgColor
        return stack
    }

    private func makeLabel(_ text: String, font: UIFont) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = font
        label.textColor = MOYAColors.uiElements
        label.numberOfLines = 0
        return label
    }
}
