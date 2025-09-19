/*
 * IMPORTANTE: CONFORMITÀ APPLE APP STORE GUIDELINES 3.1.2
 * 
 * Questo file è stato aggiornato per includere i link richiesti da Apple
 * per le app con sottoscrizioni auto-rinnovabili:
 * 
 * 1. ✅ Privacy Policy link (sezione "Privacy e Termini") - https://moyafilm.it/privacy
 * 2. ✅ Terms of Use (EULA) link (sezione "Privacy e Termini") - https://moyafilm.it/terms
 * 3. ✅ Informazioni sottoscrizione nel popup premium:
 *    - Titolo sottoscrizione ("Sottoscrizione Mensile/Annuale")
 *    - Durata ("Si rinnova automaticamente ogni mese/anno")
 *    - Prezzo ("€1,00/mese", "€10,00/anno")
 * 4. ✅ Link funzionali a Privacy e Terms nel popup premium
 * 5. ✅ Layout ottimizzato per testi lunghi in italiano
 * 
 * AZIONI RICHIESTE:
 * - ✅ URL configurati correttamente per moyafilm.it
 * - ✅ Assicurati che i link siano funzionali prima di sottomettere
 * - ⚠️  Aggiungi i link anche nei metadati dell'App Store Connect
 */

import UIKit
import SwiftUI

// MARK: - Modello per la TableView
struct SettingsSection {
    let title: String
    let items: [SettingsItem]
}


import StoreKit
import MessageUI

// Struttura per gli elementi delle impostazioni
struct SettingsItem {
    let title: String
    let icon: String
    let action: () -> Void
}

class SettingsViewController: UIViewController, UITableViewDelegate, UITableViewDataSource {
    // Rende leggibili le intestazioni delle sezioni su sfondo chiaro
    func tableView(_ tableView: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) {
        if let header = view as? UITableViewHeaderFooterView {
            header.textLabel?.textColor = MOYAColors.uiElements
            header.textLabel?.font = UIFont.systemFont(ofSize: 15, weight: .bold)
        }
    }
    private var customTabBarController: UIHostingController<AnyView>?
    private var selectedTab = 1 // Home tab di default
    
    private var sections: [SettingsSection] = []
    private var tableView: UITableView!
    private var titleLabel: UILabel!
    private var premiumBanner: UIView!
    private var premiumPopupBackdrop: UIView?

    override func viewDidLoad() {
        super.viewDidLoad()
        setupSections()
        setupUI()
        
        // Configura il listener per i cambiamenti di tema
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(themeDidChange),
            name: .themeChanged,
            object: nil
        )
        
        // Carica i prodotti StoreKit
        Task {
            await StoreKitManager.shared.loadProducts()
        }
        
        // Debug helper
        #if DEBUG
        enableDebugMode()
        #endif
        
        // Listener per acquisti completati
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(purchaseCompleted),
            name: .purchaseCompleted,
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(purchaseFailed),
            name: .purchaseFailed,
            object: nil
        )
        
        // Listener per mostrare premium quando richiesto dalla camera
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(showPremiumFromCameraNotification),
            name: Notification.Name("ShowPremiumFromCamera"),
            object: nil
        )
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self, name: .themeChanged, object: nil)
        NotificationCenter.default.removeObserver(self, name: .purchaseCompleted, object: nil)
        NotificationCenter.default.removeObserver(self, name: .purchaseFailed, object: nil)
        NotificationCenter.default.removeObserver(self, name: Notification.Name("ShowPremiumFromCamera"), object: nil)
    }
    
    @objc private func themeDidChange() {
        updateUIForCurrentTheme()
    }
    
    private func updateUIForCurrentTheme() {
        view.backgroundColor = MOYAColors.background
        titleLabel.textColor = MOYAColors.titleText
        tableView.reloadData()
        
        // Aggiorna il banner premium se necessario
        // Il banner premium usa principalmente immagini e colori statici,
        // ma potresti voler aggiornare anche quello se necessario
    }
    
    private func setupSections() {
        sections = [
            SettingsSection(title: "Acquisti In-App".loc, items: [
                SettingsItem(title: "Ripristina Acquisti".loc, icon: "purchased.circle", action: { [weak self] in self?.restorePurchases() })
            ]),
            SettingsSection(title: "Gestione Dati".loc, items: [
                SettingsItem(title: "Ottimizza Spazio".loc, icon: "arrow.3.trianglepath", action: { [weak self] in self?.clearCache() })
            ]),
            SettingsSection(title: "Privacy e Termini".loc, items: [
                SettingsItem(title: "Privacy Policy".loc, icon: "hand.raised.circle", action: { [weak self] in self?.openPrivacyPolicy() }),
                SettingsItem(title: "Termini di Utilizzo".loc, icon: "doc.text", action: { [weak self] in self?.openTermsOfUse() })
            ]),
            SettingsSection(title: "Social e Supporto".loc, items: [
                SettingsItem(title: "Instagram".loc, icon: "camera", action: { [weak self] in self?.openInstagram() }),
                SettingsItem(title: "Invia Feedback".loc, icon: "message.circle", action: { [weak self] in self?.sendFeedback() })
            ]),
            SettingsSection(title: "Personalizzazione".loc, items: [
                SettingsItem(title: "Lingua".loc, icon: "globe.circle", action: { [weak self] in self?.changeLanguage() })
            ])
        ]
    }

    private func setupUI() {
        view.backgroundColor = MOYAColors.background

        // Titolo principale
        titleLabel = UILabel()
        titleLabel.text = "Impostazioni".loc
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 36) {
            titleLabel.font = playfairFont
        } else if let playfairFont = UIFont(name: "Playfair Display-Bold", size: 36) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont(descriptor: UIFontDescriptor.preferredFontDescriptor(withTextStyle: .largeTitle).withSymbolicTraits(.traitBold)!, size: 34)
        }
        titleLabel.textColor = MOYAColors.titleText
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)



        // Banner Premium
        premiumBanner = createPremiumBanner()
        view.addSubview(premiumBanner)

        // TableView
        tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.delegate = self
        tableView.dataSource = self
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.register(SettingsCell.self, forCellReuseIdentifier: "SettingsCell")
        view.addSubview(tableView)

        // --- TabBarView personalizzata: solo la casa ---
        let tabBarView = TabBarViewSettings(
            selectedTab: Binding(get: { self.selectedTab }, set: { self.selectedTab = $0 }),
            onTabSelected: { [weak self] newTab in self?.tabSelected(index: newTab) }
        )
        let hostingController = UIHostingController(rootView: AnyView(tabBarView))
        customTabBarController = hostingController
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.isOpaque = false
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            // Titolo
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 18),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),

            // Premium Banner (altezza aumentata per testo multilinea)
            premiumBanner.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 18),
            premiumBanner.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            premiumBanner.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            premiumBanner.heightAnchor.constraint(equalToConstant: 210),

            // TableView
            tableView.topAnchor.constraint(equalTo: premiumBanner.bottomAnchor, constant: 12),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: hostingController.view.topAnchor, constant: 8),

            // TabBarView in basso
            hostingController.view.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hostingController.view.widthAnchor.constraint(equalToConstant: 340),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: 12),
            hostingController.view.heightAnchor.constraint(equalToConstant: 120)
        ])
    }

    // Gestione tab selezionato (opzionale: chiudi settings se selezioni Home o altro)
    private func tabSelected(index: Int) {
        // Chiudi sempre le impostazioni se viene premuto il tab Home
        if index == 1 {
            dismiss(animated: true)
        }
    }
    

    // MARK: - UITableView Delegate & DataSource
    func numberOfSections(in tableView: UITableView) -> Int {
        return sections.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return sections[section].items.count
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        return sections[section].title
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "SettingsCell", for: indexPath) as! SettingsCell
        let item = sections[indexPath.section].items[indexPath.row]
        cell.configure(with: item)
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let item = sections[indexPath.section].items[indexPath.row]
        item.action()
        tableView.deselectRow(at: indexPath, animated: true)
    }
} // Fine classe SettingsViewController

