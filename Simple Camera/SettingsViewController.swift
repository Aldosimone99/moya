import UIKit
import SwiftUI

class SettingsViewController: UIViewController {
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }
    
    private func setupUI() {
        // Sfondo base
        view.backgroundColor = MOYAColors.background
        
        // Titolo principale
        let titleLabel = UILabel()
        titleLabel.text = "Impostazioni"
        
        // Usa Playfair Display per il titolo
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 36) {
            titleLabel.font = playfairFont
        } else if let playfairFont = UIFont(name: "Playfair Display-Bold", size: 36) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont(descriptor: UIFontDescriptor.preferredFontDescriptor(withTextStyle: .largeTitle).withSymbolicTraits(.traitBold)!, size: 34)
        }
        
        titleLabel.textColor = MOYAColors.uiElements
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        
        // Pulsante di chiusura
        let closeButton = UIButton(type: .system)
        closeButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        closeButton.tintColor = MOYAColors.uiElements
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.addTarget(self, action: #selector(closeButtonTapped), for: .touchUpInside)
        view.addSubview(closeButton)
        
        // Container per le impostazioni
        let settingsContainer = UIView()
        settingsContainer.backgroundColor = MOYAColors.texture
        settingsContainer.layer.cornerRadius = 15
        settingsContainer.layer.shadowColor = UIColor.black.cgColor
        settingsContainer.layer.shadowOffset = CGSize(width: 0, height: 2)
        settingsContainer.layer.shadowRadius = 4
        settingsContainer.layer.shadowOpacity = 0.1
        settingsContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(settingsContainer)
        
        // Etichetta "Prossimamente"
        let comingSoonLabel = UILabel()
        comingSoonLabel.text = "Prossimamente..."
        comingSoonLabel.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        comingSoonLabel.textColor = MOYAColors.uiElements.withAlphaComponent(0.7)
        comingSoonLabel.textAlignment = .center
        comingSoonLabel.translatesAutoresizingMaskIntoConstraints = false
        settingsContainer.addSubview(comingSoonLabel)
        
        // Sottotitolo
        let subtitleLabel = UILabel()
        subtitleLabel.text = "Le impostazioni dell'app saranno disponibili in un futuro aggiornamento"
        subtitleLabel.font = UIFont.systemFont(ofSize: 14, weight: .regular)
        subtitleLabel.textColor = MOYAColors.uiElements.withAlphaComponent(0.6)
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        settingsContainer.addSubview(subtitleLabel)
        
        // Icona ingranaggio decorativa
        let gearIcon = UIImageView()
        gearIcon.image = UIImage(systemName: "gearshape.2")
        gearIcon.tintColor = MOYAColors.uiElements.withAlphaComponent(0.3)
        gearIcon.contentMode = .scaleAspectFit
        gearIcon.translatesAutoresizingMaskIntoConstraints = false
        settingsContainer.addSubview(gearIcon)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            // Titolo
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            
            // Pulsante chiusura
            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),
            
            // Container impostazioni
            settingsContainer.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 40),
            settingsContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            settingsContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            settingsContainer.heightAnchor.constraint(equalToConstant: 200),
            
            // Icona ingranaggio
            gearIcon.topAnchor.constraint(equalTo: settingsContainer.topAnchor, constant: 30),
            gearIcon.centerXAnchor.constraint(equalTo: settingsContainer.centerXAnchor),
            gearIcon.widthAnchor.constraint(equalToConstant: 50),
            gearIcon.heightAnchor.constraint(equalToConstant: 50),
            
            // Etichetta "Prossimamente"
            comingSoonLabel.topAnchor.constraint(equalTo: gearIcon.bottomAnchor, constant: 20),
            comingSoonLabel.leadingAnchor.constraint(equalTo: settingsContainer.leadingAnchor, constant: 20),
            comingSoonLabel.trailingAnchor.constraint(equalTo: settingsContainer.trailingAnchor, constant: -20),
            
            // Sottotitolo
            subtitleLabel.topAnchor.constraint(equalTo: comingSoonLabel.bottomAnchor, constant: 10),
            subtitleLabel.leadingAnchor.constraint(equalTo: settingsContainer.leadingAnchor, constant: 20),
            subtitleLabel.trailingAnchor.constraint(equalTo: settingsContainer.trailingAnchor, constant: -20),
            subtitleLabel.bottomAnchor.constraint(lessThanOrEqualTo: settingsContainer.bottomAnchor, constant: -20)
        ])
    }
    
    @objc private func closeButtonTapped() {
        dismiss(animated: true)
    }
    
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .portrait
    }

    override var shouldAutorotate: Bool {
        return false
    }
}
