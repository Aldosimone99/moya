import UIKit
import Photos
import SwiftUI
import AVFoundation


class GalleryViewController: UIViewController,
                              UICollectionViewDelegate,
                              UICollectionViewDataSource,
                              UICollectionViewDelegateFlowLayout,
                              UICollectionViewDataSourcePrefetching {
    private var customTabBarController: UIHostingController<TabBarView>?
    private var assets: [PHAsset] = []
    private var collectionView: UICollectionView!
    private var selectedAssets: Set<PHAsset> = []
    var onImagesImported: (([UIImage]) -> Void)?
    var onVideosImported: (([URL]) -> Void)?
    var onMixedMediaImported: (([UIImage], [URL]) -> Void)?
    private var importButton: UIButton!
    
    // Larghezza visiva effettiva della Tab Bar (come in HomeViewController)
    private var tabBarVisualWidth: CGFloat = 340

    // Album selection
    private var albums: [PHAssetCollection] = []
    private var selectedAlbum: PHAssetCollection?
    private var albumButton: UIButton!
    
    // Sort selection
    private var sortButton: UIButton!
    private var sortByCreationDate: Bool = true // true = data di creazione, false = data di aggiunta
    
    // Media type filter
    private var mediaTypeButton: UIButton!
    private var selectedMediaType: MediaFilterType = .all
    
    enum MediaFilterType: Int, CaseIterable {
        case all = 0
        case photos = 1
        case videos = 2
        
        var title: String {
            switch self {
            case .all: return "Tutti".loc
            case .photos: return "Foto".loc
            case .videos: return "Video".loc
            }
        }
        
        var iconName: String {
            switch self {
            case .all: return "rectangle.stack"
            case .photos: return "photo"
            case .videos: return "video"
            }
        }
    }

    private let cachingManager = PHCachingImageManager()
    private let lowResThumbnailSize = CGSize(width: 150, height: 150)
    
    // MARK: - Loading Indicator Properties
    private var loadingOverlay: UIView?
    private var loadingLabel: UILabel?
    private var progressView: UIProgressView?

    
    // MARK: - Compositional Layout
    private func createCompositionalLayout() -> UICollectionViewCompositionalLayout {
        let itemSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0/3.0),
                                              heightDimension: .fractionalWidth(1.0/3.0))
        let item = NSCollectionLayoutItem(layoutSize: itemSize)
        let groupSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0),
                                               heightDimension: .fractionalWidth(1.0/3.0))
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: groupSize, subitems: [item])
        group.interItemSpacing = .fixed(10)
        let section = NSCollectionLayoutSection(group: group)
        section.interGroupSpacing = 8
        section.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 0)
        return UICollectionViewCompositionalLayout(section: section)
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MOYAColors.background
        setupTitleLabelAndImportButton()
        setupAlbumButton()
        setupSortButton()
        setupMediaTypeButton()
        setupCollectionView()
        requestPhotoLibraryAccess()
        setupTabBar()
        
        // Configura il listener per i cambiamenti di tema
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(themeDidChange),
            name: .themeChanged,
            object: nil
        )
    }
    
    deinit {
        // Ferma qualsiasi video in riproduzione
        previewPlayer?.pause()
        previewPlayer = nil
        previewPlayerLayer?.removeFromSuperlayer()
        previewPlayerLayer = nil
        
        NotificationCenter.default.removeObserver(self, name: .themeChanged, object: nil)
    }
    
    @objc private func themeDidChange() {
        updateUIForCurrentTheme()
    }
    
    private func updateUIForCurrentTheme() {
        view.backgroundColor = MOYAColors.background
        titleLabel.textColor = MOYAColors.titleText
        importButton.tintColor = MOYAColors.uiElements
        importButton.backgroundColor = MOYAColors.buttons
        
        // Aggiorna l'album button
        updateAlbumButtonForTheme()
        
        // Aggiorna il sort button
        updateSortButtonForTheme()
        
        // Aggiorna il media type button
        updateMediaTypeButtonForTheme()
        
        // Ricarica la collection view per aggiornare le celle
        collectionView.reloadData()
    }

    private var titleLabel: UILabel!
    private func setupTitleLabelAndImportButton() {
        titleLabel = UILabel()
        titleLabel.text = "Galleria".loc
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

        importButton = UIButton(type: .system)
        // Rimuovo il testo e aggiungo l'icona +
        importButton.setTitle(nil, for: .normal)
        let plusConfig = UIImage.SymbolConfiguration(pointSize: 22, weight: .bold)
        let plusImage = UIImage(systemName: "plus", withConfiguration: plusConfig)
        importButton.setImage(plusImage, for: .normal)
        importButton.tintColor = MOYAColors.uiElements
        importButton.backgroundColor = MOYAColors.buttons
        importButton.layer.cornerRadius = 22
        importButton.clipsToBounds = true
        importButton.translatesAutoresizingMaskIntoConstraints = false
        importButton.addTarget(self, action: #selector(importSelectedImages), for: .touchUpInside)
        importButton.isHidden = true // Nascondi all'avvio
        view.addSubview(importButton)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            importButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            importButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            importButton.heightAnchor.constraint(equalToConstant: 44),
            importButton.widthAnchor.constraint(equalTo: importButton.heightAnchor)
        ])
    }

    private func setupAlbumButton() {
        albumButton = UIButton(type: .system)
        albumButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(albumButton)

        NSLayoutConstraint.activate([
            albumButton.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            albumButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            albumButton.heightAnchor.constraint(equalToConstant: 36)
        ])

        // Configure title + chevron and attach the pull‑down menu
        updateAlbumButtonTitle()
        buildAlbumMenu()
    }
    
    private func setupMediaTypeButton() {
        mediaTypeButton = UIButton(type: .system)
        mediaTypeButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(mediaTypeButton)

        NSLayoutConstraint.activate([
            mediaTypeButton.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            mediaTypeButton.trailingAnchor.constraint(equalTo: sortButton.leadingAnchor, constant: -12),
            mediaTypeButton.heightAnchor.constraint(equalToConstant: 36),
            mediaTypeButton.widthAnchor.constraint(equalToConstant: 36)  // Rendi quadrato/circolare
        ])

        // Configure title + chevron and attach the pull‑down menu
        updateMediaTypeButtonTitle()
        buildMediaTypeMenu()
    }

    private func setupSortButton() {
        sortButton = UIButton(type: .system)
        sortButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sortButton)

        NSLayoutConstraint.activate([
            sortButton.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            sortButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            sortButton.heightAnchor.constraint(equalToConstant: 36),
            sortButton.widthAnchor.constraint(equalToConstant: 36)  // Make it square/circular
        ])

        // Configure title + chevron and attach the pull‑down menu
        updateSortButtonTitle()
        buildSortMenu()
    }
    
    private func setupTabBar() {
        let tabBarView = TabBarView(selectedTab: .constant(2)) { [weak self] newTab in
            guard let self = self else { return }
            if newTab == 1 {
                self.dismiss(animated: true)
            }
        }
        let hostingController = UIHostingController(rootView: tabBarView)
        customTabBarController = hostingController
        hostingController.view.backgroundColor = .clear
        hostingController.view.isOpaque = false
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)

        // Larghezza come in HomeViewController: Pro Max ~84% (≈360 su 430), Plus/Pro 340pt, altri ~78%
        let w = view.bounds.width
        let targetWidth: CGFloat
        if w >= 430 { // iPhone Pro Max
            targetWidth = round(w * 0.84) // ~361pt su 430
        } else if w >= 414 { // Plus/Pro
            targetWidth = 340
        } else {
            targetWidth = round(w * 0.78)
        }
        self.tabBarVisualWidth = targetWidth

        // Configurazione del layout come in HomeViewController
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        let targetHeight: CGFloat = 100 // Altezza fissa per il tab bar (identica alla HomeViewController)
        let bottomOffset: CGFloat = 0 // Su dispositivi Max la barra scende a filo della safe area
        NSLayoutConstraint.activate([
            hostingController.view.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hostingController.view.widthAnchor.constraint(equalToConstant: tabBarVisualWidth),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: bottomOffset),
            hostingController.view.heightAnchor.constraint(equalToConstant: targetHeight)
        ])
    }
    
    private func requestPhotoLibraryAccess() {
        PHPhotoLibrary.requestAuthorization { [weak self] status in
            guard let self = self else { return }
            if status == .authorized || status == .limited {
                self.loadAlbumsAndAssets()
            } else {
                DispatchQueue.main.async {
                    let alert = UIAlertController(title: "Permesso negato".loc, message: "Consenti l'accesso alle foto per importare immagini.".loc, preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
                    self.present(alert, animated: true)
                }
            }
        }
    }

    private func loadAlbumsAndAssets() {
        // Carica tutti gli album
        var allAlbums: [PHAssetCollection] = []
        let userAlbums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
        userAlbums.enumerateObjects { collection, _, _ in
            allAlbums.append(collection)
        }
        let smartAlbums = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .any, options: nil)
        smartAlbums.enumerateObjects { collection, _, _ in
            allAlbums.append(collection)
        }
        // Filtra solo album con almeno una foto
        let imageOnlyOptions = PHFetchOptions()
        imageOnlyOptions.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        self.albums = allAlbums.filter { PHAsset.fetchAssets(in: $0, options: imageOnlyOptions).count > 0 }
        // Seleziona "Rullino foto" o il primo album
        if let cameraRoll = self.albums.first(where: { $0.assetCollectionSubtype == .smartAlbumUserLibrary }) {
            self.selectedAlbum = cameraRoll
        } else {
            self.selectedAlbum = self.albums.first
        }
        DispatchQueue.main.async {
            self.updateAlbumButtonTitle()
            self.updateSortButtonTitle()
            self.buildAlbumMenu()
            self.buildSortMenu()
            self.loadPhotoAssets()
        }
    }

    private func loadPhotoAssets() {
        let fetchOptions = PHFetchOptions()
        
        // Configura il filtro per il tipo di media
        switch selectedMediaType {
        case .all:
            // Carica sia foto che video
            fetchOptions.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d", 
                                                PHAssetMediaType.image.rawValue, 
                                                PHAssetMediaType.video.rawValue)
        case .photos:
            fetchOptions.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        case .videos:
            fetchOptions.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue)
        }
        
        // Configura l'ordinamento in base alla selezione dell'utente
        if sortByCreationDate {
            fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        } else {
            fetchOptions.sortDescriptors = [NSSortDescriptor(key: "modificationDate", ascending: false)]
        }
        
        var fetchResult: PHFetchResult<PHAsset>
        if let album = selectedAlbum {
            fetchResult = PHAsset.fetchAssets(in: album, options: fetchOptions)
        } else {
            // Fetch assets generici per supportare sia foto che video
            fetchResult = PHAsset.fetchAssets(with: fetchOptions)
        }
        
        var assets: [PHAsset] = []
        fetchResult.enumerateObjects { [weak self] asset, _, _ in 
            guard let self = self else { return }
            // Applica filtro aggiuntivo per i video per evitare false classificazioni
            if asset.mediaType == .video {
                // Solo per video, verifica che sia effettivamente un video valido
                if self.selectedMediaType == .videos || self.selectedMediaType == .all {
                    if self.isValidVideoAsset(asset) {
                        assets.append(asset)
                    }
                }
            } else {
                // Per le immagini, aggiungi sempre (tranne quando filtro è solo video)
                if self.selectedMediaType != .videos {
                    assets.append(asset)
                }
            }
        }
        self.assets = assets
        DispatchQueue.main.async {
            self.collectionView.reloadData()
        }
    }

    // showAlbumSelection is no longer used (replaced by pull-down menu)

    private func updateAlbumButtonTitle() {
        // Configure the pill using UIButton.Configuration so the chevron aligns with the text
        let title = selectedAlbum?.localizedTitle ?? "Tutti gli album"
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = MOYAColors.buttons
        config.baseForegroundColor = MOYAColors.mainText
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14)

        var attributed = AttributedString(title)
        attributed.font = .systemFont(ofSize: 16, weight: .semibold)
        config.attributedTitle = attributed

        config.image = UIImage(systemName: "chevron.down")
        config.imagePlacement = .trailing
        config.imagePadding = 8
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 16, weight: .bold)

        albumButton.configuration = config
    }
    
    private func updateAlbumButtonForTheme() {
        updateAlbumButtonTitle()
    }

    private func updateSortButtonTitle() {
        // Configure circular button with icon only
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = MOYAColors.buttons
        config.baseForegroundColor = MOYAColors.mainText
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)

        // Use sort icon - universal for sorting functionality
        let iconName = "arrow.up.arrow.down"
        let iconConfig = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        config.image = UIImage(systemName: iconName, withConfiguration: iconConfig)
        config.imagePlacement = .all
        
        // Remove title text
        config.title = nil
        config.attributedTitle = nil

        sortButton.configuration = config
    }
    
    private func updateSortButtonForTheme() {
        updateSortButtonTitle()
    }
    
    private func updateMediaTypeButtonTitle() {
        // Configurazione più minimalista con solo icona
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = MOYAColors.buttons
        config.baseForegroundColor = MOYAColors.mainText
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)

        // Solo icona, senza testo
        config.image = UIImage(systemName: selectedMediaType.iconName)
        config.imagePlacement = .all
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
        
        // Rimuovi il testo
        config.title = nil
        config.attributedTitle = nil

        mediaTypeButton.configuration = config
    }
    
    private func updateMediaTypeButtonForTheme() {
        updateMediaTypeButtonTitle()
    }

    private func buildSortMenu() {
        // Build actions for sort options
        let creationDateAction = UIAction(title: "Per data di creazione".loc, image: sortByCreationDate ? UIImage(systemName: "checkmark") : nil) { [weak self] _ in
            guard let self = self else { return }
            self.sortByCreationDate = true
            self.updateSortButtonTitle()
            self.loadPhotoAssets()
            self.buildSortMenu() // refresh checkmark state
        }
        
        let dateAddedAction = UIAction(title: "Per data di aggiunta".loc, image: !sortByCreationDate ? UIImage(systemName: "checkmark") : nil) { [weak self] _ in
            guard let self = self else { return }
            self.sortByCreationDate = false
            self.updateSortButtonTitle()
            self.loadPhotoAssets()
            self.buildSortMenu() // refresh checkmark state
        }
        
        sortButton.menu = UIMenu(title: "", children: [creationDateAction, dateAddedAction])
        sortButton.showsMenuAsPrimaryAction = true // Tap opens the menu anchored to the pill
    }

    private func buildAlbumMenu() {
        // Build actions from available albums and show them as a pull‑down menu from the pill
        let actions: [UIAction] = albums.map { album in
            let title = album.localizedTitle ?? "Album"
            let isSelected = (album.localIdentifier == selectedAlbum?.localIdentifier)
            return UIAction(title: title, image: isSelected ? UIImage(systemName: "checkmark") : nil) { [weak self] _ in
                guard let self = self else { return }
                self.selectedAlbum = album
                self.updateAlbumButtonTitle()
                self.buildAlbumMenu() // refresh checkmark state
                self.loadPhotoAssets()
            }
        }
        albumButton.menu = UIMenu(title: "", children: actions)
        albumButton.showsMenuAsPrimaryAction = true // Tap opens the menu anchored to the pill
    }
    
    private func buildMediaTypeMenu() {
        // Build actions for media type filtering
        let actions: [UIAction] = MediaFilterType.allCases.map { mediaType in
            let isSelected = (mediaType == selectedMediaType)
            return UIAction(
                title: mediaType.title,
                image: isSelected ? UIImage(systemName: "checkmark") : nil
            ) { [weak self] _ in
                self?.selectedMediaType = mediaType
                self?.updateMediaTypeButtonTitle()
                self?.buildMediaTypeMenu() // Rebuild menu to update checkmarks
                self?.loadPhotoAssets()
            }
        }
        
        mediaTypeButton.menu = UIMenu(title: "", children: actions)
        mediaTypeButton.showsMenuAsPrimaryAction = true
    }

    // fetchAlbums and loadPhotoAssets(for:) removed
    
    private func setupCollectionView() {
        let layout = createCompositionalLayout()
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.delegate = self
        collectionView.dataSource = self
        collectionView.backgroundColor = .clear
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.register(ImageCell.self, forCellWithReuseIdentifier: "ImageCell")
        collectionView.contentInsetAdjustmentBehavior = .always
        collectionView.showsVerticalScrollIndicator = true
        collectionView.isPrefetchingEnabled = true
        collectionView.prefetchDataSource = self
        if #available(iOS 13.0, *) {
            collectionView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
            DispatchQueue.main.async {
                for subview in self.collectionView.subviews {
                    let className = String(describing: type(of: subview))
                    if className.contains("Indicator") || className.contains("ScrollIndicator") {
                        subview.backgroundColor = MOYAColors.buttons
                        subview.layer.cornerRadius = 0 // Non arrotondata
                        subview.layer.masksToBounds = true
                        var frame = subview.frame
                        frame.size.width = 24 // Molto più grande
                        subview.frame = frame
                    }
                }
            }
        }
        view.addSubview(collectionView)
        
        // Usa l'offset fisso identico alla HomeViewController
        let collectionBottomOffset: CGFloat = -110 // Identico alla HomeViewController
        
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: albumButton.bottomAnchor, constant: 16),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: collectionBottomOffset)
        ])

        // Aggiungi gesture long press
        let longPressGesture = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPressGesture.minimumPressDuration = 0.1  // iOS gallery style - reattività immediata
        collectionView.addGestureRecognizer(longPressGesture)
    }
    
    // MARK: - UICollectionViewDataSource
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        return 1
    }


    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return assets.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "ImageCell", for: indexPath) as? ImageCell else {
            return UICollectionViewCell()
        }
        let asset = assets[indexPath.item]
        // Clear any existing image while loading new one
        cell.configure(with: nil)
        // Remove previous selection overlay if present
        cell.contentView.subviews.filter { $0.tag == 99 }.forEach { $0.removeFromSuperview() }

        // Rounded corners & shadow
        cell.contentView.layer.cornerRadius = 8
        cell.contentView.layer.masksToBounds = true
        cell.layer.shadowColor = UIColor.black.cgColor
        cell.layer.shadowOpacity = 0.15
        cell.layer.shadowRadius = 4
        cell.layer.shadowOffset = .zero
        cell.layer.masksToBounds = false

        // Load image
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.isSynchronous = false
        options.deliveryMode = .opportunistic // Carica prima la thumbnail, poi l'alta qualità se disponibile
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = true // Permette download da iCloud per le thumbnail
        
        let cellSize = self.collectionView(collectionView, layout: collectionView.collectionViewLayout, sizeForItemAt: indexPath)
        let targetSize = CGSize(width: cellSize.width * UIScreen.main.scale,
                               height: cellSize.height * UIScreen.main.scale)
        
        manager.requestImage(for: asset,
                             targetSize: targetSize,
                             contentMode: .aspectFill,
                             options: options) { image, info in
            DispatchQueue.main.async {
                // Verifica se questa cella è ancora visibile e corrisponde all'asset corretto
                if let currentIndexPath = collectionView.indexPath(for: cell),
                   currentIndexPath == indexPath,
                   let image = image {
                    cell.configure(with: image)
                }
                
                // Log per debug delle foto iCloud
                if let info = info {
                    let isInCloud = (info[PHImageResultIsInCloudKey] as? Bool) ?? false
                    let isDegraded = (info[PHImageResultIsDegradedKey] as? Bool) ?? false
                    if isInCloud {
                        print("☁️ Thumbnail caricata da iCloud: degraded=\(isDegraded)")
                    }
                }
            }
        }

        // Aggiungi icona video se necessario - con validazione rigorosa
        if asset.mediaType == .video && isValidVideoAsset(asset) {
            addVideoIcon(to: cell, duration: asset.duration)
        }
        
        // Reflect selection state
        cell.setSelected(selectedAssets.contains(asset))

        return cell
    }
    
    private func addVideoIcon(to cell: UICollectionViewCell, duration: TimeInterval) {
        // Rimuovi precedenti icone video
        cell.contentView.subviews.filter { $0.tag == 100 }.forEach { $0.removeFromSuperview() }
        
        // Container per l'icona e la durata
        let containerView = UIView()
        containerView.tag = 100
        containerView.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        containerView.layer.cornerRadius = 4
        containerView.translatesAutoresizingMaskIntoConstraints = false
        
        // Icona video
        let videoIcon = UIImageView(image: UIImage(systemName: "play.fill"))
        videoIcon.tintColor = .white
        videoIcon.contentMode = .scaleAspectFit
        videoIcon.translatesAutoresizingMaskIntoConstraints = false
        
        // Label durata
        let durationLabel = UILabel()
        durationLabel.text = formatDuration(duration)
        durationLabel.textColor = .white
        durationLabel.font = .systemFont(ofSize: 12, weight: .medium)
        durationLabel.translatesAutoresizingMaskIntoConstraints = false
        
        containerView.addSubview(videoIcon)
        containerView.addSubview(durationLabel)
        cell.contentView.addSubview(containerView)
        
        NSLayoutConstraint.activate([
            // Container positioning
            containerView.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -4),
            containerView.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -4),
            containerView.heightAnchor.constraint(equalToConstant: 20),
            
            // Video icon
            videoIcon.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 4),
            videoIcon.centerYAnchor.constraint(equalTo: containerView.centerYAnchor),
            videoIcon.widthAnchor.constraint(equalToConstant: 12),
            videoIcon.heightAnchor.constraint(equalToConstant: 12),
            
            // Duration label
            durationLabel.leadingAnchor.constraint(equalTo: videoIcon.trailingAnchor, constant: 2),
            durationLabel.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -4),
            durationLabel.centerYAnchor.constraint(equalTo: containerView.centerYAnchor)
        ])
    }
    
    private func formatDuration(_ duration: TimeInterval) -> String {
        let minutes = Int(duration) / 60
        let seconds = Int(duration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
    
    private func isValidVideoAsset(_ asset: PHAsset) -> Bool {
        // Verifica che sia effettivamente un video con durata significativa
        guard asset.mediaType == .video else { return false }
        
        // CONTROLLO PRIMARIO: esclude Live Photos che potrebbero essere classificate come video
        // Le Live Photos hanno sempre il flag photoLive attivo
        if asset.mediaSubtypes.contains(.photoLive) {
            print("🚫 Asset ignorato: è una Live Photo (non un video)")
            return false
        }
        
        // CONTROLLO DURATA: i video veri hanno durata > 1 secondo
        // Le foto, incluse quelle classificate erroneamente, hanno durata molto breve o zero
        // Alziamo la soglia a 1 secondo per maggiore sicurezza
        guard asset.duration >= 1.0 else { 
            print("🚫 Asset ignorato: durata \(String(format: "%.2f", asset.duration))s troppo breve - probabilmente una foto")
            return false 
        }
        
        // CONTROLLO RISOLUZIONE: verifica dimensioni minime per video validi
        // Video reali hanno risoluzioni ragionevoli (almeno 480p)
        guard asset.pixelWidth >= 480 && asset.pixelHeight >= 270 else {
            print("🚫 Asset ignorato: risoluzione \(asset.pixelWidth)x\(asset.pixelHeight) troppo bassa - potrebbe essere una foto o thumbnail")
            return false
        }
        
        // CONTROLLO BURST/SEQUENZE: le foto burst possono avere mediaType video
        if asset.mediaSubtypes.contains(.photoPanorama) || 
           asset.mediaSubtypes.contains(.photoHDR) ||
           asset.burstIdentifier != nil {
            print("🚫 Asset ignorato: è una foto speciale (burst/panorama/HDR) classificata come video")
            return false
        }
        
        print("✅ Video valido: durata=\(String(format: "%.1f", asset.duration))s, \(asset.pixelWidth)x\(asset.pixelHeight)")
        return true
    }
    
    private func importMixedMediaAssets(imageAssets: [PHAsset], videoAssets: [PHAsset]) {
        guard !imageAssets.isEmpty || !videoAssets.isEmpty else { return }
        
        // Mostra un indicatore di caricamento
        showLoadingIndicator()
        updateLoadingLabel("Importazione di foto e video...")
        
        var importedImages: [UIImage] = []
        var importedVideos: [URL] = []
        
        let totalAssets = imageAssets.count + videoAssets.count
        var completedRequests = 0
        var hasAtLeastOneSuccess = false
        
        // Callback di completamento condiviso
        let handleCompletion = { [weak self] in
            guard let self = self else { return }
            
            DispatchQueue.main.async {
                self.hideLoadingIndicator()
                
                let totalImported = importedImages.count + importedVideos.count
                
                if !hasAtLeastOneSuccess {
                    self.showImportError()
                } else if totalImported < totalAssets {
                    self.showPartialImportAlert(importedCount: totalImported, totalSelected: totalAssets)
                }
                
                // Importa attraverso il callback misto se entrambi i tipi sono presenti
                if !importedImages.isEmpty && !importedVideos.isEmpty {
                    self.onMixedMediaImported?(importedImages, importedVideos)
                } else if !importedImages.isEmpty {
                    self.onImagesImported?(importedImages)
                } else if !importedVideos.isEmpty {
                    self.onVideosImported?(importedVideos)
                }
                
                print("📱 Importazione completata: \(importedImages.count) foto, \(importedVideos.count) video")
                
                self.dismiss(animated: true)
                self.selectedAssets.removeAll()
                self.updateImportButtonVisibility()
            }
        }
        
        // Timeout per evitare attese infinite
        let timeoutTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: false) { _ in
            print("⏰ Timeout raggiunto per l'importazione mista")
            handleCompletion()
        }
        
        // Importa le immagini
        if !imageAssets.isEmpty {
            importImages(imageAssets) { [weak self] images in
                importedImages = images
                if !images.isEmpty { hasAtLeastOneSuccess = true }
                completedRequests += imageAssets.count
                
                DispatchQueue.main.async {
                    self?.updateLoadingProgress(Double(completedRequests) / Double(totalAssets))
                }
                
                if completedRequests >= totalAssets {
                    timeoutTimer.invalidate()
                    handleCompletion()
                }
            }
        }
        
        // Importa i video
        if !videoAssets.isEmpty {
            importVideos(videoAssets) { [weak self] videos in
                importedVideos = videos
                if !videos.isEmpty { hasAtLeastOneSuccess = true }
                completedRequests += videoAssets.count
                
                DispatchQueue.main.async {
                    self?.updateLoadingProgress(Double(completedRequests) / Double(totalAssets))
                }
                
                if completedRequests >= totalAssets {
                    timeoutTimer.invalidate()
                    handleCompletion()
                }
            }
        }
    }
    
    // Versione helper per importare solo immagini con callback
    private func importImages(_ imageAssets: [PHAsset], completion: @escaping ([UIImage]) -> Void) {
        var imagesToImport: [UIImage] = []
        let totalAssets = imageAssets.count
        var completedRequests = 0
        
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.isSynchronous = false
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        options.resizeMode = .exact
        
        for (index, asset) in imageAssets.enumerated() {
            manager.requestImage(for: asset, 
                               targetSize: PHImageManagerMaximumSize, 
                               contentMode: .aspectFit, 
                               options: options) { image, info in
                
                completedRequests += 1
                
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                let cancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
                let hasError = (info?[PHImageErrorKey] != nil)
                
                if let img = image, !isDegraded, !cancelled, !hasError {
                    imagesToImport.append(img)
                    print("✅ Immagine \(index + 1) aggiunta alla collezione mista")
                }
                
                if completedRequests >= totalAssets {
                    completion(imagesToImport)
                }
            }
        }
    }
    
    // Versione helper per importare solo video con callback  
    private func importVideos(_ videoAssets: [PHAsset], completion: @escaping ([URL]) -> Void) {
        var videosToImport: [URL] = []
        let totalAssets = videoAssets.count
        var completedRequests = 0
        
        let manager = PHImageManager.default()
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.version = .original
        
        for (index, asset) in videoAssets.enumerated() {
            manager.requestAVAsset(forVideo: asset, options: options) { avAsset, _, info in
                
                completedRequests += 1
                
                let cancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
                let hasError = (info?[PHImageErrorKey] != nil)
                
                if let urlAsset = avAsset as? AVURLAsset, !cancelled, !hasError {
                    let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                    let fileName = "video_\(UUID().uuidString).mov"
                    let destinationURL = documentsPath.appendingPathComponent(fileName)
                    
                    do {
                        try FileManager.default.copyItem(at: urlAsset.url, to: destinationURL)
                        let copiedAsset = AVAsset(url: destinationURL)
                        if copiedAsset.isReadable {
                            videosToImport.append(destinationURL)
                            print("✅ Video \(index + 1) aggiunto alla collezione mista")
                        } else {
                            try? FileManager.default.removeItem(at: destinationURL)
                        }
                    } catch {
                        videosToImport.append(urlAsset.url)
                        print("⚠️ Usando URL originale per video \(index + 1) nella collezione mista")
                    }
                }
                
                if completedRequests >= totalAssets {
                    completion(videosToImport)
                }
            }
        }
    }
    
    private func updateLoadingLabel(_ text: String) {
        loadingLabel?.text = text
    }
    
    // headerTapped removed
    
    // MARK: - UICollectionViewDelegateFlowLayout
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let spacing: CGFloat = 10
        let itemsPerRow: CGFloat = 3 // 3 foto per riga
        let totalSpacing = spacing * (itemsPerRow - 1)
        // Usa la larghezza effettiva della collection view (che già esclude i padding laterali)
        let availableWidth = collectionView.bounds.width
        let itemWidth = (availableWidth - totalSpacing) / itemsPerRow
        return CGSize(width: itemWidth, height: itemWidth)
    }
    // MARK: - Preview Overlay
    private var previewOverlay: UIView?
    private var previewPlayer: AVPlayer?
    private var previewPlayerLayer: AVPlayerLayer?

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: collectionView)
        guard let indexPath = collectionView.indexPathForItem(at: point) else { return }
        let asset = assets[indexPath.item]
        
        if gesture.state == .began {
            // Determine the cell's frame in view coordinates
            let attributes = collectionView.layoutAttributesForItem(at: indexPath)
            let cellFrameInCollection = attributes?.frame ?? .zero
            let originFrame = collectionView.convert(cellFrameInCollection, to: view)
            
            // Se è un video valido, mostra l'overlay video con riproduzione
            if asset.mediaType == .video && isValidVideoAsset(asset) {
                showVideoPreviewOverlay(for: asset, from: originFrame)
            } else {
                // Se è un'immagine, carica e mostra l'overlay immagine normale
                showImagePreviewOverlay(for: asset, from: originFrame)
            }
        } else if gesture.state == .ended || gesture.state == .cancelled {
            hidePreviewOverlay()
        }
    }

    private func showVideoPreviewOverlay(for asset: PHAsset, from originFrame: CGRect) {
        // Remove any existing overlay and stop any playing video
        previewOverlay?.removeFromSuperview()
        previewPlayer?.pause()
        previewPlayer = nil
        previewPlayerLayer?.removeFromSuperlayer()
        previewPlayerLayer = nil

        // Dimmed background overlay - IDENTICO alle foto
        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        overlay.isUserInteractionEnabled = true

        // Container per il video che inizia dalla posizione della cella - IDENTICO alle foto
        let videoContainer = UIView(frame: originFrame)
        videoContainer.backgroundColor = UIColor.black
        videoContainer.layer.cornerRadius = 18
        videoContainer.clipsToBounds = true
        overlay.addSubview(videoContainer)

        view.addSubview(overlay)
        previewOverlay = overlay

        // Add gestures to close - IDENTICO alle foto
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(hidePreviewOverlay))
        overlay.addGestureRecognizer(tapGesture)
        let swipeGesture = UISwipeGestureRecognizer(target: self, action: #selector(hidePreviewOverlay))
        swipeGesture.direction = .down
        overlay.addGestureRecognizer(swipeGesture)

        // Richiedi il video da PHAsset
        let manager = PHImageManager.default()
        let videoOptions = PHVideoRequestOptions()
        videoOptions.isNetworkAccessAllowed = true
        videoOptions.deliveryMode = .highQualityFormat
        videoOptions.version = .original

        manager.requestAVAsset(forVideo: asset, options: videoOptions) { [weak self] (avAsset, audioMix, info) in
            DispatchQueue.main.async {
                guard let self = self, 
                      let avAsset = avAsset else { 
                    self?.hidePreviewOverlay()
                    return 
                }
                
                // Calcola dimensioni finali per il video mantenendo aspect ratio
                let maxWidth = self.view.bounds.width * 0.85
                let maxHeight = self.view.bounds.height * 0.7
                
                // Ottieni aspect ratio del video usando le tracks
                avAsset.loadValuesAsynchronously(forKeys: ["tracks"]) {
                    DispatchQueue.main.async {
                        var targetWidth: CGFloat = maxWidth
                        var targetHeight: CGFloat = maxWidth * (9.0/16.0) // Default 16:9
                        
                        if avAsset.statusOfValue(forKey: "tracks", error: nil) == .loaded {
                            let videoTracks = avAsset.tracks(withMediaType: .video)
                            if let videoTrack = videoTracks.first {
                                let videoSize = videoTrack.naturalSize
                                let transform = videoTrack.preferredTransform
                                
                                // Gestisce correttamente la rotazione del video
                                var actualSize = videoSize
                                if transform.a == 0 && abs(transform.b) == 1 && transform.c == -transform.b && transform.d == 0 {
                                    // Video ruotato di 90 o 270 gradi, scambia larghezza e altezza
                                    actualSize = CGSize(width: videoSize.height, height: videoSize.width)
                                }
                                
                                let videoAspectRatio = actualSize.width / actualSize.height
                                
                                // Calcola dimensioni mantenendo l'aspect ratio
                                if videoAspectRatio > (maxWidth / maxHeight) {
                                    // Video più largo: limita dalla larghezza
                                    targetWidth = maxWidth
                                    targetHeight = maxWidth / videoAspectRatio
                                } else {
                                    // Video più alto: limita dall'altezza
                                    targetHeight = maxHeight
                                    targetWidth = maxHeight * videoAspectRatio
                                }
                            }
                        }
                        
                        let targetOrigin = CGPoint(x: (self.view.bounds.width - targetWidth) / 2,
                                                 y: (self.view.bounds.height - targetHeight) / 2)
                        let targetFrame = CGRect(origin: targetOrigin, size: CGSize(width: targetWidth, height: targetHeight))

                        // Configura AVPlayer per il video PRIMA dell'animazione
                        let playerItem = AVPlayerItem(asset: avAsset)
                        self.previewPlayer = AVPlayer(playerItem: playerItem)
                        self.previewPlayerLayer = AVPlayerLayer(player: self.previewPlayer)
                        self.previewPlayerLayer?.videoGravity = .resizeAspect  // Mantiene le proporzioni
                        
                        // IMPORTANTE: Imposta il frame finale subito per evitare scatti durante l'animazione
                        self.previewPlayerLayer?.frame = CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight)
                        videoContainer.layer.addSublayer(self.previewPlayerLayer!)

                        // ANIMAZIONE IDENTICA alle foto con spring damping - SOLO del container
                        UIView.animate(withDuration: 0.4,
                                       delay: 0,
                                       usingSpringWithDamping: 0.75,
                                       initialSpringVelocity: 0.3,
                                       options: [.curveEaseOut],
                                       animations: {
                            // Anima SOLO il container, non il player layer
                            videoContainer.frame = targetFrame
                        }, completion: { _ in
                            // DELAY prima di far partire il video (0.6 secondi come le foto)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                                self.previewPlayer?.play()
                            }
                        })
                    }
                }
            }
        }
    }

    private func showImagePreviewOverlay(for asset: PHAsset, from originFrame: CGRect) {
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.isSynchronous = false
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true

        manager.requestImage(for: asset, targetSize: CGSize(width: 900, height: 900), contentMode: .aspectFit, options: options) { [weak self] image, info in
            guard let self = self, let image = image else { return }
            
            DispatchQueue.main.async {
                self.showPreviewOverlay(with: image, from: originFrame)
            }
            
            // Log per debug
            if let info = info {
                let isInCloud = (info[PHImageResultIsInCloudKey] as? Bool) ?? false
                if isInCloud {
                    print("☁️ Anteprima caricata da iCloud")
                }
            }
        }
    }

    private func showPreviewOverlay(with image: UIImage, from originFrame: CGRect) {
        // Remove any existing overlay
        previewOverlay?.removeFromSuperview()

        // Dimmed background overlay
        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        overlay.isUserInteractionEnabled = true

        // Image view starting at the tapped cell's frame
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.layer.cornerRadius = 18
        imageView.clipsToBounds = true
        imageView.frame = originFrame
        overlay.addSubview(imageView)

        view.addSubview(overlay)
        previewOverlay = overlay

        // Add gestures to close
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(hidePreviewOverlay))
        overlay.addGestureRecognizer(tapGesture)
        let swipeDown = UISwipeGestureRecognizer(target: self, action: #selector(hidePreviewOverlay))
        swipeDown.direction = .down
        overlay.addGestureRecognizer(swipeDown)

        // Animate zoom
        let maxWidth = view.bounds.width * 0.85
        let aspectRatio = image.size.height / image.size.width
        let targetSize = CGSize(width: maxWidth, height: maxWidth * aspectRatio)
        let targetOrigin = CGPoint(x: (view.bounds.width - targetSize.width) / 2,
                                   y: (view.bounds.height - targetSize.height) / 2)
        UIView.animate(withDuration: 0.4,
                       delay: 0,
                       usingSpringWithDamping: 0.8,
                       initialSpringVelocity: 0,
                       options: [],
                       animations: {
            imageView.frame = CGRect(origin: targetOrigin, size: targetSize)
        }, completion: nil)
    }

    @objc private func hidePreviewOverlay() {
        // Ferma il video se sta riproducendo
        previewPlayer?.pause()
        previewPlayer = nil
        previewPlayerLayer?.removeFromSuperlayer()
        previewPlayerLayer = nil
        
        previewOverlay?.removeFromSuperview()
        previewOverlay = nil
    }

    // MARK: - UICollectionViewDelegate
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let asset = assets[indexPath.item]
        if selectedAssets.contains(asset) {
            selectedAssets.remove(asset)
        } else {
            selectedAssets.insert(asset)
        }
        collectionView.reloadItems(at: [indexPath])
        updateImportButtonVisibility()
    }
    
    private func updateImportButtonVisibility() {
        importButton.isHidden = selectedAssets.isEmpty
    }

    @objc private func importSelectedImages() {
        guard !selectedAssets.isEmpty else { return }
        
        // Verifica se ci sono foto di iCloud che potrebbero richiedere connessione
        checkiCloudAvailability { [weak self] hasCloudPhotos in
            if hasCloudPhotos {
                self?.showCloudDownloadWarning {
                    self?.performImport()
                }
            } else {
                self?.performImport()
            }
        }
    }
    
    private func checkiCloudAvailability(completion: @escaping (Bool) -> Void) {
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = .fastFormat
        options.isNetworkAccessAllowed = false // Non permettere download per il check
        
        var hasCloudPhotos = false
        
        // Controlla solo il primo asset per velocità
        if let firstAsset = selectedAssets.first {
            manager.requestImage(for: firstAsset, targetSize: CGSize(width: 1, height: 1), contentMode: .aspectFit, options: options) { _, info in
                let isInCloud = (info?[PHImageResultIsInCloudKey] as? Bool) ?? false
                hasCloudPhotos = isInCloud
            }
        }
        
        completion(hasCloudPhotos)
    }
    
    private func showCloudDownloadWarning(completion: @escaping () -> Void) {
        let alert = UIAlertController(
            title: "Download da iCloud",
            message: "Alcune foto selezionate sono archiviate su iCloud e verranno scaricate. Assicurati di avere una connessione internet stabile.",
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Annulla".loc, style: .cancel))
        alert.addAction(UIAlertAction(title: "Continua", style: .default) { _ in
            completion()
        })
        
        present(alert, animated: true)
    }
    
    private func performImport() {
        guard !selectedAssets.isEmpty else { return }
        
        // Separa i media per tipo con validazione per i video
        let imageAssets = selectedAssets.filter { $0.mediaType == .image }
        let videoAssets = selectedAssets.filter { $0.mediaType == .video && isValidVideoAsset($0) }
        
        // Se ci sono solo video
        if !videoAssets.isEmpty && imageAssets.isEmpty {
            importVideoAssets(Array(videoAssets))
            return
        }
        
        // Se ci sono solo immagini
        if !imageAssets.isEmpty && videoAssets.isEmpty {
            importImageAssets(Array(imageAssets))
            return
        }
        
        // Se ci sono entrambi, importa entrambi contemporaneamente
        if !imageAssets.isEmpty && !videoAssets.isEmpty {
            importMixedMediaAssets(imageAssets: Array(imageAssets), videoAssets: Array(videoAssets))
            return
        }
    }
    
    private func importImageAssets(_ imageAssets: [PHAsset]) {
        guard !imageAssets.isEmpty else { return }
        
        // Mostra un indicatore di caricamento
        showLoadingIndicator()
        
        var imagesToImport: [UIImage] = []
        let totalAssets = imageAssets.count
        var completedRequests = 0
        var hasAtLeastOneSuccess = false
        
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        
        // RISOLTO: Configura le opzioni per scaricare da iCloud
        options.isSynchronous = false // Importante: asincrono per permettere il download da iCloud
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true // Permette il download da iCloud
        options.resizeMode = .exact
        
        // Callback di progresso per foto di iCloud
        options.progressHandler = { [weak self] (progress, error, _, _) in
            DispatchQueue.main.async {
                self?.updateLoadingProgress(progress)
                if let error = error {
                    print("❌ Errore nel download da iCloud: \(error.localizedDescription)")
                }
            }
        }
        
        // Timeout per evitare attese infinite
        let timeoutTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: false) { [weak self] _ in
            print("⏰ Timeout raggiunto per il download delle immagini")
            DispatchQueue.main.async {
                self?.handleImportCompletion(
                    imagesToImport: imagesToImport,
                    hasAtLeastOneSuccess: hasAtLeastOneSuccess,
                    isTimeout: true
                )
            }
        }
        
        for (index, asset) in imageAssets.enumerated() {
            let requestID = manager.requestImage(for: asset, 
                                               targetSize: PHImageManagerMaximumSize, 
                                               contentMode: .aspectFit, 
                                               options: options) { [weak self] image, info in
                
                completedRequests += 1
                
                // Controlla se questa è l'immagine finale (non degradata)
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                let isInCloud = (info?[PHImageResultIsInCloudKey] as? Bool) ?? false
                let cancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
                let hasError = (info?[PHImageErrorKey] != nil)
                
                print("📸 Asset \(index + 1)/\(totalAssets): degraded=\(isDegraded), inCloud=\(isInCloud), cancelled=\(cancelled), error=\(hasError)")
                
                // Aggiungi l'immagine solo se non è degradata e non ci sono errori
                if let img = image, !isDegraded, !cancelled, !hasError {
                    imagesToImport.append(img)
                    hasAtLeastOneSuccess = true
                    print("✅ Immagine \(index + 1) aggiunta: \(img.size)")
                } else if hasError {
                    print("❌ Errore nell'asset \(index + 1): \(String(describing: info?[PHImageErrorKey]))")
                }
                
                // Completa l'import quando tutte le richieste sono finite
                if completedRequests >= totalAssets {
                    timeoutTimer.invalidate()
                    DispatchQueue.main.async {
                        self?.handleImportCompletion(
                            imagesToImport: imagesToImport,
                            hasAtLeastOneSuccess: hasAtLeastOneSuccess,
                            isTimeout: false
                        )
                    }
                }
            }
            
            // Log del request ID per debug
            print("🔄 Avviata richiesta \(requestID) per asset \(index + 1)/\(totalAssets)")
        }
    }
    
    private func handleImportCompletion(imagesToImport: [UIImage], hasAtLeastOneSuccess: Bool, isTimeout: Bool) {
        hideLoadingIndicator()
        
        let totalSelected = imagesToImport.count
        let importedCount = imagesToImport.count
        
        if isTimeout {
            showTimeoutAlert(importedCount: importedCount, totalSelected: totalSelected)
        } else if !hasAtLeastOneSuccess {
            showImportError()
        } else if importedCount < totalSelected {
            showPartialImportAlert(importedCount: importedCount, totalSelected: totalSelected)
        }
        
        // Importa le immagini che sono riuscite a scaricarsi
        if !imagesToImport.isEmpty {
            onImagesImported?(imagesToImport)
            print("📷 Importate \(importedCount) immagini su \(totalSelected) selezionate")
        }
        
        dismiss(animated: true)
        selectedAssets.removeAll()
        updateImportButtonVisibility()
    }
    
    private func importVideoAssets(_ videoAssets: [PHAsset]) {
        guard !videoAssets.isEmpty else { return }
        
        // Mostra un indicatore di caricamento
        showLoadingIndicator()
        
        var videosToImport: [URL] = []
        let totalAssets = videoAssets.count
        var completedRequests = 0
        var hasAtLeastOneSuccess = false
        
        let manager = PHImageManager.default()
        let options = PHVideoRequestOptions()
        
        // Configura le opzioni per scaricare da iCloud
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.version = .original  // Importante: usa la versione originale
        
        // Progress handler per video di iCloud
        options.progressHandler = { [weak self] (progress, error, _, _) in
            DispatchQueue.main.async {
                self?.updateLoadingProgress(progress)
                if let error = error {
                    print("❌ Errore nel download video da iCloud: \(error.localizedDescription)")
                }
            }
        }
        
        // Timeout per evitare attese infinite
        let timeoutTimer = Timer.scheduledTimer(withTimeInterval: 60.0, repeats: false) { [weak self] _ in
            print("⏰ Timeout raggiunto per il download dei video")
            DispatchQueue.main.async {
                self?.handleVideoImportCompletion(
                    videosToImport: videosToImport,
                    hasAtLeastOneSuccess: hasAtLeastOneSuccess,
                    isTimeout: true
                )
            }
        }
        
        for (index, asset) in videoAssets.enumerated() {
            let requestID = manager.requestAVAsset(forVideo: asset, options: options) { [weak self] avAsset, _, info in
                
                completedRequests += 1
                
                let cancelled = (info?[PHImageCancelledKey] as? Bool) ?? false
                let hasError = (info?[PHImageErrorKey] != nil)
                
                print("🎥 Video Asset \(index + 1)/\(totalAssets): cancelled=\(cancelled), error=\(hasError)")
                
                if let urlAsset = avAsset as? AVURLAsset, !cancelled, !hasError {
                    // Copia il video nella directory documenti dell'app per un accesso più stabile
                    let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                    let fileName = "video_\(UUID().uuidString).mov"
                    let destinationURL = documentsPath.appendingPathComponent(fileName)
                    
                    do {
                        // Copia il file video
                        try FileManager.default.copyItem(at: urlAsset.url, to: destinationURL)
                        
                        // Verifica che il file copiato sia valido
                        let copiedAsset = AVAsset(url: destinationURL)
                        if copiedAsset.isReadable {
                            videosToImport.append(destinationURL)
                            hasAtLeastOneSuccess = true
                            print("✅ Video \(index + 1) copiato e verificato: \(fileName)")
                        } else {
                            print("❌ Video copiato non è leggibile: \(fileName)")
                            // Rimuovi il file corrotto
                            try? FileManager.default.removeItem(at: destinationURL)
                        }
                    } catch {
                        print("❌ Errore nella copia del video: \(error.localizedDescription)")
                        // Fallback: usa l'URL originale
                        videosToImport.append(urlAsset.url)
                        hasAtLeastOneSuccess = true
                        print("⚠️ Usando URL originale come fallback per video \(index + 1)")
                    }
                } else if hasError {
                    print("❌ Errore nel video asset \(index + 1): \(String(describing: info?[PHImageErrorKey]))")
                }
                
                // Completa l'import quando tutte le richieste sono finite
                if completedRequests >= totalAssets {
                    timeoutTimer.invalidate()
                    DispatchQueue.main.async {
                        self?.handleVideoImportCompletion(
                            videosToImport: videosToImport,
                            hasAtLeastOneSuccess: hasAtLeastOneSuccess,
                            isTimeout: false
                        )
                    }
                }
            }
            
            print("🔄 Avviata richiesta video \(requestID) per asset \(index + 1)/\(totalAssets)")
        }
    }
    
    private func handleVideoImportCompletion(videosToImport: [URL], hasAtLeastOneSuccess: Bool, isTimeout: Bool) {
        hideLoadingIndicator()
        
        let importedCount = videosToImport.count
        
        if isTimeout {
            showTimeoutAlert(importedCount: importedCount, totalSelected: selectedAssets.count)
        } else if !hasAtLeastOneSuccess {
            showImportError()
        } else if importedCount < selectedAssets.count {
            showPartialImportAlert(importedCount: importedCount, totalSelected: selectedAssets.count)
        }
        
        // Importa i video che sono riusciti a scaricarsi
        if !videosToImport.isEmpty {
            onVideosImported?(videosToImport)
            print("🎬 Importati \(importedCount) video su \(selectedAssets.count) selezionati")
        }
        
        dismiss(animated: true)
        selectedAssets.removeAll()
        updateImportButtonVisibility()
    }
    
    // MARK: - Loading Indicator
    
    private func showLoadingIndicator() {
        // Rimuovi overlay esistente
        hideLoadingIndicator()
        
        // Crea overlay semi-trasparente
        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        
        // Container per il contenuto di loading
        let container = UIView()
        container.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.95)
        container.layer.cornerRadius = 16
        container.translatesAutoresizingMaskIntoConstraints = false
        overlay.addSubview(container)
        
        // Activity indicator
        let activityIndicator = UIActivityIndicatorView(style: .large)
        activityIndicator.color = MOYAColors.background
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        activityIndicator.startAnimating()
        container.addSubview(activityIndicator)
        
        // Label di testo
        let label = UILabel()
        label.text = "Scaricamento da iCloud...".loc
        label.textColor = MOYAColors.background
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        self.loadingLabel = label
        
        // Progress bar
        let progress = UIProgressView(progressViewStyle: .default)
        progress.progressTintColor = MOYAColors.buttons
        progress.trackTintColor = MOYAColors.background.withAlphaComponent(0.3)
        progress.translatesAutoresizingMaskIntoConstraints = false
        progress.progress = 0.0
        container.addSubview(progress)
        self.progressView = progress
        
        view.addSubview(overlay)
        self.loadingOverlay = overlay
        
        // Layout constraints
        NSLayoutConstraint.activate([
            container.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            container.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            container.widthAnchor.constraint(equalToConstant: 280),
            container.heightAnchor.constraint(equalToConstant: 120),
            
            activityIndicator.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            activityIndicator.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            
            label.topAnchor.constraint(equalTo: activityIndicator.bottomAnchor, constant: 12),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            
            progress.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 12),
            progress.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            progress.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            progress.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -16)
        ])
        
        // Animazione di apparizione
        overlay.alpha = 0
        UIView.animate(withDuration: 0.3) {
            overlay.alpha = 1
        }
    }
    
    private func updateLoadingProgress(_ progress: Double) {
        progressView?.progress = Float(progress)
        
        if progress > 0 {
            loadingLabel?.text = "Scaricamento: \(Int(progress * 100))%"
        }
    }
    
    private func hideLoadingIndicator() {
        guard let overlay = loadingOverlay else { return }
        
        UIView.animate(withDuration: 0.3, animations: {
            overlay.alpha = 0
        }) { _ in
            overlay.removeFromSuperview()
        }
        
        loadingOverlay = nil
        loadingLabel = nil
        progressView = nil
    }
    
    private func showImportError() {
        let alert = UIAlertController(
            title: "Errore di importazione".loc,
            message: "Non è stato possibile scaricare le foto da iCloud. Verifica la connessione internet e riprova.".loc,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        present(alert, animated: true)
    }
    
    private func showTimeoutAlert(importedCount: Int, totalSelected: Int) {
        let message: String
        if importedCount > 0 {
            message = "Timeout raggiunto. Importate \(importedCount) di \(totalSelected) foto. Le rimanenti potrebbero richiedere più tempo per il download da iCloud."
        } else {
            message = "Timeout raggiunto. Nessuna foto è stata importata. Verifica la connessione internet e riprova."
        }
        
        let alert = UIAlertController(
            title: "Download incompleto",
            message: message,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        present(alert, animated: true)
    }
    
    private func showPartialImportAlert(importedCount: Int, totalSelected: Int) {
        let message = "Importate \(importedCount) di \(totalSelected) foto. Alcune foto potrebbero non essere disponibili o richiedere più tempo per il download da iCloud."
        
        let alert = UIAlertController(
            title: "Importazione parziale",
            message: message,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        present(alert, animated: true)
    }
    // MARK: - UICollectionViewDataSourcePrefetching
    func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        let assetsToCache = indexPaths.compactMap { $0.item < assets.count ? assets[$0.item] : nil }
        cachingManager.startCachingImages(for: assetsToCache,
                                          targetSize: lowResThumbnailSize,
                                          contentMode: .aspectFill,
                                          options: nil)
    }

    func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        let assetsToCancel = indexPaths.compactMap { $0.item < assets.count ? assets[$0.item] : nil }
        cachingManager.stopCachingImages(for: assetsToCancel,
                                         targetSize: lowResThumbnailSize,
                                         contentMode: .aspectFill,
                                         options: nil)
    }
}
