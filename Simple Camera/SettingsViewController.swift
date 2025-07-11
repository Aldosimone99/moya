import UIKit
import SwiftUI
import StoreKit
import MessageUI

// MARK: - Modello per la TableView
struct SettingsSection {
    let title: String
    let items: [SettingsItem]
}

// Struttura per gli elementi delle impostazioni
struct SettingsItem {
    let title: String
    let icon: String
    let action: () -> Void
}

class SettingsViewController: UIViewController, UITableViewDelegate, UITableViewDataSource {
    
    private var sections: [SettingsSection] = []
    private var tableView: UITableView!

    override func viewDidLoad() {
        super.viewDidLoad()
        setupSections()
        setupUI()
    }
    
    private func setupSections() {
        sections = [
            SettingsSection(title: "Acquisti In-App", items: [
                SettingsItem(title: "Ripristina Acquisti", icon: "purchased.circle", action: { [weak self] in self?.restorePurchases() })
            ]),
            SettingsSection(title: "Gestione Dati", items: [
                SettingsItem(title: "Pulizia Cache", icon: "trash.circle", action: { [weak self] in self?.clearCache() })
            ]),
            SettingsSection(title: "Feedback e Supporto", items: [
                SettingsItem(title: "Invia Feedback", icon: "message.circle", action: { [weak self] in self?.sendFeedback() })
            ]),
            SettingsSection(title: "Personalizzazione", items: [
                SettingsItem(title: "Lingua", icon: "globe.circle", action: { [weak self] in self?.changeLanguage() })
            ])
        ]
    }

    private func setupUI() {
        view.backgroundColor = MOYAColors.background

        // Titolo principale
        let titleLabel = UILabel()
        titleLabel.text = "Impostazioni"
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

        // Banner Premium
        let premiumBanner = createPremiumBanner()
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

        // Bottone Instagram
        let instagramButton = createInstagramButton()
        view.addSubview(instagramButton)

        NSLayoutConstraint.activate([
            // Titolo
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),

            // Pulsante chiusura
            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            // Premium Banner
            premiumBanner.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 20),
            premiumBanner.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            premiumBanner.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            premiumBanner.heightAnchor.constraint(equalToConstant: 120),

            // TableView
            tableView.topAnchor.constraint(equalTo: premiumBanner.bottomAnchor, constant: 20),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -90),

            // Bottone Instagram
            instagramButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            instagramButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            instagramButton.widthAnchor.constraint(equalToConstant: 60),
            instagramButton.heightAnchor.constraint(equalToConstant: 60)
        ])
    }
    
    @objc private func closeButtonTapped() {
        dismiss(animated: true)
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
        var iconName = item.icon
        if item.title == "Lingua" {
            iconName = "globe"
        }
        iconImageView.image = UIImage(systemName: iconName)
        titleLabel.text = item.title
    }
}

// MARK: - Settings Actions
extension SettingsViewController {
    private func restorePurchases() {
        SKPaymentQueue.default().restoreCompletedTransactions()
        showAlert(title: "Ripristino Acquisti", message: "Ripristino degli acquisti in corso...")
    }

    private func clearCache() {
        let alert = UIAlertController(
            title: "Pulizia Cache",
            message: "Sei sicuro di voler eliminare tutti i dati temporanei?",
            preferredStyle: .alert
        )

        alert.addAction(UIAlertAction(title: "Annulla", style: .cancel))
        alert.addAction(UIAlertAction(title: "Elimina", style: .destructive) { [weak self] _ in
            self?.performCacheCleanup()
        })

        present(alert, animated: true)
    }

    private func performCacheCleanup() {
        let cacheSize = URLCache.shared.currentDiskUsage
        URLCache.shared.removeAllCachedResponses()
        showAlert(title: "Cache Pulita", message: "Sono stati liberati \(ByteCountFormatter.string(fromByteCount: Int64(cacheSize), countStyle: .file))")
    }

    private func sendFeedback() {
        if MFMailComposeViewController.canSendMail() {
            let mailComposer = MFMailComposeViewController()
            mailComposer.mailComposeDelegate = self
            mailComposer.setToRecipients(["feedback@moka.studio"])
            mailComposer.setSubject("Feedback Simple Camera")
            mailComposer.setMessageBody("Ciao team Moka,\n\n", isHTML: false)
            present(mailComposer, animated: true)
        } else {
            showAlert(title: "Email non configurata", message: "Configura un account email nelle Impostazioni per inviare feedback.")
        }
    }

