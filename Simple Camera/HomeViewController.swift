import UIKit
import SwiftUI
import Photos
import PhotosUI

// Colori della palette MOYA spostati a livello globale per l'accesso da tutte le strutture
public struct MOYAColors {
    static let background = UIColor(hex: "F4E2CF") // Beige chiaro
    static let uiElements = UIColor(hex: "7A5C50") // Marrone caldo
    static let buttons = UIColor(hex: "D7A7A0")    // Rosa polvere
    static let mainText = UIColor(hex: "1D1D1D")   // Nero vintage
    static let texture = UIColor(hex: "EFEDE9")    // Grana pellicola
}

// Definizioni delle viste SwiftUI per il tab bar
fileprivate struct HomeView: View {
    var body: some View {
        Color.clear // Vista trasparente poiché l'interfaccia principale è gestita da UIKit
    }
}

fileprivate struct FavoriteView: View {
    var body: some View {
        Color.clear
    }
}

fileprivate struct ChatView: View {
    var body: some View {
        Color.clear
    }
}

fileprivate struct ProfileView: View {
    var body: some View {
        Color.clear
    }
}

// Aggiornato per includere solo Home, Camera e Gallery
public enum TabbedItems: Int, CaseIterable {
    case camera = 0
    case home = 1   // Home è ora il tab centrale
    case gallery = 2
    
    var title: String {
        switch self {
        case .camera:
            return "Camera"
        case .home:
            return "Home"
        case .gallery:
            return "Galleria"
        }
    }
    
    var iconName: String {
        switch self {
        case .camera:
            return "camera.fill"
        case .home:
            return "house.fill"
        case .gallery:
            return "photo.stack"
        }
    }
    
    // Aggiungiamo una proprietà per determinare se l'elemento è il pulsante home centrale
    var isHomeButton: Bool {
        return self == .home
    }
}

public struct TabBarView: View {
    @Binding var selectedTab: Int
    @Environment(\.colorScheme) var colorScheme
    
    var onTabChanged: ((Int) -> Void)?
    
    private var backgroundColor: Color {
        Color(MOYAColors.buttons.withAlphaComponent(0.2))
    }
    
    private var activeColor: Color {
        Color(MOYAColors.uiElements)
    }
    
    private var inactiveColor: Color {
        Color(MOYAColors.uiElements.withAlphaComponent(0.6))
    }
    
    public var body: some View {
        ZStack {
            HStack(spacing: 8) { // Spazio ancora più ridotto tra le icone
                ForEach(TabbedItems.allCases, id: \ .self) { item in
                    Button {
                        selectedTab = item.rawValue
                        onTabChanged?(item.rawValue)
                    } label: {
                        if item.isHomeButton {
                            homeButton(isActive: selectedTab == item.rawValue)
                        } else {
                            customTabItem(
                                systemName: item.iconName,
                                title: item.title,
                                isActive: (selectedTab == item.rawValue)
                            )
                        }
                    }
                }
            }
            .padding(6)
        }
        .frame(height: 75)
        .background(backgroundColor)
        .cornerRadius(37.5)
        .padding(.horizontal, 24) // Ridotto da 48 a 24
    }
    
    // Nuovo stile di pulsante per l'indicatore Home - senza testo
    private func homeButton(isActive: Bool) -> some View {
        VStack(spacing: 4) {
            if isActive {
                ZStack {
                    Circle()
                        .foregroundColor(activeColor)
                        .frame(width: 56, height: 56)
                    Image(systemName: "house.fill")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .foregroundColor(Color.white)
                        .frame(width: 24, height: 24)
                }
            } else {
                Image(systemName: "house.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(inactiveColor)
                    .frame(width: 24, height: 24)
            }
        }
        .frame(maxWidth: .infinity)
    }
    
    private func customTabItem(systemName: String, title: String, isActive: Bool) -> some View {
        ZStack {
            if isActive {
                Circle()
                    .fill(activeColor)
                    .frame(width: 60, height: 60) // diametro ridotto, più proporzionato alla barra
            }
            Image(systemName: systemName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundColor(isActive ? Color.white : inactiveColor)
                .frame(width: 28, height: 28)
        }
        .frame(width: 60, height: 60)
    }
}

class HomeViewController: UIViewController, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UICollectionViewDelegate, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, CameraViewControllerDelegate, PHPickerViewControllerDelegate {
    
    private var selectedTab = 1 // Impostiamo il tab iniziale su Home (ora indice 1)
    private var customTabBarController: UIHostingController<TabBarView>?
    private var actionBarController: UIHostingController<ActionBarView>?
    
    // Modalità di selezione
    private var isSelectionMode = false
    private var selectedImageIndex: Int? = nil
    
    // Aggiunta proprietà per la collezione di foto e le immagini selezionate
    private var collectionView: UICollectionView!
    
    // Nuova proprietà per la vista delle frecce quando non ci sono immagini
    private var emptyStateView: UIView?
    
    // Add missing properties for filters
    private var selectedFilterIndex = 0
    private let cubeFilters = [
        "Nessun filtro",
        "KodakGold200",
        "KodakPortra400", 
        "KodakPortra800",
        "KodakEktar",
        "Ilford HP5",
        "LomoChrome 92",
        "Fuji Velvia",
        "CineStill800T"
    ]
    
    
    // Modificato per supportare la persistenza
    private struct ImageItem: Codable {
        let imagePath: String  // Path per l'immagine salvata
        let aspectRatio: CGFloat
        var image: UIImage? {
            // Carica l'immagine dal path quando necessario
            return ImageItem.loadImageFromPath(imagePath)  // Corretto per usare il metodo statico
        }
        
        init(image: UIImage, savePath: String? = nil) {
            self.aspectRatio = image.size.width / image.size.height
            
            // Genera un nome di file univoco se non specificato
            let fileName = savePath ?? UUID().uuidString + ".jpg"
            let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let fileURL = documentsDirectory.appendingPathComponent(fileName)
            self.imagePath = fileName
            
            // Salva l'immagine sul disco con qualità molto alta
            if let data = image.jpegData(compressionQuality: 0.95) { // Aumentato da 0.8 a 0.95
                try? data.write(to: fileURL)
            }
        }
        
        // Carica un'immagine dal suo path (mantenuto statico)
        private static func loadImageFromPath(_ path: String) -> UIImage? {
            let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let fileURL = documentsDirectory.appendingPathComponent(path)
            return UIImage(contentsOfFile: fileURL.path)
        }
        
        // Questo inizializzatore è necessario per la decodifica
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            imagePath = try container.decode(String.self, forKey: .imagePath)
            aspectRatio = try container.decode(CGFloat.self, forKey: .aspectRatio)
        }
        
        // Necessario per Codable
        enum CodingKeys: String, CodingKey {
            case imagePath, aspectRatio
        }
    }
    
    // Modifichiamo l'array per usare la nuova struttura
    private var selectedImages = [ImageItem]()

    // Cache delle thumbnail
    private var thumbnailCache = NSCache<NSString, UIImage>()
    
    // Chiave per UserDefaults
    private let userDefaultsKey = "selectedImagesData"
    
    // Componenti per la visualizzazione ingrandita
    private var previewImageView: UIImageView?
    private var previewBackground: UIView?
    
    // Aggiungi proprietà per il precaricamento filtri
    private var filtersPreloadingQueue = DispatchQueue(label: "com.simplecamera.filtersPreloading", qos: .utility)
    private var filtersPreloaded = false
    
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .portrait
    }

