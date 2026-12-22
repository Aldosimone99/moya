import UIKit
import Photos

/// La riga sotto il titolo dell'import: menu dell'album, del tipo di file e dell'ordine.
final class ImportFilterBar: UIView {
    var onChange: ((PhotoLibraryQuery) -> Void)?

    private var query = PhotoLibraryQuery()
    private var albums: [PHAssetCollection] = []
    private let albumButton = UIButton(type: .system)
    private let mediaButton = UIButton(type: .system)
    private let orderButton = UIButton(type: .system)

    init() {
        super.init(frame: .zero)
        mediaButton.accessibilityLabel = "Mostra".loc
        orderButton.accessibilityLabel = "Ordina".loc
        for button in [albumButton, mediaButton, orderButton] {
            button.showsMenuAsPrimaryAction = true
            button.translatesAutoresizingMaskIntoConstraints = false
            addSubview(button)
            button.topAnchor.constraint(equalTo: topAnchor).isActive = true
            button.bottomAnchor.constraint(equalTo: bottomAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 36),
            albumButton.leadingAnchor.constraint(equalTo: leadingAnchor),
            albumButton.trailingAnchor.constraint(lessThanOrEqualTo: mediaButton.leadingAnchor, constant: -12),
            orderButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            orderButton.widthAnchor.constraint(equalToConstant: 36),
            mediaButton.trailingAnchor.constraint(equalTo: orderButton.leadingAnchor, constant: -12),
            mediaButton.widthAnchor.constraint(equalToConstant: 36)
        ])
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    /// Mostra gli album e parte dal rullino.
    func setAlbums(_ albums: [PHAssetCollection]) {
        self.albums = albums
        change { $0.album = albums.first { $0.assetCollectionSubtype == .smartAlbumUserLibrary } ?? albums.first }
    }

    private func change(_ edit: (inout PhotoLibraryQuery) -> Void) {
        edit(&query)
        refresh()
        onChange?(query)
    }

    private func refresh() {
        var album = Self.baseConfiguration()
        album.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14)
        var title = AttributedString(query.album?.localizedTitle ?? "Tutti gli album".loc)
        title.font = .systemFont(ofSize: 16, weight: .semibold)
        album.attributedTitle = title
        album.titleLineBreakMode = .byTruncatingTail
        album.image = UIImage(systemName: "chevron.down")
        album.imagePlacement = .trailing
        album.imagePadding = 8
        album.preferredSymbolConfigurationForImage = .init(pointSize: 16, weight: .bold)
        albumButton.configuration = album
        albumButton.menu = menu(albums, selected: { $0.localIdentifier == self.query.album?.localIdentifier },
                                title: { $0.localizedTitle ?? "Album" }) { query, album in query.album = album }

        mediaButton.configuration = Self.iconConfiguration(query.media.iconName, size: 16, weight: .medium)
        mediaButton.accessibilityValue = query.media.title
        mediaButton.menu = menu(PhotoLibraryQuery.Media.allCases, selected: { $0 == self.query.media },
                                title: \.title) { query, media in query.media = media }

        orderButton.configuration = Self.iconConfiguration("arrow.up.arrow.down", size: 14, weight: .semibold)
        orderButton.accessibilityValue = query.order.title
        orderButton.menu = menu(PhotoLibraryQuery.Order.allCases, selected: { $0 == self.query.order },
                                title: \.title) { query, order in query.order = order }
    }

    private func menu<Choice>(_ choices: [Choice], selected: (Choice) -> Bool, title: (Choice) -> String,
                              apply: @escaping (inout PhotoLibraryQuery, Choice) -> Void) -> UIMenu {
        UIMenu(children: choices.map { choice in
            UIAction(title: title(choice), state: selected(choice) ? .on : .off) { [weak self] _ in
                self?.change { apply(&$0, choice) }
            }
        })
    }

    private static func baseConfiguration() -> UIButton.Configuration {
        var configuration = UIButton.Configuration.filled()
        configuration.baseBackgroundColor = MOYAColors.buttons
        configuration.baseForegroundColor = MOYAColors.mainText
        configuration.cornerStyle = .capsule
        return configuration
    }

    private static func iconConfiguration(_ name: String, size: CGFloat, weight: UIImage.SymbolWeight) -> UIButton.Configuration {
        var configuration = baseConfiguration()
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        configuration.image = UIImage(systemName: name)
        configuration.preferredSymbolConfigurationForImage = .init(pointSize: size, weight: weight)
        return configuration
    }
}
