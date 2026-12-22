import UIKit

/// La pillola dello zoom: un pulsante per gruppo di livelli, quello attivo più grande.
final class ZoomPillView: UIView {
    var onSelect: ((CGFloat) -> Void)?
    private(set) var buttons: [ZoomButton] = []

    private let height: CGFloat
    private let padding: CGFloat
    private let spacing: CGFloat
    private let restingSize: CGFloat
    private var levels = ZoomLevels(groups: [])
    private var zoom: CGFloat = 1

    init(layout: CameraLayout) {
        height = layout.zoomPillHeight
        padding = layout.scaled(6, large: 10)
        spacing = layout.scaled(10, large: 15)
        restingSize = layout.scaled(height * 0.82, large: height)
        super.init(frame: CGRect(x: 0, y: layout.zoomPillY - padding, width: 0, height: height + padding * 2))
        let radius = bounds.height / 2
        backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.15)
        layer.cornerRadius = radius
        layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        layer.borderWidth = 1
        applyCameraShadow()
        insertCameraBlur(radius: radius, style: .systemUltraThinMaterialDark)
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    /// Con un solo livello la pillola non serve.
    var isUseful: Bool { levels.all.count > 1 }

    func show(_ newLevels: ZoomLevels, zoom: CGFloat, centerX: CGFloat) {
        if newLevels != levels || buttons.isEmpty {
            levels = newLevels
            buttons.forEach { $0.removeFromSuperview() }
            buttons = levels.groups.indices.map { index in
                let button = ZoomButton()
                button.addAction(UIAction { [weak self] _ in self?.tapped(index) }, for: .touchUpInside)
                addSubview(button)
                return button
            }
        }
        let count = CGFloat(buttons.count)
        bounds.size.width = count * height + (count - 1) * spacing + padding * 2
        center.x = centerX
        setZoom(zoom, animated: false)
    }

    func setZoom(_ newZoom: CGFloat, animated: Bool = true) {
        zoom = newZoom
        let selected = levels.groupIndex(of: zoom)
        for (index, button) in buttons.enumerated() {
            let isSelected = index == selected
            button.configure(title: levels.title(forGroup: index, current: zoom), isSelected: isSelected,
                             options: levels.groups[index], current: zoom)
            let size = isSelected ? height : restingSize
            let update = {
                button.bounds.size = CGSize(width: size, height: size)
                button.center = CGPoint(x: self.padding + self.height / 2 + CGFloat(index) * (self.height + self.spacing),
                                        y: self.bounds.midY)
                button.layoutIfNeeded()
            }
            animated ? UIView.animate(withDuration: 0.2, animations: update) : update()
        }
    }

    private func tapped(_ index: Int) {
        onSelect?(levels.next(inGroup: index, current: zoom))
    }
}

/// Un livello di zoom; i pallini mostrano quanti valori ha il gruppo.
final class ZoomButton: UIButton {
    private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    private let dots = UIStackView()

    init() {
        super.init(frame: .zero)
        blur.isUserInteractionEnabled = false
        blur.clipsToBounds = true
        insertSubview(blur, at: 0)
        applyCameraShadow()
        dots.isUserInteractionEnabled = false
        addSubview(dots)
        titleLabel?.adjustsFontSizeToFitWidth = true
        titleLabel?.minimumScaleFactor = 0.6
        titleLabel?.textAlignment = .center
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    func configure(title: String, isSelected: Bool, options: [CGFloat], current: CGFloat) {
        let accent = MOYAColors.cameraAccent
        backgroundColor = isSelected ? accent.withAlphaComponent(0.25) : MOYAColors.uiElements.withAlphaComponent(0.3)
        layer.borderColor = (isSelected ? accent.withAlphaComponent(0.8) : UIColor.white.withAlphaComponent(0.25)).cgColor
        layer.borderWidth = isSelected ? 2 : 1
        // Senza animazione, o mentre il cerchio cambia dimensione il testo sparisce per un attimo
        UIView.performWithoutAnimation {
            titleLabel?.font = .systemFont(ofSize: isSelected ? 18 : 15, weight: .semibold)
            setTitleColor(isSelected ? accent : .white, for: .normal)
            setTitle(title, for: .normal)
            layoutIfNeeded()
        }
        accessibilityLabel = String(format: "Zoom %@".loc, title)
        accessibilityTraits = isSelected ? [.button, .selected] : .button

        dots.arrangedSubviews.forEach { $0.removeFromSuperview() }
        guard options.count > 1 else { return }
        let size: CGFloat = options.count > 2 ? 2.6 : 3
        dots.spacing = options.count > 2 ? 1.8 : 2
        let active = options.contains(current) ? current : options[0]
        for option in options {
            let dot = UIView()
            dot.backgroundColor = option == active ? accent : UIColor.white.withAlphaComponent(0.4)
            dot.layer.cornerRadius = size / 2
            dot.widthAnchor.constraint(equalToConstant: size).isActive = true
            dot.heightAnchor.constraint(equalToConstant: size).isActive = true
            dots.addArrangedSubview(dot)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
        blur.frame = bounds
        blur.layer.cornerRadius = bounds.height / 2
        if let titleLabel { bringSubviewToFront(titleLabel) }
        let size = dots.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        dots.frame = CGRect(x: (bounds.width - size.width) / 2, y: bounds.height - size.height - 6, width: size.width, height: size.height)
        bringSubviewToFront(dots)
    }
}
