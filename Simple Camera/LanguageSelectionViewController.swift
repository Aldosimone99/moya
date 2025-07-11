import UIKit

class LanguageSelectionViewController: UIViewController, UITableViewDelegate, UITableViewDataSource {
    let languages: [(code: String, name: String, flag: String)] = [
        ("it", "Italiano", "🇮🇹"),
        ("en", "English", "🇬🇧"),
        ("fr", "Français", "🇫🇷"),
        ("de", "Deutsch", "🇩🇪"),
        ("es", "Español", "🇪🇸")
        // Aggiungi qui altre lingue supportate
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MOYAColors.background
        setupUI()
    }

    private func setupUI() {
        // Titolo
        let titleLabel = UILabel()
        titleLabel.text = "Lingua"
        titleLabel.font = UIFont(name: "PlayfairDisplay-Bold", size: 32) ?? UIFont.systemFont(ofSize: 28, weight: .bold)
        titleLabel.textColor = MOYAColors.uiElements
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)

        // TableView
        let tableView = UITableView()
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.delegate = self
        tableView.dataSource = self
        tableView.backgroundColor = .clear
        tableView.separatorColor = MOYAColors.uiElements.withAlphaComponent(0.15)
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            titleLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            tableView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 16),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return languages.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath)
        let lang = languages[indexPath.row]
        cell.textLabel?.text = "\(lang.flag)  \(lang.name)"
        cell.textLabel?.font = UIFont.systemFont(ofSize: 20, weight: .medium)
        cell.backgroundColor = MOYAColors.texture
        cell.textLabel?.textColor = MOYAColors.uiElements
        cell.selectionStyle = .default
        cell.accessoryType = .none
        // Evidenzia la lingua attuale
        let current = (UserDefaults.standard.array(forKey: "AppleLanguages")?.first as? String) ?? "it"
        if lang.code == current {
            cell.accessoryType = .checkmark
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let lang = languages[indexPath.row]
        UserDefaults.standard.set([lang.code], forKey: "AppleLanguages")
        UserDefaults.standard.synchronize()
        let alert = UIAlertController(title: "Lingua Cambiata", message: "Riavvia l'app per applicare \(lang.name).", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
            self.dismiss(animated: true)
        })
        present(alert, animated: true)
    }
}
