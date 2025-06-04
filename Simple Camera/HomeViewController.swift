import UIKit
import SwiftUI
import Photos

// Colori della palette MOYA spostati a livello globale per l'accesso da tutte le strutture
struct MOYAColors {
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
fileprivate enum TabbedItems: Int, CaseIterable {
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

fileprivate struct TabBarView: View {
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
    
    var body: some View {
        ZStack {
            HStack {
                ForEach(TabbedItems.allCases, id: \.self) { item in
                    Button {
                        selectedTab = item.rawValue
                        onTabChanged?(item.rawValue)
                    } label: {
                        // Utilizzo un item diverso per il pulsante Home centrale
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
        .frame(height: 75) // Aumentato l'altezza da 65 a 75
        .background(backgroundColor)
        .cornerRadius(37.5) // Adattato il raggio alla nuova altezza
        .padding(.horizontal, 60)
    }
    
    // Nuovo stile di pulsante per l'indicatore Home - senza testo
    private func homeButton(isActive: Bool) -> some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .foregroundColor(isActive ? activeColor : Color(MOYAColors.buttons))
                    .frame(width: 56, height: 56)
                
                Image(systemName: "house.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(isActive ? Color.white : Color(MOYAColors.background))
                    .frame(width: 24, height: 24)
            }
            
            // Rimosso il testo "Home" sotto l'icona
        }
        .frame(maxWidth: .infinity)
    }
    
    private func customTabItem(systemName: String, title: String, isActive: Bool) -> some View {
        HStack(spacing: 10) {
            Spacer()
            Image(systemName: systemName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundColor(isActive ? activeColor : inactiveColor)
                .frame(width: 24, height: 24) // Aumentato da 20 a 24 per uniformità
            if isActive {
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(isActive ? activeColor : inactiveColor)
            }
            Spacer()
        }
        .frame(maxWidth: isActive ? .infinity : 70, minHeight: 60) // Aumentato da 60 a 70
        .background(isActive ? activeColor.opacity(0.2) : Color.clear)
        .cornerRadius(30)
    }
}

class HomeViewController: UIViewController, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UICollectionViewDelegate, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, CameraViewControllerDelegate {
    
    private var selectedTab = 1 // Impostiamo il tab iniziale su Home (ora indice 1)
    private var customTabBarController: UIHostingController<TabBarView>?
    private var actionBarController: UIHostingController<ActionBarView>?
    
    // Modalità di selezione
    private var isSelectionMode = false
    private var selectedImageIndex: Int? = nil
    
    // Aggiunta proprietà per la collezione di foto e le immagini selezionate
    private var collectionView: UICollectionView!
    
    // Add missing properties for filters
    private var selectedFilterIndex = 0
    private let filtersManager = FiltersManager.shared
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
    
    private let filterThumbnailNames: [String: String] = [
        "Nessun filtro": "NoFilter",
        "KodakGold200": "KodakGold200",
        "KodakPortra400": "KodakPortra400",
        "KodakPortra800": "KodakPortra800",
        "KodakEktar": "KodakEktar",
        "Ilford HP5": "IlfordHP5",
        "LomoChrome 92": "LomoChrome92",
        "Fuji Velvia": "FujiVelvia100",
        "CineStill800T": "CineStill800T"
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
            
            // Salva l'immagine sul disco
            if let data = image.jpegData(compressionQuality: 0.8) {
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
        setupLongPressGesture() // Aggiungiamo il riconoscitore di pressione lunga
        
        // Avvia il precaricamento dei filtri in background
        preloadFiltersInBackground()
    }
    
    private func setupUI() {
        // Sfondo base
        view.backgroundColor = MOYAColors.background
        
        // Aggiungi etichetta "Home" in alto a sinistra con Playfair Display
        let titleLabel = UILabel()
        titleLabel.text = "Home"
        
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
        
        // Vincoli per posizionare l'etichetta in alto a sinistra
        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20)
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
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            hostingController.view.heightAnchor.constraint(equalToConstant: 95) // Aumentato da 85 a 95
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
        
        // Aggiungi contraints per posizionare la collezione
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110) // Aumentato da -100 a -110
        ])
    }
    
    // Nuovo metodo per configurare il gestore della pressione prolungata
    private func setupLongPressGesture() {
        let longPressGesture = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress))
        longPressGesture.minimumPressDuration = 0.5 // Mezzo secondo di pressione
        longPressGesture.delaysTouchesBegan = false // Cambiato da true a false
        longPressGesture.delaysTouchesEnded = true  // Aggiungiamo questa proprietà
        longPressGesture.cancelsTouchesInView = false // Non cancelliamo altri tocchi
        collectionView.addGestureRecognizer(longPressGesture)
    }
    
