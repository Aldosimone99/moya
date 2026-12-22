import UIKit
import SwiftUI

/// La schermata principale: griglia della galleria, selezione e apertura di camera, import ed editor.
/// Elenco e file stanno in `GalleryStore`; le viste nella cartella `Gallery`.
class HomeViewController: UIViewController {
    private let store = GalleryStore()
    private lazy var actions = GalleryActions(store: store)
    private lazy var space = GallerySpaceAdvisor(store: store, actions: actions)
    private let thumbnails = GalleryThumbnailStore.shared
    private let thumbnailQueue = DispatchQueue(label: "com.simplecamera.cache", qos: .userInitiated)

    // Identificatori e non posizioni: un video che arriva a selezione aperta sposta le celle
    private var selectedIDs = Set<String>()
    /// Con la selezione aperta un tocco segna la voce, altrimenti la apre a schermo intero.
    private var isSelecting = false
    private var selectedItems: [GalleryItem] {
        store.items.filter { selectedIDs.contains($0.stableID) }
    }

    private var tabBar: UIHostingController<TabBarView>!
    private var actionBarController: UIHostingController<GalleryActionBarView>?

    private let header = HomeHeaderView()
    private var collectionView: UICollectionView!
    /// La griglia lavora su `stableID`; `gridItems` sono le voci mostrate adesso.
    private var dataSource: UICollectionViewDiffableDataSource<Int, String>!
    private var gridItems: [String: GalleryItem] = [:]
    private lazy var emptyStateView = GalleryEmptyStateView(tabBarWidth: TabBarView.width(in: view.bounds.width))
    /// Il video in esportazione.
    private var processingIDs: Set<String> = []
    private weak var viewer: GalleryViewerViewController?

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var shouldAutorotate: Bool { false }

    // MARK: - Ciclo di vita