    override var shouldAutorotate: Bool {
        return false
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        loadSavedImages()
        setupUI()
        setupTabBar()
        setupCollectionView()

        // Importa immagine condivisa tramite Share Extension
        importSharedImageIfAvailable()

        // Aggiorna la visibilità delle viste in base al numero di immagini
        updateEmptyStateVisibility()
        preloadFiltersInBackground()
    }

    // Importa la foto condivisa tramite App Group
    private func importSharedImageIfAvailable() {
        let appGroupID = "com.aldosimone.moya" // Deve essere identico a quello usato nell'estensione!
        if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            let fileURL = containerURL.appendingPathComponent("shared.jpg")
            if FileManager.default.fileExists(atPath: fileURL.path),
               let image = UIImage(contentsOfFile: fileURL.path) {
                let imageItem = ImageItem(image: image)
                selectedImages.insert(imageItem, at: 0)
                saveImages()
                collectionView.reloadData()
                updateEmptyStateVisibility()
                showToast(message: "Foto importata dalla condivisione!".loc)
                // Cancella il file dopo l'import
                try? FileManager.default.removeItem(at: fileURL)
            }
        }
    }
    
    private func setupUI() {
        // Sfondo base
        view.backgroundColor = MOYAColors.background
        
        // Aggiungi etichetta "Home" in alto a sinistra con Playfair Display
        let titleLabel = UILabel()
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
        
        titleLabel.textColor = MOYAColors.uiElements
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)
        
        // Pulsante ingranaggio per le impostazioni
        let settingsButton = UIButton(type: .system)
        settingsButton.setImage(UIImage(systemName: "gearshape.fill"), for: .normal)
        settingsButton.tintColor = MOYAColors.uiElements
        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.addTarget(self, action: #selector(settingsButtonTapped), for: .touchUpInside)
        view.addSubview(settingsButton)
        
        // Vincoli per posizionare l'etichetta in alto a sinistra e il pulsante impostazioni in alto a destra
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            
            settingsButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            settingsButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            settingsButton.widthAnchor.constraint(equalToConstant: 32),
            settingsButton.heightAnchor.constraint(equalToConstant: 32)
        ])
    }
    
    private func setupTabBar() {
        // Creazione del tab bar SwiftUI
        let tabBarView = TabBarView(selectedTab: .constant(selectedTab)) { [weak self] newTab in
            self?.tabSelected(index: newTab)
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
        
        // Configurazione del layout
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hostingController.view.widthAnchor.constraint(equalToConstant: 340), // larghezza uguale alla gallery
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            hostingController.view.heightAnchor.constraint(equalToConstant: 95)
        ])
    }
    
    // Setup della collezione per visualizzare le immagini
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
        collectionView.addGestureRecognizer(longPressGesture)

        // Aggiungi contraints per posizionare la collezione
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110) // Aumentato da -100 a -110
        ])

        // Configura la vista per quando non ci sono immagini
        setupEmptyStateView()
    }
    // MARK: - Preview 3D Touch (long press)
    private var previewOverlay: UIView?

    @objc private func handleLongPressOnPhoto(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: collectionView)
        guard let indexPath = collectionView.indexPathForItem(at: point) else { return }
        let imageItem = selectedImages[indexPath.item]
        guard let image = imageItem.image else { return }

        if gesture.state == .began {
            // Determine the cell's frame in view coordinates
            if let attributes = collectionView.layoutAttributesForItem(at: indexPath) {
                let cellFrameInCollection = attributes.frame
                let originFrame = collectionView.convert(cellFrameInCollection, to: view)
                showPreviewOverlay(with: image, from: originFrame)
            } else {
                showPreviewOverlay(with: image, from: .zero)
            }
        } else if gesture.state == .ended || gesture.state == .cancelled {
            hidePreviewOverlay()
        }
    }

    private func showPreviewOverlay(with image: UIImage, from originFrame: CGRect) {
        // Remove any existing overlay
        previewOverlay?.removeFromSuperview()

        // Create full-screen overlay with blur and dim
        let overlay = UIView(frame: view.bounds)
        overlay.isUserInteractionEnabled = true

        let blur = UIBlurEffect(style: .systemMaterialDark)
        let blurView = UIVisualEffectView(effect: blur)
        blurView.frame = overlay.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.addSubview(blurView)

        let dimView = UIView(frame: overlay.bounds)
        dimView.backgroundColor = UIColor.black.withAlphaComponent(0.18)
        dimView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.addSubview(dimView)

        // Image view starting at the tapped cell's frame
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.layer.cornerRadius = 18
        imageView.clipsToBounds = true
        imageView.frame = originFrame
        overlay.addSubview(imageView)

        view.addSubview(overlay)
        previewOverlay = overlay

        // Close gestures
        let tap = UITapGestureRecognizer(target: self, action: #selector(hidePreviewOverlay))
        overlay.addGestureRecognizer(tap)
        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(hidePreviewOverlay))
        swipe.direction = .down
        overlay.addGestureRecognizer(swipe)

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
        guard let overlay = previewOverlay else { return }
        UIView.animate(withDuration: 0.22, animations: {
            overlay.alpha = 0.0
        }) { _ in
            overlay.removeFromSuperview()
            self.previewOverlay = nil
        }
    }
    
    // Nuovo metodo per configurare la vista vuota con le frecce
    private func setupEmptyStateView() {
        emptyStateView = UIView()
        emptyStateView?.translatesAutoresizingMaskIntoConstraints = false
        emptyStateView?.backgroundColor = .clear
        view.addSubview(emptyStateView!)
        
        // Container principale per il contenuto
        let containerView = UIView()
        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.backgroundColor = .clear
        containerView.layer.cornerRadius = 20
        emptyStateView?.addSubview(containerView)
        
        // Titolo principale
        let titleLabel = UILabel()
        titleLabel.text = "Inizia a catturare i tuoi ricordi".loc
        
        // Applica il font Playfair Display per uno stile MOYA elegante
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 28) {
            titleLabel.font = playfairFont
        } else if let playfairFont = UIFont(name: "Playfair Display-Bold", size: 28) {
            titleLabel.font = playfairFont
        } else {
            // Fallback su un font serif elegante
            titleLabel.font = UIFont(descriptor: UIFontDescriptor.preferredFontDescriptor(withTextStyle: .title1).withSymbolicTraits(.traitBold)!, size: 28)
        }
        
        titleLabel.textColor = MOYAColors.uiElements
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(titleLabel)
        
        // Sottotitolo
        let subtitleLabel = UILabel()
        subtitleLabel.text = "Scatta una nuova foto o importane una dalla galleria".loc
        subtitleLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        subtitleLabel.textColor = MOYAColors.uiElements.withAlphaComponent(0.7)
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(subtitleLabel)
        
        // Freccia verso la fotocamera (sinistra)
        let cameraArrow = createArrowView(
            direction: .downToLeft,
            text: "Scatta una foto".loc
        )
        emptyStateView?.addSubview(cameraArrow)
        
        // Freccia verso la galleria (destra)
        let galleryArrow = createArrowView(
            direction: .downToRight,
            text: "Importa dalla galleria".loc
        )
        emptyStateView?.addSubview(galleryArrow)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            // Empty state view
            emptyStateView!.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            emptyStateView!.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            emptyStateView!.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            emptyStateView!.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110),
            
            // Container view
            containerView.centerXAnchor.constraint(equalTo: emptyStateView!.centerXAnchor),
            containerView.centerYAnchor.constraint(equalTo: emptyStateView!.centerYAnchor, constant: -50),
            containerView.leadingAnchor.constraint(equalTo: emptyStateView!.leadingAnchor, constant: 20),
            containerView.trailingAnchor.constraint(equalTo: emptyStateView!.trailingAnchor, constant: -20),
            
            // Title
            titleLabel.topAnchor.constraint(equalTo: containerView.topAnchor, constant: 30),
            titleLabel.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            
            // Subtitle
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),
            subtitleLabel.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            subtitleLabel.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            subtitleLabel.bottomAnchor.constraint(equalTo: containerView.bottomAnchor, constant: -30),
            
            // Camera arrow (punta al pulsante camera nella tab bar)
            cameraArrow.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -120),
            cameraArrow.centerXAnchor.constraint(equalTo: view.centerXAnchor, constant: -85),
            cameraArrow.widthAnchor.constraint(equalToConstant: 120),
            cameraArrow.heightAnchor.constraint(equalToConstant: 108), // Aumentato da 80 a 108
            
            // Gallery arrow (punta al pulsante galleria nella tab bar)
            galleryArrow.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -120),
            galleryArrow.centerXAnchor.constraint(equalTo: view.centerXAnchor, constant: 85),
            galleryArrow.widthAnchor.constraint(equalToConstant: 120),
            galleryArrow.heightAnchor.constraint(equalToConstant: 108) // Aumentato da 80 a 108
        ])
        
        // Inizialmente nascosta
        emptyStateView?.isHidden = true
    }
    
    // Enum per le direzioni delle frecce
    private enum ArrowDirection {
        case downToLeft, downToRight
    }
    
    // Metodo per creare una vista freccia con testo
    private func createArrowView(direction: ArrowDirection, text: String) -> UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        
        // Testo sopra la freccia
        let label = UILabel()
        label.text = text
        label.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        label.textColor = MOYAColors.uiElements
        label.textAlignment = .center
        label.numberOfLines = 2
        label.lineBreakMode = .byWordWrapping
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        
        // Container circolare per la freccia
        let arrowContainer = UIView()
        arrowContainer.translatesAutoresizingMaskIntoConstraints = false
        arrowContainer.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.4)
        arrowContainer.layer.cornerRadius = 30
        arrowContainer.layer.shadowColor = MOYAColors.uiElements.cgColor
        arrowContainer.layer.shadowOffset = CGSize(width: 0, height: 2)
        arrowContainer.layer.shadowRadius = 4
        arrowContainer.layer.shadowOpacity = 0.2
        container.addSubview(arrowContainer)
        
        // Freccia di sistema più grande e visibile
        let arrowImageView = UIImageView()
        let arrowImageName = direction == .downToLeft ? "arrow.down.left" : "arrow.down.right"
        arrowImageView.image = UIImage(systemName: arrowImageName)
        arrowImageView.tintColor = MOYAColors.uiElements
        arrowImageView.contentMode = .scaleAspectFit
        arrowImageView.translatesAutoresizingMaskIntoConstraints = false
        arrowContainer.addSubview(arrowImageView)
        
        // Layout con testo sopra e freccia sotto
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            label.heightAnchor.constraint(equalToConstant: 42), // Aumentato da 32 a 42 per due righe
            
            arrowContainer.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 6),
            arrowContainer.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            arrowContainer.widthAnchor.constraint(equalToConstant: 60),
            arrowContainer.heightAnchor.constraint(equalToConstant: 60),
            arrowContainer.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            
            arrowImageView.centerXAnchor.constraint(equalTo: arrowContainer.centerXAnchor),
            arrowImageView.centerYAnchor.constraint(equalTo: arrowContainer.centerYAnchor),
            arrowImageView.widthAnchor.constraint(equalToConstant: 28),
            arrowImageView.heightAnchor.constraint(equalToConstant: 28)
        ])
        
        return container
    }
    
    // Metodo per aggiornare la visibilità della vista vuota
    private func updateEmptyStateVisibility() {
        emptyStateView?.isHidden = !selectedImages.isEmpty
        collectionView.isHidden = selectedImages.isEmpty
    }
    
    private func tabSelected(index: Int) {
        selectedTab = index
        
        // Gestisci le azioni in base al tab selezionato
        switch index {
        case 0: // Camera
            openCamera()
        case 1: // Home
            // Siamo già nella home, non fare nulla
            break
        case 2: // Gallery
            openGallery()
        default:
            break
        }
    }
    
    @objc private func openCamera() {
        let cameraVC = CameraViewController()
        // Imposta l'homeVC come delegato del cameraVC
        cameraVC.delegate = self
        cameraVC.modalPresentationStyle = .fullScreen
        present(cameraVC, animated: true)
    }
    
    @objc private func settingsButtonTapped() {
        let settingsVC = SettingsViewController()
        settingsVC.modalPresentationStyle = .fullScreen
        present(settingsVC, animated: true)
    }
    
    // Metodo per aprire la galleria
    private func openGallery() {
        let galleryVC = GalleryViewController()
        galleryVC.modalPresentationStyle = .fullScreen
        galleryVC.onImagesImported = { [weak self] importedImages in
            guard let self = self else { return }
            for image in importedImages {
                let imageItem = ImageItem(image: image)
                self.selectedImages.insert(imageItem, at: 0)
            }
            self.saveImages()
            self.updateEmptyStateVisibility()
            self.collectionView.reloadData()
            if !self.selectedImages.isEmpty {
                self.collectionView.scrollToItem(at: IndexPath(item: 0, section: 0), at: .top, animated: true)
            }
            // Messaggio di conferma rimosso
        }
        present(galleryVC, animated: true)
    }
    
    // Callback quando un'immagine è selezionata dalla galleria (PHPickerViewController)
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true) { [weak self] in
            guard let self = self,
                  let result = results.first else { return }
            
            // Carica l'immagine dal risultato
            result.itemProvider.loadObject(ofClass: UIImage.self) { [weak self] (image, error) in
                guard let self = self,
                      let selectedImage = image as? UIImage else { return }
                
                DispatchQueue.main.async {
                    // Crea un nuovo ImageItem che salverà l'immagine sul disco
                    let imageItem = ImageItem(image: selectedImage)
                    
                    // Inserisci all'inizio dell'array
                    self.selectedImages.insert(imageItem, at: 0)
                    
                    // Salva gli aggiornamenti
                    self.saveImages()
                    
                    // Aggiorna la collezione
                    self.updateEmptyStateVisibility()
                    self.collectionView.reloadData()
                    
                    // Scroll all'inizio per mostrare la nuova foto
                    if !self.selectedImages.isEmpty {
                        self.collectionView.scrollToItem(at: IndexPath(item: 0, section: 0), 
                                                      at: .top, 
                                                      animated: true)
                    }
                }
            }
        }
    }
    
    // Callback quando la selezione è annullata
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }
    
    // Nuovo metodo per caricare le immagini salvate
    private func loadSavedImages() {
        guard let data = UserDefaults.standard.data(forKey: userDefaultsKey) else { return }
        
        do {
            // Decodifica l'array di ImageItem dai dati salvati
            selectedImages = try JSONDecoder().decode([ImageItem].self, from: data)
        } catch {
            print("Errore nel caricare le immagini salvate: \(error)")
        }
    }
    
    // Nuovo metodo per salvare le immagini
    private func saveImages() {
        do {
            // Codifica l'array di ImageItem e salvalo in UserDefaults
            let data = try JSONEncoder().encode(selectedImages)
            UserDefaults.standard.set(data, forKey: userDefaultsKey)
            UserDefaults.standard.synchronize() // Forza la sincronizzazione immediata
            print("✅ Dati immagini salvati con successo in UserDefaults")
        } catch {
            print("❌ Errore nel salvare le immagini: \(error)")
            
            // Mostra un alert in caso di errore di salvataggio
            let alert = UIAlertController(
                title: "Errore di salvataggio",
                message: "Non è stato possibile salvare le modifiche. Dettaglio: \(error.localizedDescription)",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            present(alert, animated: true)
        }
    }
    
    // Nuovo metodo per salvare direttamente l'immagine su disco
    private func saveImageToDisk(_ image: UIImage, at path: String) -> Bool {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let fileURL = documentsDirectory.appendingPathComponent(path)
        
        // Assicurati che il percorso esista
        do {
            // Crea la directory se necessario
            let directory = fileURL.deletingLastPathComponent()
            if !FileManager.default.fileExists(atPath: directory.path) {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            
            // Converti l'immagine in dati JPEG con qualità molto alta
            guard let data = image.jpegData(compressionQuality: 0.95) else { // Aumentato da 0.8 a 0.95
                print("❌ Errore: Impossibile convertire l'immagine in dati JPEG")
                return false
            }
            
            // Scrivi i dati su disco
            try data.write(to: fileURL)
            print("✅ Immagine salvata con successo al percorso: \(fileURL.path)")
            return true
        } catch {
            print("❌ Errore nel salvare l'immagine: \(error)")
            return false
        }
    }
    
    
    // Add missing applyFilter method
    private func applyFilter(at index: Int) {
        // This is a placeholder implementation for HomeViewController
        // Filters are typically applied in PhotoEditViewController
        print("Filter selection at index \(index) - this is for UI purposes only in HomeViewController")
        selectedFilterIndex = index
    }

    // MARK: - UICollectionViewDataSource
    
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return selectedImages.count
    }
    
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "ImageCell", for: indexPath) as? ImageCell else {
            return UICollectionViewCell()
        }

        let imageItem = selectedImages[indexPath.item]
        let cacheKey = imageItem.imagePath as NSString

        // Se la thumbnail è già in cache, usala subito
        if let thumbnail = thumbnailCache.object(forKey: cacheKey) {
            cell.configure(with: thumbnail)
        } else {
            // Carica la thumbnail in background
            cell.configure(with: nil) // Mostra placeholder
            DispatchQueue.global(qos: .userInitiated).async { [weak self, weak cell] in
                guard let self = self else { return }
                if let image = imageItem.image {
                    let thumbnail = self.resizeImage(image: image, targetSize: CGSize(width: 400, height: 400))
                    self.thumbnailCache.setObject(thumbnail, forKey: cacheKey)
                    DispatchQueue.main.async {
                        // Aggiorna la cella solo se è ancora visibile
                        if let visibleCell = collectionView.cellForItem(at: indexPath) as? ImageCell {
                            visibleCell.configure(with: thumbnail)
                        }
                    }
                }
            }
        }

        return cell
    }
    // Funzione per ridimensionare l'immagine (thumbnail)
    private func resizeImage(image: UIImage, targetSize: CGSize) -> UIImage {
        let size = image.size
        let widthRatio  = targetSize.width  / size.width
        let heightRatio = targetSize.height / size.height
        let scaleFactor = min(widthRatio, heightRatio)
        let newSize = CGSize(width: size.width * scaleFactor, height: size.height * scaleFactor)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
    
    // MARK: - UICollectionViewDelegateFlowLayout
    
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        // Ottieni la larghezza disponibile per la collezione
        let availableWidth = collectionView.bounds.width
        let imageItem = selectedImages[indexPath.item]
        
        // Controlla se l'immagine è orizzontale o verticale
        let isHorizontal = imageItem.aspectRatio > 1.0
        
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
    
    // MARK: - UICollectionViewDelegate - Gestione selezione foto

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let image = selectedImages[indexPath.item].image else { return }
        
        if isSelectionMode {
            // Deseleziona se stai toccando la stessa immagine
            if selectedImageIndex == indexPath.item {
                selectedImageIndex = nil
                isSelectionMode = false
                updateActionBar(visible: false)
                collectionView.deselectItem(at: indexPath, animated: true)
                if let cell = collectionView.cellForItem(at: indexPath) as? ImageCell {
                    cell.setSelected(false)
                }
            } else {
                // Deseleziona la precedente cella selezionata
                if let previousIndex = selectedImageIndex, 
                   let previousCell = collectionView.cellForItem(at: IndexPath(item: previousIndex, section: 0)) as? ImageCell {
                    previousCell.setSelected(false)
                }
                
                // Seleziona la nuova cella
                selectedImageIndex = indexPath.item
                if let cell = collectionView.cellForItem(at: indexPath) as? ImageCell {
                    cell.setSelected(true)
                }
                updateActionBar(visible: true)
            }
        } else {
            // Entra in modalità selezione
            isSelectionMode = true
            selectedImageIndex = indexPath.item
            if let cell = collectionView.cellForItem(at: indexPath) as? ImageCell {
                cell.setSelected(true)
            }
            updateActionBar(visible: true)
        }
    }
    
    // Nuovo metodo per aggiornare la barra delle azioni
    private func updateActionBar(visible: Bool) {
        if visible {
            showActionBar()
        } else {
            hideActionBar()
        }
    }
    
    // Mostra la barra delle azioni
    private func showActionBar() {
        // Rimuovi la precedente barra delle azioni se esiste
        actionBarController?.view.removeFromSuperview()
        actionBarController?.removeFromParent()
        actionBarController = nil
        
        // Nascondi immediatamente la tab bar normale con animazione
        UIView.animate(withDuration: 0.2, animations: {
            self.customTabBarController?.view.alpha = 0
        }, completion: { _ in
            self.customTabBarController?.view.isHidden = true
        })
        
        // Crea la barra delle azioni
        let actionBar = ActionBarView(
            onEdit: { [weak self] in self?.editSelectedImage() },
            onShare: { [weak self] in self?.shareSelectedImage() },
            onDelete: { [weak self] in self?.deleteSelectedImage() },
            onSave: { [weak self] in self?.saveSelectedImageToGallery() },
            onCancel: { [weak self] in self?.cancelSelection() }
        )
        
        // Crea un hosting controller per la barra delle azioni
        let hostingController = UIHostingController(rootView: actionBar)
        actionBarController = hostingController
        
        // Configura il controller
        hostingController.view.backgroundColor = .clear
        hostingController.view.isOpaque = false
        
        // Aggiungi il controller come figlio
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Configura il layout
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            hostingController.view.heightAnchor.constraint(equalToConstant: 95)
        ])
        
        // Anima l'apparizione della action bar
        hostingController.view.alpha = 0
        UIView.animate(withDuration: 0.3, delay: 0.1) {
            hostingController.view.alpha = 1
        }
    }
    
    // Nascondi la barra delle azioni con animazione migliorata
    private func hideActionBar() {
        // Assicurati che la tab bar standard sia nascosta e preparata
        customTabBarController?.view.isHidden = true
        customTabBarController?.view.alpha = 0
        
        // Rimuovi immediatamente la action bar senza animazione per evitare sovrapposizioni
        actionBarController?.view.removeFromSuperview()
        actionBarController?.removeFromParent()
        actionBarController = nil
        
        // Attendi un momento breve prima di mostrare la tab bar standard
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            // Prepara e mostra la tab bar standard
            self.customTabBarController?.view.isHidden = false
            
            // Animazione di fade-in per la tab bar standard
            UIView.animate(withDuration: 0.25, delay: 0.0, options: [.curveEaseOut], animations: {
                self.customTabBarController?.view.alpha = 1
            })
        }
    }
    
    // Azioni per la barra delle azioni
    private func editSelectedImage() {
        guard let index = selectedImageIndex, let image = selectedImages[index].image else { return }

        // Salva l'indice in una variabile locale per evitare problemi di cancellazione
        let editingIndex = index
        let imagePath = selectedImages[index].imagePath

        // Estrai l'identificatore univoco dalla stringa del percorso (rimuovendo l'estensione .jpg)
        let identifier = imagePath.replacingOccurrences(of: ".jpg", with: "")
        print("🔑 Aprendo editor per foto con ID: \(identifier)")

        // Crea un controller per l'editing delle foto con l'identificatore corretto
        let editVC = PhotoEditViewController(image: image, identifier: identifier)

        // Configura il callback per quando l'immagine viene modificata
        editVC.onImageEdited = { [weak self] editedImage in
            guard let self = self else { return }

            let originalPath = self.selectedImages[editingIndex].imagePath

            // Salva direttamente l'immagine modificata sul disco
            if self.saveImageToDisk(editedImage, at: originalPath) {
                // Aggiorna la cache della thumbnail (se presente)
                let cacheKey = originalPath as NSString
                self.thumbnailCache.removeObject(forKey: cacheKey)

                // Crea un nuovo ImageItem con l'immagine modificata e lo stesso path
                let newImageItem = ImageItem(image: editedImage, savePath: originalPath)
                self.selectedImages[editingIndex] = newImageItem
                self.saveImages()

                print("✅ Immagine modificata salvata con successo al path: \(originalPath)")

                // Aggiorna la visualizzazione della cella modificata
                DispatchQueue.main.async {
                    self.collectionView.reloadItems(at: [IndexPath(item: editingIndex, section: 0)])
                }
            } else {
                print("❌ Errore nel salvare l'immagine modificata")
                let alert = UIAlertController(
                    title: "Errore di salvataggio",
                    message: "Non è stato possibile salvare l'immagine modificata.",
                    preferredStyle: .alert
                )
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                DispatchQueue.main.async {
                    self.present(alert, animated: true)
                }
            }
        }

        // Presenta il controller di modifica a schermo intero
        editVC.modalPresentationStyle = .fullScreen
        present(editVC, animated: true)
    }
    
    private func shareSelectedImage() {
        guard let index = selectedImageIndex, let image = selectedImages[index].image else { return }
        
        // Implementazione della condivisione
        let activityVC = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        present(activityVC, animated: true)
    }
    
    private func deleteSelectedImage() {
        guard let index = selectedImageIndex else { return }
        
        // Chiedi conferma prima di eliminare
        let alert = UIAlertController(
            title: "Elimina immagine".loc,
            message: "Sei sicuro di voler eliminare questa immagine?".loc,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Annulla".loc, style: .cancel))
        alert.addAction(UIAlertAction(title: "Elimina".loc, style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            
            // Rimuovi l'immagine dall'array
            self.selectedImages.remove(at: index)
            
            // Salva le modifiche
            self.saveImages()
            
            // Aggiorna la collezione
            self.collectionView.reloadData()
            
            // Esci dalla modalità selezione
            self.cancelSelection()
            
            // Aggiorna la visibilità dell'empty state
            self.updateEmptyStateVisibility()
        })
        
        present(alert, animated: true)
    }
    
    private func cancelSelection() {
        // Deseleziona l'immagine corrente
        if let index = selectedImageIndex, 
           let cell = collectionView.cellForItem(at: IndexPath(item: index, section: 0)) as? ImageCell {
            cell.setSelected(false)
        }
        
        // Resetta lo stato
        selectedImageIndex = nil
        isSelectionMode = false
        
        // Nascondi la barra delle azioni e mostra la tab bar normale
        hideActionBar()
    }

    // Salva l'immagine selezionata nel rullino foto
    private func saveSelectedImageToGallery() {
        guard let index = selectedImageIndex, let image = selectedImages[index].image else { return }
        UIImageWriteToSavedPhotosAlbum(image, self, #selector(image(_:didFinishSavingWithError:contextInfo:)), nil)
    }

    // Callback per il salvataggio
    @objc private func image(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        if let error = error {
            showToast(message: "Errore nel salvataggio: \(error.localizedDescription)")
        } else {
            showSuccessPopup()
        }
    }

    // Mostra un popup centrale con checkmark per conferma salvataggio
    private func showSuccessPopup() {
        let popupSize: CGFloat = 120
        let popupView = UIView(frame: CGRect(x: 0, y: 0, width: popupSize, height: popupSize))
        popupView.backgroundColor = MOYAColors.buttons
        popupView.layer.cornerRadius = popupSize / 2
        popupView.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        popupView.alpha = 0.0
        popupView.clipsToBounds = true

        // Icona checkmark
        let checkmark = UIImageView(image: UIImage(systemName: "checkmark"))
        checkmark.tintColor = UIColor.white
        checkmark.contentMode = .scaleAspectFit
        checkmark.frame = CGRect(x: 0, y: 0, width: 60, height: 60)
        checkmark.center = CGPoint(x: popupSize/2, y: popupSize/2)
        popupView.addSubview(checkmark)

        view.addSubview(popupView)

        // Animazione di apparizione
        UIView.animate(withDuration: 0.3, animations: {
            popupView.alpha = 1.0
        }) { _ in
            UIView.animate(withDuration: 0.3, delay: 1.2, options: .curveEaseIn, animations: {
                popupView.alpha = 0.0
            }, completion: { _ in
                popupView.removeFromSuperview()
            })
        }
    }
    
    // Implementazione del metodo del delegato CameraViewControllerDelegate
    func didCaptureImage(_ image: UIImage) {
        // Crea un nuovo ImageItem con l'immagine scattata
        let imageItem = ImageItem(image: image)
        
        // Aggiungi la nuova immagine all'INIZIO dell'array (in alto nella collection)
        selectedImages.insert(imageItem, at: 0)
        
        // Salva le immagini aggiornate in UserDefaults
        saveImages()
        
        // Aggiorna la collezione di immagini e la visibilità dell'empty state
        DispatchQueue.main.async {
            self.updateEmptyStateVisibility()
            self.collectionView.reloadData()
            
            // Animazione dello scroll all'inizio della collezione (opzionale)
            if !self.selectedImages.isEmpty {
                self.collectionView.scrollToItem(at: IndexPath(item: 0, section: 0), 
                                               at: .top,
                                               animated: true)
            }
        }
    }
    
    func openPhotoEditFromGallery(_ image: UIImage) {
        // Cerca se questa è un'immagine modificata precedentemente
        let identifier = checkIfPhotoWasEdited(image)
        
        let photoEditor = PhotoEditViewController(image: image, identifier: identifier)
        
        photoEditor.onImageEdited = { [weak self] editedImage in
            // Gestisci l'immagine modificata
            self?.refreshLatestPhotos()
        }
        
        photoEditor.modalPresentationStyle = .fullScreen
        present(photoEditor, animated: true)
    }
    
    // Controlla se questa foto è stata modificata in precedenza
    private func checkIfPhotoWasEdited(_ image: UIImage) -> String? {
        // Implementazione semplificata: confrontare hash o dati dell'immagine con quelle salvate
        // In una implementazione reale, potrebbe usare i metadati o un algoritmo di confronto immagini
        let editedPhotos = UserDefaults.standard.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] ?? [:]
        // RIMOSSA reference a LomoChrome92Filter
        return nil // Per ora sempre nil (implementazione vera da completare)
    }
    
    // MARK: - Filter Preloading
    
    private func preloadFiltersInBackground() {
        guard !filtersPreloaded else { return }
        print("🚀 Avvio precaricamento filtri...")
        FiltersPreloader.shared.preloadAllFiltersConcurrent { [weak self] in
            DispatchQueue.main.async {
                self?.filtersPreloaded = true
            }
        }
    }
    
    // MARK: - Helper Methods

    // Add the missing refreshLatestPhotos method
    private func refreshLatestPhotos() {
        // Reload saved images data
        loadSavedImages()
        
        // Update UI
        DispatchQueue.main.async {
            self.collectionView.reloadData()
            
            // Scroll to top if there are images
            if !self.selectedImages.isEmpty {
                self.collectionView.scrollToItem(at: IndexPath(item: 0, section: 0), 
                                               at: .top,
                                               animated: true)
            }
        }
    }

    // Add the missing showToast method
    private func showToast(message: String) {
        let toastLabel = UILabel()
        toastLabel.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        toastLabel.textColor = UIColor.white
        toastLabel.textAlignment = .center
        toastLabel.font = UIFont.systemFont(ofSize: 16)
        toastLabel.text = message
        toastLabel.alpha = 0.0
        toastLabel.layer.cornerRadius = 10
        toastLabel.clipsToBounds = true
        
        let toastWidth: CGFloat = 250
        let toastHeight: CGFloat = 40
        let toastX = (view.frame.size.width - toastWidth) / 2
        let toastY = view.frame.size.height - 150
        
        toastLabel.frame = CGRect(x: toastX, y: toastY, width: toastWidth, height: toastHeight)
        view.addSubview(toastLabel)
        
        UIView.animate(withDuration: 0.5, delay: 0.0, options: .curveEaseOut, animations: {
            toastLabel.alpha = 1.0
        }, completion: { _ in
            UIView.animate(withDuration: 0.5, delay: 1.5, options: .curveEaseIn, animations: {
                toastLabel.alpha = 0.0
            }, completion: { _ in
                toastLabel.removeFromSuperview()
            })
        })
    }
}

