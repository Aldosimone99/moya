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

    private var tableView: UITableView!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MOYAColors.background
        setupUI()
    }

    private func setupUI() {
        // Titolo
        let titleLabel = UILabel()
        titleLabel.text = "Lingua"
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

        // TableView
        tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.delegate = self
        tableView.dataSource = self
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.register(LanguageCell.self, forCellReuseIdentifier: "LanguageCell")
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),

            closeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            closeButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            closeButton.widthAnchor.constraint(equalToConstant: 32),
            closeButton.heightAnchor.constraint(equalToConstant: 32),

            tableView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 20),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
    }

    @objc private func closeButtonTapped() {
        dismiss(animated: true)
    }
    
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return languages.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "LanguageCell", for: indexPath) as! LanguageCell
        let lang = languages[indexPath.row]
        let current = (UserDefaults.standard.array(forKey: "AppleLanguages")?.first as? String) ?? "it"
        let isSelected = lang.code == current
        cell.configure(flag: lang.flag, name: lang.name, selected: isSelected)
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
        tableView.deselectRow(at: indexPath, animated: true)
        tableView.reloadData()
    }

}

// MARK: - LanguageCell
class LanguageCell: UITableViewCell {
    private let flagLabel = UILabel()
    private let nameLabel = UILabel()
    private let checkmarkImageView = UIImageView()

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

        flagLabel.translatesAutoresizingMaskIntoConstraints = false
        flagLabel.font = UIFont.systemFont(ofSize: 24)
        contentView.addSubview(flagLabel)

        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        nameLabel.textColor = MOYAColors.uiElements
        contentView.addSubview(nameLabel)

        checkmarkImageView.translatesAutoresizingMaskIntoConstraints = false
        checkmarkImageView.contentMode = .scaleAspectFit
        checkmarkImageView.image = UIImage(systemName: "checkmark.circle.fill")
        checkmarkImageView.tintColor = MOYAColors.uiElements
        checkmarkImageView.isHidden = true
        contentView.addSubview(checkmarkImageView)

        NSLayoutConstraint.activate([
            flagLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            flagLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            flagLabel.widthAnchor.constraint(equalToConstant: 32),

            nameLabel.leadingAnchor.constraint(equalTo: flagLabel.trailingAnchor, constant: 12),
            nameLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),

            checkmarkImageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            checkmarkImageView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            checkmarkImageView.widthAnchor.constraint(equalToConstant: 24),
            checkmarkImageView.heightAnchor.constraint(equalToConstant: 24)
        ])
    }

    func configure(flag: String, name: String, selected: Bool) {
        flagLabel.text = flag
        nameLabel.text = name
        checkmarkImageView.isHidden = !selected
    }
}