    override func viewDidLoad() {
        super.viewDidLoad()

        setupActions()
        setupHeader()
        tabBar = embedTabBar(selected: .home) { [weak self] in self?.tabSelected($0) }
        setupCollectionView()

        // Tocco fuori dalle celle: annulla la selezione
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleBackgroundTap))
        tapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(tapGesture)

        store.addMissingVideos { [weak self] in self?.reloadGallery() }
        preloadThumbnails()
        updateEmptyStateVisibility(animated: false)
        importSharedImageIfAvailable()

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(themeDidChange), name: .themeChanged, object: nil)
        center.addObserver(self, selector: #selector(videoSaveStarted(_:)), name: .init("VideoSaveStarted"), object: nil)
        center.addObserver(self, selector: #selector(videoSaveCompleted(_:)), name: .init("VideoSaveCompleted"), object: nil)
        center.addObserver(self, selector: #selector(videoSavedToApp(_:)), name: .init("VideoSavedToApp"), object: nil)
        center.addObserver(self, selector: #selector(didReceiveMemoryWarningNotification),
                           name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        space.check(from: self)
    }

    @objc private func didReceiveMemoryWarningNotification() {
        thumbnails.removeAllFromMemory()
    }

    // MARK: - Interfaccia

    private func setupHeader() {
        view.backgroundColor = MOYAColors.background
        header.isSelectHidden = store.items.isEmpty
        header.onSelect = { [weak self] in self?.startSelection() }
        header.onSettings = { [weak self] in
            let settings = SettingsViewController()
            settings.modalPresentationStyle = .fullScreen
            self?.present(settings, animated: true)
        }
        header.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(header)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            header.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            header.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20)
        ])
    }

    private func setupActions() {
        actions.host = self
        actions.isProcessing = { [weak self] in self?.processingIDs.contains($0) == true }
        actions.onChanged = { [weak self] in self?.updateGrid() }
        actions.onDeleted = { [weak self] in
            guard let self else { return }
            if self.isSelecting { self.cancelSelection() }
            self.updateGrid(animated: true)
            self.updateEmptyStateVisibility()
        }
        space.onChanged = { [weak self] in
            guard let self else { return }
            if self.isSelecting { self.cancelSelection() }
            self.reloadGallery()
        }
    }

    private func setupCollectionView() {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumLineSpacing = 20 // Aumentato lo spazio verticale tra le righe
        layout.minimumInteritemSpacing = 15 // Spazio tra le celle in una stessa riga
        layout.sectionInset = UIEdgeInsets(top: 10, left: 0, bottom: 10, right: 0) // Aggiunto padding verticale

        // Inizializza la collezione
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.delegate = self
        collectionView.backgroundColor = .clear
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.register(ImageCell.self, forCellWithReuseIdentifier: "ImageCell")
        collectionView.contentInsetAdjustmentBehavior = .always // Assicura che il contenuto rispetti i safe area
        collectionView.showsVerticalScrollIndicator = false // Nasconde la barra di scorrimento verticale
        view.addSubview(collectionView)
        setupDataSource()

        // Pressione lunga: apre la selezione con quella voce già segnata
        let longPressGesture = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPressOnPhoto(_:)))
        longPressGesture.minimumPressDuration = 0.35
        collectionView.addGestureRecognizer(longPressGesture)

        // Aggiungi contraints per posizionare la collezione
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110) // Aumentato da -100 a -110
        ])

        emptyStateView.isHidden = true
        emptyStateView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyStateView)
        NSLayoutConstraint.activate([
            emptyStateView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            emptyStateView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            emptyStateView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            emptyStateView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110)
        ])
    }

    private func updateEmptyStateVisibility(animated: Bool = true) {
        let shouldShowEmptyState = store.items.isEmpty
        header.isSelectHidden = shouldShowEmptyState || isSelecting
        
        // Se è la prima volta o lo stato dovrebbe cambiare
        if shouldShowEmptyState != !emptyStateView.isHidden {
            // Anima la transizione tra empty state e collection view
            UIView.animate(withDuration: animated ? 0.4 : 0, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.2, options: [.curveEaseInOut], animations: {
                if shouldShowEmptyState {
                    // Mostra empty state, nascondi collection view
                    self.emptyStateView.isHidden = false
                    self.emptyStateView.alpha = 1.0
                    self.emptyStateView.transform = .identity
                    
                    self.collectionView.alpha = 0.0
                    self.collectionView.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
                } else {
                    // Nascondi empty state, mostra collection view
                    self.emptyStateView.alpha = 0.0
                    self.emptyStateView.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
                    
                    self.collectionView.isHidden = false
                    self.collectionView.alpha = 1.0
                    self.collectionView.transform = .identity
                }
            }) { _ in
                // Completa la transizione nascondendo definitivamente la vista non utilizzata
                if shouldShowEmptyState {
                    self.collectionView.isHidden = true
                    self.collectionView.transform = .identity  // Reset per la prossima volta
                } else {
                    self.emptyStateView.isHidden = true
                    self.emptyStateView.transform = .identity  // Reset per la prossima volta
                }
            }
        }
    }

    private func setupDataSource() {
        dataSource = UICollectionViewDiffableDataSource(collectionView: collectionView) { [weak self] collectionView, indexPath, id in
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "ImageCell", for: indexPath)
            if let cell = cell as? ImageCell, let item = self?.gridItems[id] { self?.configure(cell, with: item) }
            return cell
        }
        updateGrid()
    }

    private func configure(_ cell: ImageCell, with item: GalleryItem) {
        let thumbnail = thumbnails.cachedThumbnail(for: item.imagePath)
        cell.configure(with: thumbnail ?? ImageCell.placeholder, isModified: item.isModified)
        if thumbnail == nil { loadThumbnail(for: item.imagePath) }

        cell.setSelected(selectedIDs.contains(item.stableID), isSelecting: isSelecting)
        cell.isProcessing = processingIDs.contains(item.stableID)
        if item.isVideo {
            cell.showVideoIndicator(duration: item.duration)
        } else {
            cell.hideVideoIndicator()
        }
        cell.describe(isVideo: item.isVideo, duration: item.duration, isModified: item.isModified)
    }

    /// Porta la griglia allo stato attuale della galleria, aggiornando anche le celle già presenti.
    private func updateGrid(animated: Bool = false, completion: (() -> Void)? = nil) {
        var snapshot = NSDiffableDataSourceSnapshot<Int, String>()
        snapshot.appendSections([0])
        // Un indice delle vecchie versioni potrebbe avere due voci uguali, e qui sarebbero un crash
        var seen = Set<String>()
        snapshot.appendItems(store.items.map(\.stableID).filter { seen.insert($0).inserted })
        gridItems = Dictionary(store.items.map { ($0.stableID, $0) }, uniquingKeysWith: { first, _ in first })
        snapshot.reconfigureItems(dataSource.snapshot().itemIdentifiers.filter(seen.contains))
        dataSource.apply(snapshot, animatingDifferences: animated, completion: completion)
        viewer?.update(items: store.items)
        viewer?.processingIDs = processingIDs
    }

    private func item(at indexPath: IndexPath) -> GalleryItem? {
        dataSource.itemIdentifier(for: indexPath).flatMap { gridItems[$0] }
    }

    private func reloadGallery(scrollToTop: Bool = false) {
        updateEmptyStateVisibility()
        updateGrid()
        if scrollToTop { scrollToFirstItem() }
    }

    private func scrollToFirstItem() {
        guard !store.items.isEmpty else { return }
        collectionView.scrollToItem(at: IndexPath(item: 0, section: 0), at: .top, animated: true)
    }

    // MARK: - Miniature

    /// Prepara in background le miniature delle prime celle; le altre si caricano quando servono.
    private func preloadThumbnails() {
        for item in store.items.prefix(12) where thumbnails.cachedThumbnail(for: item.imagePath) == nil {
            loadThumbnail(for: item.imagePath)
        }
    }

    private func loadThumbnail(for path: String) {
        thumbnailQueue.async { [weak self] in
            guard let self = self, let thumbnail = self.thumbnails.thumbnail(for: path) else { return }
            DispatchQueue.main.async { self.showThumbnail(thumbnail, forPath: path) }
        }
    }

    /// Mette la miniatura nella cella visibile che mostra ancora quel file.
    private func showThumbnail(_ thumbnail: UIImage, forPath path: String) {
        for indexPath in collectionView.indexPathsForVisibleItems {
            guard let item = self.item(at: indexPath), item.imagePath == path,
                  let cell = collectionView.cellForItem(at: indexPath) as? ImageCell else { continue }
            cell.configure(with: thumbnail, isModified: item.isModified)
        }
    }

    // MARK: - Navigazione

    private func tabSelected(_ tab: TabbedItems?) {
        switch tab {
        case .camera: openCamera()
        case .gallery: openGallery()
        case .home, nil: break
        }
    }

    private func openCamera() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        let cameraVC = CameraViewController()
        cameraVC.delegate = self
        cameraVC.modalPresentationStyle = .fullScreen
        cameraVC.modalTransitionStyle = .crossDissolve
        present(cameraVC, animated: true)
    }

    private func openGallery() {
        let galleryVC = GalleryViewController()
        galleryVC.modalPresentationStyle = .fullScreen
        galleryVC.addToGallery = { [weak self] file in try self?.store.add(file) }
        galleryVC.onCamera = { [weak self] in self?.openCamera() }
        galleryVC.onImported = { [weak self] in self?.reloadGallery(scrollToTop: true) }
        present(galleryVC, animated: true)
    }

    // Importa la foto condivisa tramite App Group
    private func importSharedImageIfAvailable() {
        let appGroupID = "com.aldosimone.moya" // Deve essere identico a quello usato nell'estensione!
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else { return }
        let fileURL = container.appendingPathComponent("shared.jpg")
        guard let image = UIImage(contentsOfFile: fileURL.path),
              actions.saving({ try store.addPhoto(image) }) != nil else { return }
        reloadGallery()
        view.showToast(message: "Foto importata dalla condivisione!".loc)
        try? FileManager.default.removeItem(at: fileURL)
    }

    // MARK: - Tema

    @objc private func themeDidChange() {
        UIView.animate(withDuration: 0.4, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
            self.view.backgroundColor = MOYAColors.background
            self.header.updateColors()
            self.emptyStateView.updateColors()
        }
        updateGrid()
    }

    // MARK: - Video dalla camera e in esportazione

    /// Video girato con la camera di moya.
    @objc private func videoSavedToApp(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self,
                  let videoURL = notification.userInfo?["videoURL"] as? URL,
                  let thumbnail = notification.userInfo?["thumbnail"] as? UIImage,
                  self.actions.saving({ try self.store.addVideo(at: videoURL, thumbnail: thumbnail) }) != nil else { return }
            self.reloadGallery()
            self.view.showToast(message: "Video aggiunto alla galleria".loc)
        }
    }

    @objc private func videoSaveStarted(_ notification: Notification) {
        let id = notification.userInfo?["identifier"] as? String
        DispatchQueue.main.async { [weak self] in self?.setProcessing(true, id: id) }
    }

    @objc private func videoSaveCompleted(_ notification: Notification) {
        let id = notification.userInfo?["identifier"] as? String
        let success = notification.userInfo?["success"] as? Bool ?? false
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.setProcessing(false, id: id)
            if !success {
                self.actions.showAlert(title: "Errore Video".loc, message: "Non è stato possibile salvare le modifiche.".loc)
            }
        }
    }

    /// Spinner nella cella dei video in esportazione: la segue se si scorre.
    private func setProcessing(_ isProcessing: Bool, id: String?) {
        guard let id = id else { return }
        if isProcessing { processingIDs.insert(id) } else { processingIDs.remove(id) }
        updateGrid()
    }

    // MARK: - Selezione

    @objc private func handleBackgroundTap(_ gesture: UITapGestureRecognizer) {
        // Sulle celle ci pensa la collection view
        guard collectionView.indexPathForItem(at: gesture.location(in: collectionView)) == nil else { return }
        if isSelecting { cancelSelection() }
    }

    private func startSelection(with id: String? = nil) {
        isSelecting = true
        header.isSelectHidden = true
        if let id = id { selectedIDs.insert(id) }
        updateVisibleSelection()
        updateActionBar()
    }

    private func toggleSelection(at indexPath: IndexPath) {
        guard let id = dataSource.itemIdentifier(for: indexPath) else { return }
        let isSelected = !selectedIDs.contains(id)
        if isSelected { selectedIDs.insert(id) } else { selectedIDs.remove(id) }
        (collectionView.cellForItem(at: indexPath) as? ImageCell)?.setSelected(isSelected, isSelecting: true)
        updateActionBar()
    }

    private func cancelSelection() {
        isSelecting = false
        selectedIDs.removeAll()
        header.isSelectHidden = store.items.isEmpty
        updateVisibleSelection()
        updateActionBar()
    }

    private func updateVisibleSelection() {
        for indexPath in collectionView.indexPathsForVisibleItems {
            guard let id = dataSource.itemIdentifier(for: indexPath) else { continue }
            (collectionView.cellForItem(at: indexPath) as? ImageCell)?.setSelected(selectedIDs.contains(id), isSelecting: isSelecting)
        }
    }

    /// La barra delle azioni prende il posto della tab bar finché la selezione è aperta.
    private func updateActionBar() {
        if !isSelecting {
            hideActionBar()
        } else if let actionBarController = actionBarController {
            actionBarController.rootView = makeActionBar()
        } else {
            showActionBar()
        }
    }

    private func makeActionBar() -> GalleryActionBarView {
        GalleryActionBarView(
            selectedCount: selectedIDs.count,
            onEdit: { [weak self] in
                // L'editing è disponibile solo per un singolo media
                guard let self = self, self.selectedItems.count == 1, let item = self.selectedItems.first else { return }
                self.actions.edit(item)
            },
            onShare: { [weak self] in self.map { $0.actions.share($0.selectedItems) } },
            onDelete: { [weak self] in self.map { $0.actions.confirmDelete($0.selectedItems) } },
            onSave: { [weak self] in self.map { $0.actions.saveToPhotos($0.selectedItems) } },
            onCancel: { [weak self] in self?.cancelSelection() }
        )
    }

    private func showActionBar() {
        UIView.animate(withDuration: 0.2, animations: {
            self.tabBar.view.alpha = 0
        }, completion: { _ in
            // La selezione può essere già finita durante l'animazione
            if self.isSelecting { self.tabBar.view.isHidden = true }
        })

        let hostingController = UIHostingController(rootView: makeActionBar())
        actionBarController = hostingController
        hostingController.view.backgroundColor = .clear
        hostingController.view.isOpaque = false
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)

        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100) // come la tab bar
        ])

        hostingController.view.alpha = 0
        UIView.animate(withDuration: 0.3, delay: 0.1) {
            hostingController.view.alpha = 1
        }
    }

    private func hideActionBar() {
        tabBar.view.isHidden = true
        tabBar.view.alpha = 0

        // Senza animazione, per non sovrapporre le due barre
        actionBarController?.willMove(toParent: nil)
        actionBarController?.view.removeFromSuperview()
        actionBarController?.removeFromParent()
        actionBarController = nil

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            guard !self.isSelecting else { return }
            self.tabBar.view.isHidden = false
            UIView.animate(withDuration: 0.25, delay: 0.0, options: [.curveEaseOut], animations: {
                self.tabBar.view.alpha = 1
            })
        }
    }

    // MARK: - Schermo intero e pressione lunga

    private func openViewer(on item: GalleryItem) {
        guard presentedViewController == nil else { return }
        let viewer = GalleryViewerViewController(
            items: store.items,
            currentID: item.stableID,
            actions: .init(
                edit: { [weak self] in self?.actions.edit($0) },
                share: { [weak self] in self?.actions.share([$0]) },
                save: { [weak self] in self?.actions.saveToPhotos([$0]) },
                delete: { [weak self] in self?.actions.confirmDelete([$0]) }
            ),
            cellFrame: { [weak self] id, reveal in self?.cellFrame(of: id, reveal: reveal) }
        )
        viewer.processingIDs = processingIDs
        self.viewer = viewer
        present(viewer, animated: true)
    }

    /// Dove si trova la cella sullo schermo; con `reveal` la griglia ci scorre, se non si vede tutta.
    private func cellFrame(of id: String, reveal: Bool) -> CGRect? {
        guard let indexPath = dataSource.indexPath(for: id) else { return nil }
        if reveal, let frame = collectionView.layoutAttributesForItem(at: indexPath)?.frame, !collectionView.bounds.contains(frame) {
            collectionView.scrollToItem(at: indexPath, at: .centeredVertically, animated: false)
            collectionView.layoutIfNeeded()
        }
        guard let frame = collectionView.layoutAttributesForItem(at: indexPath)?.frame else { return nil }
        return collectionView.convert(frame, to: nil)
    }

    @objc private func handleLongPressOnPhoto(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began,
              let indexPath = collectionView.indexPathForItem(at: gesture.location(in: collectionView)),
              let id = dataSource.itemIdentifier(for: indexPath) else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        isSelecting ? toggleSelection(at: indexPath) : startSelection(with: id)
    }
}