class SettingsCell: UITableViewCell {
    private let iconImageView = UIImageView()
    private let titleLabel = UILabel()
    private let arrowImageView = UIImageView()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setupCell()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupCell()
    }

    private func setupCell() {
        backgroundColor = MOYAColors.texture
        selectionStyle = .default
        layer.cornerRadius = 12
        clipsToBounds = true

        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        iconImageView.contentMode = .scaleAspectFit
        iconImageView.tintColor = MOYAColors.uiElements
        contentView.addSubview(iconImageView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        titleLabel.textColor = MOYAColors.uiElements
        contentView.addSubview(titleLabel)

        arrowImageView.translatesAutoresizingMaskIntoConstraints = false
        arrowImageView.contentMode = .scaleAspectFit
        arrowImageView.image = UIImage(systemName: "chevron.right")
        arrowImageView.tintColor = MOYAColors.uiElements.withAlphaComponent(0.5)
        contentView.addSubview(arrowImageView)

        NSLayoutConstraint.activate([
            iconImageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            iconImageView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconImageView.widthAnchor.constraint(equalToConstant: 24),
            iconImageView.heightAnchor.constraint(equalToConstant: 24),

            titleLabel.leadingAnchor.constraint(equalTo: iconImageView.trailingAnchor, constant: 12),
            titleLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),

            arrowImageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            arrowImageView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            arrowImageView.widthAnchor.constraint(equalToConstant: 12),
            arrowImageView.heightAnchor.constraint(equalToConstant: 12)
        ])
    }

    func configure(with item: SettingsItem) {
        if item.title == "Instagram".loc {
            if let img = UIImage(named: "instagram")?.withRenderingMode(.alwaysTemplate) {
                iconImageView.image = img
                iconImageView.tintColor = MOYAColors.uiElements
            } else {
                iconImageView.image = nil
            }
        } else {
            var iconName = item.icon
            if item.title == "Lingua".loc {
                iconName = "globe"
            }
            iconImageView.image = UIImage(systemName: iconName)
            iconImageView.tintColor = MOYAColors.uiElements
        }
        titleLabel.text = item.title
        
        // Aggiorna i colori per il tema corrente
        updateColorsForCurrentTheme()
    }
    
    private func updateColorsForCurrentTheme() {
        backgroundColor = MOYAColors.texture
        titleLabel.textColor = MOYAColors.uiElements
        iconImageView.tintColor = MOYAColors.uiElements
        arrowImageView.tintColor = MOYAColors.uiElements.withAlphaComponent(0.5)
    }
}

// MARK: - Settings Actions
extension SettingsViewController {
    private func restorePurchases() {
        showMOYARestorePurchasesPopup()
    }
    private func clearCache() {
        // 🚀 VSCO-style: Mostra popup premium con spiegazioni dettagliate
        showPremiumSpaceOptimizationPopup()
    }
    
    // 🎨 Popup in stile Premium per l'ottimizzazione spazio
    private func showPremiumSpaceOptimizationPopup() {
        let currentUsage = calculateDetailedStorageUsage()
        
        // Crea overlay con sfondo blur
        let overlayView = UIView(frame: view.bounds)
        overlayView.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        
        // Effetto blur elegante
        let blurEffect = UIBlurEffect(style: .systemMaterialDark)
        let blurView = UIVisualEffectView(effect: blurEffect)
        blurView.frame = overlayView.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlayView.addSubview(blurView)
        
        // Container principale del popup
        let popupContainer = UIView()
        popupContainer.backgroundColor = ThemeManager.shared.isDarkMode ? MOYAColors.texture : UIColor.white
        popupContainer.layer.cornerRadius = 24
        popupContainer.layer.shadowColor = UIColor.black.cgColor
        popupContainer.layer.shadowOffset = CGSize(width: 0, height: 8)
        popupContainer.layer.shadowRadius = 24
        popupContainer.layer.shadowOpacity = 0.3
        popupContainer.translatesAutoresizingMaskIntoConstraints = false
        overlayView.addSubview(popupContainer)
        
        // Titolo principale con emoji
        let titleLabel = UILabel()
        titleLabel.text = "Ottimizzazione Spazio".loc
        titleLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        titleLabel.textColor = MOYAColors.uiElements
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(titleLabel)
        
        // Container per le opzioni
        let optionsStackView = UIStackView()
        optionsStackView.axis = .vertical
        optionsStackView.spacing = 16
        optionsStackView.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(optionsStackView)
        
        // Opzione 1: Pulizia Standard
        let standardOption = createOptionView(
            icon: "",
            title: "Pulizia Standard".loc,
            description: "• Elimina cache di rete e file temporanei\n• Pulisce thumbnail obsolete\n• Rimuove file orfani\n• Sicura e veloce".loc,
            buttonTitle: "Avvia Pulizia Standard".loc,
            buttonColor: MOYAColors.buttons,
            action: { [weak self] in
                overlayView.removeFromSuperview()
                self?.performStandardCleanup()
            }
        )
        optionsStackView.addArrangedSubview(standardOption)
        
        // Separatore elegante
        let separator = UIView()
        separator.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.2)
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.heightAnchor.constraint(equalToConstant: 1).isActive = true
        optionsStackView.addArrangedSubview(separator)
        
        // Opzione 2: Pulizia Aggressiva
        let aggressiveOption = createOptionView(
            icon: "",
            title: "Pulizia Aggressiva".loc,
            description: "• Tutto quello della pulizia standard\n• Ricomprimi foto con qualità ridotta (60%)\n• Pulizia cache sistema profonda\n• Massimo risparmio spazio (-70-80%)".loc,
            buttonTitle: "Avvia Pulizia Aggressiva".loc,
            buttonColor: UIColor.systemOrange,
            action: { [weak self] in
                overlayView.removeFromSuperview()
                self?.performAggressiveCleanup()
            }
        )
        optionsStackView.addArrangedSubview(aggressiveOption)
        
