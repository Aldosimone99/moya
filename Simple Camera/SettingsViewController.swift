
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
    private var customTabBarController: UIHostingController<AnyView>?
    private var selectedTab = 1 // Home tab di default
    
    private var sections: [SettingsSection] = []
    private var tableView: UITableView!

    override func viewDidLoad() {
        super.viewDidLoad()
        setupSections()
        setupUI()
    }
    
    private func setupSections() {
        sections = [
            SettingsSection(title: "Acquisti In-App".loc, items: [
                SettingsItem(title: "Ripristina Acquisti".loc, icon: "purchased.circle", action: { [weak self] in self?.restorePurchases() })
            ]),
            SettingsSection(title: "Gestione Dati".loc, items: [
                SettingsItem(title: "Pulizia Cache".loc, icon: "trash.circle", action: { [weak self] in self?.clearCache() })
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
        let titleLabel = UILabel()
        titleLabel.text = "Impostazioni".loc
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

            // Pulsante chiusura
            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            // Premium Banner
            premiumBanner.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 18),
            premiumBanner.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            premiumBanner.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            premiumBanner.heightAnchor.constraint(equalToConstant: 120),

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
        // Esempio: chiudi le impostazioni se selezioni un altro tab
        if index != 1 {
            dismiss(animated: true)
        }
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
    }
}

// MARK: - Settings Actions
extension SettingsViewController {
    private func restorePurchases() {
        SKPaymentQueue.default().restoreCompletedTransactions()
        showAlert(title: "Ripristino Acquisti".loc, message: "Ripristino degli acquisti in corso...".loc)
    }

    private func clearCache() {
        let alert = UIAlertController(
            title: "Pulizia Cache".loc,
            message: "Sei sicuro di voler eliminare tutti i dati temporanei?".loc,
            preferredStyle: .alert
        )

        alert.addAction(UIAlertAction(title: "Annulla".loc, style: .cancel))
        alert.addAction(UIAlertAction(title: "Elimina".loc, style: .destructive) { [weak self] _ in
            self?.performCacheCleanup()
        })

        present(alert, animated: true)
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
                showAlert(title: "Impossibile aprire impostazioni".loc, message: "Non è stato possibile aprire le impostazioni di sistema.".loc)
            }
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




        // Stack verticale per contenuto premium (senza bottone)
        let verticalStack = UIStackView()
        verticalStack.axis = .vertical
        verticalStack.alignment = .fill
        verticalStack.spacing = 4
        verticalStack.translatesAutoresizingMaskIntoConstraints = false
        bannerContainer.addSubview(verticalStack)

        let premiumIcon = UIImageView()
        premiumIcon.image = UIImage(systemName: "crown.fill")
        premiumIcon.tintColor = .white
        premiumIcon.contentMode = .scaleAspectFit
        premiumIcon.translatesAutoresizingMaskIntoConstraints = false

        let titleLabel = UILabel()
        titleLabel.text = "Passa a Premium"
        titleLabel.font = UIFont.systemFont(ofSize: 20, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        let subtitleLabel = UILabel()
        subtitleLabel.text = "Niente più pubblicità, funzioni esclusive"
        subtitleLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        subtitleLabel.textColor = .white.withAlphaComponent(0.9)
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        let promoLabel = UILabel()
        promoLabel.text = "Sblocca tutte le funzionalità, rimuovi la pubblicità e supporta lo sviluppo dell'app passando a Simple Camera Premium!"
        promoLabel.font = UIFont.systemFont(ofSize: 18, weight: .bold)
        promoLabel.textColor = UIColor.white
        promoLabel.textAlignment = .center
        promoLabel.numberOfLines = 3
        promoLabel.minimumScaleFactor = 0.8
        promoLabel.adjustsFontSizeToFitWidth = true
        promoLabel.translatesAutoresizingMaskIntoConstraints = false

        verticalStack.addArrangedSubview(premiumIcon)
        verticalStack.addArrangedSubview(promoLabel)
        verticalStack.addArrangedSubview(titleLabel)
        verticalStack.addArrangedSubview(subtitleLabel)

        // Bottone "Scopri" centrato in basso
        let ctaButton = UIButton(type: .system)
        ctaButton.setTitle("Scopri", for: .normal)
        ctaButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        ctaButton.setTitleColor(MOYAColors.uiElements, for: .normal)
        ctaButton.backgroundColor = .white
        ctaButton.layer.cornerRadius = 12
        ctaButton.translatesAutoresizingMaskIntoConstraints = false
        ctaButton.addTarget(self, action: #selector(premiumButtonTapped), for: .touchUpInside)
        bannerContainer.addSubview(ctaButton)

        NSLayoutConstraint.activate([
            verticalStack.topAnchor.constraint(equalTo: bannerContainer.topAnchor, constant: 10),
            verticalStack.leadingAnchor.constraint(equalTo: bannerContainer.leadingAnchor, constant: 18),
            verticalStack.trailingAnchor.constraint(equalTo: bannerContainer.trailingAnchor, constant: -18),
            premiumIcon.widthAnchor.constraint(equalToConstant: 36),
            premiumIcon.heightAnchor.constraint(equalToConstant: 36),

            titleLabel.widthAnchor.constraint(equalTo: verticalStack.widthAnchor),
            subtitleLabel.widthAnchor.constraint(equalTo: verticalStack.widthAnchor),
            promoLabel.widthAnchor.constraint(equalTo: verticalStack.widthAnchor),

            ctaButton.bottomAnchor.constraint(equalTo: bannerContainer.bottomAnchor, constant: -18),
            ctaButton.centerXAnchor.constraint(equalTo: bannerContainer.centerXAnchor),
            ctaButton.widthAnchor.constraint(equalToConstant: 90),
            ctaButton.heightAnchor.constraint(equalToConstant: 40),

            verticalStack.bottomAnchor.constraint(lessThanOrEqualTo: ctaButton.topAnchor, constant: -6)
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
        showAlert(title: "Premium".loc, message: "Funzionalità Premium in arrivo!".loc)
    }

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

