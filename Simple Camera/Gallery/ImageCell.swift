import UIKit

/// Cella della griglia. La selezione la decide solo la Home con `setSelected`: seguire anche
/// `isSelected` di UIKit (selezione singola) toglieva la spunta alle altre celle a ogni tocco.
final class ImageCell: UICollectionViewCell {
    private let imageView = UIImageView()
    private let processingOverlay = UIView()
    private let selectionBorder = UIView()
    private let checkmarkIcon = UIImageView()
    private let videoIndicatorView = UIView()
    private let playIcon = UIImageView()
    private let durationLabel = UILabel()
    private let processingSpinner = UIActivityIndicatorView(style: .large)
    private var mediaDescription = ""
    private let modifiedIndicator = UIView() // Indicatore per video/immagini modificati
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupViews()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }
    
    private func setupViews() {
        // Configura l'aspetto della cella
        contentView.layer.cornerRadius = 10
        contentView.layer.masksToBounds = true
        contentView.backgroundColor = MOYAColors.texture
        
        // Aggiungi un'ombra per un effetto di profondità
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.shadowRadius = 4
        layer.shadowOpacity = 0.2
        layer.masksToBounds = false
        
        // Configura l'imageView con impostazioni per alta qualità
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.minificationFilter = .trilinear // Migliora la qualità quando rimpicciolita
        imageView.layer.magnificationFilter = .trilinear // Migliora la qualità quando ingrandita
        imageView.translatesAutoresizingMaskIntoConstraints = false
        
        contentView.addSubview(imageView)

        processingOverlay.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        processingOverlay.isUserInteractionEnabled = false
        processingOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        processingOverlay.isHidden = true
        imageView.addSubview(processingOverlay)
        processingSpinner.color = UIColor(red: 0.9, green: 0.7, blue: 0.5, alpha: 1.0) // Marroncino chiaro e visibile
        processingSpinner.autoresizingMask = [.flexibleTopMargin, .flexibleBottomMargin, .flexibleLeftMargin, .flexibleRightMargin]
        processingOverlay.addSubview(processingSpinner)
        
        // Crea il bordo di selezione - Migliorato per maggiore visibilità
        selectionBorder.backgroundColor = .clear
        selectionBorder.layer.borderColor = MOYAColors.uiElements.cgColor
        selectionBorder.layer.borderWidth = 5 // Aumentato da 3 a 5
        selectionBorder.layer.cornerRadius = 10
        selectionBorder.isHidden = true
        selectionBorder.translatesAutoresizingMaskIntoConstraints = false
        
        // Aggiungo un effetto di glow al bordo per aumentare la visibilità
        selectionBorder.layer.shadowColor = MOYAColors.uiElements.cgColor
        selectionBorder.layer.shadowOffset = .zero
        selectionBorder.layer.shadowRadius = 4
        selectionBorder.layer.shadowOpacity = 0.5
        contentView.addSubview(selectionBorder)
        
        // Crea l'icona di selezione - ingrandita
        checkmarkIcon.image = UIImage(systemName: "checkmark.circle.fill")
        checkmarkIcon.tintColor = MOYAColors.uiElements
        checkmarkIcon.contentMode = .scaleAspectFit
        checkmarkIcon.isHidden = true
        checkmarkIcon.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(checkmarkIcon)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            
            selectionBorder.topAnchor.constraint(equalTo: contentView.topAnchor),
            selectionBorder.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            selectionBorder.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            selectionBorder.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            
            // Ingrandisco l'icona di checkmark e la posiziono meglio
            checkmarkIcon.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            checkmarkIcon.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            checkmarkIcon.widthAnchor.constraint(equalToConstant: 30), // Aumentato da 24 a 30
            checkmarkIcon.heightAnchor.constraint(equalToConstant: 30) // Aumentato da 24 a 30
        ])
        
        // Setup video indicator
        setupVideoIndicator()
        
        // Setup modified indicator
        setupModifiedIndicator()
    }
    
    private func setupModifiedIndicator() {
        modifiedIndicator.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.9)
        modifiedIndicator.layer.cornerRadius = 10
        modifiedIndicator.isHidden = true
        modifiedIndicator.translatesAutoresizingMaskIntoConstraints = false
        
        // Icona per indicare che è modificato
        let modifiedIcon = UIImageView(image: UIImage(systemName: "wand.and.stars"))
        modifiedIcon.tintColor = MOYAColors.uiElements
        modifiedIcon.contentMode = .scaleAspectFit
        modifiedIcon.translatesAutoresizingMaskIntoConstraints = false
        
        modifiedIndicator.addSubview(modifiedIcon)
        contentView.addSubview(modifiedIndicator)
        
        NSLayoutConstraint.activate([
            modifiedIndicator.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            modifiedIndicator.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            modifiedIndicator.widthAnchor.constraint(equalToConstant: 30),
            modifiedIndicator.heightAnchor.constraint(equalToConstant: 20),
            
            modifiedIcon.centerXAnchor.constraint(equalTo: modifiedIndicator.centerXAnchor),
            modifiedIcon.centerYAnchor.constraint(equalTo: modifiedIndicator.centerYAnchor),
            modifiedIcon.widthAnchor.constraint(equalToConstant: 16),
            modifiedIcon.heightAnchor.constraint(equalToConstant: 16)
        ])
    }
    
    // Configura la cella con l'immagine e informazioni se è modificato
    func configure(with image: UIImage?, isModified: Bool = false) {
        imageView.image = image
        modifiedIndicator.isHidden = !isModified
    }
    
    /// Con la selezione aperta le voci non segnate mostrano un cerchio vuoto.
    func setSelected(_ selected: Bool, isSelecting: Bool = false) {
        isMarked = selected
        selectionBorder.isHidden = !selected
        checkmarkIcon.isHidden = !(selected || isSelecting)
        checkmarkIcon.image = UIImage(systemName: selected ? "checkmark.circle.fill" : "circle")
        checkmarkIcon.tintColor = selected ? MOYAColors.uiElements : .white
        
        // Aggiungi un'animazione più pronunciata per enfatizzare la selezione
        if selected {
            UIView.animate(withDuration: 0.3) { // Animazione leggermente più lunga
                self.transform = CGAffineTransform(scaleX: 0.95, y: 0.95) // Più evidente
            }
        } else {
            UIView.animate(withDuration: 0.3) {
                self.transform = .identity
            }
        }
    }
    
    // MARK: - VoiceOver

    /// Segnata con la spunta. `isSelected` di UIKit non c'entra: dice solo qual è l'ultima cella toccata.
    private var isMarked = false

    /// Cosa legge VoiceOver, es. "Video, 0:16, modificato".
    func describe(isVideo: Bool, duration: TimeInterval?, isModified: Bool = false, date: Date? = nil) {
        mediaDescription = Self.mediaDescription(isVideo: isVideo, duration: duration, isModified: isModified, date: date)
    }

    static func mediaDescription(isVideo: Bool, duration: TimeInterval?, isModified: Bool, date: Date? = nil) -> String {
        var parts = [isVideo ? "Un video".loc : "Una foto".loc]
        if isVideo, let duration = duration {
            let formatter = DateComponentsFormatter()
            formatter.unitsStyle = .full
            formatter.allowedUnits = [.minute, .second]
            if let text = formatter.string(from: duration) { parts.append(text) }
        }
        if isModified { parts.append("Con modifiche".loc) }
        if let date = date { parts.append(DateFormatter.localizedString(from: date, dateStyle: .long, timeStyle: .short)) }
        return parts.joined(separator: ", ")
    }

    override var isAccessibilityElement: Bool {
        get { true }
        set {}
    }
    override var accessibilityLabel: String? {
        get { isProcessing ? mediaDescription + ", " + "Esportazione in corso".loc : mediaDescription }
        set {}
    }
    override var accessibilityTraits: UIAccessibilityTraits {
        get { isMarked ? [.button, .selected] : .button }
        set {}
    }

    // MARK: - Video Indicator
    
    private func setupVideoIndicator() {
        // Video indicator background
        videoIndicatorView.backgroundColor = MOYAColors.texture.withAlphaComponent(0.88)
        videoIndicatorView.layer.cornerRadius = 11
        videoIndicatorView.layer.borderWidth = 1
        videoIndicatorView.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.18).cgColor
        videoIndicatorView.layer.shadowColor = UIColor.black.cgColor
        videoIndicatorView.layer.shadowOpacity = 0.18
        videoIndicatorView.layer.shadowRadius = 6
        videoIndicatorView.layer.shadowOffset = CGSize(width: 0, height: 2)
        videoIndicatorView.layer.masksToBounds = false
        videoIndicatorView.isHidden = true
        videoIndicatorView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(videoIndicatorView)
        
        // Play icon
        playIcon.image = UIImage(
            systemName: "play.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .bold)
        )
        playIcon.tintColor = MOYAColors.uiElements
        playIcon.contentMode = .scaleAspectFit
        playIcon.translatesAutoresizingMaskIntoConstraints = false
        videoIndicatorView.addSubview(playIcon)
        
        // Duration label
        durationLabel.textColor = UIColor.white.withAlphaComponent(0.94)
        durationLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        durationLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        durationLabel.setContentHuggingPriority(.required, for: .horizontal)
        durationLabel.translatesAutoresizingMaskIntoConstraints = false
        videoIndicatorView.addSubview(durationLabel)
        
        NSLayoutConstraint.activate([
            // Video indicator positioning
            videoIndicatorView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -7),
            videoIndicatorView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 7),
            videoIndicatorView.heightAnchor.constraint(equalToConstant: 22),
            
            // Play icon
            playIcon.leadingAnchor.constraint(equalTo: videoIndicatorView.leadingAnchor, constant: 8),
            playIcon.centerYAnchor.constraint(equalTo: videoIndicatorView.centerYAnchor),
            playIcon.widthAnchor.constraint(equalToConstant: 9),
            playIcon.heightAnchor.constraint(equalToConstant: 9),
            
            // Duration label
            durationLabel.leadingAnchor.constraint(equalTo: playIcon.trailingAnchor, constant: 6),
            durationLabel.trailingAnchor.constraint(equalTo: videoIndicatorView.trailingAnchor, constant: -8),
            durationLabel.centerYAnchor.constraint(equalTo: videoIndicatorView.centerYAnchor)
        ])
    }
    
    func showVideoIndicator(duration: TimeInterval?) {
        videoIndicatorView.isHidden = false
        
        if let duration = duration {
            let minutes = Int(duration) / 60
            let seconds = Int(duration) % 60
            durationLabel.text = String(format: "%d:%02d", minutes, seconds)
        } else {
            durationLabel.text = "0:00"
        }
    }
    
    func hideVideoIndicator() {
        videoIndicatorView.isHidden = true
    }
    
    // MARK: - Elaborazione in corso

    /// Scurisce la cella del video che si sta esportando e mostra lo spinner.
    var isProcessing = false {
        didSet {
            guard isProcessing != oldValue else { return }
            processingOverlay.frame = imageView.bounds
            processingOverlay.isHidden = !isProcessing
            processingSpinner.center = CGPoint(x: processingOverlay.bounds.midX, y: processingOverlay.bounds.midY)
            isProcessing ? processingSpinner.startAnimating() : processingSpinner.stopAnimating()
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageView.image = nil
        modifiedIndicator.isHidden = true
        hideVideoIndicator()
        isProcessing = false
        // Reset della trasformazione
        transform = .identity
    }

    // MARK: - Segnaposto

    /// Mostrato finché la miniatura non è pronta.
    static let placeholder = makePlaceholder()

    private static func makePlaceholder() -> UIImage {
        let size = CGSize(width: 300, height: 300)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            // Sfondo con texture MOYA
            MOYAColors.texture.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            
            // Gradient subtile per depth
            let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    MOYAColors.texture.withAlphaComponent(0.3).cgColor,
                    MOYAColors.texture.withAlphaComponent(0.1).cgColor
                ] as CFArray,
                locations: [0.0, 1.0]
            )
            
            if let gradient = gradient {
                context.cgContext.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: size.width, y: size.height),
                    options: []
                )
            }
            
            // Icona placeholder centrata
            let iconSize: CGFloat = 60
            let iconRect = CGRect(
                x: (size.width - iconSize) / 2,
                y: (size.height - iconSize) / 2,
                width: iconSize,
                height: iconSize
            )
            
            if let icon = UIImage(systemName: "photo")?.withTintColor(
                MOYAColors.uiElements.withAlphaComponent(0.3),
                renderingMode: .alwaysOriginal
            ) {
                icon.draw(in: iconRect)
            }
        }
    }
}
