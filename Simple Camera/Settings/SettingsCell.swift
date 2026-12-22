import UIKit

final class SettingsCell: UITableViewCell {
    static let reuseIdentifier = "SettingsCell"

    private let iconImageView = UIImageView()
    private let titleLabel = UILabel()
    private let arrowImageView = UIImageView(image: UIImage(systemName: "chevron.right"))

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        layer.cornerRadius = 12
        clipsToBounds = true
        accessibilityTraits = .button

        iconImageView.contentMode = .scaleAspectFit
        arrowImageView.contentMode = .scaleAspectFit
        titleLabel.font = .systemFont(ofSize: 16, weight: .medium)
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.8

        for subview in [iconImageView, titleLabel, arrowImageView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            contentView.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            iconImageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            iconImageView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            iconImageView.widthAnchor.constraint(equalToConstant: 24),
            iconImageView.heightAnchor.constraint(equalToConstant: 24),

            titleLabel.leadingAnchor.constraint(equalTo: iconImageView.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: arrowImageView.leadingAnchor, constant: -12),
            titleLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),

            arrowImageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            arrowImageView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            arrowImageView.widthAnchor.constraint(equalToConstant: 12),
            arrowImageView.heightAnchor.constraint(equalToConstant: 12)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    /// I colori si aggiornano qui: al cambio di tema la tabella ricarica le celle.
    func configure(with item: SettingsItem) {
        titleLabel.text = item.title
        iconImageView.image = item.icon.image
        backgroundColor = MOYAColors.texture
        titleLabel.textColor = MOYAColors.uiElements
        iconImageView.tintColor = MOYAColors.uiElements
        arrowImageView.tintColor = MOYAColors.uiElements.withAlphaComponent(0.5)
    }
}
