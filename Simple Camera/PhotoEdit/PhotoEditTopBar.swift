import UIKit

/// Controlli in alto dell'editor foto: Indietro, pillola Vintage/Strumenti, Conferma e, sotto,
/// annulla/ripeti e prima e dopo/condividi.
final class PhotoEditTopBar: UIView {
    let backButton = PhotoEditTopBar.makeRoundButton("chevron.left", size: 46, label: "Indietro".loc)
    let saveButton = PhotoEditTopBar.makeRoundButton("checkmark", size: 46, label: "Salva".loc)
    let vintageButton = PhotoEditTopBar.makePillButton("wand.and.stars", title: "Vintage".loc)
    let toolsButton = PhotoEditTopBar.makePillButton("slider.horizontal.3", title: "Strumenti".loc)
    let undoButton = PhotoEditTopBar.makeRoundButton("arrow.uturn.backward", size: 38, label: "Annulla modifica".loc)
    let redoButton = PhotoEditTopBar.makeRoundButton("arrow.uturn.forward", size: 38, label: "Ripeti modifica".loc)
    let compareButton = PhotoEditTopBar.makeRoundButton("square.split.2x1", size: 38, label: "Prima e dopo".loc)
    let shareButton = PhotoEditTopBar.makeRoundButton("square.and.arrow.up", size: 38, label: "Condividi".loc)

    override init(frame: CGRect) {
        super.init(frame: frame)
        let pill = makePill()
        for view in [backButton, pill, saveButton, undoButton, redoButton, compareButton, shareButton] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            backButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            backButton.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            pill.centerXAnchor.constraint(equalTo: centerXAnchor),
            pill.topAnchor.constraint(equalTo: backButton.topAnchor),
            pill.heightAnchor.constraint(equalToConstant: 46),
            saveButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            saveButton.topAnchor.constraint(equalTo: backButton.topAnchor),

            undoButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            undoButton.topAnchor.constraint(equalTo: backButton.bottomAnchor, constant: 12),
            undoButton.bottomAnchor.constraint(equalTo: bottomAnchor),
            redoButton.leadingAnchor.constraint(equalTo: undoButton.trailingAnchor, constant: 8),
            redoButton.topAnchor.constraint(equalTo: undoButton.topAnchor),
            shareButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            shareButton.topAnchor.constraint(equalTo: undoButton.topAnchor),
            compareButton.trailingAnchor.constraint(equalTo: shareButton.leadingAnchor, constant: -8),
            compareButton.topAnchor.constraint(equalTo: undoButton.topAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    /// Lo spazio tra i pulsanti lascia passare i tocchi alla foto
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        subviews.contains { $0.frame.contains(point) }
    }

    func setActive(vintage: Bool, tools: Bool) {
        for (button, isActive) in [(vintageButton, vintage), (toolsButton, tools)] {
            button.configuration?.background.backgroundColor = isActive ? PhotoEditPalette.activeSegment : .clear
            button.configuration?.background.strokeColor = isActive ? PhotoEditPalette.activeSegmentBorder : .clear
            button.accessibilityTraits = isActive ? [.button, .selected] : .button
            button.alpha = isActive ? 1 : 0.88
        }
    }

    func setHistory(canUndo: Bool, canRedo: Bool) {
        for (button, isEnabled) in [(undoButton, canUndo), (redoButton, canRedo)] {
            button.isEnabled = isEnabled
            button.alpha = isEnabled ? 1 : 0.4
        }
    }

    // MARK: - Costruzione

    private func makePill() -> UIView {
        let pill = UIView()
        pill.backgroundColor = PhotoEditPalette.button
        Self.style(pill, radius: 23, borderAlpha: 0.18)

        let separator = UIView()
        separator.backgroundColor = UIColor.white.withAlphaComponent(0.10)
        separator.widthAnchor.constraint(equalToConstant: 1).isActive = true
        separator.heightAnchor.constraint(equalToConstant: 18).isActive = true

        let stack = UIStackView(arrangedSubviews: [vintageButton, separator, toolsButton])
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: pill.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: pill.trailingAnchor),
            stack.topAnchor.constraint(equalTo: pill.topAnchor),
            stack.bottomAnchor.constraint(equalTo: pill.bottomAnchor),
            vintageButton.heightAnchor.constraint(equalTo: pill.heightAnchor),
            toolsButton.heightAnchor.constraint(equalTo: pill.heightAnchor)
        ])
        return pill
    }

    private static func makePillButton(_ symbol: String, title: String) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold))
        configuration.imagePadding = 8
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14)
        configuration.baseForegroundColor = .white
        configuration.attributedTitle = AttributedString(title, attributes: AttributeContainer([
            .font: UIFont.systemFont(ofSize: 13, weight: .semibold)
        ]))
        configuration.cornerStyle = .fixed
        configuration.background.cornerRadius = 19
        configuration.background.backgroundInsets = NSDirectionalEdgeInsets(top: 3, leading: 3, bottom: 3, trailing: 3)
        configuration.background.strokeWidth = 1
        let button = UIButton(configuration: configuration)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return button
    }

    private static func makeRoundButton(_ symbol: String, size: CGFloat, label: String) -> UIButton {
        let isPrimary = size > 40
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(
            pointSize: isPrimary ? 16 : 14, weight: isPrimary ? .bold : .semibold)), for: .normal)
        button.tintColor = .white
        button.backgroundColor = isPrimary ? PhotoEditPalette.button : PhotoEditPalette.secondaryButton
        button.accessibilityLabel = label
        style(button, radius: size / 2, borderAlpha: isPrimary ? 0.18 : 0.14)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: size),
            button.heightAnchor.constraint(equalToConstant: size)
        ])
        return button
    }

    private static func style(_ view: UIView, radius: CGFloat, borderAlpha: CGFloat) {
        view.layer.cornerRadius = radius
        view.layer.borderWidth = 1
        view.layer.borderColor = UIColor.white.withAlphaComponent(borderAlpha).cgColor
    }
}
