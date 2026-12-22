import UIKit

/// Il menu delle impostazioni di scatto: quattro riquadri sopra l'otturatore. Un tocco fuori lo chiude.
final class CameraMenuView: UIView {
    enum Item: CaseIterable { case flash, grid, format, megapixel }

    struct Content {
        let symbol: String
        let value: String
        /// Diverso dal valore di base: solo allora prende l'accento.
        let isActive: Bool
        /// `false` se questa fotocamera ha una sola scelta.
        var isEnabled = true
    }

    var onSelect: ((Item) -> Void)?
    var onClose: (() -> Void)?
    private var tiles: [Item: CameraMenuTile] = [:]

    private let panel = UIView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isHidden = true
        let outside = UITapGestureRecognizer(target: self, action: #selector(tappedOutside))
        outside.delegate = self
        addGestureRecognizer(outside)

        panel.backgroundColor = UIColor.black.withAlphaComponent(0.28)
        panel.layer.cornerRadius = 28
        panel.layer.borderColor = UIColor.white.withAlphaComponent(0.10).cgColor
        panel.layer.borderWidth = 1
        panel.layer.shadowColor = UIColor.black.cgColor
        panel.layer.shadowOffset = CGSize(width: 0, height: 10)
        panel.layer.shadowRadius = 14
        panel.layer.shadowOpacity = 0.16
        panel.insertCameraBlur(radius: 28, style: .systemMaterialDark)
        addSubview(panel)

        let titles: [Item: String] = [.flash: "Flash".loc, .grid: "Griglia".loc, .format: "Formato".loc, .megapixel: "Qualità".loc]
        for item in Item.allCases {
            let tile = CameraMenuTile(title: titles[item] ?? "")
            tile.addAction(UIAction { [weak self] _ in self?.onSelect?(item) }, for: .touchUpInside)
            tiles[item] = tile
        }
        func row(_ items: [Item]) -> UIStackView {
            let row = UIStackView(arrangedSubviews: items.compactMap { tiles[$0] })
            row.spacing = 8
            row.distribution = .fillEqually
            return row
        }
        let stack = UIStackView(arrangedSubviews: [row([.flash, .grid]), row([.format, .megapixel])])
        stack.axis = .vertical
        stack.spacing = 8
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -10),
            stack.topAnchor.constraint(equalTo: panel.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -10)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    /// Dove stanno i riquadri dentro la vista, che copre tutto lo schermo.
    func setMenuFrame(_ frame: CGRect) { panel.frame = frame }

    func update(_ content: (Item) -> Content) {
        for (item, tile) in tiles { tile.show(content(item)) }
    }

    @objc private func tappedOutside() { onClose?() }
}

extension CameraMenuView: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        touch.view === self
    }
}

private final class CameraMenuTile: UIControl {
    private let title: String
    private let icon = UIImageView()
    private let valueLabel = UILabel()

    init(title: String) {
        self.title = title
        super.init(frame: .zero)
        layer.cornerRadius = 20
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = title

        icon.contentMode = .scaleAspectFit
        valueLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        valueLabel.adjustsFontSizeToFitWidth = true
        valueLabel.minimumScaleFactor = 0.82
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        titleLabel.textColor = UIColor.white.withAlphaComponent(0.66)

        let labels = UIStackView(arrangedSubviews: [valueLabel, titleLabel])
        labels.axis = .vertical
        labels.alignment = .leading
        labels.spacing = 1
        let content = UIStackView(arrangedSubviews: [icon, labels])
        content.alignment = .center
        content.spacing = 9
        content.isUserInteractionEnabled = false
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            content.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -10),
            content.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -1),
            icon.widthAnchor.constraint(equalToConstant: 26),
            icon.heightAnchor.constraint(equalToConstant: 26)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    func show(_ content: CameraMenuView.Content) {
        let accent = MOYAColors.cameraAccent
        icon.image = UIImage(systemName: content.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold))
        icon.tintColor = content.isActive ? accent : .white.withAlphaComponent(0.92)
        valueLabel.text = content.value
        valueLabel.textColor = content.isActive ? accent : .white
        backgroundColor = content.isActive ? accent.withAlphaComponent(0.18) : .white.withAlphaComponent(0.09)
        layer.borderColor = (content.isActive ? accent.withAlphaComponent(0.55) : .white.withAlphaComponent(0.10)).cgColor
        accessibilityValue = content.value
        isEnabled = content.isEnabled
        alpha = isEnabled ? 1 : 0.45
        accessibilityTraits = isEnabled ? .button : [.button, .notEnabled]
    }

    override var isHighlighted: Bool {
        didSet {
            UIView.animate(withDuration: 0.12) {
                self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity
                self.alpha = self.isHighlighted ? 0.92 : (self.isEnabled ? 1 : 0.45)
            }
        }
    }
}
