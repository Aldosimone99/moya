import UIKit
import SwiftUI
import Photos
import AVFoundation

/// La schermata principale: griglia della galleria, selezione e apertura di camera, import ed editor.
/// Elenco e file stanno in `GalleryStore`; le viste nella cartella `Gallery`.
class HomeViewController: UIViewController {

    private let store = GalleryStore()
    private let thumbnails = GalleryThumbnailStore.shared
    private let thumbnailQueue = DispatchQueue(label: "com.simplecamera.cache", qos: .userInitiated)

    // Identificatori e non posizioni: un video che arriva a selezione aperta sposta le celle
    private var selectedIDs = Set<String>()
    private var isSelectionMode: Bool { !selectedIDs.isEmpty }
    private var selectedItems: [GalleryItem] {
        store.items.filter { selectedIDs.contains($0.stableID) }
    }

    // Larghezza visiva effettiva della Tab Bar (usata anche per allineare le frecce)
    private var tabBarVisualWidth: CGFloat = 340
    private var customTabBarController: UIHostingController<TabBarView>?
    private var actionBarController: UIHostingController<GalleryActionBarView>?

    private var titleLabel: UILabel!
    private var darkModeButton: UIButton!
    private let settingsButton = UIButton(type: .system)
    private var collectionView: UICollectionView!
    private lazy var emptyStateView = GalleryEmptyStateView(tabBarWidth: tabBarVisualWidth)
    private var videoProcessingSpinner: UIActivityIndicatorView?
    private weak var previewOverlay: MediaPreviewOverlay?

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var shouldAutorotate: Bool { false }

    // MARK: - Ciclo di vita