        // Pulsante chiudi
        let closeButton = UIButton(type: .system)
        closeButton.setTitle("Annulla", for: .normal)
        closeButton.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        closeButton.setTitleColor(MOYAColors.uiElements.withAlphaComponent(0.7), for: .normal)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.addTarget(self, action: #selector(dismissPopup(_:)), for: .touchUpInside)
        popupContainer.addSubview(closeButton)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            popupContainer.centerXAnchor.constraint(equalTo: overlayView.centerXAnchor),
            popupContainer.centerYAnchor.constraint(equalTo: overlayView.centerYAnchor),
            popupContainer.leadingAnchor.constraint(greaterThanOrEqualTo: overlayView.leadingAnchor, constant: 20),
            popupContainer.trailingAnchor.constraint(lessThanOrEqualTo: overlayView.trailingAnchor, constant: -20),
            popupContainer.widthAnchor.constraint(lessThanOrEqualToConstant: 380),
            
            titleLabel.topAnchor.constraint(equalTo: popupContainer.topAnchor, constant: 24),
            titleLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            optionsStackView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 24),
            optionsStackView.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            optionsStackView.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            closeButton.topAnchor.constraint(equalTo: optionsStackView.bottomAnchor, constant: 20),
            closeButton.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            closeButton.bottomAnchor.constraint(equalTo: popupContainer.bottomAnchor, constant: -20)
        ])
        
        // Aggiungi alla vista e anima
        view.addSubview(overlayView)
        
        // Animazione di apparizione
        popupContainer.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        popupContainer.alpha = 0
        overlayView.alpha = 0
        
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.2, options: .curveEaseOut) {
            overlayView.alpha = 1
            popupContainer.alpha = 1
            popupContainer.transform = .identity
        }
    }
    
    // Crea una vista opzione elegante
    private func createOptionView(icon: String, title: String, description: String, buttonTitle: String, buttonColor: UIColor, action: @escaping () -> Void) -> UIView {
        let container = UIView()
        container.backgroundColor = MOYAColors.texture.withAlphaComponent(0.3)
        container.layer.cornerRadius = 16
        container.layer.borderWidth = 1
        container.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.1).cgColor
        
        // Icon + Title container
        let headerStack = UIStackView()
        headerStack.axis = .horizontal
        headerStack.spacing = 12
        headerStack.alignment = .center
        headerStack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(headerStack)
        
        let iconLabel = UILabel()
        iconLabel.text = icon
        iconLabel.font = UIFont.systemFont(ofSize: 24)
        headerStack.addArrangedSubview(iconLabel)
        
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        titleLabel.textColor = MOYAColors.uiElements
        headerStack.addArrangedSubview(titleLabel)
        
        // Description
        let descLabel = UILabel()
        descLabel.text = description
        descLabel.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        descLabel.textColor = MOYAColors.uiElements.withAlphaComponent(0.8)
        descLabel.numberOfLines = 0
        descLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(descLabel)
        
        // Action button
        let actionButton = UIButton(type: .system)
        actionButton.setTitle(buttonTitle, for: .normal)
        actionButton.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        actionButton.setTitleColor(.white, for: .normal)
        actionButton.backgroundColor = buttonColor
        actionButton.layer.cornerRadius = 12
        actionButton.translatesAutoresizingMaskIntoConstraints = false
        actionButton.addAction(UIAction { _ in action() }, for: .touchUpInside)
        container.addSubview(actionButton)
        
        NSLayoutConstraint.activate([
            headerStack.topAnchor.constraint(equalTo: container.topAnchor, constant: 16),
            headerStack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            headerStack.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -16),
            
            descLabel.topAnchor.constraint(equalTo: headerStack.bottomAnchor, constant: 12),
            descLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            descLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            
            actionButton.topAnchor.constraint(equalTo: descLabel.bottomAnchor, constant: 16),
            actionButton.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            actionButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            actionButton.heightAnchor.constraint(equalToConstant: 44),
            actionButton.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -16)
        ])
        
        return container
    }
    
    @objc private func dismissPopup(_ sender: UIButton) {
        if let overlayView = sender.superview?.superview {
            UIView.animate(withDuration: 0.3) {
                overlayView.alpha = 0
            } completion: { _ in
                overlayView.removeFromSuperview()
            }
        }
    }

    // 🚀 VSCO-style: Calcola dettagliatamente lo spazio utilizzato
    private func calculateDetailedStorageUsage() -> (photos: String, thumbnails: String, systemCache: String, tempFiles: String, totalFreeable: String) {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let cachesDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let tempDirectory = FileManager.default.temporaryDirectory
        
        var photosSize: Int64 = 0
        var thumbnailsSize: Int64 = 0
        var systemCacheSize: Int64 = Int64(URLCache.shared.currentDiskUsage)
        var tempFilesSize: Int64 = 0
        
        do {
            // Calcola dimensioni foto nell'app
            let photoFiles = try FileManager.default.contentsOfDirectory(at: documentsDirectory, includingPropertiesForKeys: [.fileSizeKey])
                .filter { $0.pathExtension.lowercased() == "jpg" }
            
            for fileURL in photoFiles {
                if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    photosSize += Int64(size)
                }
            }
            
            // Calcola dimensioni cache thumbnails (stima)
            thumbnailsSize = 150 * 1024 * 1024 // Stima 150MB per thumbnails cache
            
            // Calcola file temporanei
            let tempFiles = try FileManager.default.contentsOfDirectory(at: tempDirectory, includingPropertiesForKeys: [.fileSizeKey])
            for fileURL in tempFiles {
                if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    tempFilesSize += Int64(size)
                }
            }
            
            // Calcola cache di sistema aggiuntive
            let cacheFiles = try FileManager.default.contentsOfDirectory(at: cachesDirectory, includingPropertiesForKeys: [.fileSizeKey])
            for fileURL in cacheFiles {
                if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    systemCacheSize += Int64(size)
                }
            }
        } catch {
            print("❌ Errore nel calcolare storage: \(error)")
        }
        
        let totalFreeable = thumbnailsSize + systemCacheSize + tempFilesSize
        
        return (
            photos: formatFileSize(photosSize),
            thumbnails: formatFileSize(thumbnailsSize),
            systemCache: formatFileSize(systemCacheSize),
            tempFiles: formatFileSize(tempFilesSize),
            totalFreeable: formatFileSize(totalFreeable)
        )
    }
    
    // 🚀 Pulizia Standard: Cache + File temporanei
    private func performStandardCleanup() {
        var totalFreed: Int64 = 0
        var operations: [String] = []
        
        // 1. Pulisci URLCache
        let urlCacheSize = Int64(URLCache.shared.currentDiskUsage)
        URLCache.shared.removeAllCachedResponses()
        totalFreed += urlCacheSize
        let networkCacheText = String(format: "Cache di rete: %@".loc, formatFileSize(urlCacheSize))
        operations.append(networkCacheText)
        
        // 2. Pulisci file temporanei
        let tempFreed = cleanTemporaryFiles()
        totalFreed += tempFreed
        let tempFilesText = String(format: "File temporanei: %@".loc, formatFileSize(tempFreed))
        operations.append(tempFilesText)
        
        // 3. Pulisci cache immagini in memoria (HomeViewController)
        cleanInMemoryImageCache()
        operations.append("Cache thumbnail: pulita".loc)
        
        // 4. Pulisci file orfani (usando la logica VSCO dal HomeViewController)
        let orphanFreed = cleanOrphanedImageFiles()
        totalFreed += orphanFreed
        let orphanFilesText = String(format: "File orfani: %@".loc, formatFileSize(orphanFreed))
        operations.append(orphanFilesText)
        
        showCleanupResultPopup(
            title: "Pulizia Standard Completata".loc,
            operations: operations,
            totalFreed: totalFreed,
            type: .standard
        )
    }
    
    // 🔥 Pulizia Aggressiva: Include ricompressione foto
    private func performAggressiveCleanup() {
        var totalFreed: Int64 = 0
        var operations: [String] = []
        
        // Tutte le operazioni della pulizia standard
        let urlCacheSize = Int64(URLCache.shared.currentDiskUsage)
        URLCache.shared.removeAllCachedResponses()
        totalFreed += urlCacheSize
        let networkCacheText = String(format: "Cache di rete: %@".loc, formatFileSize(urlCacheSize))
        operations.append(networkCacheText)
        
        let tempFreed = cleanTemporaryFiles()
        totalFreed += tempFreed
        let tempFilesText = String(format: "File temporanei: %@".loc, formatFileSize(tempFreed))
        operations.append(tempFilesText)
        
        cleanInMemoryImageCache()
        operations.append("Cache thumbnail: pulita".loc)
        
        let orphanFreed = cleanOrphanedImageFiles()
        totalFreed += orphanFreed
        let orphanFilesText = String(format: "File orfani: %@".loc, formatFileSize(orphanFreed))
        operations.append(orphanFilesText)
        
        // 🔥 AGGRESSIVO: Ricomprimi tutte le foto con qualità più bassa
        let compressionFreed = recompressAllPhotosWithLowerQuality()
        totalFreed += compressionFreed
        let photoCompressionText = String(format: "Ricompressione foto: %@".loc, formatFileSize(compressionFreed))
        operations.append(photoCompressionText)
        
        // 🔥 AGGRESSIVO: Pulisci cache di sistema più profonda
        let systemCacheFreed = cleanSystemCaches()
        totalFreed += systemCacheFreed
        let systemCacheText = String(format: "Cache sistema: %@".loc, formatFileSize(systemCacheFreed))
        operations.append(systemCacheText)
        
        showCleanupResultPopup(
            title: "Pulizia Aggressiva Completata".loc,
            operations: operations,
            totalFreed: totalFreed,
            type: .aggressive
        )
    }
    
    // Helper per formattare dimensioni file
    private func formatFileSize(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
    
    // Pulisci file temporanei
    private func cleanTemporaryFiles() -> Int64 {
        let tempDirectory = FileManager.default.temporaryDirectory
        var totalFreed: Int64 = 0
        
        do {
            let tempFiles = try FileManager.default.contentsOfDirectory(at: tempDirectory, includingPropertiesForKeys: [.fileSizeKey])
            for fileURL in tempFiles {
                do {
                    if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                        totalFreed += Int64(size)
                    }
                    try FileManager.default.removeItem(at: fileURL)
                } catch {
                    print("❌ Errore rimozione file temp: \(error)")
                }
            }
        } catch {
            print("❌ Errore accesso directory temp: \(error)")
        }
        
        return totalFreed
    }
    
    // Pulisci cache immagini in memoria
    private func cleanInMemoryImageCache() {
        // Invia notifica per pulire le cache del HomeViewController
        NotificationCenter.default.post(name: NSNotification.Name("CleanImageCaches"), object: nil)
    }
    
    // Pulisci file orfani (implementazione simile a HomeViewController)
    private func cleanOrphanedImageFiles() -> Int64 {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        var totalFreed: Int64 = 0
        
        do {
            // Ottieni i file salvati dall'utente
            let userDefaults = UserDefaults.standard
            let selectedImagesData = userDefaults.data(forKey: "selectedImagesData")
            var activeFiles = Set<String>()
            
            if let data = selectedImagesData {
                if let imageItems = try? JSONDecoder().decode([ImageItemProxy].self, from: data) {
                    activeFiles = Set(imageItems.map { $0.imagePath })
                }
            }
            
            // Trova e rimuovi file orfani
            let allFiles = try FileManager.default.contentsOfDirectory(at: documentsDirectory, includingPropertiesForKeys: [.fileSizeKey])
            let imageFiles = allFiles.filter { $0.pathExtension.lowercased() == "jpg" }
            
            for fileURL in imageFiles {
                let fileName = fileURL.lastPathComponent
                if !activeFiles.contains(fileName) {
                    do {
                        if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                            totalFreed += Int64(size)
                        }
                        try FileManager.default.removeItem(at: fileURL)
                    } catch {
                        print("❌ Errore rimozione file orfano: \(error)")
                    }
                }
            }
        } catch {
            print("❌ Errore pulizia file orfani: \(error)")
        }
        
        return totalFreed
    }
    
    // Ricomprimi tutte le foto con qualità più bassa
    private func recompressAllPhotosWithLowerQuality() -> Int64 {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        var totalFreed: Int64 = 0
        
        do {
            let imageFiles = try FileManager.default.contentsOfDirectory(at: documentsDirectory, includingPropertiesForKeys: [.fileSizeKey])
                .filter { $0.pathExtension.lowercased() == "jpg" }
            
            for fileURL in imageFiles {
                do {
                    // Dimensione originale
                    let originalSize = try fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                    
                    // Carica, ricomprimi e salva
                    if let image = UIImage(contentsOfFile: fileURL.path) {
                        // Applica compressione VSCO + qualità ridotta
                        let compressedImage = compressImageVSCOStyle(image)
                        if let compressedData = compressedImage.jpegData(compressionQuality: 0.6) { // Qualità molto ridotta
                            try compressedData.write(to: fileURL)
                            
                            // Calcola spazio liberato
                            let newSize = try fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                            totalFreed += Int64(originalSize - newSize)
                        }
                    }
                } catch {
                    print("❌ Errore ricompressione \(fileURL.lastPathComponent): \(error)")
                }
            }
        } catch {
            print("❌ Errore accesso file per ricompressione: \(error)")
        }
        
        return totalFreed
    }
    
    // Applica compressione VSCO-style (copia della logica da HomeViewController)
    private func compressImageVSCOStyle(_ image: UIImage) -> UIImage {
        let maxDimension: CGFloat = 2048
        let currentMax = max(image.size.width, image.size.height)
        
        if currentMax <= maxDimension {
            return image
        }
        
        let scale = maxDimension / currentMax
        let newSize = CGSize(
            width: round(image.size.width * scale),
            height: round(image.size.height * scale)
        )
        
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
    
    // Pulisci cache di sistema più profonde
    private func cleanSystemCaches() -> Int64 {
        let cachesDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        var totalFreed: Int64 = 0
        
        do {
            let cacheContents = try FileManager.default.contentsOfDirectory(at: cachesDirectory, includingPropertiesForKeys: [.fileSizeKey])
            
            for itemURL in cacheContents {
                do {
                    if let size = try? itemURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                        totalFreed += Int64(size)
                    }
                    try FileManager.default.removeItem(at: itemURL)
                } catch {
                    print("❌ Errore rimozione cache sistema: \(error)")
                }
            }
        } catch {
            print("❌ Errore accesso directory cache: \(error)")
        }
        
        return totalFreed
    }

    // Struct proxy per decodificare ImageItem senza dipendenze
    private struct ImageItemProxy: Codable {
        let imagePath: String
        let aspectRatio: CGFloat
    }

    // Mostra popup con risultati della pulizia
    private func showCleanupResultPopup(title: String, operations: [String], totalFreed: Int64, type: CleanupType) {
        let spaceFreedTemplate = "Spazio liberato: %@\n\n".loc
        var message = String(format: spaceFreedTemplate, formatFileSize(totalFreed))
        message += "Operazioni eseguite:\n".loc
        message += operations.map { "• \($0)" }.joined(separator: "\n")
        
        if type == .aggressive {
            message += "\n\n⚠️ La qualità delle foto è stata ridotta per massimizzare il risparmio di spazio.".loc
        }
        
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    private enum CleanupType {
        case standard, aggressive
    }

    private func performCacheCleanup() {
        let cacheSize = URLCache.shared.currentDiskUsage
        URLCache.shared.removeAllCachedResponses()
        showAlert(title: "Cache Pulita".loc, message: "Sono stati liberati ".loc + "\(ByteCountFormatter.string(fromByteCount: Int64(cacheSize), countStyle: .file))")
    }

    private func sendFeedback() {
        if MFMailComposeViewController.canSendMail() {
            let mailComposer = MFMailComposeViewController()
            mailComposer.mailComposeDelegate = self
            mailComposer.setToRecipients(["aldosimone@live.com"])
            mailComposer.setSubject("Feedback Simple Camera")
            mailComposer.setMessageBody("Ciao Aldo,\n\n", isHTML: false)
            present(mailComposer, animated: true)
        } else {
            showAlert(title: "Email non configurata".loc, message: "Configura un account email nelle Impostazioni per inviare feedback.".loc)
        }
    }

    private func openInstagram() {
        let instagramURL = URL(string: "instagram://user?username=moya.film")!
        let webURL = URL(string: "https://instagram.com/moya.film")!

        if UIApplication.shared.canOpenURL(instagramURL) {
            UIApplication.shared.open(instagramURL)
        } else {
            UIApplication.shared.open(webURL)
        }
    }

    private func changeLanguage() {
        // Apri direttamente le impostazioni di iOS per l'app
        if let url = URL(string: UIApplication.openSettingsURLString) {
            if UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
            } else {
                showAlert(title: "Impossibile aprire impostazioni".loc, message: "Non è stato possibile aprire le impostazioni di sistema.".loc)
            }
        }
    }

    private func openPrivacyPolicy() {
        // URL della privacy policy - IMPORTANTE: Sostituisci con il tuo URL reale
        // Esempio: https://your-domain.com/privacy-policy
        let privacyURL = URL(string: "https://moyafilm.it/privacy")!
        
        if UIApplication.shared.canOpenURL(privacyURL) {
            UIApplication.shared.open(privacyURL)
        } else {
            showAlert(title: "Errore".loc, message: "Impossibile aprire la Privacy Policy. Verifica la connessione internet.".loc)
        }
    }

    private func openTermsOfUse() {
        // URL dei termini di utilizzo - IMPORTANTE: Sostituisci con il tuo URL reale  
        // Esempio: https://your-domain.com/terms-of-use
        // In alternativa, puoi usare i Terms of Use standard di Apple
        let termsURL = URL(string: "https://moyafilm.it/terms")!
        
        if UIApplication.shared.canOpenURL(termsURL) {
            UIApplication.shared.open(termsURL)
        } else {
            showAlert(title: "Errore".loc, message: "Impossibile aprire i Termini di Utilizzo. Verifica la connessione internet.".loc)
        }
    }

    private func setLanguage(_ code: String) {
        UserDefaults.standard.set([code], forKey: "AppleLanguages")
        UserDefaults.standard.synchronize()
        showAlert(title: "Lingua Cambiata".loc, message: "Riavvia l'app per applicare la nuova lingua.".loc)
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        present(alert, animated: true)
    }

    // MARK: - Premium Banner
    private func createPremiumBanner() -> UIView {
        let bannerContainer = UIView()
        bannerContainer.translatesAutoresizingMaskIntoConstraints = false
        bannerContainer.backgroundColor = .clear

        // Immagine di sfondo dagli asset
        let bgImageView = UIImageView()
        bgImageView.translatesAutoresizingMaskIntoConstraints = false
        bgImageView.image = UIImage(named: "premium_bg") // Sostituisci con il nome effettivo dell'immagine negli asset
        bgImageView.contentMode = .scaleAspectFill
        bgImageView.clipsToBounds = true
        bgImageView.layer.cornerRadius = 18
        bannerContainer.addSubview(bgImageView)

        // Gradient overlay opzionale sopra l'immagine
        let gradientLayer = CAGradientLayer()
        gradientLayer.colors = [
            MOYAColors.buttons.withAlphaComponent(0.2).cgColor,
            MOYAColors.uiElements.withAlphaComponent(0.2).cgColor
        ]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0)
        gradientLayer.cornerRadius = 18
        // Il gradientLayer sarà aggiunto dopo aver impostato il frame

        // Contenuto
        let contentView = UIView()
        contentView.translatesAutoresizingMaskIntoConstraints = false
        contentView.backgroundColor = .clear
        bannerContainer.addSubview(contentView)

        // Scritta motivazionale ben visibile e centrata
        let promoLabel = UILabel()
        promoLabel.text = "premium_banner_message".loc
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 22) {
            promoLabel.font = playfairFont
        } else if let playfairFont = UIFont(name: "Playfair Display-Bold", size: 22) {
            promoLabel.font = playfairFont
        } else {
            promoLabel.font = UIFont.systemFont(ofSize: 22, weight: .bold)
        }
        promoLabel.textColor = .white
        promoLabel.textAlignment = .center
        promoLabel.numberOfLines = 0
        promoLabel.minimumScaleFactor = 0.7
        promoLabel.adjustsFontSizeToFitWidth = true
        promoLabel.translatesAutoresizingMaskIntoConstraints = false
        // Shadow per contrasto
        promoLabel.layer.shadowColor = UIColor.black.cgColor
        promoLabel.layer.shadowOffset = CGSize(width: 0, height: 1)
        promoLabel.layer.shadowRadius = 2
        promoLabel.layer.shadowOpacity = 0.35
        promoLabel.layer.masksToBounds = false
        contentView.addSubview(promoLabel)

        // Bottone "Scopri"
        let ctaButton = UIButton(type: .system)
        ctaButton.setTitle("Discover".loc, for: .normal)
        ctaButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        ctaButton.setTitleColor(MOYAColors.uiElements, for: .normal)
        ctaButton.backgroundColor = .white
        ctaButton.layer.cornerRadius = 12
        ctaButton.translatesAutoresizingMaskIntoConstraints = false
        ctaButton.addTarget(self, action: #selector(premiumButtonTapped), for: .touchUpInside)
        contentView.addSubview(ctaButton)

        // Layout
        NSLayoutConstraint.activate([
            // bgImageView copre tutto il banner
            bgImageView.topAnchor.constraint(equalTo: bannerContainer.topAnchor),
            bgImageView.leadingAnchor.constraint(equalTo: bannerContainer.leadingAnchor),
            bgImageView.trailingAnchor.constraint(equalTo: bannerContainer.trailingAnchor),
            bgImageView.bottomAnchor.constraint(equalTo: bannerContainer.bottomAnchor),

            contentView.topAnchor.constraint(equalTo: bannerContainer.topAnchor, constant: 0),
            contentView.leadingAnchor.constraint(equalTo: bannerContainer.leadingAnchor, constant: 0),
            contentView.trailingAnchor.constraint(equalTo: bannerContainer.trailingAnchor, constant: 0),
            contentView.bottomAnchor.constraint(equalTo: bannerContainer.bottomAnchor, constant: 0),

            // promoLabel centrato e con padding laterale
            promoLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor, constant: -6),
            promoLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 18),
            promoLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -18),

            ctaButton.topAnchor.constraint(equalTo: promoLabel.bottomAnchor, constant: 18),
            ctaButton.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            ctaButton.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -18),
            ctaButton.widthAnchor.constraint(equalToConstant: 110),
            ctaButton.heightAnchor.constraint(equalToConstant: 44)
        ])

        // Gradient overlay sopra l'immagine
        DispatchQueue.main.async {
            gradientLayer.frame = bannerContainer.bounds
            if let sublayers = bannerContainer.layer.sublayers, sublayers.count > 0 {
                bannerContainer.layer.insertSublayer(gradientLayer, above: sublayers[0])
            } else {
                bannerContainer.layer.insertSublayer(gradientLayer, at: 0)
            }
        }

        bannerContainer.layer.cornerRadius = 18
        bannerContainer.layer.masksToBounds = true
        bannerContainer.layer.shadowColor = UIColor.black.cgColor
        bannerContainer.layer.shadowOffset = CGSize(width: 0, height: 2)
        bannerContainer.layer.shadowRadius = 6
        bannerContainer.layer.shadowOpacity = 0.15

        return bannerContainer
    }

    @objc private func premiumButtonTapped() {
        showMOYAPremiumPopup()
    }
    
    // MARK: - Public Premium Methods
    
    func showPremiumViewController() {
        showMOYAPremiumPopup()
    }
    
    // MARK: - MOYA Style Premium Popup
    
    private func showMOYARestorePurchasesPopup() {
        // Backdrop con blur
        let backdrop = UIView(frame: view.bounds)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        backdrop.alpha = 0
        
        // Blur effect
        let blurEffect = UIBlurEffect(style: ThemeManager.shared.isDarkMode ? .systemMaterialDark : .systemMaterial)
        let blurView = UIVisualEffectView(effect: blurEffect)
        blurView.frame = backdrop.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backdrop.addSubview(blurView)
        
        view.addSubview(backdrop)
        premiumPopupBackdrop = backdrop
        
        // Container del popup
        let popupContainer = UIView()
        popupContainer.backgroundColor = MOYAColors.texture
        popupContainer.layer.cornerRadius = 20
        popupContainer.layer.shadowColor = UIColor.black.cgColor
        popupContainer.layer.shadowOffset = CGSize(width: 0, height: 10)
        popupContainer.layer.shadowRadius = 20
        popupContainer.layer.shadowOpacity = 0.3
        popupContainer.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(popupContainer)
        
        // Icona di ripristino
        let restoreIcon = UILabel()
        restoreIcon.text = "🔄"
        restoreIcon.font = UIFont.systemFont(ofSize: 40)
        restoreIcon.textAlignment = .center
        restoreIcon.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(restoreIcon)
        
        // Titolo
        let titleLabel = UILabel()
        titleLabel.text = "Ripristina Acquisti".loc
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 24) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        }
        titleLabel.textColor = MOYAColors.titleText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(titleLabel)
        
        // Messaggio
        let messageLabel = UILabel()
        messageLabel.text = "Ripristina i tuoi acquisti precedenti collegati al tuo account Apple ID.".loc
        messageLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        messageLabel.textColor = MOYAColors.uiElements
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(messageLabel)
        
        // Bottone Ripristina (ora centrato)
        let restoreButton = createCenteredButton(
            title: "🔄 Ripristina Acquisti".loc,
            isHighlighted: true
        )
        restoreButton.addTarget(self, action: #selector(performRestorePurchases), for: .touchUpInside)
        popupContainer.addSubview(restoreButton)
        
        // Bottone Annulla
        let cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla".loc, for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        cancelButton.setTitleColor(MOYAColors.uiElements.withAlphaComponent(0.7), for: .normal)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.addTarget(self, action: #selector(dismissPremiumPopup), for: .touchUpInside)
        popupContainer.addSubview(cancelButton)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            // Popup container
            popupContainer.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            popupContainer.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            popupContainer.widthAnchor.constraint(equalToConstant: 320),
            
            // Restore icon
            restoreIcon.topAnchor.constraint(equalTo: popupContainer.topAnchor, constant: 24),
            restoreIcon.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            
            // Title
            titleLabel.topAnchor.constraint(equalTo: restoreIcon.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Message
            messageLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            messageLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            messageLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Restore button
            restoreButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 24),
            restoreButton.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            restoreButton.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            restoreButton.heightAnchor.constraint(equalToConstant: 56),
            
            // Cancel button
            cancelButton.topAnchor.constraint(equalTo: restoreButton.bottomAnchor, constant: 16),
            cancelButton.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            cancelButton.bottomAnchor.constraint(equalTo: popupContainer.bottomAnchor, constant: -20),
            cancelButton.heightAnchor.constraint(equalToConstant: 44)
        ])
        
        // Animazione di entrata
        popupContainer.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: []) {
            backdrop.alpha = 1
            popupContainer.transform = .identity
        }
        
        // Tap per chiudere
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissPremiumPopup))
        backdrop.addGestureRecognizer(tapGesture)
    }
    
    @objc private func performRestorePurchases() {
        dismissPremiumPopup()
        
        // Mostra un loading indicator con opzione di cancellazione
        let loadingAlert = UIAlertController(title: "Ripristino in corso...".loc, message: nil, preferredStyle: .alert)
        
        // Aggiungi bottone Annulla
        loadingAlert.addAction(UIAlertAction(title: "Annulla".loc, style: .cancel) { _ in
            // L'utente ha cancellato, non mostrare il popup di successo
        })
        
        present(loadingAlert, animated: true)
        
        Task {
            let success = await StoreKitManager.shared.restorePurchases()
            await MainActor.run {
                // Controlla se il loading alert è ancora visibile prima di mostrare il risultato
                if self.presentedViewController == loadingAlert {
                    loadingAlert.dismiss(animated: true) {
                        if success {
                            self.showMOYASuccessPopup(
                                title: "Ripristino Completato".loc,
                                message: "I tuoi acquisti sono stati ripristinati con successo.".loc,
                                icon: "✅"
                            )
                        } else {
                            self.showMOYAErrorPopup(
                                title: "Errore".loc,
                                message: "Nessun acquisto trovato per questo account.".loc,
                                icon: "ℹ️"
                            )
                        }
                    }
                }
            }
        }
    }
    
    private func showMOYAErrorPopup(title: String, message: String, icon: String) {
        // Backdrop con blur
        let backdrop = UIView(frame: view.bounds)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        backdrop.alpha = 0
        
        // Blur effect
        let blurEffect = UIBlurEffect(style: ThemeManager.shared.isDarkMode ? .systemMaterialDark : .systemMaterial)
        let blurView = UIVisualEffectView(effect: blurEffect)
        blurView.frame = backdrop.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backdrop.addSubview(blurView)
        
        view.addSubview(backdrop)
        
        // Container del popup
        let popupContainer = UIView()
        popupContainer.backgroundColor = MOYAColors.texture
        popupContainer.layer.cornerRadius = 20
        popupContainer.layer.shadowColor = UIColor.black.cgColor
        popupContainer.layer.shadowOffset = CGSize(width: 0, height: 10)
        popupContainer.layer.shadowRadius = 20
        popupContainer.layer.shadowOpacity = 0.3
        popupContainer.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(popupContainer)
        
        // Icona di info
        let infoIcon = UILabel()
        infoIcon.text = icon
        infoIcon.font = UIFont.systemFont(ofSize: 50)
        infoIcon.textAlignment = .center
        infoIcon.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(infoIcon)
        
        // Titolo
        let titleLabel = UILabel()
        titleLabel.text = title
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 24) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        }
        titleLabel.textColor = MOYAColors.titleText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(titleLabel)
        
        // Messaggio
        let messageLabel = UILabel()
        messageLabel.text = message
        messageLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        messageLabel.textColor = MOYAColors.uiElements
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(messageLabel)
        
        // Bottone OK (ora centrato)
        let okButton = createCenteredButton(
            title: "OK".loc,
            isHighlighted: false
        )
        okButton.addTarget(self, action: #selector(dismissErrorPopup(_:)), for: .touchUpInside)
        popupContainer.addSubview(okButton)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            // Popup container
            popupContainer.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            popupContainer.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            popupContainer.widthAnchor.constraint(equalToConstant: 300),
            
            // Info icon
            infoIcon.topAnchor.constraint(equalTo: popupContainer.topAnchor, constant: 24),
            infoIcon.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            
            // Title
            titleLabel.topAnchor.constraint(equalTo: infoIcon.bottomAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Message
            messageLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            messageLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            messageLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // OK button
            okButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 24),
            okButton.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            okButton.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            okButton.heightAnchor.constraint(equalToConstant: 50),
            okButton.bottomAnchor.constraint(equalTo: popupContainer.bottomAnchor, constant: -20)
        ])
        
        // Animazione di entrata
        popupContainer.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: []) {
            backdrop.alpha = 1
            popupContainer.transform = .identity
        }
        
        // Salva il riferimento per la dismissione
        backdrop.tag = 998
        
        // Auto-dismiss dopo 4 secondi per i messaggi di errore
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
            self.dismissErrorPopupByTag()
        }
    }
    
    @objc private func dismissErrorPopup(_ sender: UIButton) {
        dismissErrorPopupByTag()
    }
    
    private func dismissErrorPopupByTag() {
        guard let backdrop = view.subviews.first(where: { $0.tag == 998 }) else { return }
        
        UIView.animate(withDuration: 0.25, animations: {
            backdrop.alpha = 0
            backdrop.subviews.last?.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        }) { _ in
            backdrop.removeFromSuperview()
        }
    }
    
    private func showMOYASuccessPopup(title: String, message: String, icon: String) {
        // Backdrop con blur
        let backdrop = UIView(frame: view.bounds)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        backdrop.alpha = 0
        
        // Blur effect
        let blurEffect = UIBlurEffect(style: ThemeManager.shared.isDarkMode ? .systemMaterialDark : .systemMaterial)
        let blurView = UIVisualEffectView(effect: blurEffect)
        blurView.frame = backdrop.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backdrop.addSubview(blurView)
        
        view.addSubview(backdrop)
        
        // Container del popup
        let popupContainer = UIView()
        popupContainer.backgroundColor = MOYAColors.texture
        popupContainer.layer.cornerRadius = 20
        popupContainer.layer.shadowColor = UIColor.black.cgColor
        popupContainer.layer.shadowOffset = CGSize(width: 0, height: 10)
        popupContainer.layer.shadowRadius = 20
        popupContainer.layer.shadowOpacity = 0.3
        popupContainer.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(popupContainer)
        
        // Icona di successo
        let successIcon = UILabel()
        successIcon.text = icon
        successIcon.font = UIFont.systemFont(ofSize: 50)
        successIcon.textAlignment = .center
        successIcon.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(successIcon)
        
        // Titolo
        let titleLabel = UILabel()
        titleLabel.text = title
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 24) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        }
        titleLabel.textColor = MOYAColors.titleText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(titleLabel)
        
        // Messaggio
        let messageLabel = UILabel()
        messageLabel.text = message
        messageLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        messageLabel.textColor = MOYAColors.uiElements
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(messageLabel)
        
        // Bottone OK (ora centrato)
        let okButton = createCenteredButton(
            title: "OK".loc,
            isHighlighted: true
        )
        okButton.addTarget(self, action: #selector(dismissSuccessPopup(_:)), for: .touchUpInside)
        popupContainer.addSubview(okButton)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            // Popup container
            popupContainer.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            popupContainer.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            popupContainer.widthAnchor.constraint(equalToConstant: 300),
            
            // Success icon
            successIcon.topAnchor.constraint(equalTo: popupContainer.topAnchor, constant: 24),
            successIcon.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            
            // Title
            titleLabel.topAnchor.constraint(equalTo: successIcon.bottomAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Message
            messageLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            messageLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            messageLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // OK button
            okButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 24),
            okButton.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            okButton.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            okButton.heightAnchor.constraint(equalToConstant: 50),
            okButton.bottomAnchor.constraint(equalTo: popupContainer.bottomAnchor, constant: -20)
        ])
        
        // Animazione di entrata
        popupContainer.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: []) {
            backdrop.alpha = 1
            popupContainer.transform = .identity
        }
        
        // Salva il riferimento per la dismissione
        backdrop.tag = 999
        
        // Auto-dismiss dopo 3 secondi
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            self.dismissSuccessPopupByTag()
        }
    }
    
    @objc private func dismissSuccessPopup(_ sender: UIButton) {
        dismissSuccessPopupByTag()
    }
    
    private func dismissSuccessPopupByTag() {
        guard let backdrop = view.subviews.first(where: { $0.tag == 999 }) else { return }
        
        UIView.animate(withDuration: 0.25, animations: {
            backdrop.alpha = 0
            backdrop.subviews.last?.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        }) { _ in
            backdrop.removeFromSuperview()
        }
    }
    
    private func showMOYAPremiumPopup() {
        // Backdrop con blur
        let backdrop = UIView(frame: view.bounds)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        backdrop.alpha = 0
        
        // Blur effect
        let blurEffect = UIBlurEffect(style: ThemeManager.shared.isDarkMode ? .systemMaterialDark : .systemMaterial)
        let blurView = UIVisualEffectView(effect: blurEffect)
        blurView.frame = backdrop.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backdrop.addSubview(blurView)
        
        view.addSubview(backdrop)
        premiumPopupBackdrop = backdrop
        
        // Container del popup
        let popupContainer = UIView()
        popupContainer.backgroundColor = MOYAColors.texture
        popupContainer.layer.cornerRadius = 20
        popupContainer.layer.shadowColor = UIColor.black.cgColor
        popupContainer.layer.shadowOffset = CGSize(width: 0, height: 10)
        popupContainer.layer.shadowRadius = 20
        popupContainer.layer.shadowOpacity = 0.3
        popupContainer.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(popupContainer)
        
        // Icona premium
        let premiumIcon = UILabel()
        premiumIcon.text = "🌟"
        premiumIcon.font = UIFont.systemFont(ofSize: 40)
        premiumIcon.textAlignment = .center
        premiumIcon.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(premiumIcon)
        
        // Titolo
        let titleLabel = UILabel()
        titleLabel.text = "Premium".loc
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 24) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        }
        titleLabel.textColor = MOYAColors.titleText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(titleLabel)
        
        // Messaggio
        let messageLabel = UILabel()
        messageLabel.text = "Sblocca tutte le funzionalità premium di moya:\n\n• Filtri live in tempo reale nella fotocamera\n• Collezioni di filtri professionali\n• Rimozione di tutte le pubblicità\n\nPer un'esperienza fotografica senza interruzioni.".loc
        messageLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        messageLabel.textColor = MOYAColors.uiElements
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(messageLabel)
        
        // Bottone Mensile
        let monthlyButton = createPremiumButton(
            title: "📱 Sottoscrizione Mensile".loc,
            subtitle: "€1,00/" + "mese".loc,
            additionalInfo: "Si rinnova automaticamente ogni mese".loc,
            isHighlighted: false
        )
        monthlyButton.addTarget(self, action: #selector(monthlyButtonTapped), for: .touchUpInside)
        popupContainer.addSubview(monthlyButton)
        
        // Bottone Annuale (evidenziato)
        let yearlyButton = createPremiumButton(
            title: "💎 Sottoscrizione Annuale".loc,
            subtitle: "€10,00/" + "anno".loc,
            additionalInfo: "Si rinnova automaticamente ogni anno".loc,
            isHighlighted: true
        )
        yearlyButton.addTarget(self, action: #selector(yearlyButtonTapped), for: .touchUpInside)
        popupContainer.addSubview(yearlyButton)
        
        // Container per i link privacy e termini
        let linksContainer = UIStackView()
        linksContainer.axis = .horizontal
        linksContainer.distribution = .fillEqually
        linksContainer.spacing = 16
        linksContainer.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(linksContainer)
        
        // Bottone Privacy Policy
        let privacyButton = UIButton(type: .system)
        privacyButton.setTitle("Privacy Policy".loc, for: .normal)
        privacyButton.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        privacyButton.setTitleColor(MOYAColors.uiElements.withAlphaComponent(0.8), for: .normal)
        privacyButton.addTarget(self, action: #selector(openPrivacyPolicyFromPopup), for: .touchUpInside)
        linksContainer.addArrangedSubview(privacyButton)
        
        // Bottone Terms of Use
        let termsButton = UIButton(type: .system)
        termsButton.setTitle("Termini di Utilizzo".loc, for: .normal)
        termsButton.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        termsButton.setTitleColor(MOYAColors.uiElements.withAlphaComponent(0.8), for: .normal)
        termsButton.addTarget(self, action: #selector(openTermsOfUseFromPopup), for: .touchUpInside)
        linksContainer.addArrangedSubview(termsButton)
        
        // Bottone Annulla
        let cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla".loc, for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        cancelButton.setTitleColor(MOYAColors.uiElements.withAlphaComponent(0.7), for: .normal)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.addTarget(self, action: #selector(dismissPremiumPopup), for: .touchUpInside)
        popupContainer.addSubview(cancelButton)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            // Popup container
            popupContainer.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            popupContainer.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            popupContainer.widthAnchor.constraint(equalToConstant: 320),
            
            // Premium icon
            premiumIcon.topAnchor.constraint(equalTo: popupContainer.topAnchor, constant: 24),
            premiumIcon.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            
            // Title
            titleLabel.topAnchor.constraint(equalTo: premiumIcon.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Message
            messageLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            messageLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            messageLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Monthly button
            monthlyButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 24),
            monthlyButton.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            monthlyButton.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            monthlyButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 85), // Aumentato da 75 a 85 per 3 righe
            
            // Yearly button
            yearlyButton.topAnchor.constraint(equalTo: monthlyButton.bottomAnchor, constant: 12),
            yearlyButton.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            yearlyButton.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            yearlyButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 85), // Aumentato da 75 a 85 per 3 righe
            
            // Links container
            linksContainer.topAnchor.constraint(equalTo: yearlyButton.bottomAnchor, constant: 16),
            linksContainer.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            linksContainer.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            linksContainer.heightAnchor.constraint(equalToConstant: 30),
            
            // Cancel button
            cancelButton.topAnchor.constraint(equalTo: linksContainer.bottomAnchor, constant: 16),
            cancelButton.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            cancelButton.bottomAnchor.constraint(equalTo: popupContainer.bottomAnchor, constant: -20),
            cancelButton.heightAnchor.constraint(equalToConstant: 44)
        ])
        
        // Animazione di entrata
        popupContainer.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: []) {
            backdrop.alpha = 1
            popupContainer.transform = .identity
        }
        
        // Tap per chiudere
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissPremiumPopup))
        backdrop.addGestureRecognizer(tapGesture)
    }
    
    private func createPremiumButton(title: String, subtitle: String?, additionalInfo: String? = nil, isHighlighted: Bool) -> UIButton {
        let button = UIButton(type: .custom)
        button.backgroundColor = isHighlighted ? MOYAColors.buttons : MOYAColors.background
        button.layer.cornerRadius = 16
        button.layer.borderWidth = isHighlighted ? 0 : 1.5
        button.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.3).cgColor
        button.translatesAutoresizingMaskIntoConstraints = false
        
        // Container principale per tutto il contenuto
        let mainContainer = UIView()
        mainContainer.isUserInteractionEnabled = false
        mainContainer.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(mainContainer)
        
        // Container per emoji e testo (orizzontale)
        let contentContainer = UIStackView()
        contentContainer.axis = .horizontal
        contentContainer.spacing = 8
        contentContainer.alignment = .center
        contentContainer.distribution = .fill // Aggiungiamo distribution per gestire meglio lo spazio
        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        mainContainer.addSubview(contentContainer)
        
        // Emoji separata (se presente nel titolo)
        if title.contains("💎") || title.contains("📱") || title.contains("🔄") {
            let emojiLabel = UILabel()
            let emoji = title.contains("💎") ? "💎" : (title.contains("📱") ? "📱" : "🔄")
            emojiLabel.text = emoji
            emojiLabel.font = UIFont.systemFont(ofSize: 20)
            emojiLabel.translatesAutoresizingMaskIntoConstraints = false
            emojiLabel.setContentHuggingPriority(.required, for: .horizontal) // Emoji mantiene la sua dimensione
            emojiLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
            contentContainer.addArrangedSubview(emojiLabel)
        }
        
        // Container per il testo (verticale)
        let textStack = UIStackView()
        textStack.axis = .vertical
        textStack.spacing = 4 // Aumentato da 2 a 4 per più spazio tra titolo e sottotitolo
        textStack.alignment = .leading
        textStack.distribution = .fillProportionally
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal) // Il testo può espandersi
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textStack.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addArrangedSubview(textStack)
        
        // Titolo principale (senza emoji)
        let titleLabel = UILabel()
        let cleanTitle = title.replacingOccurrences(of: "💎 ", with: "").replacingOccurrences(of: "📱 ", with: "").replacingOccurrences(of: "🔄 ", with: "")
        titleLabel.text = cleanTitle
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold) // Ripristinato a 16 da 15
        titleLabel.textColor = isHighlighted ? .white : MOYAColors.uiElements
        titleLabel.numberOfLines = 2 // Permetti 2 linee per il titolo
        titleLabel.adjustsFontSizeToFitWidth = false // Disabilitiamo la riduzione automatica
        titleLabel.lineBreakMode = .byWordWrapping
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal) // Può espandersi orizzontalmente
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        textStack.addArrangedSubview(titleLabel)
        
        // Sottotitolo se presente (prezzo)
        if let subtitle = subtitle {
            let subtitleLabel = UILabel()
            subtitleLabel.text = subtitle
            subtitleLabel.font = UIFont.systemFont(ofSize: 15, weight: .bold) // Font più grande e bold per il prezzo
            subtitleLabel.textColor = isHighlighted ? UIColor.white : MOYAColors.buttons
            subtitleLabel.numberOfLines = 1
            subtitleLabel.lineBreakMode = .byTruncatingTail
            subtitleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
            subtitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
            textStack.addArrangedSubview(subtitleLabel)
        }
        
        // Informazioni aggiuntive se presenti
        if let additionalInfo = additionalInfo {
            let additionalLabel = UILabel()
            additionalLabel.text = additionalInfo
            additionalLabel.font = UIFont.systemFont(ofSize: 12, weight: .medium) // Font più piccolo per info aggiuntive
            additionalLabel.textColor = isHighlighted ? UIColor.white.withAlphaComponent(0.85) : MOYAColors.uiElements.withAlphaComponent(0.7)
            additionalLabel.numberOfLines = 2
            additionalLabel.lineBreakMode = .byWordWrapping
            additionalLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
            additionalLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            additionalLabel.translatesAutoresizingMaskIntoConstraints = false
            textStack.addArrangedSubview(additionalLabel)
        }
        
        // Layout constraints
        NSLayoutConstraint.activate([
            mainContainer.topAnchor.constraint(equalTo: button.topAnchor, constant: 12),
            mainContainer.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 12), // Ridotto da 16 a 12
            mainContainer.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -12), // Ridotto da -16 a -12
            mainContainer.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -12),
            
            contentContainer.topAnchor.constraint(equalTo: mainContainer.topAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: mainContainer.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: mainContainer.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: mainContainer.bottomAnchor)
        ])
        
        // Effetto di feedback al tocco
        button.addTarget(self, action: #selector(buttonTouchDown(_:)), for: .touchDown)
        button.addTarget(self, action: #selector(buttonTouchUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        
        return button
    }
    
    // Metodo per creare bottoni con contenuto centrato (per restore purchases, OK buttons, etc.)
    private func createCenteredButton(title: String, isHighlighted: Bool) -> UIButton {
        let button = UIButton(type: .custom)
        button.backgroundColor = isHighlighted ? MOYAColors.buttons : MOYAColors.background
        button.layer.cornerRadius = 16
        button.layer.borderWidth = isHighlighted ? 0 : 1.5
        button.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.3).cgColor
        button.translatesAutoresizingMaskIntoConstraints = false
        
        // Container principale centrato
        let mainContainer = UIView()
        mainContainer.isUserInteractionEnabled = false
        mainContainer.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(mainContainer)
        
        // Label del titolo centrata
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = isHighlighted ? .white : MOYAColors.uiElements
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 1
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        mainContainer.addSubview(titleLabel)
        
        // Layout constraints per centrare completamente
        NSLayoutConstraint.activate([
            mainContainer.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 16),
            mainContainer.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -16),
            mainContainer.topAnchor.constraint(equalTo: button.topAnchor, constant: 12),
            mainContainer.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -12),
            
            titleLabel.centerXAnchor.constraint(equalTo: mainContainer.centerXAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: mainContainer.centerYAnchor),
            titleLabel.leadingAnchor.constraint(greaterThanOrEqualTo: mainContainer.leadingAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: mainContainer.trailingAnchor)
        ])
        
        // Effetto di feedback al tocco
        button.addTarget(self, action: #selector(buttonTouchDown(_:)), for: .touchDown)
        button.addTarget(self, action: #selector(buttonTouchUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        
        return button
    }
    
    @objc private func buttonTouchDown(_ sender: UIButton) {
        UIView.animate(withDuration: 0.1) {
            sender.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }
    }
    
    @objc private func buttonTouchUp(_ sender: UIButton) {
        UIView.animate(withDuration: 0.1) {
            sender.transform = .identity
        }
    }
    
    @objc private func monthlyButtonTapped() {
        dismissPremiumPopup()
        purchaseMonthlySubscription()
    }
    
    @objc private func yearlyButtonTapped() {
        dismissPremiumPopup()
        purchaseYearlySubscription()
    }
    
    @objc private func dismissPremiumPopup() {
        guard let backdrop = premiumPopupBackdrop else { return }
        
        UIView.animate(withDuration: 0.25, animations: {
            backdrop.alpha = 0
            backdrop.subviews.last?.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        }) { _ in
            backdrop.removeFromSuperview()
            self.premiumPopupBackdrop = nil
        }
    }
    
    @objc private func openPrivacyPolicyFromPopup() {
        dismissPremiumPopup()
        openPrivacyPolicy()
    }
    
    @objc private func openTermsOfUseFromPopup() {
        dismissPremiumPopup()
        openTermsOfUse()
    }
    
    private func purchaseMonthlySubscription() {
        Task {
            await StoreKitManager.shared.purchaseMonthly()
        }
    }
    
    private func purchaseYearlySubscription() {
        Task {
            await StoreKitManager.shared.purchaseYearly()
        }
    }
    
    @objc private func purchaseCompleted(_ notification: Notification) {
        guard let productID = notification.userInfo?["productID"] as? String else { return }
        
        let message = productID.contains("monthly") ? 
            "Abbonamento mensile attivato con successo!".loc :
            "Abbonamento annuale attivato con successo!".loc
            
        showAlert(title: "Acquisto Completato".loc, message: message)
    }
    
    @objc private func purchaseFailed(_ notification: Notification) {
        let errorMessage = notification.userInfo?["error"] as? String ?? "Errore sconosciuto".loc
        showAlert(title: "Errore Acquisto".loc, message: errorMessage)
    }
    
    @objc private func showPremiumFromCameraNotification() {
        // Mostra il popup premium quando richiesto dalla camera
        DispatchQueue.main.async { [weak self] in
            self?.showMOYAPremiumPopup()
        }
    }
    
    // MARK: - Debug Methods
    #if DEBUG
    private func enableDebugMode() {
        // Aggiungi un pulsante nascosto per il debug (triple tap)
        let debugGesture = UITapGestureRecognizer(target: self, action: #selector(handleDebugTripleTap))
        debugGesture.numberOfTapsRequired = 3
        titleLabel.addGestureRecognizer(debugGesture)
        titleLabel.isUserInteractionEnabled = true
    }
    
    @objc private func handleDebugTripleTap() {
        let alert = UIAlertController(
            title: "Debug StoreKit",
            message: "Scegli un'azione di debug",
            preferredStyle: .actionSheet
        )
        
        alert.addAction(UIAlertAction(title: "Reset Premium Status", style: .destructive) { _ in
            UserDefaults.standard.set(false, forKey: "isPremiumUser")
            UserDefaults.standard.synchronize()
            self.showAlert(title: "Debug", message: "Premium status reset")
        })
        
        alert.addAction(UIAlertAction(title: "Test Error Popup", style: .default) { _ in
            self.showMOYAErrorPopup(
                title: "Errore".loc,
                message: "Nessun acquisto trovato per questo account.".loc,
                icon: "ℹ️"
            )
        })
        
        alert.addAction(UIAlertAction(title: "Annulla", style: .cancel))
        
        present(alert, animated: true)
    }
    #endif

    // Rimosso il bottone Instagram, ora è nella sezione Social e Supporto

    override var shouldAutorotate: Bool {
        return false
    }
}

// MARK: - MFMailComposeViewControllerDelegate
extension SettingsViewController: MFMailComposeViewControllerDelegate {
    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
        controller.dismiss(animated: true)
        switch result {
        case .sent:
            showAlert(title: "Feedback Inviato".loc, message: "Grazie per il tuo feedback!".loc)
        case .failed:
            showAlert(title: "Errore".loc, message: "Impossibile inviare il feedback. Riprova più tardi.".loc)
        default:
            break
        }
    }
}

// MARK: - TabBarViewSettings: solo la casa
struct TabBarViewSettings: View {
    @Binding var selectedTab: Int
    var onTabSelected: (Int) -> Void

    var body: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button(action: {
                    selectedTab = 1
                    onTabSelected(1)
                }) {
                    ZStack {
                        Circle()
                            .fill(Color(MOYAColors.uiElements))
                            .frame(width: 60, height: 60)
                            .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 2)
                        Image(systemName: "house.fill")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 28, height: 28)
                            .foregroundColor(Color(MOYAColors.texture))
                    }
                }
                Spacer()
            }
            Spacer().frame(height: 12)
        }
        .frame(height: 120)
        .background(Color.clear)
    }
}