// Cella personalizzata per mostrare le immagini nella collezione
class ImageCell: UICollectionViewCell {
    private let imageView = UIImageView()
    private let selectionBorder = UIView()
    private let checkmarkIcon = UIImageView()
    
    override var isSelected: Bool {
        didSet {
            setSelected(isSelected)
        }
    }
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        setupViews()
    }
    
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupViews()
    }
    
    private func setupViews() {
        // Configura l'aspetto della cella
        contentView.layer.cornerRadius = 10
        contentView.layer.masksToBounds = true
        contentView.backgroundColor = MOYAColors.texture
        
        // Aggiungi un'ombra per un effetto di profondità
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.shadowRadius = 4
        layer.shadowOpacity = 0.2
        layer.masksToBounds = false
        
        // Configura l'imageView con impostazioni per alta qualità
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.minificationFilter = .trilinear // Migliora la qualità quando rimpicciolita
        imageView.layer.magnificationFilter = .trilinear // Migliora la qualità quando ingrandita
        imageView.translatesAutoresizingMaskIntoConstraints = false
        
        contentView.addSubview(imageView)
        
        // Crea il bordo di selezione - Migliorato per maggiore visibilità
        selectionBorder.backgroundColor = .clear
        selectionBorder.layer.borderColor = MOYAColors.uiElements.cgColor
        selectionBorder.layer.borderWidth = 5 // Aumentato da 3 a 5
        selectionBorder.layer.cornerRadius = 10
        selectionBorder.isHidden = true
        selectionBorder.translatesAutoresizingMaskIntoConstraints = false
        
        // Aggiungo un effetto di glow al bordo per aumentare la visibilità
        selectionBorder.layer.shadowColor = MOYAColors.uiElements.cgColor
        selectionBorder.layer.shadowOffset = .zero
        selectionBorder.layer.shadowRadius = 4
        selectionBorder.layer.shadowOpacity = 0.5
        contentView.addSubview(selectionBorder)
        
        // Crea l'icona di selezione - ingrandita
        checkmarkIcon.image = UIImage(systemName: "checkmark.circle.fill")
        checkmarkIcon.tintColor = MOYAColors.uiElements
        checkmarkIcon.contentMode = .scaleAspectFit
        checkmarkIcon.isHidden = true
        checkmarkIcon.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(checkmarkIcon)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            
            selectionBorder.topAnchor.constraint(equalTo: contentView.topAnchor),
            selectionBorder.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            selectionBorder.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            selectionBorder.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            
            // Ingrandisco l'icona di checkmark e la posiziono meglio
            checkmarkIcon.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            checkmarkIcon.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
            checkmarkIcon.widthAnchor.constraint(equalToConstant: 30), // Aumentato da 24 a 30
            checkmarkIcon.heightAnchor.constraint(equalToConstant: 30) // Aumentato da 24 a 30
        ])
    }
    
    // Configura la cella con l'immagine (ora opzionale)
    func configure(with image: UIImage?) {
        imageView.image = image
    }
    
    func setSelected(_ selected: Bool) {
        selectionBorder.isHidden = !selected
        checkmarkIcon.isHidden = !selected
        
        // Aggiungi un'animazione più pronunciata per enfatizzare la selezione
        if selected {
            UIView.animate(withDuration: 0.3) { // Animazione leggermente più lunga
                self.transform = CGAffineTransform(scaleX: 0.95, y: 0.95) // Più evidente
            }
        } else {
            UIView.animate(withDuration: 0.3) {
                self.transform = .identity
            }
        }
    }
    
    func showLoadingEffect() {
        imageView.alpha = 0.5
        imageView.image = UIImage(systemName: "photo") // Placeholder icona
        let shimmer = CAGradientLayer()
        shimmer.colors = [UIColor.clear.cgColor, UIColor.white.withAlphaComponent(0.3).cgColor, UIColor.clear.cgColor]
        shimmer.locations = [0, 0.5, 1]
        shimmer.startPoint = CGPoint(x: 0, y: 0.5)
        shimmer.endPoint = CGPoint(x: 1, y: 0.5)
        shimmer.frame = imageView.bounds
        shimmer.name = "shimmerLayer"
        imageView.layer.addSublayer(shimmer)
        let animation = CABasicAnimation(keyPath: "locations")
        animation.fromValue = [0, 0.5, 1]
        animation.toValue = [1, 1, 1]
        animation.duration = 0.8
        animation.repeatCount = .infinity
        shimmer.add(animation, forKey: "shimmer")
    }

    func hideLoadingEffect() {
        imageView.alpha = 1.0
        if let layers = imageView.layer.sublayers {
            for layer in layers where layer.name == "shimmerLayer" {
                layer.removeFromSuperlayer()
            }
        }
    }
    
    override func prepareForReuse() {
        super.prepareForReuse()
        imageView.image = nil
    }
}