// MARK: - Griglia

extension HomeViewController: UICollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        // Ottieni la larghezza disponibile per la collezione
        let availableWidth = collectionView.bounds.width
        // Controlla se l'immagine è orizzontale o verticale
        let isHorizontal = (item(at: indexPath)?.aspectRatio ?? 1) > 1.0
        
        if isHorizontal {
            // Immagini orizzontali occupano l'intera riga
            return CGSize(width: availableWidth, height: 200)
        } else {
            // Calcolo più preciso per immagini verticali: due per riga con spazio adeguato
            let spacing = (collectionViewLayout as? UICollectionViewFlowLayout)?.minimumInteritemSpacing ?? 15
            let itemWidth = (availableWidth - spacing) / 2
            return CGSize(width: itemWidth, height: 300)
        }
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: false) // la spunta la gestisce la cella
        if isSelecting {
            toggleSelection(at: indexPath)
        } else if let item = item(at: indexPath) {
            openViewer(on: item)
        }
    }
}

// MARK: - Scatto dalla camera

extension HomeViewController: CameraViewControllerDelegate {
    func didCapture(_ result: CaptureResult) {
        guard actions.saving({ try store.addPhoto(result.image, jpegData: result.jpegData) }) != nil else { return }

        DispatchQueue.main.async {
            self.updateEmptyStateVisibility()
            
            // Se era vuota, l'animazione è già quella di updateEmptyStateVisibility
            if self.store.items.count == 1 {
                self.updateGrid()
            } else {
                self.updateGrid(animated: true) {
                    // Animazione dell'immagine appena inserita
                    if let cell = self.collectionView.cellForItem(at: IndexPath(item: 0, section: 0)) {
                        cell.alpha = 0.0
                        cell.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
                        
                        UIView.animate(withDuration: 0.5, delay: 0.1, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.3, options: [.curveEaseOut], animations: {
                            cell.alpha = 1.0
                            cell.transform = .identity
                        })
                        
                        // Feedback aptico per conferma
                        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                        impactFeedback.impactOccurred()
                    }
                }
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self.scrollToFirstItem() }
        }
    }
}