    private func openInstagram() {
        let instagramURL = URL(string: "instagram://user?username=moka.studio")!
        let webURL = URL(string: "https://instagram.com/moka.studio")!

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
                showAlert(title: "Impossibile aprire impostazioni", message: "Non è stato possibile aprire le impostazioni di sistema.")
            }
        }
    }

    private func setLanguage(_ code: String) {
        UserDefaults.standard.set([code], forKey: "AppleLanguages")
        UserDefaults.standard.synchronize()
        showAlert(title: "Lingua Cambiata", message: "Riavvia l'app per applicare la nuova lingua.")
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }

    // MARK: - Premium Banner
    private func createPremiumBanner() -> UIView {
        let bannerContainer = UIView()
        bannerContainer.translatesAutoresizingMaskIntoConstraints = false

        let gradientLayer = CAGradientLayer()
        gradientLayer.colors = [
            MOYAColors.buttons.cgColor,
            MOYAColors.uiElements.withAlphaComponent(0.8).cgColor
        ]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0)
        gradientLayer.cornerRadius = 15
        bannerContainer.layer.insertSublayer(gradientLayer, at: 0)
        bannerContainer.layer.addSublayer(gradientLayer)

        let contentStack = UIStackView()
        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        bannerContainer.addSubview(contentStack)

        let premiumIcon = UIImageView()
        premiumIcon.image = UIImage(systemName: "crown.fill")
        premiumIcon.tintColor = .white
        premiumIcon.contentMode = .scaleAspectFit
        premiumIcon.translatesAutoresizingMaskIntoConstraints = false

        let textContainer = UIStackView()
        textContainer.axis = .vertical
        textContainer.alignment = .leading
        textContainer.spacing = 2

        let titleLabel = UILabel()
        titleLabel.text = "Passa a Premium"
        titleLabel.font = UIFont.systemFont(ofSize: 20, weight: .bold)
        titleLabel.textColor = .white

        let subtitleLabel = UILabel()
        subtitleLabel.text = "Niente più pubblicità, funzioni esclusive"
        subtitleLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        subtitleLabel.textColor = .white.withAlphaComponent(0.9)

        textContainer.addArrangedSubview(titleLabel)
        textContainer.addArrangedSubview(subtitleLabel)

        let ctaButton = UIButton(type: .system)
        ctaButton.setTitle("Scopri", for: .normal)
        ctaButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        ctaButton.setTitleColor(MOYAColors.uiElements, for: .normal)
        ctaButton.backgroundColor = .white
        ctaButton.layer.cornerRadius = 12
        ctaButton.translatesAutoresizingMaskIntoConstraints = false
        ctaButton.addTarget(self, action: #selector(premiumButtonTapped), for: .touchUpInside)

        contentStack.addArrangedSubview(premiumIcon)
        contentStack.addArrangedSubview(textContainer)
        contentStack.addArrangedSubview(ctaButton)

        NSLayoutConstraint.activate([
            contentStack.topAnchor.constraint(equalTo: bannerContainer.topAnchor, constant: 24),
            contentStack.bottomAnchor.constraint(equalTo: bannerContainer.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: bannerContainer.leadingAnchor, constant: 28),
            contentStack.trailingAnchor.constraint(equalTo: bannerContainer.trailingAnchor, constant: -28),
            premiumIcon.widthAnchor.constraint(equalToConstant: 36),
            premiumIcon.heightAnchor.constraint(equalToConstant: 36),
            ctaButton.widthAnchor.constraint(equalToConstant: 90),
            ctaButton.heightAnchor.constraint(equalToConstant: 40)
        ])

        DispatchQueue.main.async {
            gradientLayer.frame = bannerContainer.bounds
        }

        bannerContainer.layer.shadowColor = UIColor.black.cgColor
        bannerContainer.layer.shadowOffset = CGSize(width: 0, height: 2)
        bannerContainer.layer.shadowRadius = 6
        bannerContainer.layer.shadowOpacity = 0.15

        return bannerContainer
    }

    @objc private func premiumButtonTapped() {
        showAlert(title: "Premium", message: "Funzionalità Premium in arrivo!")
    }

    private func createInstagramButton() -> UIButton {
        let button = UIButton(type: .system)
        button.backgroundColor = .clear
        button.layer.cornerRadius = 30
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.layer.shadowOpacity = 0.3
        button.layer.shadowRadius = 4

        if let instagramIcon = UIImage(named: "instagram") {
            let targetSize = CGSize(width: 48, height: 48)
            let renderer = UIGraphicsImageRenderer(size: targetSize)
            let resizedIcon = renderer.image { context in
                instagramIcon.draw(in: CGRect(origin: .zero, size: targetSize))
            }
            button.setImage(resizedIcon.withRenderingMode(.alwaysTemplate), for: .normal)
        }

        button.tintColor = MOYAColors.uiElements
        button.imageView?.contentMode = .center
        button.imageEdgeInsets = UIEdgeInsets.zero

        button.translatesAutoresizingMaskIntoConstraints = false
        button.addTarget(self, action: #selector(instagramButtonTapped), for: .touchUpInside)

        return button
    }

    @objc private func instagramButtonTapped() {
        openInstagram()
    }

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
            showAlert(title: "Feedback Inviato", message: "Grazie per il tuo feedback!")
        case .failed:
            showAlert(title: "Errore", message: "Impossibile inviare il feedback. Riprova più tardi.")
        default:
            break
        }
    }
}

