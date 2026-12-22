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
    /// Mette in galleria un file importato, appena è pronto.
    var addToGallery: ((GalleryImporter.File) throws -> Void)?
    /// Fine dell'import, anche se annullato: qualcosa è stato aggiunto.
    var onImported: (() -> Void)?
    private var importTask: Task<Void, Never>?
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

    // Celle e prefetch devono chiedere la stessa misura con le stesse opzioni, o la cache non serve
    private let thumbnailManager = PHCachingImageManager()
    private let thumbnailOptions: PHImageRequestOptions = {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic // prima una versione ridotta, poi quella definitiva
        options.resizeMode = .exact
        options.isNetworkAccessAllowed = true
        return options
    }()
    private var thumbnailPixelSize: CGSize {
        let side = (collectionView.bounds.width / 3 * UIScreen.main.scale).rounded()
        return CGSize(width: side, height: side)
    }
    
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
        importButton.accessibilityLabel = "Importa".loc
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
        sortButton.accessibilityLabel = "Ordina".loc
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
        // Solo album con almeno una foto o un video
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d",
                                        PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        options.fetchLimit = 1
        self.albums = allAlbums.filter { PHAsset.fetchAssets(in: $0, options: options).count > 0 }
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
        }
        
        var fetchResult: PHFetchResult<PHAsset>
        if let album = selectedAlbum {
            fetchResult = PHAsset.fetchAssets(in: album, options: fetchOptions)
        } else {
            // Fetch assets generici per supportare sia foto che video
            fetchResult = PHAsset.fetchAssets(with: fetchOptions)
        }
        
        // Senza ordinamento Foto dà gli elementi nell'ordine in cui sono stati aggiunti, dal più vecchio
        let assets = fetchResult.objects(at: IndexSet(integersIn: 0..<fetchResult.count))
        self.assets = sortByCreationDate ? assets : assets.reversed()
        DispatchQueue.main.async {
            self.collectionView.reloadData()
        }
    }

    // showAlbumSelection is no longer used (replaced by pull-down menu)

    private func updateAlbumButtonTitle() {
        // Configure the pill using UIButton.Configuration so the chevron aligns with the text
        let title = selectedAlbum?.localizedTitle ?? "Tutti gli album".loc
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
        
        mediaTypeButton.accessibilityLabel = "Mostra".loc
        mediaTypeButton.accessibilityValue = selectedMediaType.title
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
        longPressGesture.minimumPressDuration = 0.3 // meno, e un tocco un po' lento apriva l'anteprima invece di selezionare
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
        // Reset esplicito del badge video per evitare riuso sporco tra foto e video
        cell.hideVideoIndicator()
        cell.contentView.subviews.filter { $0.tag == 100 }.forEach { $0.removeFromSuperview() }

        // Rounded corners & shadow
        cell.contentView.layer.cornerRadius = 8
        cell.contentView.layer.masksToBounds = true
        cell.layer.shadowColor = UIColor.black.cgColor
        cell.layer.shadowOpacity = 0.15
        cell.layer.shadowRadius = 4
        cell.layer.shadowOffset = .zero
        cell.layer.masksToBounds = false

        thumbnailManager.requestImage(for: asset, targetSize: thumbnailPixelSize, contentMode: .aspectFill,
                                      options: thumbnailOptions) { [weak self, weak cell] image, _ in
            // La cella può essere già passata a un altro elemento
            guard let self = self, let cell = cell, let image = image,
                  let current = collectionView.indexPath(for: cell),
                  current.item < self.assets.count, self.assets[current.item] == asset else { return }
            cell.configure(with: image)
        }

        // Aggiungi icona video se necessario - con validazione rigorosa
        if asset.mediaType == .video {
            cell.showVideoIndicator(duration: asset.duration)
        } else {
            cell.hideVideoIndicator()
        }
        
        cell.describe(isVideo: asset.mediaType == .video, duration: asset.duration, date: asset.creationDate)
        // Reflect selection state
        cell.setSelected(selectedAssets.contains(asset))

        return cell
    }
    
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
    // MARK: - Anteprima (pressione lunga)
    private weak var previewOverlay: MediaPreviewOverlay?
    private var isPreviewing = false

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            guard let indexPath = collectionView.indexPathForItem(at: gesture.location(in: collectionView)),
                  let attributes = collectionView.layoutAttributesForItem(at: indexPath) else { return }
            let asset = assets[indexPath.item]
            let originFrame = collectionView.convert(attributes.frame, to: view)
            isPreviewing = true
            previewOverlay?.close()
            if asset.mediaType == .video {
                previewVideo(asset, from: originFrame)
            } else {
                previewPhoto(asset, from: originFrame)
            }
        case .ended, .cancelled:
            isPreviewing = false
            previewOverlay?.close()
        default:
            break
        }
    }

    private func previewVideo(_ asset: PHAsset, from originFrame: CGRect) {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.version = .current // la stessa che si importa
        previewOverlay = MediaPreviewOverlay.showVideo(from: originFrame, in: view, style: .importer) { completion in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in completion(avAsset) }
        }
    }

    private func previewPhoto(_ asset: PHAsset, from originFrame: CGRect) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 900, height: 900),
                                              contentMode: .aspectFit, options: options) { [weak self] image, _ in
            DispatchQueue.main.async {
                // Con iCloud la foto può arrivare quando il dito si è già alzato
                guard let self = self, self.isPreviewing, let image = image else { return }
                self.previewOverlay?.close()
                self.previewOverlay = MediaPreviewOverlay.showPhoto(image, from: originFrame, in: self.view, style: .importer)
            }
        }
    }

    // MARK: - UICollectionViewDelegate
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false) // la spunta la gestisce la cella
        let asset = assets[indexPath.item]
        if selectedAssets.contains(asset) {
            selectedAssets.remove(asset)
        } else {
            selectedAssets.insert(asset)
        }
        (collectionView.cellForItem(at: indexPath) as? ImageCell)?.setSelected(selectedAssets.contains(asset))
        updateImportButtonVisibility()
    }

    private func updateImportButtonVisibility() {
        importButton.isHidden = selectedAssets.isEmpty
    }

    // MARK: - Import

    @objc private func importSelectedImages() {
        guard importTask == nil, !selectedAssets.isEmpty, let addToGallery = addToGallery else { return }
        // Ogni elemento va in cima alla galleria: importando dal più vecchio resta in alto il più recente
        let sources = selectedAssets.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }

        showLoadingIndicator()
        importTask = Task { @MainActor in
            let outcome = await GalleryImporter.run(sources, load: { try await GalleryImporter.load($0, onProgress: $1) },
                                                    add: addToGallery, onProgress: { self.showProgress($0) })
            importTask = nil
            finishImport(outcome, total: sources.count)
        }
    }

    /// Resta selezionato solo ciò che non è stato importato, così si può riprovare.
    private func finishImport(_ outcome: GalleryImporter.Outcome<PHAsset>, total: Int) {
        hideLoadingIndicator()
        selectedAssets.subtract(outcome.imported)
        updateImportButtonVisibility()
        for indexPath in collectionView.indexPathsForVisibleItems {
            (collectionView.cellForItem(at: indexPath) as? ImageCell)?.setSelected(selectedAssets.contains(assets[indexPath.item]))
        }
        if !outcome.imported.isEmpty { onImported?() }

        let count = outcome.imported.count
        if count == total {
            dismiss(animated: true)
        } else if outcome.saveError != nil {
            showAlert(title: "Errore di salvataggio".loc,
                      message: String(format: "Importati: %d di %d. Controlla lo spazio libero sull'iPhone e riprova.".loc, count, total))
        } else if outcome.wasCancelled {
            if count > 0 { view.showToast(message: String(format: "Importati: %d di %d".loc, count, total)) }
        } else {
            showAlert(title: "Importazione incompleta".loc,
                      message: String(format: "Importati: %d di %d. Gli altri non sono disponibili: se sono su iCloud, controlla la connessione e riprova.".loc, count, total))
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        present(alert, animated: true)
    }

    @objc private func cancelImport() {
        importTask?.cancel()
    }
    
    // MARK: - Loading Indicator
    
    private func showLoadingIndicator() {
        // Rimuovi overlay esistente
        hideLoadingIndicator()
        
        // Crea overlay semi-trasparente
        let overlay = UIView(frame: view.bounds)
        overlay.accessibilityViewIsModal = true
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
        
        let cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla".loc, for: .normal)
        cancelButton.setTitleColor(MOYAColors.background, for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        cancelButton.addTarget(self, action: #selector(cancelImport), for: .touchUpInside)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(cancelButton)

        // Layout constraints
        NSLayoutConstraint.activate([
            container.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            container.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            container.widthAnchor.constraint(equalToConstant: 280),
            
            activityIndicator.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            activityIndicator.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            
            label.topAnchor.constraint(equalTo: activityIndicator.bottomAnchor, constant: 12),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            
            progress.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 12),
            progress.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            progress.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),

            cancelButton.topAnchor.constraint(equalTo: progress.bottomAnchor, constant: 8),
            cancelButton.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            cancelButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 120),
            cancelButton.heightAnchor.constraint(equalToConstant: 44),
            cancelButton.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -4)
        ])
        
        // Animazione di apparizione
        overlay.alpha = 0
        UIView.animate(withDuration: 0.3) {
            overlay.alpha = 1
        }
    }
    
    private func showProgress(_ progress: GalleryImporter.Progress) {
        loadingLabel?.text = String(format: "Importazione %d di %d".loc, progress.current, progress.total)
        progressView?.setProgress(Float(progress.overall), animated: true)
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
    
    // MARK: - UICollectionViewDataSourcePrefetching
    func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        thumbnailManager.startCachingImages(for: assets(at: indexPaths), targetSize: thumbnailPixelSize,
                                            contentMode: .aspectFill, options: thumbnailOptions)
    }

    func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        thumbnailManager.stopCachingImages(for: assets(at: indexPaths), targetSize: thumbnailPixelSize,
                                           contentMode: .aspectFill, options: thumbnailOptions)
    }

    private func assets(at indexPaths: [IndexPath]) -> [PHAsset] {
        indexPaths.compactMap { $0.item < assets.count ? assets[$0.item] : nil }
    }
}
