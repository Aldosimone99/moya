import UIKit

/// La riga in alto della Home: titolo, "Seleziona", tema e impostazioni.
final class HomeHeaderView: UIView {
    var onSelect: (() -> Void)?
    var onSettings: (() -> Void)?

    private let titleLabel = UILabel()
    private let selectButton = UIButton(type: .system)
    private let themeButton = UIButton(type: .system)
    private let settingsButton = UIButton(type: .system)

    var isSelectHidden: Bool {
        get { selectButton.isHidden }
        set { selectButton.isHidden = newValue }
    }

    init() {
        super.init(frame: .zero)
        titleLabel.text = "Home".loc
        titleLabel.font = .moyaTitle(size: 36)
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.6
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        selectButton.setTitle("Seleziona".loc, for: .normal)
        selectButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        selectButton.addAction(UIAction { [weak self] _ in self?.onSelect?() }, for: .touchUpInside)

        themeButton.addAction(UIAction { [weak self] _ in self?.toggleTheme() }, for: .touchUpInside)

        settingsButton.accessibilityLabel = "Impostazioni".loc
        settingsButton.setImage(UIImage(systemName: "gearshape.fill"), for: .normal)
        settingsButton.addAction(UIAction { [weak self] _ in self?.onSettings?() }, for: .touchUpInside)

        for view in [titleLabel, selectButton, themeButton, settingsButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: topAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor),
            settingsButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            settingsButton.widthAnchor.constraint(equalToConstant: 32),
            settingsButton.heightAnchor.constraint(equalToConstant: 32),
            themeButton.trailingAnchor.constraint(equalTo: settingsButton.leadingAnchor, constant: -12),
            themeButton.widthAnchor.constraint(equalToConstant: 32),
            themeButton.heightAnchor.constraint(equalToConstant: 32),
            selectButton.trailingAnchor.constraint(equalTo: themeButton.leadingAnchor, constant: -14),
            selectButton.heightAnchor.constraint(equalToConstant: 44),
            // "Startseite" e "Auswählen" insieme non entrano sugli iPhone stretti: si riduce il titolo
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: selectButton.leadingAnchor, constant: -10)
        ])
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    func updateColors() {
        titleLabel.textColor = MOYAColors.titleText
        for button in [selectButton, themeButton, settingsButton] { button.tintColor = MOYAColors.uiElements }
        let isDark = ThemeManager.shared.isDarkMode
        themeButton.setImage(UIImage(systemName: isDark ? "sun.max.fill" : "moon.fill"), for: .normal)
        themeButton.accessibilityLabel = isDark ? "Tema chiaro".loc : "Tema scuro".loc
    }

    private func toggleTheme() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        UIView.animate(withDuration: 0.15, animations: {
            self.themeButton.transform = CGAffineTransform(scaleX: 0.85, y: 0.85)
        }) { _ in
            UIView.animate(withDuration: 0.15) { self.themeButton.transform = .identity }
        }
        ThemeManager.shared.isDarkMode.toggle()
    }
}
