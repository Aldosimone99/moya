import UIKit

/// Quello che si vede senza foto: titolo, invito e due frecce verso i pulsanti della tab bar.
final class GalleryEmptyStateView: UIView {
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private var arrowLabels: [UILabel] = []
    private var arrowIcons: [UIImageView] = []

    /// - Parameter tabBarWidth: larghezza della tab bar, per allineare le frecce ai suoi pulsanti.
    init(tabBarWidth: CGFloat) {
        super.init(frame: .zero)
        backgroundColor = .clear
        setup(tabBarWidth: tabBarWidth)
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    private func setup(tabBarWidth: CGFloat) {
        // Container principale per il contenuto
        let containerView = UIView()
        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.backgroundColor = .clear
        containerView.layer.cornerRadius = 20
        addSubview(containerView)
        
        // Titolo principale
        titleLabel.text = "Inizia a catturare i tuoi ricordi".loc
        
        // Applica il font Playfair Display per uno stile MOYA elegante
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 28) {
            titleLabel.font = playfairFont
        } else if let playfairFont = UIFont(name: "Playfair Display-Bold", size: 28) {
            titleLabel.font = playfairFont
        } else {
            // Fallback su un font serif elegante
            titleLabel.font = UIFont(descriptor: UIFontDescriptor.preferredFontDescriptor(withTextStyle: .title1).withSymbolicTraits(.traitBold)!, size: 28)
        }
        
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(titleLabel)
        
        // Sottotitolo
        subtitleLabel.text = "Scatta una nuova foto o importane una dalla galleria".loc
        subtitleLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(subtitleLabel)
        
        // Freccia verso la fotocamera (sinistra)
        let cameraArrow = createArrowView(
            direction: .downToLeft,
            text: "Scatta una foto".loc
        )
        addSubview(cameraArrow)
        
        // Freccia verso la galleria (destra)
        let galleryArrow = createArrowView(
            direction: .downToRight,
            text: "Importa dalla galleria".loc
        )
        addSubview(galleryArrow)
        
        // Layout constraints (valori fissi come prima)
        let bottomOffset: CGFloat = -10
        // Centra le frecce rispetto alla nuova larghezza della tab bar
        let centerOffset: CGFloat = round(tabBarWidth * 0.25)
        let arrowViewWidth: CGFloat = 120
        let arrowViewHeight: CGFloat = 108

        NSLayoutConstraint.activate([
            // Container view
            containerView.centerXAnchor.constraint(equalTo: centerXAnchor),
            containerView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -50),
            containerView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            containerView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),

            // Title
            titleLabel.topAnchor.constraint(equalTo: containerView.topAnchor, constant: 30),
            titleLabel.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),

            // Subtitle
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),
            subtitleLabel.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            subtitleLabel.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            subtitleLabel.bottomAnchor.constraint(equalTo: containerView.bottomAnchor, constant: -30),

            // Camera arrow (punta al pulsante camera nella tab bar)
            cameraArrow.bottomAnchor.constraint(equalTo: bottomAnchor, constant: bottomOffset),
            cameraArrow.centerXAnchor.constraint(equalTo: centerXAnchor, constant: -centerOffset),
            cameraArrow.widthAnchor.constraint(equalToConstant: arrowViewWidth),
            cameraArrow.heightAnchor.constraint(equalToConstant: arrowViewHeight),

            // Gallery arrow (punta al pulsante galleria nella tab bar)
            galleryArrow.bottomAnchor.constraint(equalTo: bottomAnchor, constant: bottomOffset),
            galleryArrow.centerXAnchor.constraint(equalTo: centerXAnchor, constant: centerOffset),
            galleryArrow.widthAnchor.constraint(equalToConstant: arrowViewWidth),
            galleryArrow.heightAnchor.constraint(equalToConstant: arrowViewHeight)
        ])
    }

    // Enum per le direzioni delle frecce
    private enum ArrowDirection {
        case downToLeft, downToRight
    }
    
    // Metodo per creare una vista freccia con testo
    private func createArrowView(direction: ArrowDirection, text: String) -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        
        // Testo sopra la freccia
        let label = UILabel()
        arrowLabels.append(label)
        label.text = text
        label.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        label.textAlignment = .center
        label.numberOfLines = 2
        label.lineBreakMode = .byWordWrapping
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        
        // Container circolare per la freccia
        let arrowContainer = UIView()
        arrowContainer.translatesAutoresizingMaskIntoConstraints = false
        arrowContainer.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.4)
        arrowContainer.layer.cornerRadius = 30
        arrowContainer.layer.shadowColor = MOYAColors.uiElements.cgColor
        arrowContainer.layer.shadowOffset = CGSize(width: 0, height: 2)
        arrowContainer.layer.shadowRadius = 4
        arrowContainer.layer.shadowOpacity = 0.2
        container.addSubview(arrowContainer)
        
        // Freccia di sistema più grande e visibile
        let arrowImageView = UIImageView()
        arrowIcons.append(arrowImageView)
        let arrowImageName = direction == .downToLeft ? "arrow.down.left" : "arrow.down.right"
        arrowImageView.image = UIImage(systemName: arrowImageName)
        arrowImageView.contentMode = .scaleAspectFit
        arrowImageView.translatesAutoresizingMaskIntoConstraints = false
        arrowContainer.addSubview(arrowImageView)
        
        // Layout con testo sopra e freccia sotto
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            label.heightAnchor.constraint(equalToConstant: 42),

            arrowContainer.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 6),
            arrowContainer.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            arrowContainer.widthAnchor.constraint(equalToConstant: 60),
            arrowContainer.heightAnchor.constraint(equalToConstant: 60),
            arrowContainer.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            arrowImageView.centerXAnchor.constraint(equalTo: arrowContainer.centerXAnchor),
            arrowImageView.centerYAnchor.constraint(equalTo: arrowContainer.centerYAnchor),
            arrowImageView.widthAnchor.constraint(equalToConstant: 28),
            arrowImageView.heightAnchor.constraint(equalToConstant: 28)
        ])

        arrowContainer.layer.cornerRadius = 30
        return container
    }

    /// Da chiamare quando cambia il tema.
    func updateColors() {
        titleLabel.textColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements : MOYAColors.titleText
        subtitleLabel.textColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements.withAlphaComponent(0.7) : MOYAColors.titleText.withAlphaComponent(0.8)
        
        for label in arrowLabels {
            label.textColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements : MOYAColors.titleText.withAlphaComponent(0.9)
        }
        
        for icon in arrowIcons {
            icon.tintColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements : MOYAColors.titleText
        }
    }
}