    override func viewDidLoad() {
        super.viewDidLoad()

        setupUI()
        setupTabBar()
        setupCollectionView()

        // Tocco fuori dalle celle: annulla la selezione
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleBackgroundTap))
        tapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(tapGesture)

        store.addMissingVideos { [weak self] in self?.reloadGallery() }
        preloadThumbnails()
        importSharedImageIfAvailable()
        updateEmptyStateVisibility()

        // Forza l'aggiornamento iniziale se non ci sono immagini
        if store.items.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                guard self.store.items.isEmpty else { return }
                self.emptyStateView.isHidden = false
                self.emptyStateView.alpha = 1.0
                self.collectionView.isHidden = true
                self.collectionView.alpha = 0.0
            }
        }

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
        DispatchQueue.global(qos: .background).async { self.performSmartCleanup() }
    }

    @objc private func didReceiveMemoryWarningNotification() {
        thumbnails.removeAllFromMemory()
    }

    // MARK: - Interfaccia

    private func setupUI() {
        // Sfondo base
        view.backgroundColor = MOYAColors.background
        
        // Aggiungi etichetta "Home" in alto a sinistra con Playfair Display
        titleLabel = UILabel()
        titleLabel.text = "Home".loc
        
        // Tentiamo di usare Playfair Display se disponibile, altrimenti ricadiamo su un font serif
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 36) {
            titleLabel.font = playfairFont
        } else if let playfairFont = UIFont(name: "Playfair Display-Bold", size: 36) {
            // Prova con nome alternativo (con spazio)
            titleLabel.font = playfairFont
        } else {
            // Fallback su un font serif predefinito se Playfair non è disponibile
            titleLabel.font = UIFont(descriptor: UIFontDescriptor.preferredFontDescriptor(withTextStyle: .largeTitle).withSymbolicTraits(.traitBold)!, size: 34)
        }
        
        titleLabel.textColor = MOYAColors.titleText
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        
        // Pulsante toggle per la dark mode
        darkModeButton = UIButton(type: .system)
        updateDarkModeButtonIcon(darkModeButton)
        darkModeButton.tintColor = MOYAColors.uiElements
        darkModeButton.translatesAutoresizingMaskIntoConstraints = false
        darkModeButton.addTarget(self, action: #selector(darkModeButtonTapped), for: .touchUpInside)
        view.addSubview(darkModeButton)
        
        // Pulsante ingranaggio per le impostazioni
        settingsButton.setImage(UIImage(systemName: "gearshape.fill"), for: .normal)
        settingsButton.tintColor = MOYAColors.uiElements
        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.addTarget(self, action: #selector(settingsButtonTapped), for: .touchUpInside)
        view.addSubview(settingsButton)
        
        // Vincoli per posizionare l'etichetta in alto a sinistra e i pulsanti in alto a destra
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            
            settingsButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            settingsButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            settingsButton.widthAnchor.constraint(equalToConstant: 32),
            settingsButton.heightAnchor.constraint(equalToConstant: 32),
            
            darkModeButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            darkModeButton.trailingAnchor.constraint(equalTo: settingsButton.leadingAnchor, constant: -12),
            darkModeButton.widthAnchor.constraint(equalToConstant: 32),
            darkModeButton.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    private func setupTabBar() {
        // Creazione del tab bar SwiftUI
        let tabBarView = TabBarView(selectedTab: .constant(TabbedItems.home.rawValue)) { [weak self] newTab in
            self?.tabSelected(TabbedItems(rawValue: newTab))
        }

        // Creazione dell'hosting controller per integrare SwiftUI
        let hostingController = UIHostingController(rootView: tabBarView)
        customTabBarController = hostingController

        // Rendi trasparente lo sfondo del UIHostingController
        hostingController.view.backgroundColor = .clear
        hostingController.view.isOpaque = false

        // Aggiungi l'hosting controller come child view controller
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)

        // Larghezza come nello screen: Pro Max ~84% (≈360 su 430), Plus/Pro 340pt, altri ~78%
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

        // Configurazione del layout (sposta la barra più in basso solo su Pro Max/Max-width)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        let targetHeight: CGFloat = 100 // Altezza fissa per il tab bar
        // Su dispositivi Max (>=430pt) la barra scende a filo della safe area per aumentare lo spazio con le immagini
        let bottomOffset: CGFloat = 0
        NSLayoutConstraint.activate([
            hostingController.view.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hostingController.view.widthAnchor.constraint(equalToConstant: tabBarVisualWidth),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: bottomOffset),
            hostingController.view.heightAnchor.constraint(equalToConstant: targetHeight)
        ])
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
        collectionView.dataSource = self
        collectionView.backgroundColor = .clear
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.register(ImageCell.self, forCellWithReuseIdentifier: "ImageCell")
        collectionView.contentInsetAdjustmentBehavior = .always // Assicura che il contenuto rispetti i safe area
        collectionView.showsVerticalScrollIndicator = false // Nasconde la barra di scorrimento verticale
        view.addSubview(collectionView)

        // Aggiungi gesture long press per preview 3D Touch
        let longPressGesture = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPressOnPhoto(_:)))
        longPressGesture.minimumPressDuration = 0.1  // iOS gallery style - reattività immediata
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

    private func updateEmptyStateVisibility() {
        let shouldShowEmptyState = store.items.isEmpty
        
        // Se è la prima volta o lo stato dovrebbe cambiare
        if shouldShowEmptyState != !emptyStateView.isHidden {
            // Anima la transizione tra empty state e collection view
            UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.2, options: [.curveEaseInOut], animations: {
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

    private func reloadGallery(scrollToTop: Bool = false) {
        updateEmptyStateVisibility()
        collectionView.reloadData()
        if scrollToTop { scrollToFirstItem() }
    }

    private func scrollToFirstItem() {
        guard !store.items.isEmpty else { return }
        collectionView.scrollToItem(at: IndexPath(item: 0, section: 0), at: .top, animated: true)
    }

    /// Esegue una modifica della galleria; se il salvataggio fallisce lo dice e restituisce `nil`.
    @discardableResult
    private func saving<Result>(_ change: () throws -> Result) -> Result? {
        do {
            return try change()
        } catch {
            camLog("❌ Errore nel salvare la galleria: \(error)")
            let alert = UIAlertController(
                title: "Errore di salvataggio".loc,
                message: "Non è stato possibile salvare le modifiche. Dettaglio: \(error.localizedDescription)",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
            // Può esserci sopra la camera o l'editor
            var presenter: UIViewController = self
            while let next = presenter.presentedViewController, !next.isBeingDismissed { presenter = next }
            presenter.present(alert, animated: true)
            return nil
        }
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
            guard indexPath.item < store.items.count, store.items[indexPath.item].imagePath == path,
                  let cell = collectionView.cellForItem(at: indexPath) as? ImageCell else { continue }
            cell.configure(with: thumbnail, isModified: store.items[indexPath.item].isModified)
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
        galleryVC.onMediaImported = { [weak self] images, videoURLs in
            self?.addImported(images: images, videoURLs: videoURLs)
        }
        present(galleryVC, animated: true)
    }

    private func addImported(images: [UIImage], videoURLs: [URL]) {
        saving {
            for image in images { try store.addPhoto(image) }
        }
        for url in videoURLs {
            do {
                try store.importVideo(at: url)
            } catch {
                camLog("❌ Video non importato: \(error)")
            }
        }
        reloadGallery(scrollToTop: true)
    }

    @objc private func settingsButtonTapped() {
        let settingsVC = SettingsViewController()
        settingsVC.modalPresentationStyle = .fullScreen
        present(settingsVC, animated: true)
    }

    // Importa la foto condivisa tramite App Group
    private func importSharedImageIfAvailable() {
        let appGroupID = "com.aldosimone.moya" // Deve essere identico a quello usato nell'estensione!
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else { return }
        let fileURL = container.appendingPathComponent("shared.jpg")
        guard let image = UIImage(contentsOfFile: fileURL.path),
              saving({ try store.addPhoto(image) }) != nil else { return }
        reloadGallery()
        view.showToast(message: "Foto importata dalla condivisione!".loc)
        try? FileManager.default.removeItem(at: fileURL)
    }

    // MARK: - Tema

    @objc private func darkModeButtonTapped() {
        // Animazione di feedback tattile
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
        
        // Animazione semplice e fluida dell'icona del pulsante
        UIView.animate(withDuration: 0.15, animations: {
            self.darkModeButton.transform = CGAffineTransform(scaleX: 0.85, y: 0.85)
        }) { _ in
            UIView.animate(withDuration: 0.15) {
                self.darkModeButton.transform = .identity
            }
        }
        
        // Esegui l'animazione di transizione fluida
        performSmoothThemeTransition {
            // Toggle della dark mode
            ThemeManager.shared.isDarkMode.toggle()
        }
    }

    @objc private func themeDidChange() {
        emptyStateView.updateColors()
    }

    private func updateDarkModeButtonIcon(_ button: UIButton) {
        let iconName = ThemeManager.shared.isDarkMode ? "sun.max.fill" : "moon.fill"
        button.setImage(UIImage(systemName: iconName), for: .normal)
    }

    private func performSmoothThemeTransition(completion: @escaping () -> Void) {
        // Cambio tema immediato
        completion()
        
        // Animazione fluida e naturale di tutti i colori dell'interfaccia
        UIView.animate(withDuration: 0.4, delay: 0, options: [.curveEaseInOut, .allowUserInteraction], animations: {
            // Aggiorna tutti i colori in una singola animazione fluida
            self.view.backgroundColor = MOYAColors.background
            self.titleLabel.textColor = MOYAColors.titleText
            self.darkModeButton.tintColor = MOYAColors.uiElements
            
            // Aggiorna l'icona del pulsante dark mode
            self.updateDarkModeButtonIcon(self.darkModeButton)
            
            self.settingsButton.tintColor = MOYAColors.uiElements
        }) { _ in
            // Aggiorna le celle della collection view con animazione fluida
            self.updateCollectionViewForTheme()
            
            // Aggiorna le viste personalizzate
            self.updateEmptyStateVisibility()
        }
    }
    
    private func updateCollectionViewForTheme() {
        // Aggiorna le celle visibili con un'animazione fluida e graduale
        let visibleCells = collectionView.visibleCells
        
        for (index, cell) in visibleCells.enumerated() {
            let delay = Double(index) * 0.03 // Ritardo graduale ridotto per maggiore fluidità
            
            UIView.animate(withDuration: 0.25, delay: delay, options: [.curveEaseOut, .allowUserInteraction], animations: {
                // Animazione sottile per le celle
                if let imageCell = cell as? ImageCell {
                    imageCell.alpha = 0.95
                }
            }) { _ in
                UIView.animate(withDuration: 0.15, animations: {
                    cell.alpha = 1.0
                })
            }
        }
        
        // Ricarica i dati dopo un breve ritardo per aggiornare i colori delle nuove celle
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.collectionView.reloadData()
        }
    }

    // MARK: - Video dalla camera e in esportazione

    /// Video girato con la camera di moya.
    @objc private func videoSavedToApp(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self,
                  let videoURL = notification.userInfo?["videoURL"] as? URL,
                  let thumbnail = notification.userInfo?["thumbnail"] as? UIImage,
                  self.saving({ try self.store.addVideo(at: videoURL, thumbnail: thumbnail) }) != nil else { return }
            self.reloadGallery()
            self.view.showToast(message: "Video aggiunto alla collezione")
        }
    }

    @objc private func videoSaveStarted(_ notification: Notification) {
        let videoURL = notification.userInfo?["videoURL"] as? URL
        DispatchQueue.main.async { [weak self] in self?.showVideoProcessingIndicator(for: videoURL) }
    }

    @objc private func videoSaveCompleted(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.hideVideoProcessingIndicator() }
    }

    /// Spinner sulla cella del video in esportazione (sull'ultimo video se non si trova, al centro se non è visibile).
    private func showVideoProcessingIndicator(for videoURL: URL?) {
        guard videoProcessingSpinner == nil else { return }

        let index = store.items.firstIndex { $0.isVideo && $0.videoPath == videoURL?.lastPathComponent }
            ?? store.items.lastIndex { $0.isVideo }
        let cell = index.flatMap { collectionView.cellForItem(at: IndexPath(item: $0, section: 0)) as? ImageCell }
        cell?.isProcessing = true

        let spinner = UIActivityIndicatorView(style: .large)
        spinner.color = UIColor(red: 0.9, green: 0.7, blue: 0.5, alpha: 1.0) // Marroncino chiaro e visibile
        spinner.frame = CGRect(x: 0, y: 0, width: 50, height: 50)
        spinner.center = cell.map { collectionView.convert($0.center, to: view) } ?? CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        spinner.alpha = 0.0
        spinner.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)
        view.addSubview(spinner)
        videoProcessingSpinner = spinner
        spinner.startAnimating()

        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [.curveEaseOut], animations: {
            spinner.alpha = 1.0
            spinner.transform = .identity
        })
    }

    private func hideVideoProcessingIndicator() {
        guard let spinner = videoProcessingSpinner else { return }
        spinner.stopAnimating()
        for case let cell as ImageCell in collectionView.visibleCells { cell.isProcessing = false }
        collectionView.reloadData()

        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseIn], animations: {
            spinner.alpha = 0.0
            spinner.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        }, completion: { _ in
            spinner.removeFromSuperview()
            self.videoProcessingSpinner = nil
        })
    }

    // MARK: - Selezione

    @objc private func handleBackgroundTap(_ gesture: UITapGestureRecognizer) {
        // Sulle celle ci pensa la collection view
        guard collectionView.indexPathForItem(at: gesture.location(in: collectionView)) == nil else { return }
        if isSelectionMode { cancelSelection() }
    }

    private func toggleSelection(at indexPath: IndexPath) {
        let id = store.items[indexPath.item].stableID
        let isSelected = !selectedIDs.contains(id)
        if isSelected { selectedIDs.insert(id) } else { selectedIDs.remove(id) }
        (collectionView.cellForItem(at: indexPath) as? ImageCell)?.setSelected(isSelected)
        updateActionBar()
    }

    private func cancelSelection() {
        selectedIDs.removeAll()
        for case let cell as ImageCell in collectionView.visibleCells { cell.setSelected(false) }
        updateActionBar()
    }

    /// La barra delle azioni prende il posto della tab bar finché c'è una selezione.
    private func updateActionBar() {
        if !isSelectionMode {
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
            onEdit: { [weak self] in self?.editSelectedItem() },
            onShare: { [weak self] in self?.shareSelectedItems() },
            onDelete: { [weak self] in self?.deleteSelectedItems() },
            onSave: { [weak self] in self?.saveSelectedItemsToPhotos() },
            onCancel: { [weak self] in self?.cancelSelection() }
        )
    }

    private func showActionBar() {
        UIView.animate(withDuration: 0.2, animations: {
            self.customTabBarController?.view.alpha = 0
        }, completion: { _ in
            // La selezione può essere già finita durante l'animazione
            if self.isSelectionMode { self.customTabBarController?.view.isHidden = true }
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
        customTabBarController?.view.isHidden = true
        customTabBarController?.view.alpha = 0

        // Senza animazione, per non sovrapporre le due barre
        actionBarController?.willMove(toParent: nil)
        actionBarController?.view.removeFromSuperview()
        actionBarController?.removeFromParent()
        actionBarController = nil

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            guard !self.isSelectionMode else { return }
            self.customTabBarController?.view.isHidden = false
            UIView.animate(withDuration: 0.25, delay: 0.0, options: [.curveEaseOut], animations: {
                self.customTabBarController?.view.alpha = 1
            })
        }
    }

    // MARK: - Azioni sulla selezione

    private func editSelectedItem() {
        // L'editing è disponibile solo per un singolo media
        guard selectedItems.count == 1, let item = selectedItems.first else { return }
        if item.isVideo { editVideo(item) } else { editPhoto(item) }
    }

    private func editVideo(_ item: GalleryItem) {
        guard let videoURL = item.videoURL() else {
            view.showToast(message: "Video non trovato")
            return
        }
        let id = item.stableID
        let editor = VideoEditViewController(videoAsset: AVAsset(url: videoURL), identifier: id)
        editor.modalPresentationStyle = .fullScreen
        editor.onVideoEdited = { [weak self] editedURL, thumbnail in
            // L'esportazione continua dopo la chiusura dell'editor: lo store cerca la voce adesso
            DispatchQueue.main.async {
                guard let self = self,
                      let index = self.saving({ try self.store.replaceVideo(id: id, with: editedURL, thumbnail: thumbnail) }) ?? nil
                else { return }
                self.collectionView.reloadItems(at: [IndexPath(item: index, section: 0)])
            }
        }
        present(editor, animated: true)
    }

    private func editPhoto(_ item: GalleryItem) {
        guard let image = item.loadImage() else { return }
        let id = item.stableID
        let editor = PhotoEditViewController(image: image, identifier: item.photoEditIdentifier, imageFileURL: item.imageURL())
        editor.modalPresentationStyle = .fullScreen
        editor.onImageEdited = { [weak self] editedImage, jpegData in
            // Il JPEG arriva già codificato dall'editor (P3, con i metadati): si scrive così com'è
            guard let self = self,
                  let index = self.saving({ try self.store.replacePhoto(id: id, with: editedImage, jpegData: jpegData) }) ?? nil
            else { return }
            DispatchQueue.main.async {
                self.collectionView.reloadItems(at: [IndexPath(item: index, section: 0)])
            }
        }
        present(editor, animated: true)
    }

    private func shareSelectedItems() {
        var itemsToShare: [Any] = []
        for item in selectedItems {
            if item.isVideo {
                if let videoURL = item.videoURL() { itemsToShare.append(videoURL) }
            } else if let image = item.loadImage() {
                itemsToShare.append(image)
            }
        }
        guard !itemsToShare.isEmpty else { return }
        present(UIActivityViewController(activityItems: itemsToShare, applicationActivities: nil), animated: true)
    }

    private func deleteSelectedItems() {
        // La selezione al momento della richiesta: il popup resta aperto mentre la galleria può cambiare
        let items = selectedItems
        guard !items.isEmpty else { return }
        let ids = Set(items.map(\.stableID))
        let videoCount = items.filter { $0.isVideo }.count
        let imageCount = items.count - videoCount

        let messageText: String
        let titleText: String
        
        if items.count == 1 {
            // Un solo elemento
            if items.first?.isVideo == true {
                titleText = "Elimina video".loc
                messageText = "Questa azione non può essere annullata.\nIl video verrà eliminato da moya. Se non è nel rullino, andrà perso.".loc
            } else {
                titleText = "Elimina immagine".loc
                messageText = "Questa azione non può essere annullata.\nL'immagine verrà eliminata da moya. Se non è nel rullino, andrà persa.".loc
            }
        } else {
            // Più elementi
            if videoCount == items.count {
                // Solo video
                titleText = "Elimina video".loc
                messageText = String(format: "Questa azione non può essere annullata.\nI %d video verranno eliminati da moya. Quelli che non sono nel rullino andranno persi.".loc, videoCount)
            } else if imageCount == items.count {
                // Solo immagini
                titleText = "Elimina immagini".loc
                messageText = String(format: "Questa azione non può essere annullata.\nLe %d immagini verranno eliminate da moya. Quelle che non sono nel rullino andranno perse.".loc, imageCount)
            } else {
                // Mix di video e immagini
                titleText = "Elimina file".loc
                messageText = "Questa azione non può essere annullata.\nI file selezionati verranno eliminati da moya. Quelli che non sono nel rullino andranno persi.".loc
            }
        }

        DeleteConfirmationView.show(in: view, title: titleText, message: messageText) { [weak self] in
            guard let self = self, self.saving({ try self.store.delete(ids: ids) }) != nil else { return }
            self.hideVideoProcessingIndicator()
            self.collectionView.reloadData()
            self.cancelSelection()
            self.updateEmptyStateVisibility()
        }
    }

    private func saveSelectedItemsToPhotos() {
        let items = selectedItems
        guard !items.isEmpty else { return }

        var savedCount = 0
        for item in items {
            if item.isVideo {
                guard let videoURL = item.videoURL() else { continue }
                UISaveVideoAtPathToSavedPhotosAlbum(videoURL.path, self, #selector(video(_:didFinishSavingWithError:contextInfo:)), nil)
            } else {
                guard let image = item.loadImage() else { continue }
                UIImageWriteToSavedPhotosAlbum(image, self, #selector(image(_:didFinishSavingWithError:contextInfo:)), nil)
            }
            savedCount += 1
        }

        if savedCount > 0 {
            view.showSuccessPopup()
        } else {
            view.showToast(message: "Errore: Nessun elemento da salvare")
        }
    }

    @objc private func image(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        guard let error = error else { return }
        view.showToast(message: "Errore nel salvataggio immagine: \(error.localizedDescription)")
    }

    @objc private func video(_ videoPath: String, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        guard let error = error else { return }
        view.showToast(message: "Errore nel salvataggio video: \(error.localizedDescription)")
    }

    // MARK: - Anteprima (pressione lunga)

    @objc private func handleLongPressOnPhoto(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            guard let indexPath = collectionView.indexPathForItem(at: gesture.location(in: collectionView)),
                  let attributes = collectionView.layoutAttributesForItem(at: indexPath) else { return }
            let item = store.items[indexPath.item]
            let originFrame = collectionView.convert(attributes.frame, to: view)
            previewOverlay?.removeFromSuperview()
            if item.isVideo {
                guard let videoURL = item.videoURL() else { return }
                previewOverlay = MediaPreviewOverlay.showVideo(from: originFrame, in: view, style: .home) { completion in
                    completion(AVAsset(url: videoURL))
                }
            } else if let image = item.loadImage() {
                previewOverlay = MediaPreviewOverlay.showPhoto(image, from: originFrame, in: view, style: .home)
            }
        case .ended, .cancelled:
            previewOverlay?.close()
        default:
            break
        }
    }

    // MARK: - Spazio occupato

    /// In background, ogni volta che la Home appare.
    private func performSmartCleanup() {
        let cleanedMB = Double(store.removeOrphans()) / (1024 * 1024)
        // Mostra notifica solo se significativo (>10MB)
        if cleanedMB > 10 {
            DispatchQueue.main.async {
                self.view.showToast(message: String(format: "Liberati %.1f MB di spazio".loc, cleanedMB))
            }
        }

        let photosSize = store.photosSize()
        if photosSize > 1024 * 1024 * 1024 {
            DispatchQueue.main.async { self.showStorageWarningIfNeeded(photosSize: photosSize) }
        }
    }

    private func showStorageWarningIfNeeded(photosSize: Int64) {
        // Al massimo una volta al giorno
        let now = Date().timeIntervalSince1970
        guard now - UserDefaults.standard.double(forKey: "lastStorageWarning") > 86400 else { return }
        UserDefaults.standard.set(now, forKey: "lastStorageWarning")

        let size = String(format: "%.2f GB", Double(photosSize) / (1024 * 1024 * 1024))
        let alert = UIAlertController(
            title: "Spazio di archiviazione".loc,
            message: "La tua collezione occupa \(size). Considera di salvare le foto nel rullino e rimuoverle dall'app per liberare spazio.".loc,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        alert.addAction(UIAlertAction(title: "Libera spazio".loc, style: .destructive) { _ in
            self.showSpaceCleanupOptions(size: size)
        })
        present(alert, animated: true)
    }

    private func showSpaceCleanupOptions(size: String) {
        let alert = UIAlertController(
            title: "Ottimizza spazio".loc,
            message: "Scegli come liberare spazio (\(size) utilizzati):".loc,
            preferredStyle: .actionSheet
        )
        alert.addAction(UIAlertAction(title: "Salva tutto nel rullino e pulisci app".loc, style: .default) { _ in
            self.saveAllToGalleryAndClean()
        })
        alert.addAction(UIAlertAction(title: "Ricomprimi foto per risparmiare spazio".loc, style: .default) { _ in
            self.recompressAllImages()
        })
        alert.addAction(UIAlertAction(title: "Annulla".loc, style: .cancel))
        present(alert, animated: true)
    }

    private func saveAllToGalleryAndClean() {
        let items = store.items
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { [weak self] status in
            guard status == .authorized || status == .limited else {
                self?.finishSaveAll(savedIDs: [], total: items.count)
                return
            }
            // Un elemento alla volta, dal file: si toglie dall'app solo ciò che è arrivato nel rullino
            DispatchQueue.global(qos: .userInitiated).async {
                var savedIDs = Set<String>()
                for item in items {
                    let url = item.isVideo ? item.videoURL() : item.imageURL()
                    guard let url = url, FileManager.default.fileExists(atPath: url.path) else { continue }
                    let saved = (try? PHPhotoLibrary.shared().performChangesAndWait {
                        PHAssetCreationRequest.forAsset().addResource(with: item.isVideo ? .video : .photo, fileURL: url, options: nil)
                    }) != nil
                    if saved { savedIDs.insert(item.stableID) }
                }
                self?.finishSaveAll(savedIDs: savedIDs, total: items.count)
            }
        }
    }

    private func finishSaveAll(savedIDs: Set<String>, total: Int) {
        DispatchQueue.main.async {
            guard self.saving({ try self.store.delete(ids: savedIDs) }) != nil else { return }
            self.collectionView.reloadData()
            if self.isSelectionMode { self.cancelSelection() }
            self.updateEmptyStateVisibility()
            self.view.showToast(message: savedIDs.count == total
                ? "Foto e video salvati nel rullino e app pulita!".loc
                : "Alcuni elementi non sono stati salvati: restano nell'app.".loc)
        }
    }

    private func recompressAllImages() {
        DispatchQueue.global(qos: .background).async {
            let freedMB = Double(self.store.recompressPhotos()) / (1024 * 1024)
            DispatchQueue.main.async {
                self.view.showToast(message: String(format: "Liberati %.1f MB ricomprimendo".loc, freedMB))
                // Le miniature vanno rilette dalle foto ricompresse
                self.thumbnails.removeAllFromMemory()
                self.collectionView.reloadData()
            }
        }
    }
}

// MARK: - Griglia

extension HomeViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        store.items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "ImageCell", for: indexPath) as? ImageCell else {
            return UICollectionViewCell()
        }
        let item = store.items[indexPath.item]
        let thumbnail = thumbnails.cachedThumbnail(for: item.imagePath)
        cell.configure(with: thumbnail ?? ImageCell.placeholder, isModified: item.isModified)
        if thumbnail == nil { loadThumbnail(for: item.imagePath) }

        cell.setSelected(selectedIDs.contains(item.stableID))
        if item.isVideo {
            cell.showVideoIndicator(duration: item.duration)
        } else {
            cell.hideVideoIndicator()
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        // Ottieni la larghezza disponibile per la collezione
        let availableWidth = collectionView.bounds.width
        // Controlla se l'immagine è orizzontale o verticale
        let isHorizontal = store.items[indexPath.item].aspectRatio > 1.0
        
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
        // Basta che il file esista: decodificare la foto intera qui bloccava il tocco.
        guard FileManager.default.fileExists(atPath: store.items[indexPath.item].imageURL().path) else { return }
        toggleSelection(at: indexPath)
    }
}

// MARK: - Scatto dalla camera

extension HomeViewController: CameraViewControllerDelegate {

    func didCapture(_ result: CaptureResult) {
        guard saving({ try store.addPhoto(result.image, jpegData: result.jpegData) }) != nil else { return }

        DispatchQueue.main.async {
            self.updateEmptyStateVisibility()
            
            // Se era vuoto prima, evita l'animazione di inserimento perché è già gestita da updateEmptyStateVisibility
            if self.store.items.count == 1 {
                self.collectionView.reloadData()
            } else {
                // Animazione di inserimento della nuova immagine in cima
                self.collectionView.performBatchUpdates({
                    self.collectionView.insertItems(at: [IndexPath(item: 0, section: 0)])
                }) { _ in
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
