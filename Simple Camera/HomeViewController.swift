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
    
    // Nuovo stile di pulsante per l'indicatore Home - aumentato le dimensioni
    private func homeButton(isActive: Bool) -> some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .foregroundColor(isActive ? activeColor : Color(MOYAColors.buttons))
                    .frame(width: 56, height: 56) // Aumentato da 50 a 56
                
                Image(systemName: "house.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(isActive ? Color.white : Color(MOYAColors.background))
                    .frame(width: 24, height: 24) // Aumentato da 20 a 24
            }
            
            Text("Home")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isActive ? activeColor : inactiveColor)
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

class HomeViewController: UIViewController, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UICollectionViewDelegate, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    
    private var selectedTab = 1 // Impostiamo il tab iniziale su Home (ora indice 1)
    private var customTabBarController: UIHostingController<TabBarView>?
    
    // Aggiunta proprietà per la collezione di foto e le immagini selezionate
    private var collectionView: UICollectionView!
    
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
    
    override func viewDidLoad() {
        super.viewDidLoad()
        loadSavedImages()
        setupUI()
        setupTabBar()
        setupCollectionView()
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
        view.addSubview(collectionView)
        
        // Aggiungi contraints per posizionare la collezione
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110) // Aumentato da -100 a -110
        ])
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
                self.selectedImages.append(imageItem)
                
                // Salva gli aggiornamenti
                self.saveImages()
                
                // Aggiorna la collezione
                DispatchQueue.main.async {
                    self.collectionView.reloadData()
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
        } catch {
            print("Errore nel salvare le immagini: \(error)")
        }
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
}

// Cella personalizzata per mostrare le immagini nella collezione
class ImageCell: UICollectionViewCell {
    private let imageView = UIImageView()
    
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
        
        // Layout constraints
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
    }
    
    // Configura la cella con l'immagine
    func configure(with image: UIImage) {
        imageView.image = image
    }
    
    override func prepareForReuse() {
        super.prepareForReuse()
        imageView.image = nil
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
