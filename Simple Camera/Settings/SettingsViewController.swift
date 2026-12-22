import MessageUI
import UIKit

struct SettingsItem {
    enum Icon {
        case symbol(String)
        case asset(String)

        var image: UIImage? {
            switch self {
            case .symbol(let name): return UIImage(systemName: name)
            case .asset(let name): return UIImage(named: name)?.withRenderingMode(.alwaysTemplate)
            }
        }
    }

    let title: String
    let icon: Icon
    let action: () -> Void
}

struct SettingsSection {
    let title: String
    let items: [SettingsItem]
}

final class SettingsViewController: UIViewController {
    private var sections: [SettingsSection] = []
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private let titleLabel = UILabel()
    private let homeButton = UIButton(type: .custom)

    override var shouldAutorotate: Bool { false }

    override func viewDidLoad() {
        super.viewDidLoad()
        sections = makeSections()
        setupUI()
        updateColors()
        NotificationCenter.default.addObserver(self, selector: #selector(updateColors), name: .themeChanged, object: nil)
    }

    private func makeSections() -> [SettingsSection] {
        [
            SettingsSection(title: "Gestione Dati".loc, items: [
                SettingsItem(title: "Ottimizza Spazio".loc, icon: .symbol("arrow.3.trianglepath")) { [weak self] in self?.showCleanupOptions() }
            ]),
            SettingsSection(title: "Privacy e Termini".loc, items: [
                SettingsItem(title: "Privacy Policy".loc, icon: .symbol("hand.raised.circle")) { [weak self] in
                    self?.open("https://moyafilm.it/privacy",
                               errorMessage: "Impossibile aprire la Privacy Policy. Verifica la connessione internet.".loc)
                },
                SettingsItem(title: "Termini di Utilizzo".loc, icon: .symbol("doc.text")) { [weak self] in
                    self?.open("https://moyafilm.it/terms",
                               errorMessage: "Impossibile aprire i Termini di Utilizzo. Verifica la connessione internet.".loc)
                }
            ]),
            SettingsSection(title: "Social e Supporto".loc, items: [
                // Il link web apre l'app di Instagram, se c'è
                SettingsItem(title: "Instagram".loc, icon: .asset("instagram")) { [weak self] in self?.open("https://instagram.com/moya.film") },
                SettingsItem(title: "Invia Feedback".loc, icon: .symbol("message.circle")) { [weak self] in self?.sendFeedback() }
            ]),
            SettingsSection(title: "Personalizzazione".loc, items: [
                // La lingua dell'app si sceglie nelle Impostazioni di iOS
                SettingsItem(title: "Lingua".loc, icon: .symbol("globe")) { [weak self] in
                    self?.open(UIApplication.openSettingsURLString, title: "Impossibile aprire impostazioni".loc,
                               errorMessage: "Non è stato possibile aprire le impostazioni di sistema.".loc)
                }
            ])
        ]
    }

    private func setupUI() {
        titleLabel.text = "Impostazioni".loc
        titleLabel.font = .moyaTitle(size: 36)
        titleLabel.accessibilityTraits = .header

        tableView.delegate = self
        tableView.dataSource = self
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.register(SettingsCell.self, forCellReuseIdentifier: SettingsCell.reuseIdentifier)

        homeButton.setImage(UIImage(systemName: "house.fill",
                                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 24, weight: .regular)), for: .normal)
        homeButton.layer.cornerRadius = 30
        homeButton.layer.shadowOpacity = 0.08
        homeButton.layer.shadowRadius = 8
        homeButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        homeButton.accessibilityLabel = "Home".loc
        homeButton.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)

        for subview in [titleLabel, tableView, homeButton] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 18),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),

            tableView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 18),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: homeButton.topAnchor, constant: -16),

            homeButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            homeButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            homeButton.widthAnchor.constraint(equalToConstant: 60),
            homeButton.heightAnchor.constraint(equalToConstant: 60)
        ])
    }

    @objc private func updateColors() {
        view.backgroundColor = MOYAColors.background
        titleLabel.textColor = MOYAColors.titleText
        homeButton.backgroundColor = MOYAColors.uiElements
        homeButton.tintColor = MOYAColors.texture
        tableView.reloadData()
    }

    // MARK: - Azioni

    private func open(_ address: String, title: String = "Errore".loc, errorMessage: String? = nil) {
        guard let url = URL(string: address) else { return }
        UIApplication.shared.open(url) { [weak self] opened in
            if !opened, let errorMessage { self?.showAlert(title: title, message: errorMessage) }
        }
    }

    private func sendFeedback() {
        guard MFMailComposeViewController.canSendMail() else {
            showAlert(title: "Email non configurata".loc,
                      message: "Configura un account email nelle Impostazioni per inviare feedback.".loc)
            return
        }
        let mail = MFMailComposeViewController()
        mail.mailComposeDelegate = self
        mail.setToRecipients(["aldosimone@live.com"])
        mail.setSubject("Feedback moya")
        present(mail, animated: true)
    }

    private func showCleanupOptions() {
        let cleanup = StorageCleanupViewController()
        cleanup.onStart = { [weak self] mode in self?.clean(mode) }
        present(cleanup, animated: true)
    }

    private func clean(_ mode: StorageCleaner.Mode) {
        let progress = UIAlertController(title: "Ottimizzazione Spazio".loc, message: "Pulizia in corso...".loc, preferredStyle: .alert)
        present(progress, animated: true) {
            // Ricomprimere una galleria grande richiede tempo: fuori dal main thread
            DispatchQueue.global(qos: .userInitiated).async {
                let report = StorageCleaner().clean(mode)
                DispatchQueue.main.async {
                    progress.dismiss(animated: true) {
                        self.showAlert(title: report.title, message: report.message)
                    }
                }
            }
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        present(alert, animated: true)
    }
}

// MARK: - Tabella

extension SettingsViewController: UITableViewDataSource, UITableViewDelegate {
    func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].items.count }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { sections[section].title }

    func tableView(_ tableView: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) {
        // Leggibile anche sullo sfondo chiaro
        guard let header = view as? UITableViewHeaderFooterView else { return }
        header.textLabel?.textColor = MOYAColors.uiElements
        header.textLabel?.font = .systemFont(ofSize: 15, weight: .bold)
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: SettingsCell.reuseIdentifier, for: indexPath)
        (cell as? SettingsCell)?.configure(with: sections[indexPath.section].items[indexPath.row])
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        sections[indexPath.section].items[indexPath.row].action()
    }
}

// MARK: - Email

extension SettingsViewController: MFMailComposeViewControllerDelegate {
    func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
        controller.dismiss(animated: true) { [weak self] in
            switch result {
            case .sent:
                self?.showAlert(title: "Feedback Inviato".loc, message: "Grazie per il tuo feedback!".loc)
            case .failed:
                self?.showAlert(title: "Errore".loc, message: "Impossibile inviare il feedback. Riprova più tardi.".loc)
            default:
                break
            }
        }
    }
}
