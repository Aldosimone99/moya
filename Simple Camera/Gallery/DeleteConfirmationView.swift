import UIKit

/// Conferma di eliminazione nello stile dell'app. Un tocco fuori dai pulsanti annulla.
final class DeleteConfirmationView: UIView {
    private let popupContainer = UIView()
    private var onConfirm: (() -> Void)?

    static func show(in view: UIView, title: String, message: String, onConfirm: @escaping () -> Void) {
        // Un solo popup alla volta
        guard !view.subviews.contains(where: { ($0 as? DeleteConfirmationView)?.onConfirm != nil }) else { return }
        let popup = DeleteConfirmationView(frame: view.bounds)
        popup.onConfirm = onConfirm
        popup.setup(title: title, message: message)
        view.addSubview(popup)
        popup.appear()
    }

    private func setup(title: String, message: String) {
        // Calcola le dimensioni responsive del popup
        let screenWidth = bounds.width
        
        // Dimensioni responsive basate sulla larghezza dello schermo
        let popupWidthRatio: CGFloat
        let cornerRadius: CGFloat
        let iconSize: CGFloat
        let titleFontSize: CGFloat
        let messageFontSize: CGFloat
        let buttonHeight: CGFloat
        let verticalPadding: CGFloat
        
        if screenWidth >= 430 { // iPhone Pro Max
            popupWidthRatio = 0.74 // 320pt su 430pt
            cornerRadius = 24
            iconSize = 28
            titleFontSize = 24
            messageFontSize = 16
            buttonHeight = 48
            verticalPadding = 32
        } else if screenWidth >= 414 { // iPhone Plus/Pro
            popupWidthRatio = 0.77 // 320pt su 414pt
            cornerRadius = 22
            iconSize = 26
            titleFontSize = 22
            messageFontSize = 15
            buttonHeight = 46
            verticalPadding = 28
        } else if screenWidth >= 390 { // iPhone 14/15
            popupWidthRatio = 0.82 // 320pt su 390pt
            cornerRadius = 20
            iconSize = 24
            titleFontSize = 20
            messageFontSize = 14
            buttonHeight = 44
            verticalPadding = 24
        } else { // iPhone SE e dispositivi più piccoli
            popupWidthRatio = 0.88 // Massimizza l'uso dello spazio
            cornerRadius = 18
            iconSize = 22
            titleFontSize = 18
            messageFontSize = 13
            buttonHeight = 42
            verticalPadding = 20
        }
        
        let popupWidth = screenWidth * popupWidthRatio
        
        backgroundColor = UIColor.black.withAlphaComponent(0.4)
        alpha = 0

        // Container principale del popup
        popupContainer.backgroundColor = MOYAColors.background
        popupContainer.layer.cornerRadius = cornerRadius
        popupContainer.layer.shadowColor = UIColor.black.cgColor
        popupContainer.layer.shadowOffset = CGSize(width: 0, height: 8)
        popupContainer.layer.shadowRadius = 16
        popupContainer.layer.shadowOpacity = 0.3
        popupContainer.translatesAutoresizingMaskIntoConstraints = false
        addSubview(popupContainer)
        
        // Icona di eliminazione (responsive)
        let iconContainer = UIView()
        iconContainer.backgroundColor = UIColor.systemRed.withAlphaComponent(0.15)
        iconContainer.layer.cornerRadius = 30
        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(iconContainer)
        
        let deleteIcon = UIImageView(image: UIImage(systemName: "trash.fill"))
        deleteIcon.tintColor = UIColor.systemRed
        deleteIcon.contentMode = .scaleAspectFit
        deleteIcon.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.addSubview(deleteIcon)
        
        // Titolo principale (responsive)
        let titleLabel = UILabel()
        titleLabel.text = title
        
        // Usa il font Playfair Display se disponibile
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: titleFontSize) {
            titleLabel.font = playfairFont
        } else if let playfairFont = UIFont(name: "Playfair Display-Bold", size: titleFontSize) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont.boldSystemFont(ofSize: titleFontSize)
        }
        
        titleLabel.textColor = MOYAColors.mainText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(titleLabel)
        
        // Messaggio descrittivo (responsive)
        let messageLabel = UILabel()
        messageLabel.text = message
        messageLabel.font = UIFont.systemFont(ofSize: messageFontSize, weight: .medium)
        messageLabel.textColor = MOYAColors.uiElements.withAlphaComponent(0.8)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(messageLabel)
        
        // Container per i pulsanti
        let buttonsContainer = UIView()
        buttonsContainer.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(buttonsContainer)
        
        // Pulsante Annulla (responsive)
        let cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla".loc, for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: messageFontSize, weight: .semibold)
        cancelButton.setTitleColor(MOYAColors.uiElements, for: .normal)
        cancelButton.backgroundColor = MOYAColors.texture
        cancelButton.layer.cornerRadius = 12
        cancelButton.layer.borderWidth = 1
        cancelButton.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.2).cgColor
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        buttonsContainer.addSubview(cancelButton)
        
        // Pulsante Elimina (responsive)
        let deleteButton = UIButton(type: .system)
        deleteButton.setTitle("Elimina".loc, for: .normal)
        deleteButton.titleLabel?.font = UIFont.systemFont(ofSize: messageFontSize, weight: .semibold)
        deleteButton.setTitleColor(.white, for: .normal)
        deleteButton.backgroundColor = UIColor.systemRed
        deleteButton.layer.cornerRadius = 12
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        buttonsContainer.addSubview(deleteButton)
        
        // Layout constraints (responsive)
        NSLayoutConstraint.activate([
            // Popup container - larghezza dinamica
            popupContainer.centerXAnchor.constraint(equalTo: centerXAnchor),
            popupContainer.centerYAnchor.constraint(equalTo: centerYAnchor),
            popupContainer.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 20),
            popupContainer.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -20),
            popupContainer.widthAnchor.constraint(equalToConstant: popupWidth),
            
            // Icon container - dimensioni responsive
            iconContainer.topAnchor.constraint(equalTo: popupContainer.topAnchor, constant: verticalPadding),
            iconContainer.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            iconContainer.widthAnchor.constraint(equalToConstant: 60),
            iconContainer.heightAnchor.constraint(equalToConstant: 60),
            
            // Delete icon - dimensioni responsive
            deleteIcon.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
            deleteIcon.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            deleteIcon.widthAnchor.constraint(equalToConstant: iconSize),
            deleteIcon.heightAnchor.constraint(equalToConstant: iconSize),
            
            // Title - spaziatura responsive
            titleLabel.topAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: verticalPadding * 0.6),
            titleLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Message - spaziatura responsive
            messageLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: verticalPadding * 0.4),
            messageLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            messageLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Buttons container - altezza responsive
            buttonsContainer.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: verticalPadding),
            buttonsContainer.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            buttonsContainer.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            buttonsContainer.bottomAnchor.constraint(equalTo: popupContainer.bottomAnchor, constant: -20),
            buttonsContainer.heightAnchor.constraint(equalToConstant: buttonHeight),
            
            // Cancel button
            cancelButton.leadingAnchor.constraint(equalTo: buttonsContainer.leadingAnchor),
            cancelButton.centerYAnchor.constraint(equalTo: buttonsContainer.centerYAnchor),
            cancelButton.heightAnchor.constraint(equalTo: buttonsContainer.heightAnchor),
            
            // Delete button
            deleteButton.trailingAnchor.constraint(equalTo: buttonsContainer.trailingAnchor),
            deleteButton.centerYAnchor.constraint(equalTo: buttonsContainer.centerYAnchor),
            deleteButton.heightAnchor.constraint(equalTo: buttonsContainer.heightAnchor),
            deleteButton.leadingAnchor.constraint(equalTo: cancelButton.trailingAnchor, constant: 12),
            deleteButton.widthAnchor.constraint(equalTo: cancelButton.widthAnchor)
        ])

        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(cancel)))
        cancelButton.addTarget(self, action: #selector(cancel), for: .touchUpInside)
        deleteButton.addTarget(self, action: #selector(confirm), for: .touchUpInside)
    }

    private func appear() {
        popupContainer.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.2) {
            self.alpha = 1
            self.popupContainer.transform = .identity
        }
    }

    @objc private func cancel() { close() }

    @objc private func confirm() {
        // Il secondo tocco durante la chiusura non trova più nulla da confermare
        let action = onConfirm
        close()
        action?()
    }

    private func close() {
        onConfirm = nil
        UIView.animate(withDuration: 0.3, animations: {
            self.alpha = 0
            self.popupContainer.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        }) { _ in
            self.removeFromSuperview()
        }
    }
}