// Vista SwiftUI per la barra delle azioni
fileprivate struct ActionBarView: View {
    var onEdit: () -> Void
    var onShare: () -> Void
    var onDelete: () -> Void
    var onSave: () -> Void
    var onCancel: () -> Void

    var body: some View {
        ZStack {
            HStack {
                // Pulsante Annulla
                Button(action: onCancel) {
                    VStack(spacing: 6) {
                        Image(systemName: "xmark.circle")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 28, height: 28)
                        Text("Annulla")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(Color(MOYAColors.uiElements))
                }
                .padding(.leading, 10)
                .frame(width: 70)

                Spacer()

                // Pulsanti centrali
                HStack(spacing: 30) {
                    // Modifica
                    Button(action: onEdit) {
                        VStack(spacing: 6) {
                            Image(systemName: "pencil")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 26, height: 26)
                            Text("Modifica")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(Color(MOYAColors.uiElements))
                    }
                    // Condividi
                    Button(action: onShare) {
                        VStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 26, height: 26)
                            Text("Condividi")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(Color(MOYAColors.uiElements))
                    }
                    // Salva
                    Button(action: onSave) {
                        VStack(spacing: 6) {
                            Image(systemName: "tray.and.arrow.down")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 26, height: 26)
                            Text("Salva")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(Color(MOYAColors.uiElements))
                    }
                    // Elimina
                    Button(action: onDelete) {
                        VStack(spacing: 6) {
                            Image(systemName: "trash")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 26, height: 26)
                            Text("Elimina")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(Color.red)
                    }
                }
                .frame(maxWidth: .infinity)
                Spacer()
            }
            .padding(.vertical, 10)
        }
        .frame(height: 75)
        .background(Color(MOYAColors.buttons.withAlphaComponent(0.2)))
        .cornerRadius(37.5)
        .padding(.horizontal, 26)
    }
}

// Estensione di UIColor per supportare codici esadecimali
extension UIColor {
    convenience init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int = UInt64()
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: CGFloat(a) / 255)
    }
}