    // Gestore per la pressione prolungata
    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: collectionView)
        
        switch gesture.state {
        case .began:
            // Solo quando inizia la pressione, verifichiamo se c'è un'immagine e la mostriamo
            if let indexPath = collectionView.indexPathForItem(at: point),
               let image = selectedImages[indexPath.item].image {
                // Quando inizia la pressione, mostra l'anteprima ingrandita con l'indice
                showLargePreview(for: image, at: indexPath)
                
                // Fornisci feedback tattile
                let generator = UIImpactFeedbackGenerator(style: .medium)
                generator.impactOccurred()
            }
            
        case .ended, .cancelled, .failed:
            // Quando la pressione termina, rimuovi l'anteprima
            hideLargePreview()
            
        case .changed:
            // Se il dito si è spostato, non facciamo nulla per evitare conflitti con lo scroll
            break
            
        default:
            break
        }
    }
    
    // Mostra l'anteprima ingrandita con metadati
    private func showLargePreview(for image: UIImage, at indexPath: IndexPath) {
        // Crea lo sfondo semi-trasparente
        let background = UIView(frame: view.bounds)
        background.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        view.addSubview(background)
        
        // Aggiungiamo un tap gesture per chiudere l'anteprima quando l'utente tocca
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissPreview))
        background.addGestureRecognizer(tapGesture)
        
        // Crea una vista immagine ingrandita
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 12
        imageView.isUserInteractionEnabled = false // L'immagine non deve ricevere tocchi
        
        // Calcola le dimensioni ottimali mantenendo l'aspect ratio
        let screenWidth = view.bounds.width * 0.85
        let screenHeight = view.bounds.height * 0.75 // Riduciamo leggermente per fare spazio ai metadati
        let imageRatio = image.size.width / image.size.height
        let screenRatio = screenWidth / screenHeight
        
        var imageSize: CGSize
        if imageRatio > screenRatio {
            // Immagine più larga dello schermo
            imageSize = CGSize(width: screenWidth, height: screenWidth / imageRatio)
        } else {
            // Immagine più alta dello schermo
            imageSize = CGSize(width: screenHeight * imageRatio, height: screenHeight)
        }
        
        // Posiziona al centro dello schermo ma leggermente più in alto per i metadati
        imageView.frame = CGRect(
            x: (view.bounds.width - imageSize.width) / 2,
            y: (view.bounds.height - imageSize.height) / 3,
            width: imageSize.width,
            height: imageSize.height
        )
        
        // Aggiungi un'animazione di scala
        imageView.transform = CGAffineTransform(scaleX: 0.1, y: 0.1)
        
        // Aggiungi alla view
        background.addSubview(imageView)
        
        // Crea la vista per i metadati
        let metadataView = createMetadataView(for: indexPath.item)
        metadataView.alpha = 0
        background.addSubview(metadataView)
        
        // Posiziona la vista metadati sotto l'immagine
        metadataView.frame = CGRect(
            x: (view.bounds.width - screenWidth) / 2,
            y: imageView.frame.maxY + 20,
            width: screenWidth,
            height: 150 // Altezza fissa per i metadati
        )
        
        // Salva riferimenti per successivo aggiornamento/rimozione
        previewImageView = imageView
        previewBackground = background
        
        // Anima l'ingrandimento
        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut], animations: {
            imageView.transform = .identity
            metadataView.alpha = 1
        })
    }
    
    // Crea una vista per mostrare i metadati dell'immagine
    private func createMetadataView(for index: Int) -> UIView {
        // Contenitore principale
        let container = UIView()
        container.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        container.layer.cornerRadius = 12
        
        // Recupera i metadati salvati per questa immagine
        let imageItem = selectedImages[index]
        let imageIdentifier = imageItem.imagePath.replacingOccurrences(of: ".jpg", with: "")
        
        // Interroga UserDefaults per i metadati
        let defaults = UserDefaults.standard
        let editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] ?? [:]
        
        // Crea una label per i metadati
        let metadataLabel = UILabel()
        metadataLabel.textColor = .white
        metadataLabel.font = UIFont.systemFont(ofSize: 14)
        metadataLabel.numberOfLines = 0
        metadataLabel.textAlignment = .left
        metadataLabel.translatesAutoresizingMaskIntoConstraints = false
        
        // Imposta il testo dei metadati
        var metadataText = "Dimensione: \(Int(imageItem.image?.size.width ?? 0))x\(Int(imageItem.image?.size.height ?? 0))\n"
        
        // Aggiungi metadati EXIF se presenti
        if let photoData = editedPhotos[imageIdentifier],
           let exifMetadata = photoData["exifMetadata"] as? [String: Any] {
            
            if let cameraMake = exifMetadata["cameraMake"] as? String,
               let cameraModel = exifMetadata["cameraModel"] as? String {
                metadataText += "Fotocamera: \(cameraMake) \(cameraModel)\n"
            }
            
            if let focalLength = exifMetadata["focalLength"] as? String {
                metadataText += "Focale: \(focalLength)\n"
            }
            
            if let aperture = exifMetadata["aperture"] as? String,
               let shutterSpeed = exifMetadata["shutterSpeed"] as? String,
               let iso = exifMetadata["iso"] as? String {
                metadataText += "Esposizione: \(aperture), \(shutterSpeed), \(iso)\n"
            }
        } else {
            metadataText += "Nessun metadato EXIF disponibile"
        }
        
        metadataLabel.text = metadataText
        container.addSubview(metadataLabel)
        
        NSLayoutConstraint.activate([
            metadataLabel.topAnchor.constraint(equalTo: container.topAnchor, constant: 16),
            metadataLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            metadataLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            metadataLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -16)
        ])
        
        return container
    }
    
    // Nuovo metodo per gestire il tap sul background
    @objc private func dismissPreview() {
        hideLargePreview()
    }
    
    // Nasconde l'anteprima ingrandita
    private func hideLargePreview() {
        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn], animations: {
            self.previewImageView?.transform = CGAffineTransform(scaleX: 0.1, y: 0.1)
            self.previewBackground?.alpha = 0
        }, completion: { _ in
            self.previewImageView?.removeFromSuperview()
            self.previewBackground?.removeFromSuperview()
            self.previewImageView = nil
            self.previewBackground = nil
        })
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
    
    // Metodo per aprire la galleria
    private func openGallery() {
        // Verifica i permessi di accesso alla galleria
        PHPhotoLibrary.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                guard let self = self else { return }
                
                if status == .authorized {
                    // Configura il picker con le opzioni per la galleria
                    let imagePicker = UIImagePickerController()
                    imagePicker.delegate = self
                    imagePicker.sourceType = .photoLibrary
                    imagePicker.allowsEditing = false
                    self.present(imagePicker, animated: true)
                } else {
                    // Mostra un alert se i permessi sono negati
                    let alert = UIAlertController(title: "Accesso negato", message: "Per favore, abilita l'accesso alla galleria nelle impostazioni.", preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    self.present(alert, animated: true)
                }
            }
        }
    }
    
    // Callback quando un'immagine è selezionata dalla galleria
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
        picker.dismiss(animated: true) { [weak self] in
            guard let self = self else { return }
            
            if let selectedImage = info[.originalImage] as? UIImage {
                // Crea un nuovo ImageItem che salverà l'immagine sul disco
                let imageItem = ImageItem(image: selectedImage)
                
                // Inserisci all'inizio dell'array invece che alla fine
                self.selectedImages.insert(imageItem, at: 0)  // ← MODIFICATO: inserisci all'inizio
                
                // Salva gli aggiornamenti
                self.saveImages()
                
                // Aggiorna la collezione
                DispatchQueue.main.async {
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
            
            // Converti l'immagine in dati JPEG
            guard let data = image.jpegData(compressionQuality: 0.8) else {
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
    
    // Nuovo metodo per configurare la barra dei filtri SwiftUI (se necessario nella home)
    private func setupFiltersBarSwiftUI() {
        // Usa i nomi delle immagini da Assets.xcassets invece delle preview live
        let filtersBarView = FiltersBarView(
            filters: cubeFilters,
            abbreviations: filtersManager.filterAbbreviations,
            filterThumbnailNames: filterThumbnailNames, // Passa i nomi delle immagini
            selectedIndex: Binding(
                get: { self.selectedFilterIndex },
                set: { self.selectedFilterIndex = $0 }
            ),
            onFilterSelected: { [weak self] idx in self?.applyFilter(at: idx) }
        )
        
        // Creazione dell'hosting controller per integrare SwiftUI
        let hostingController = UIHostingController(rootView: filtersBarView)
        
        // Rendi trasparente lo sfondo del UIHostingController
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.isOpaque = false
        
        // Aggiungi l'hosting controller come child view controller
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Configurazione del layout
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            hostingController.view.heightAnchor.constraint(equalToConstant: 80) // Altezza fissa per la barra dei filtri
        ])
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
        
        // Configura la cella con l'immagine (se disponibile)
        if let image = selectedImages[indexPath.item].image {
            cell.configure(with: image)
        }
        
        return cell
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
            // Ripristina la tab bar normale
            customTabBarController?.view.isHidden = false
        }
    }
    
    // Mostra la barra delle azioni
    private func showActionBar() {
        // Nascondi la tab bar normale
        customTabBarController?.view.isHidden = true
        
        // Rimuovi la precedente barra delle azioni se esiste
        actionBarController?.view.removeFromSuperview()
        actionBarController?.removeFromParent()
        
        // Crea la barra delle azioni
        let actionBar = ActionBarView(
            onEdit: { [weak self] in self?.editSelectedImage() },
            onShare: { [weak self] in self?.shareSelectedImage() },
            onDelete: { [weak self] in self?.deleteSelectedImage() },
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
        
        // Anima l'apparizione
        hostingController.view.alpha = 0
        UIView.animate(withDuration: 0.4) { // Leggermente più lenta
            hostingController.view.alpha = 1
        }
    }
    
    // Nascondi la barra delle azioni con animazione ulteriormente ottimizzata
    private func hideActionBar() {
        // Preparazione: assicurati che la tab bar standard sia ancora nascosta
        customTabBarController?.view.isHidden = true
        customTabBarController?.view.alpha = 0
        
        // Fade-out più veloce della barra delle azioni
        UIView.animate(withDuration: 0.3, animations: { // Ridotta ulteriormente da 0.5 a 0.3 secondi
            self.actionBarController?.view.alpha = 0
        }, completion: { _ in
            // Rimuovi la barra delle azioni dalla vista
            self.actionBarController?.view.removeFromSuperview()
            self.actionBarController?.removeFromParent()
            self.actionBarController = nil
            
            // Attendi un tempo minimo prima di mostrare la tab bar standard
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { // Ridotto da 0.3 a 0.15
                // Prepara la tab bar standard mantenendola invisibile
                self.customTabBarController?.view.isHidden = false
                self.customTabBarController?.view.alpha = 0
                
                // Animazione più veloce di fade-in per la tab bar standard
                UIView.animate(withDuration: 0.25, delay: 0.0, options: [.curveEaseIn], animations: { // Ridotta da 0.4 a 0.25, delay rimosso
                    self.customTabBarController?.view.alpha = 1
                })
            }
        })
    }
    
    // Azioni per la barra delle azioni
    private func editSelectedImage() {
        guard let index = selectedImageIndex, let image = selectedImages[index].image else { return }
        
        // IMPORTANTE: Salva l'indice in una variabile locale per evitare problemi di cancellazione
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
            
            // Usa l'indice salvato localmente invece di selectedImageIndex
            // che potrebbe essere già stato resettato a nil
            let originalPath = self.selectedImages[editingIndex].imagePath
            
            // Salva direttamente l'immagine sul disco senza creare un nuovo ImageItem
            if self.saveImageToDisk(editedImage, at: originalPath) {
                // Crea un nuovo ImageItem con l'immagine modificata e lo stesso path
                let newImageItem = ImageItem(image: editedImage, savePath: originalPath)
                
                // Sostituisci l'immagine nell'array
                self.selectedImages[editingIndex] = newImageItem
                
                // Forza il salvataggio immediato in UserDefaults
                self.saveImages()
                
                // Log di debug per confermare il salvataggio
                print("✅ Immagine modificata salvata con successo al path: \(originalPath)")
                
                // Aggiorna la visualizzazione
                DispatchQueue.main.async {
                    self.collectionView.reloadItems(at: [IndexPath(item: editingIndex, section: 0)])
                }
            } else {
                print("❌ Errore nel salvare l'immagine modificata")
                // Mostra un errore all'utente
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
        
        // MIGLIORAMENTO: Callback migliorato per il ripristino dell'immagine originale
        editVC.onRestoreRequested = { [weak self] in
            guard let self = self else { return }
            print("🔁 Richiesta di ripristino per l'immagine con ID: \(identifier)")
            
            // Ricarica l'immagine originale dal percorso corretto
            if let originalImage = self.loadOriginalImage(withIdentifier: identifier) {
                print("✅ Immagine originale caricata con successo")
                
                // Aggiorna l'immagine nell'array
                if let index = self.findImageIndex(withPath: imagePath) {
                    // Crea un nuovo ImageItem con l'immagine originale e lo stesso path
                    let newImageItem = ImageItem(image: originalImage, savePath: imagePath)
                    
                    // Sostituisci l'immagine nell'array
                    self.selectedImages[index] = newImageItem
                    
                    // Forza il salvataggio immediato in UserDefaults
                    self.saveImages()
                    
                    // Aggiorna la visualizzazione
                    DispatchQueue.main.async {
                        self.collectionView.reloadItems(at: [IndexPath(item: index, section: 0)])
                    }
                    
                    self.showToast(message: "Immagine originale ripristinata")
                } else {
                    print("❌ Impossibile trovare l'indice dell'immagine")
                    self.showToast(message: "Errore nel ripristino dell'immagine")
                }
            } else {
                print("❌ Impossibile caricare l'immagine originale")
                self.showToast(message: "Originale non trovato")
            }
        }
        
        // Presenta il controller di modifica a schermo intero
        editVC.modalPresentationStyle = .fullScreen
        present(editVC, animated: true)
    }
    
    // Nuovo metodo per trovare l'indice di un'immagine dato il suo path
    private func findImageIndex(withPath path: String) -> Int? {
        return selectedImages.firstIndex { $0.imagePath == path }
    }
    
    // Nuovo metodo per caricare l'immagine originale
    private func loadOriginalImage(withIdentifier identifier: String) -> UIImage? {
        let fileManager = FileManager.default
        guard let documentDirectory = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return nil
        }
        
        // Prova diversi percorsi possibili
        let possiblePaths = [
            documentDirectory.appendingPathComponent("OriginalImages/\(identifier).jpg"),
            documentDirectory.appendingPathComponent("\(identifier)_original.jpg"),
            documentDirectory.appendingPathComponent("OriginalImages").appendingPathComponent("\(identifier).jpg")
        ]
        
        print("🔍 Cercando l'immagine originale per \(identifier) in:")
        
        for path in possiblePaths {
            print("   - \(path.path)")
            if fileManager.fileExists(atPath: path.path),
               let image = UIImage(contentsOfFile: path.path) {
                print("✅ Immagine originale trovata in: \(path.path)")
                return image
            }
        }
        
        print("❌ Nessuna immagine originale trovata per \(identifier)")
        return nil
    }
    
    // Modifica il metodo restoreOriginalPhoto per utilizzare la nuova funzione
    private func restoreOriginalPhoto(withIdentifier identifier: String) {
        if let originalImage = loadOriginalImage(withIdentifier: identifier) {
            // Cerca l'immagine corrispondente nell'array delle immagini
            for (index, item) in selectedImages.enumerated() {
                let itemIdentifier = item.imagePath.replacingOccurrences(of: ".jpg", with: "")
                
                if itemIdentifier == identifier {
                    // Sostituisci l'immagine con l'originale
                    let newItem = ImageItem(image: originalImage, savePath: item.imagePath)
                    selectedImages[index] = newItem
                    
                    // Salva le modifiche e aggiorna la UI
                    saveImages()
                    refreshLatestPhotos()
                    
                    showToast(message: "Foto originale ripristinata")
                    return
                }
            }
            
            // Se arriviamo qui, l'immagine non è stata trovata nell'array
            showToast(message: "Immagine non trovata nella galleria")
        } else {
            showToast(message: "Originale non trovato")
        }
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
            title: "Elimina immagine",
            message: "Sei sicuro di voler eliminare questa immagine?",
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Annulla", style: .cancel))
        alert.addAction(UIAlertAction(title: "Elimina", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            
            // Rimuovi l'immagine dall'array
            self.selectedImages.remove(at: index)
            
            // Salva le modifiche
            self.saveImages()
            
            // Aggiorna la collezione
            self.collectionView.reloadData()
            
            // Esci dalla modalità selezione
            self.cancelSelection()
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
        
        // Nascondi la barra delle azioni
        updateActionBar(visible: false)
    }
    
    // Implementazione del metodo del delegato CameraViewControllerDelegate
    func didCaptureImage(_ image: UIImage) {
        // Crea un nuovo ImageItem con l'immagine scattata
        let imageItem = ImageItem(image: image)
        
        // Aggiungi la nuova immagine all'INIZIO dell'array (in alto nella collection)
        selectedImages.insert(imageItem, at: 0)
        
        // Salva le immagini aggiornate in UserDefaults
        saveImages()
        
        // Aggiorna la collezione di immagini
        DispatchQueue.main.async {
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
        
        // Aggiungi un pulsante di ripristino se l'immagine è stata modificata precedentemente
        if let photoId = identifier, canRestoreOriginal(photoId) {
            photoEditor.showRestoreButton = true
            photoEditor.onRestoreRequested = { [weak self] in
                self?.restoreOriginalPhoto(withIdentifier: photoId)
            }
        }
        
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
        
        // Per ora restituiamo un esempio di identificatore
        // Questo è un placeholder - in una implementazione reale dovresti usare
        // un meccanismo per confrontare le immagini o i loro identificatori
        return nil // Per ora sempre nil (implementazione vera da completare)
    }
    
    private func canRestoreOriginal(_ identifier: String) -> Bool {
        let fileManager = FileManager.default
        guard let documentDirectory = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return false
        }
        
        let originalImagesDirectory = documentDirectory.appendingPathComponent("OriginalImages")
        let filePath = originalImagesDirectory.appendingPathComponent("\(identifier).jpg")
        
        return fileManager.fileExists(atPath: filePath.path)
    }
    
    // MARK: - Filter Preloading
    
    private func preloadFiltersInBackground() {
        guard !filtersPreloaded else { return }
        
        print("🚀 Avvio precaricamento filtri...")
        
        filtersPreloadingQueue.async { [weak self] in
            guard let self = self else { return }
            
            // Precarica tutti i filtri disponibili
            let startTime = CFAbsoluteTimeGetCurrent()
            
            var preloadedCount = 0
            let totalFilters = 8
            
            // Precarica ogni filtro individualmente
            if KodakGoldFilter.shared.isCUBEFileAvailable {
                preloadedCount += 1
                print("✅ Filtro KodakGold200 precaricato")
            }
            
            if KodakPortra400Filter.shared.isCUBEFileAvailable {
                preloadedCount += 1
                print("✅ Filtro KodakPortra400 precaricato")
            }
            
            if KodakPortra800Filter.shared.isCUBEFileAvailable {
                preloadedCount += 1
                print("✅ Filtro KodakPortra800 precaricato")
            }
            
            if KodakEktarFilter.shared.isCUBEFileAvailable {
                preloadedCount += 1
                print("✅ Filtro KodakEktar precaricato")
            }
            
            if IlfordHP5Filter.shared.isCUBEFileAvailable {
                preloadedCount += 1
                print("✅ Filtro Ilford HP5 precaricato")
            }
            
            if LomoChrome92Filter.shared.isCUBEFileAvailable {
                preloadedCount += 1
                print("✅ Filtro LomoChrome 92 precaricato")
            }
            
            if FujiVelviaFilter.shared.isCUBEFileAvailable {
                preloadedCount += 1
                print("✅ Filtro Fuji Velvia precaricato")
            }
            
            if CineStill800TFilter.shared.isCUBEFileAvailable {
                preloadedCount += 1
                print("✅ Filtro CineStill800T precaricato")
            }
            
            let endTime = CFAbsoluteTimeGetCurrent()
            let timeElapsed = endTime - startTime
            
            print("🎯 Precaricamento completato: \(preloadedCount)/\(totalFilters) filtri in \(String(format: "%.2f", timeElapsed))s")
            
            DispatchQueue.main.async {
                self.filtersPreloaded = true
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
        
        // Configura l'imageView
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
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
    
    // Configura la cella con l'immagine
    func configure(with image: UIImage) {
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
    var onCancel: () -> Void
    
    var body: some View {
        ZStack {
            HStack {
                // Pulsante Annulla - posizionato a sinistra con padding
                Button(action: onCancel) {
                    VStack(spacing: 6) {
                        Image(systemName: "xmark.circle")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 28, height: 28) // Ingrandito
                        Text("Annulla")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(Color(MOYAColors.uiElements))
                }
                .padding(.leading, 10)
                .frame(width: 70)
                
                Spacer()
                
                // Contenitore centrale per i pulsanti di azione
                HStack(spacing: 30) { // Aumentato spacing
                    // Pulsante Modifica
                    Button(action: onEdit) {
                        VStack(spacing: 6) {
                            Image(systemName: "pencil")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 26, height: 26) // Ingrandito
                            Text("Modifica")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(Color(MOYAColors.uiElements))
                    }
                    
                    // Pulsante Condividi
                    Button(action: onShare) {
                        VStack(spacing: 6) {
                            Image(systemName: "square.and.arrow.up")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 26, height: 26) // Ingrandito
                            Text("Condividi")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundColor(Color(MOYAColors.uiElements))
                    }
                    
                    // Pulsante Elimina
                    Button(action: onDelete) {
                        VStack(spacing: 6) {
                            Image(systemName: "trash")
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 26, height: 26) // Ingrandito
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
