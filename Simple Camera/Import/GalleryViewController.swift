import UIKit
import Photos

/// Import dal rullino: griglia di foto e video da scegliere (`ImportFilterBar` sceglie quali mostrare).
/// La copia dei file la fa `GalleryImporter`.
final class GalleryViewController: UIViewController {
    /// Mette in galleria un file importato, appena è pronto.
    var addToGallery: ((GalleryImporter.File) throws -> Void)?
    /// Fine dell'import, anche se annullato: qualcosa è stato aggiunto.
    var onImported: (() -> Void)?
    /// Tocco sulla scheda Fotocamera: la apre la Home, a import chiuso.
    var onCamera: (() -> Void)?

    private var assets: [PHAsset] = []
    private var selectedAssets: Set<PHAsset> = []
    private var importTask: Task<Void, Never>?

    private let titleLabel = UILabel()
    private let importButton = UIButton(type: .system)
    private let filterBar = ImportFilterBar()
    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: Self.layout)

    private weak var previewOverlay: MediaPreviewOverlay?
    private var isPreviewing = false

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
        let side = (collectionView.bounds.width / 3 * traitCollection.displayScale).rounded()
        return CGSize(width: side, height: side)
    }
    
    // MARK: - Schermata

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MOYAColors.background
        setupHeader()
        setupCollectionView()
        _ = embedTabBar(selected: .gallery) { [weak self] tab in
            switch tab {
            case .home: self?.dismiss(animated: true)
            case .camera: self?.dismiss(animated: true) { [onCamera = self?.onCamera] in onCamera?() }
            case .gallery: break
            }
        }
        filterBar.onChange = { [weak self] query in
            guard let self else { return }
            self.assets = query.assets()
            self.collectionView.reloadData()
        }
        requestPhotoLibraryAccess()
    }

    private func setupHeader() {
        titleLabel.text = "Galleria".loc
        titleLabel.font = .moyaTitle(size: 36)
        titleLabel.textColor = MOYAColors.uiElements

        importButton.accessibilityLabel = "Importa".loc
        importButton.setImage(UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .bold)), for: .normal)
        importButton.tintColor = MOYAColors.uiElements
        importButton.backgroundColor = MOYAColors.buttons
        importButton.layer.cornerRadius = 22
        importButton.isHidden = true
        importButton.addAction(UIAction { [weak self] _ in self?.importSelected() }, for: .touchUpInside)

        for subview in [titleLabel, importButton, filterBar] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            importButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            importButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            importButton.heightAnchor.constraint(equalToConstant: 44),
            importButton.widthAnchor.constraint(equalTo: importButton.heightAnchor),
            filterBar.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            filterBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            filterBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20)
        ])
    }

    private func setupCollectionView() {
        collectionView.delegate = self
        collectionView.dataSource = self
        collectionView.prefetchDataSource = self
        collectionView.backgroundColor = .clear
        collectionView.register(ImageCell.self, forCellWithReuseIdentifier: "ImageCell")
        collectionView.contentInsetAdjustmentBehavior = .always
        collectionView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: filterBar.bottomAnchor, constant: 16),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110)
        ])

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.3 // meno, e un tocco un po' lento apriva l'anteprima invece di selezionare
        collectionView.addGestureRecognizer(longPress)
    }

    /// Tre quadrati per riga.
    private static var layout: UICollectionViewLayout {
        let item = NSCollectionLayoutItem(layoutSize: .init(widthDimension: .fractionalWidth(1.0 / 3.0),
                                                            heightDimension: .fractionalWidth(1.0 / 3.0)))
        let group = NSCollectionLayoutGroup.horizontal(
            layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .fractionalWidth(1.0 / 3.0)),
            subitems: [item])
        group.interItemSpacing = .fixed(10)
        let section = NSCollectionLayoutSection(group: group)
        section.interGroupSpacing = 8
        section.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 0)
        return UICollectionViewCompositionalLayout(section: section)
    }

    private func requestPhotoLibraryAccess() {
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
            // Fuori dal main thread: con molti album richiede un attimo
            let albums = status == .authorized || status == .limited ? PhotoLibraryQuery.albums() : nil
            DispatchQueue.main.async {
                if let albums {
                    self?.filterBar.setAlbums(albums)
                } else {
                    self?.showAlert(title: "Permesso negato".loc, message: "Consenti l'accesso alle foto per importare immagini.".loc)
                }
            }
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        present(alert, animated: true)
    }

    // MARK: - Import

    private func importSelected() {
        guard importTask == nil, !selectedAssets.isEmpty, let addToGallery else { return }
        // Ogni elemento va in cima alla galleria: importando dal più vecchio resta in alto il più recente
        let sources = selectedAssets.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }

        let progressView = ImportProgressView.show(in: view) { [weak self] in self?.importTask?.cancel() }
        importTask = Task { @MainActor in
            let outcome = await GalleryImporter.run(sources, load: { try await GalleryImporter.load($0, onProgress: $1) },
                                                    add: addToGallery, onProgress: { progressView.update($0) })
            importTask = nil
            progressView.close()
            finishImport(outcome, total: sources.count)
        }
    }

    /// Resta selezionato solo ciò che non è stato importato, così si può riprovare.
    private func finishImport(_ outcome: GalleryImporter.Outcome<PHAsset>, total: Int) {
        selectedAssets.subtract(outcome.imported)
        importButton.isHidden = selectedAssets.isEmpty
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

    // MARK: - Anteprima (pressione lunga)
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
        previewOverlay = MediaPreviewOverlay.showVideo(from: originFrame, in: view) { completion in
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
                self.previewOverlay = MediaPreviewOverlay.showPhoto(image, from: originFrame, in: self.view)
            }
        }
    }
}

// MARK: - Griglia

extension GalleryViewController: UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDataSourcePrefetching {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        assets.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "ImageCell", for: indexPath)
        guard let cell = cell as? ImageCell else { return cell }
        let asset = assets[indexPath.item], isVideo = asset.mediaType == .video
        cell.configure(with: nil)
        cell.contentView.layer.cornerRadius = 8
        cell.layer.shadowOpacity = 0.15
        cell.layer.shadowRadius = 4
        cell.layer.shadowOffset = .zero
        if isVideo { cell.showVideoIndicator(duration: asset.duration) } else { cell.hideVideoIndicator() }
        cell.describe(isVideo: isVideo, duration: asset.duration, date: asset.creationDate)
        cell.setSelected(selectedAssets.contains(asset))

        thumbnailManager.requestImage(for: asset, targetSize: thumbnailPixelSize, contentMode: .aspectFill,
                                      options: thumbnailOptions) { [weak self, weak cell] image, _ in
            // La cella può essere già passata a un altro elemento
            guard let self, let cell, let image, let current = collectionView.indexPath(for: cell),
                  current.item < self.assets.count, self.assets[current.item] == asset else { return }
            cell.configure(with: image)
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false) // la spunta la gestisce la cella
        let asset = assets[indexPath.item]
        if selectedAssets.remove(asset) == nil { selectedAssets.insert(asset) }
        (collectionView.cellForItem(at: indexPath) as? ImageCell)?.setSelected(selectedAssets.contains(asset))
        importButton.isHidden = selectedAssets.isEmpty
    }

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
