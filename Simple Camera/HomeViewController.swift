import UIKit
import SwiftUI
import Photos
import PhotosUI
import AVFoundation
import ObjectiveC

// Manager per la gestione della Dark Mode
public class ThemeManager: ObservableObject {
    static let shared = ThemeManager()
    
    @Published var isDarkMode: Bool {
        didSet {
            UserDefaults.standard.set(isDarkMode, forKey: "isDarkMode")
            NotificationCenter.default.post(name: .themeChanged, object: nil)
        }
    }
    
    private init() {
        // Inizializzazione sicura per evitare crash durante il primo caricamento
        self.isDarkMode = UserDefaults.standard.object(forKey: "isDarkMode") as? Bool ?? false
    }
}

extension Notification.Name {
    static let themeChanged = Notification.Name("themeChanged")
}

// Colori della palette MOYA con supporto per Dark Mode
public struct MOYAColors {
    /// Unico accento della fotocamera: stato attivo di zoom, filtri, flash, griglia, messa a fuoco.
    /// (Il rosso resta solo per la registrazione in corso.)
    static let cameraAccent = UIColor.systemYellow

    // Light Mode Colors
    private static let lightBackground = UIColor(red: 244/255, green: 226/255, blue: 207/255, alpha: 1.0) // Beige chiaro
    private static let lightUIElements = UIColor(red: 122/255, green: 92/255, blue: 80/255, alpha: 1.0) // Marrone caldo
    private static let lightButtons = UIColor(red: 215/255, green: 167/255, blue: 160/255, alpha: 1.0)    // Rosa polvere
    private static let lightMainText = UIColor(red: 29/255, green: 29/255, blue: 29/255, alpha: 1.0)   // Nero vintage
    private static let lightTexture = UIColor(red: 239/255, green: 237/255, blue: 233/255, alpha: 1.0)    // Grana pellicola
    private static let lightTitleText = UIColor(red: 90/255, green: 62/255, blue: 53/255, alpha: 1.0)  // Marrone scuro per titoli
    
    // Dark Mode Colors - Colori più accesi e contrastati
    private static let darkBackground = UIColor(red: 18/255, green: 18/255, blue: 18/255, alpha: 1.0)  // Nero profondo
    private static let darkUIElements = UIColor(red: 232/255, green: 196/255, blue: 160/255, alpha: 1.0)  // Beige molto chiaro e caldo
    private static let darkButtons = UIColor(red: 212/255, green: 165/255, blue: 116/255, alpha: 1.0)     // Arancio dorato più vivace
    private static let darkMainText = UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)    // Bianco puro per massimo contrasto
    private static let darkTexture = UIColor(red: 30/255, green: 30/255, blue: 30/255, alpha: 1.0)     // Grigio molto scuro
    private static let darkTitleText = UIColor(red: 245/255, green: 213/255, blue: 168/255, alpha: 1.0)   // Oro chiaro per titoli
    
    static var background: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightBackground // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkBackground : lightBackground
    }
    
    static var uiElements: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightUIElements // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkUIElements : lightUIElements
    }
    
    static var buttons: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightButtons // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkButtons : lightButtons
    }
    
    static var mainText: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightMainText // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkMainText : lightMainText
    }
    
    static var texture: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightTexture // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkTexture : lightTexture
    }
    
    static var titleText: UIColor {
        guard let themeManager = ThemeManager.shared as ThemeManager? else {
            return lightTitleText // Fallback per evitare crash
        }
        return themeManager.isDarkMode ? darkTitleText : lightTitleText
    }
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
    @ObservedObject private var themeManager = ThemeManager.shared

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
        GeometryReader { geo in
            let width = geo.size.width
            // Scala in base a 430pt (Pro Max)
            let designWidth: CGFloat = 430
            let s = max(0.82, min(1.0, width / designWidth))

            // Altezza della pillola: su device grandi allineata alla Tab Bar (~82pt)
            let deviceW = UIScreen.main.bounds.width
            let barHeight: CGFloat = deviceW >= 414 ? 82 : max(72, round(80 * s))
            let sidePadding: CGFloat = 24 // torna alla larghezza visiva precedente
            let hSpacing: CGFloat = round(18 * s)
            // Scala le icone rispetto alla larghezza del dispositivo (non quella della pillola)
            let deviceWidth = UIScreen.main.bounds.width
            let sIcons = min(1.0, deviceWidth / designWidth)
            let iconSize: CGFloat = max(23, round(26 * sIcons))           // laterali
            let activeDiameter: CGFloat = max(52, round(60 * sIcons))     // cerchi laterali
            let homeActiveDiameter: CGFloat = max(60, round(64 * sIcons)) // cerchio centrale leggermente più piccolo
            let homeIconSize: CGFloat = max(24, round(26 * sIcons))       // icona home

            ZStack {
                HStack(spacing: hSpacing) {
                    ForEach(TabbedItems.allCases, id: \.self) { item in
                        Button {
                            selectedTab = item.rawValue
                            onTabChanged?(item.rawValue)
                        } label: {
                            if item.isHomeButton {
                                homeButton(isActive: selectedTab == item.rawValue,
                                           iconSize: homeIconSize,
                                           activeDiameter: homeActiveDiameter)
                            } else {
                                customTabItem(
                                    systemName: item.iconName,
                                    title: item.title,
                                    isActive: (selectedTab == item.rawValue),
                                    iconSize: iconSize,
                                    activeDiameter: activeDiameter
                                )
                            }
                        }
                    }
                }
                .padding(.all, max(4, round(6 * s)))
            }
            .frame(height: barHeight)
            .background(backgroundColor)
            .cornerRadius(barHeight / 2)
            .padding(.horizontal, sidePadding)
        }
    }

    private func homeButton(isActive: Bool, iconSize: CGFloat, activeDiameter: CGFloat) -> some View {
        VStack(spacing: 4) {
            if isActive {
                ZStack {
                    Circle()
                        .foregroundColor(activeColor)
                        .frame(width: activeDiameter, height: activeDiameter)
                    Image(systemName: "house.fill")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .foregroundColor(Color.white)
                        .frame(width: iconSize, height: iconSize)
                }
            } else {
                Image(systemName: "house.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(inactiveColor)
                    .frame(width: iconSize, height: iconSize)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func customTabItem(systemName: String, title: String, isActive: Bool, iconSize: CGFloat, activeDiameter: CGFloat) -> some View {
        ZStack {
            if isActive {
                Circle()
                    .fill(activeColor)
                    .frame(width: activeDiameter, height: activeDiameter)
            }
            Image(systemName: systemName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundColor(isActive ? Color.white : inactiveColor)
                .frame(width: iconSize, height: iconSize)
        }
        .frame(width: activeDiameter, height: activeDiameter)
    }
}

class HomeViewController: UIViewController, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UICollectionViewDelegate, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, CameraViewControllerDelegate, PHPickerViewControllerDelegate {
    
    private var selectedTab = 1 // Impostiamo il tab iniziale su Home (ora indice 1)
    // Larghezza visiva effettiva della Tab Bar (usata anche per allineare le frecce)
    private var tabBarVisualWidth: CGFloat = 340
    private var customTabBarController: UIHostingController<TabBarView>?
    private var actionBarController: UIHostingController<ActionBarView>?
    
    // Pulsante per la dark mode
    private var darkModeButton: UIButton!
    
    // Riferimento al titolo per aggiornamenti del tema
    private var titleLabel: UILabel!
    
    // Modalità di selezione multipla
    private var isSelectionMode = false
    private var selectedImageIndices = Set<Int>()
    
    // Aggiunta proprietà per la collezione di foto e le immagini selezionate
    private var collectionView: UICollectionView!
    
    // Nuova proprietà per la vista delle frecce quando non ci sono immagini
    private var emptyStateView: UIView?
    private var emptyStateTitleLabel: UILabel?
    private var emptyStateSubtitleLabel: UILabel?
    private var emptyStateArrowLabels: [UILabel] = []
    private var emptyStateArrowIcons: [UIImageView] = []
    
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
    
    // Video processing indicators
    private var videoProcessingIndicator: UIView?
    private var videoProcessingSpinner: UIActivityIndicatorView?
    private var videoProcessingLabel: UILabel?
    
    
    // Enum per il tipo di media
    private enum MediaType: String, Codable {
        case image
        case video
    }
    
    // Modificato per supportare la persistenza e video
    private struct ImageItem: Codable {
        let imagePath: String  // Path per l'immagine/video salvato
        let aspectRatio: CGFloat
        let originalIdentifier: String?  // Identifier del media originale (se è stato modificato)
        let mediaType: MediaType  // Tipo di media (immagine o video)
        let videoPath: String?  // Path del video originale (solo per video)
        let duration: TimeInterval?  // Durata del video (solo per video)
        let isModified: Bool  // Indica se il video/immagine è stato modificato
        
        var image: UIImage? {
            // Carica l'immagine dal path quando necessario
            return ImageItem.loadImageFromPath(imagePath)  // Corretto per usare il metodo statico
        }
        
        var isVideo: Bool {
            return mediaType == .video
        }
        
        // Inizializzatore per immagini
        init(image: UIImage, savePath: String? = nil, originalIdentifier: String? = nil, skipCompression: Bool = false, encodedData: Data? = nil) {
            self.aspectRatio = image.size.width / image.size.height
            self.originalIdentifier = originalIdentifier
            self.mediaType = .image
            self.videoPath = nil
            self.duration = nil
            self.isModified = originalIdentifier != nil // Se ha originalIdentifier, è modificato
            
            // Genera un nome di file univoco se non specificato
            let fileName = savePath ?? UUID().uuidString + ".jpg"
            let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let fileURL = documentsDirectory.appendingPathComponent(fileName)
            self.imagePath = fileName
            
            // 🔧 MAXIMUM QUALITY: Salva sempre con la massima qualità possibile
            if let encodedData = encodedData {
                try? encodedData.write(to: fileURL)
            } else if skipCompression {
                // Salva l'immagine originale con qualità massima (quasi lossless)
                if let data = image.jpegData(compressionQuality: 0.98) {
                    try? data.write(to: fileURL)
                    print("💾 Immagine salvata con qualità MASSIMA: \(fileName), dimensioni: \(image.size)")
                }
            } else {
                // Anche con "compressione", mantieni la risoluzione originale e usa qualità alta
                let optimizedImage = Self.vscoStyleCompression(image: image) // Ora non ridimensiona più
                let adaptiveQuality = Self.getAdaptiveCompressionQuality() // Ora restituisce sempre 0.95
                
                // Salva l'immagine con qualità molto alta
                if let data = optimizedImage.jpegData(compressionQuality: adaptiveQuality) {
                    try? data.write(to: fileURL)
                    print("💾 Immagine salvata con qualità ALTA: \(fileName), qualità: \(adaptiveQuality), dimensioni: \(optimizedImage.size)")
                }
            }
        }
        
        // Inizializzatore per video
        init(videoURL: URL, thumbnail: UIImage, originalIdentifier: String? = nil) {
            // Salva il thumbnail
            let thumbnailFileName = UUID().uuidString + "_thumb.jpg"
            let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let thumbnailURL = documentsDirectory.appendingPathComponent(thumbnailFileName)
            
            if let data = thumbnail.jpegData(compressionQuality: 0.8) {
                try? data.write(to: thumbnailURL)
            }
            
            self.imagePath = thumbnailFileName
            self.aspectRatio = thumbnail.size.width / thumbnail.size.height
            self.originalIdentifier = originalIdentifier
            self.mediaType = .video
            self.videoPath = videoURL.lastPathComponent
            self.isModified = originalIdentifier != nil // Se ha originalIdentifier, è modificato
            
            // Ottieni la durata del video
            let asset = AVAsset(url: videoURL)
            self.duration = CMTimeGetSeconds(asset.duration)
            
            // Copia il video nella directory dei documenti
            let videoFileName = UUID().uuidString + ".mp4"
            let videoFileURL = documentsDirectory.appendingPathComponent(videoFileName)
            do {
                try FileManager.default.copyItem(at: videoURL, to: videoFileURL)
                print("📹 Video salvato: \(videoFileName)")
            } catch {
                print("❌ Errore nel salvare video: \(error)")
            }
        }
        
        // Ottieni l'URL del video salvato
        var videoURL: URL? {
            guard let videoPath = videoPath else { 
                print("🎬 DEBUG ImageItem.videoURL: videoPath è nil")
                return nil 
            }
            
            let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            
            // CORRETTO: Prima controlla nella directory Videos, poi fallback alla directory principale
            let videosDirectoryURL = documentsDirectory.appendingPathComponent("Videos").appendingPathComponent(videoPath)
            
            print("🎬 DEBUG ImageItem.videoURL:")
            print("   📄 videoPath: \(videoPath)")
            print("   📁 videosDirectoryURL: \(videosDirectoryURL)")
            print("   ✅ File esiste in Videos: \(FileManager.default.fileExists(atPath: videosDirectoryURL.path))")
            
            if FileManager.default.fileExists(atPath: videosDirectoryURL.path) {
                print("   ✅ Restituendo URL dalla directory Videos")
                return videosDirectoryURL
            }
            
            // Fallback per compatibilità con video salvati precedentemente
            let fallbackURL = documentsDirectory.appendingPathComponent(videoPath)
            print("   📁 fallbackURL: \(fallbackURL)")
            print("   ✅ File esiste nel fallback: \(FileManager.default.fileExists(atPath: fallbackURL.path))")
            print("   ⚠️ Restituendo URL fallback")
            
            return fallbackURL
        }
        
        // Carica un'immagine dal suo path (mantenuto statico)
        private static func loadImageFromPath(_ path: String) -> UIImage? {
            let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let fileURL = documentsDirectory.appendingPathComponent(path)
            return UIImage(contentsOfFile: fileURL.path)
        }
        
        // 🚀 MAXIMUM QUALITY: Mantieni sempre la risoluzione originale per foto ad alta qualità
        static func vscoStyleCompression(image: UIImage) -> UIImage {
            // FIXED: Non ridimensionare mai le immagini, mantieni sempre la risoluzione originale
            // Questo preserva la qualità massima per foto 12MP, 24MP, 48MP
            print("📐 vscoStyleCompression: Mantenendo risoluzione originale \(image.size)")
            return image
        }
        
        // 🚀 MAXIMUM QUALITY: Usa sempre la massima qualità JPEG possibile
        static func getAdaptiveCompressionQuality() -> CGFloat {
            // FIXED: Usa sempre qualità molto alta per preservare la risoluzione
            // 0.95 mantiene quasi tutta la qualità originale con compressione minima
            return 0.95
        }
        
        // Helper per ottenere lo spazio libero disponibile
        static func getAvailableSpace() -> Int64? {
            do {
                let url = URL(fileURLWithPath: NSHomeDirectory())
                let values = try url.resourceValues(forKeys: [.volumeAvailableCapacityKey])
                return values.volumeAvailableCapacity != nil ? Int64(values.volumeAvailableCapacity!) : nil
            } catch {
                return nil
            }
        }
        
        // Questo inizializzatore è necessario per la decodifica
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            imagePath = try container.decode(String.self, forKey: .imagePath)
            aspectRatio = try container.decode(CGFloat.self, forKey: .aspectRatio)
            // Supporto per retrocompatibilità: originalIdentifier può essere nil se non presente
            originalIdentifier = try container.decodeIfPresent(String.self, forKey: .originalIdentifier)
            
            // Supporto per retrocompatibilità: i nuovi campi per video potrebbero non essere presenti
            mediaType = try container.decodeIfPresent(MediaType.self, forKey: .mediaType) ?? .image
            videoPath = try container.decodeIfPresent(String.self, forKey: .videoPath)
            duration = try container.decodeIfPresent(TimeInterval.self, forKey: .duration)
            isModified = try container.decodeIfPresent(Bool.self, forKey: .isModified) ?? false
        }
        
        // Necessario per Codable
        enum CodingKeys: String, CodingKey {
            case imagePath, aspectRatio, originalIdentifier, mediaType, videoPath, duration, isModified
        }
    }
    
    // Modifichiamo l'array per usare la nuova struttura
    private var selectedImages = [ImageItem]()

    // 🚀 VSCO-style: Cache a due livelli per ottimizzazione memoria
    private var thumbnailCache = NSCache<NSString, UIImage>() // Cache per thumbnail piccole (grid)
    private var previewCache = NSCache<NSString, UIImage>()   // Cache per preview medie (anteprima veloce)
    private let cacheQueue = DispatchQueue(label: "com.simplecamera.cache", qos: .utility)
    
    // Chiave per UserDefaults
    private let userDefaultsKey = "selectedImagesData"
    
    // Componenti per la visualizzazione ingrandita
    private var previewImageView: UIImageView?
    private var previewBackground: UIView?
    
    // MOYA Loading Bar components
    private var moyaLoadingOverlay: UIView?
    private var moyaLoadingBar: UIView?
    private var moyaProgressView: UIProgressView?
    private var moyaLoadingLabel: UILabel?
    
    // Aggiungi proprietà per il precaricamento filtri
    private var filtersPreloadingQueue = DispatchQueue(label: "com.simplecamera.filtersPreloading", qos: .utility)
    private var filtersPreloaded = false
    
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .portrait
    }

    override var shouldAutorotate: Bool {
        return false
    }
    
    // MARK: - MOYA Style Loading Bar
    
    private func showMOYALoadingBar(message: String, onComplete: @escaping () -> Void) {
        // Crea overlay semi-trasparente con blur elegante
        moyaLoadingOverlay = UIView(frame: view.bounds)
        moyaLoadingOverlay?.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        moyaLoadingOverlay?.alpha = 0
        
        // Aggiungi effetto blur moderno
        let blurEffect = UIBlurEffect(style: ThemeManager.shared.isDarkMode ? .systemUltraThinMaterialDark : .systemUltraThinMaterial)
        let blurView = UIVisualEffectView(effect: blurEffect)
        blurView.frame = moyaLoadingOverlay!.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        moyaLoadingOverlay?.addSubview(blurView)
        
        view.addSubview(moyaLoadingOverlay!)
        
        // Container principale della barra di caricamento con nuovo design
        let containerSize = CGSize(width: 300, height: 140)
        moyaLoadingBar = UIView(frame: CGRect(
            x: (view.bounds.width - containerSize.width) / 2,
            y: (view.bounds.height - containerSize.height) / 2,
            width: containerSize.width,
            height: containerSize.height
        ))
        moyaLoadingBar?.backgroundColor = MOYAColors.background.withAlphaComponent(0.95)
        moyaLoadingBar?.layer.cornerRadius = 24
        moyaLoadingBar?.layer.shadowColor = UIColor.black.cgColor
        moyaLoadingBar?.layer.shadowOffset = CGSize(width: 0, height: 8)
        moyaLoadingBar?.layer.shadowRadius = 24
        moyaLoadingBar?.layer.shadowOpacity = 0.15
        moyaLoadingBar?.layer.borderWidth = 1
        moyaLoadingBar?.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.1).cgColor
        moyaLoadingBar?.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        moyaLoadingOverlay?.addSubview(moyaLoadingBar!)
        
        // Icona film più grande e animata
        let filmIcon = UIImageView(image: UIImage(systemName: "video.badge.waveform.fill"))
        filmIcon.tintColor = MOYAColors.uiElements
        filmIcon.contentMode = .scaleAspectFit
        filmIcon.frame = CGRect(x: 35, y: 25, width: 28, height: 28)
        moyaLoadingBar?.addSubview(filmIcon)
        
        // Aggiungi animazione pulsante all'icona
        let pulseAnimation = CABasicAnimation(keyPath: "transform.scale")
        pulseAnimation.duration = 1.0
        pulseAnimation.fromValue = 1.0
        pulseAnimation.toValue = 1.1
        pulseAnimation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        pulseAnimation.autoreverses = true
        pulseAnimation.repeatCount = .infinity
        filmIcon.layer.add(pulseAnimation, forKey: "pulse")
        
        // Label del messaggio con design migliorato
        moyaLoadingLabel = UILabel()
        moyaLoadingLabel?.text = message
        moyaLoadingLabel?.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        moyaLoadingLabel?.textColor = MOYAColors.titleText
        moyaLoadingLabel?.numberOfLines = 2
        moyaLoadingLabel?.textAlignment = .left
        moyaLoadingLabel?.frame = CGRect(x: 35, y: 58, width: 230, height: 45)
        moyaLoadingBar?.addSubview(moyaLoadingLabel!)
        
        // Barra di progresso più elegante e spessa
        moyaProgressView = UIProgressView(progressViewStyle: .default)
        moyaProgressView?.progressTintColor = MOYAColors.buttons
        moyaProgressView?.trackTintColor = MOYAColors.buttons.withAlphaComponent(0.2)
        moyaProgressView?.layer.cornerRadius = 3
        moyaProgressView?.clipsToBounds = true
        moyaProgressView?.transform = CGAffineTransform(scaleX: 1.0, y: 1.5) // Più spessa
        moyaProgressView?.frame = CGRect(x: 35, y: 110, width: 230, height: 6)
        moyaProgressView?.progress = 0.0
        moyaLoadingBar?.addSubview(moyaProgressView!)
        
        // Animazione di apparizione più fluida
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [.curveEaseOut], animations: {
            self.moyaLoadingOverlay?.alpha = 1
            self.moyaLoadingBar?.transform = CGAffineTransform.identity
        }) { _ in
            // Avvia il caricamento
            onComplete()
        }
    }
    
    private func updateMOYALoadingProgress(_ progress: Float) {
        DispatchQueue.main.async {
            self.moyaProgressView?.setProgress(progress, animated: true)
        }
    }
    
    private func hideMOYALoadingBar() {
        UIView.animate(withDuration: 0.35, delay: 0, options: .curveEaseInOut, animations: {
            self.moyaLoadingOverlay?.alpha = 0
            self.moyaLoadingBar?.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)
        }) { _ in
            self.moyaLoadingOverlay?.removeFromSuperview()
            self.moyaLoadingOverlay = nil
            self.moyaLoadingBar = nil
            self.moyaProgressView = nil
            self.moyaLoadingLabel = nil
        }
    }
    
    // MARK: - Video Filter Pre-compilation
    
    private func preCompileAllVideoFilters(completion: @escaping () -> Void) {
        print("🔥 HomeViewController: Starting SMART video filter discovery and pre-compilation...")
        
        // Use the new smart discovery system with progress tracking
        
        VideoFilterCache.shared.preCompileAllAvailableFilters(
            progress: { [weak self] progressValue in
                // Update progress bar in real-time
                DispatchQueue.main.async {
                    self?.updateMOYALoadingProgress(progressValue)
                    print("📊 Compilation Progress: \(Int(progressValue * 100))%")
                }
            },
            completion: { [weak self] compiledFilters in
                DispatchQueue.main.async {
                    self?.updateMOYALoadingProgress(1.0)
                
                print("� HomeViewController: SMART pre-compilation completed!")
                    print("   📹 Total filters discovered and compiled: \(compiledFilters.count)")
                print("   ✅ Available filters: \(compiledFilters.sorted())")
                
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        completion()
                    }
                }
            }
        )
    }
    
    /// Ensure ALL filters are pre-compiled before opening VideoEditViewController
    private func ensureAllFiltersPreCompiled(completion: @escaping () -> Void) {
        print("🔥 HomeViewController: ENSURING comprehensive filter pre-compilation...")
        
        let startTime = CFAbsoluteTimeGetCurrent()
        
        VideoFilterCache.shared.preCompileAllAvailableFilters(
            progress: { [weak self] progressValue in
                // Update progress bar in real-time
                DispatchQueue.main.async {
                    self?.updateMOYALoadingProgress(progressValue)
                    print("📊 Progress: \(Int(progressValue * 100))%")
                }
            },
            completion: { [weak self] compiledFilters in
                DispatchQueue.main.async {
                    let totalTime = CFAbsoluteTimeGetCurrent() - startTime
                    self?.updateMOYALoadingProgress(1.0)
                    
                    print("🎉 HomeViewController: ALL FILTERS PRE-COMPILED!")
                    print("   📹 Total filters: \(compiledFilters.count)")
                    print("   ⏱️ Time: \(String(format: "%.2f", totalTime))s")
                    print("   ✅ Filters: \(compiledFilters.sorted())")
                    
                    // Verify critical filters
                    let criticalFilters = ["Expired 1", "Expired 2", "Cinematic 1", "Film 1"]
                    for filter in criticalFilters {
                        if compiledFilters.contains(filter) {
                            print("🎯 HomeViewController: '\(filter)' ✅ CONFIRMED")
                        } else {
                            print("⚠️ HomeViewController: '\(filter)' ❌ MISSING")
                        }
                    }
                    
                    // Verify cache state
                    let cachedCount = VideoFilterCache.shared.getCachedFilterNames().count
                    print("🔍 HomeViewController: Final cache verification - \(cachedCount) filters ready")
                    
                    completion()
                }
            }
        )
    }
    
    deinit {
        // Ferma qualsiasi video in riproduzione
        previewPlayer?.pause()
        previewPlayer = nil
        previewPlayerLayer?.removeFromSuperlayer()
        previewPlayerLayer = nil
        
        NotificationCenter.default.removeObserver(self, name: .themeChanged, object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name("VideoSaveStarted"), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name("VideoSaveCompleted"), object: nil)
        NotificationCenter.default.removeObserver(self, name: NSNotification.Name("VideoSavedToApp"), object: nil)
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        // 🚀 VSCO-style: Configura cache a due livelli per ottimizzazione memoria
        setupVSCOStyleCache()
        
        // Non impostiamo più alpha 0 qui, viene gestito dal LaunchScreenViewController
        
        loadSavedImages()
        loadExistingVideosFromDirectory() // NUOVO: Carica i video esistenti
        setupUI()
        setupTabBar()
        setupCollectionView()

        // Aggiungi tap gesture per deselezionare quando si tocca fuori dalle celle
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleBackgroundTap))
        tapGesture.cancelsTouchesInView = false
        view.addGestureRecognizer(tapGesture)

        // 🚀 NUOVO: Precarica thumbnail in background per performance migliori
        preloadImageThumbnails()

        // Importa immagine condivisa tramite Share Extension
        importSharedImageIfAvailable()

        // Aggiorna la visibilità delle viste in base al numero di immagini
        updateEmptyStateVisibility()
        
        // Forza l'aggiornamento iniziale se non ci sono immagini
        if selectedImages.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.emptyStateView?.isHidden = false
                self.emptyStateView?.alpha = 1.0
                self.collectionView.isHidden = true
                self.collectionView.alpha = 0.0
            }
        }
        preloadFiltersInBackground()
        
        // 🚀 OTTIMIZZAZIONE: Pre-carica autorizzazioni fotocamera per migliorare l'apertura
        preloadCameraPermissions()
        
        // Configura il listener per i cambiamenti di tema
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(themeDidChange),
            name: .themeChanged,
            object: nil
        )
        
        // Configura i listeners per il salvataggio video
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(videoSaveStarted(_:)),
            name: NSNotification.Name("VideoSaveStarted"),
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(videoSaveCompleted(_:)),
            name: NSNotification.Name("VideoSaveCompleted"),
            object: nil
        )
        
        // NUOVO: Configura il listener per i video salvati nell'app
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(videoSavedToApp(_:)),
            name: NSNotification.Name("VideoSavedToApp"),
            object: nil
        )
    }

    // 🚀 VSCO-style: Configura cache a due livelli per gestione ottimale della memoria
    private func setupVSCOStyleCache() {
        // Thumbnail cache (piccole - per grid view)
        thumbnailCache.countLimit = 200
        thumbnailCache.totalCostLimit = 50 * 1024 * 1024 // 50MB per thumbnail
        
        // Preview cache (medie - per preview veloce e zoom)
        previewCache.countLimit = 50
        previewCache.totalCostLimit = 100 * 1024 * 1024 // 100MB per preview
        
        // Auto-pulizia memoria quando ricevi warning (come VSCO)
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            print("🧹 Memory warning: pulizia cache per liberare memoria")
            self?.thumbnailCache.removeAllObjects()
            self?.previewCache.removeAllObjects()
        }
        
        print("🚀 Cache VSCO-style configurata: \(thumbnailCache.countLimit) thumb, \(previewCache.countLimit) preview")
    }
    
    // 🚀 NUOVO: Precarica thumbnail in background per startup veloce
    private func preloadImageThumbnails() {
        guard !selectedImages.isEmpty else { return }
        
        print("🚀 Avvio precaricamento di \(selectedImages.count) thumbnail per performance ottimali")
        
        // Carica le prime 20 immagini immediatamente (quelle visibili)
        let priorityImages = Array(selectedImages.prefix(20))
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            for (index, imageItem) in priorityImages.enumerated() {
                let cacheKey = imageItem.imagePath as NSString
                
                // Salta se già in cache
                if self.thumbnailCache.object(forKey: cacheKey) != nil {
                    continue
                }
                
                // Genera thumbnail VSCO-style
                if let image = imageItem.image {
                    let thumbnail = self.createVSCOThumbnail(from: image)
                    self.thumbnailCache.setObject(thumbnail, forKey: cacheKey)
                    
                    // Aggiorna UI progressivamente solo per le prime immagini
                    if index < 9 { // Prime 9 = 3x3 griglia visibile
                        DispatchQueue.main.async {
                            let indexPath = IndexPath(item: index, section: 0)
                            let visibleIndexPaths = self.collectionView.indexPathsForVisibleItems
                            if visibleIndexPaths.contains(indexPath) {
                                self.collectionView.reloadItems(at: [indexPath])
                            }
                        }
                    }
                }
                
                // Pausa tra le immagini per non bloccare l'UI
                usleep(10000) // 10ms di pausa
            }
            
            // Precarica il resto delle immagini a priorità più bassa
            let remainingImages = Array(selectedImages.dropFirst(20))
            
            DispatchQueue.global(qos: .background).async {
                for imageItem in remainingImages {
                    let cacheKey = imageItem.imagePath as NSString
                    
                    if self.thumbnailCache.object(forKey: cacheKey) == nil,
                       let image = imageItem.image {
                        let thumbnail = self.createVSCOThumbnail(from: image)
                        self.thumbnailCache.setObject(thumbnail, forKey: cacheKey)
                    }
                    
                    // Pausa più lunga per il background loading
                    usleep(50000) // 50ms di pausa
                }
                
                print("✅ Precaricamento thumbnail completato!")
            }
        }
    }

    // 🚀 VSCO-style: Pulizia automatica periodica quando l'app appare
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        // 🧪 DEBUG: Mostra statistiche di ottimizzazione al primo avvio
        if UserDefaults.standard.object(forKey: "hasShownOptimizationStats") == nil {
            UserDefaults.standard.set(true, forKey: "hasShownOptimizationStats")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.showOptimizationBenefits()
            }
        }
        
        // Pulizia periodica in background (come VSCO) per liberare spazio
        DispatchQueue.global(qos: .background).async {
            self.performSmartCleanup()
        }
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
        let settingsButton = UIButton(type: .system)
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
        longPressGesture.minimumPressDuration = 0.1  // iOS gallery style - reattività immediata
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
    private var previewPlayer: AVPlayer?
    private var previewPlayerLayer: AVPlayerLayer?

    @objc private func handleLongPressOnPhoto(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: collectionView)
        guard let indexPath = collectionView.indexPathForItem(at: point) else { return }
        let imageItem = selectedImages[indexPath.item]

        if gesture.state == .began {
            // Determine the cell's frame in view coordinates
            if let attributes = collectionView.layoutAttributesForItem(at: indexPath) {
                let cellFrameInCollection = attributes.frame
                let originFrame = collectionView.convert(cellFrameInCollection, to: view)
                
                // Se è un video, mostra l'overlay video con riproduzione
                if imageItem.isVideo, let videoURL = imageItem.videoURL {
                    showVideoPreviewOverlay(with: videoURL, from: originFrame)
                } else if let image = imageItem.image {
                    // Se è un'immagine, mostra l'overlay immagine normale
                    showPreviewOverlay(with: image, from: originFrame)
                }
            } else {
                if imageItem.isVideo, let videoURL = imageItem.videoURL {
                    showVideoPreviewOverlay(with: videoURL, from: .zero)
                } else if let image = imageItem.image {
                    showPreviewOverlay(with: image, from: .zero)
                }
            }
        } else if gesture.state == .ended || gesture.state == .cancelled {
            hidePreviewOverlay()
        }
    }

    private func showVideoPreviewOverlay(with videoURL: URL, from originFrame: CGRect) {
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

        // Calcola dimensioni finali per il video mantenendo aspect ratio
        let maxWidth = view.bounds.width * 0.85
        let maxHeight = view.bounds.height * 0.7
        
        // Ottieni aspect ratio del video (asincrono per non bloccare l'UI)
        let asset = AVAsset(url: videoURL)
        asset.loadValuesAsynchronously(forKeys: ["tracks"]) { [weak self] in
            DispatchQueue.main.async {
                guard let self = self else { return }
                
                var targetWidth: CGFloat = maxWidth
                var targetHeight: CGFloat = maxWidth * (9.0/16.0) // Default 16:9
                
                if asset.statusOfValue(forKey: "tracks", error: nil) == .loaded {
                    let videoTracks = asset.tracks(withMediaType: .video)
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
                self.previewPlayer = AVPlayer(url: videoURL)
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
        
        // Ferma il video se sta riproducendo
        previewPlayer?.pause()
        previewPlayer = nil
        previewPlayerLayer?.removeFromSuperlayer()
        previewPlayerLayer = nil
        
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
        emptyStateTitleLabel = titleLabel  // Salva il riferimento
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
        
        titleLabel.textColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements : MOYAColors.titleText
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(titleLabel)
        
        // Sottotitolo
        let subtitleLabel = UILabel()
        emptyStateSubtitleLabel = subtitleLabel  // Salva il riferimento
        subtitleLabel.text = "Scatta una nuova foto o importane una dalla galleria".loc
        subtitleLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        subtitleLabel.textColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements.withAlphaComponent(0.7) : MOYAColors.titleText.withAlphaComponent(0.8)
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
        
        // Layout constraints (valori fissi come prima)
        let bottomEmpty: CGFloat = -110
        let bottomOffset: CGFloat = -120
        // Centra le frecce rispetto alla nuova larghezza della tab bar
        let centerOffset: CGFloat = round(tabBarVisualWidth * 0.25)
        let arrowViewWidth: CGFloat = 120
        let arrowViewHeight: CGFloat = 108

        NSLayoutConstraint.activate([
            // Empty state view
            emptyStateView!.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            emptyStateView!.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            emptyStateView!.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            emptyStateView!.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: bottomEmpty),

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
            cameraArrow.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: bottomOffset),
            cameraArrow.centerXAnchor.constraint(equalTo: view.centerXAnchor, constant: -centerOffset),
            cameraArrow.widthAnchor.constraint(equalToConstant: arrowViewWidth),
            cameraArrow.heightAnchor.constraint(equalToConstant: arrowViewHeight),

            // Gallery arrow (punta al pulsante galleria nella tab bar)
            galleryArrow.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: bottomOffset),
            galleryArrow.centerXAnchor.constraint(equalTo: view.centerXAnchor, constant: centerOffset),
            galleryArrow.widthAnchor.constraint(equalToConstant: arrowViewWidth),
            galleryArrow.heightAnchor.constraint(equalToConstant: arrowViewHeight)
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
        emptyStateArrowLabels.append(label)  // Salva il riferimento
        label.text = text
        label.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        label.textColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements : MOYAColors.titleText.withAlphaComponent(0.9)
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
        emptyStateArrowIcons.append(arrowImageView)  // Salva il riferimento
        let arrowImageName = direction == .downToLeft ? "arrow.down.left" : "arrow.down.right"
        arrowImageView.image = UIImage(systemName: arrowImageName)
        arrowImageView.tintColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements : MOYAColors.titleText
        arrowImageView.contentMode = .scaleAspectFit
        arrowImageView.translatesAutoresizingMaskIntoConstraints = false
        arrowContainer.addSubview(arrowImageView)
        
        // Layout con testo sopra e freccia sotto
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: container.topAnchor),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            label.heightAnchor.constraint(equalToConstant: 42),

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

        arrowContainer.layer.cornerRadius = 30
        return container
    }
    
    // Metodo per aggiornare la visibilità della vista vuota con animazioni eleganti
    private func updateEmptyStateVisibility() {
        let shouldShowEmptyState = selectedImages.isEmpty
        
        // Se è la prima volta o lo stato dovrebbe cambiare
        if shouldShowEmptyState != !(emptyStateView?.isHidden ?? true) {
            // Anima la transizione tra empty state e collection view
            UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.2, options: [.curveEaseInOut], animations: {
                if shouldShowEmptyState {
                    // Mostra empty state, nascondi collection view
                    self.emptyStateView?.isHidden = false
                    self.emptyStateView?.alpha = 1.0
                    self.emptyStateView?.transform = .identity
                    
                    self.collectionView.alpha = 0.0
                    self.collectionView.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
                } else {
                    // Nascondi empty state, mostra collection view
                    self.emptyStateView?.alpha = 0.0
                    self.emptyStateView?.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
                    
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
                    self.emptyStateView?.isHidden = true
                    self.emptyStateView?.transform = .identity  // Reset per la prossima volta
                }
            }
        }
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
        // Feedback haptico immediato per migliorare la percezione di reattività
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
        
        let cameraVC = CameraViewController()
        // Imposta l'homeVC come delegato del cameraVC
        cameraVC.delegate = self
        cameraVC.modalPresentationStyle = .fullScreen
        
        // 🚀 OTTIMIZZAZIONE: Transizione più veloce con durata personalizzata
        cameraVC.modalTransitionStyle = .crossDissolve // Transizione più fluida
        
        // Presenta immediatamente
        present(cameraVC, animated: true) {
            // Completion block per indicare che l'apertura è completata
            print("📸 Fotocamera aperta con successo")
        }
    }
    
    @objc private func settingsButtonTapped() {
        let settingsVC = SettingsViewController()
        settingsVC.modalPresentationStyle = .fullScreen
        present(settingsVC, animated: true)
    }
    
    // MARK: - Dark Mode Methods
    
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
        // Questo metodo ora è principalmente per aggiornamenti aggiuntivi
        // L'animazione principale viene gestita da performSmoothThemeTransition
        updateEmptyStateColors()
    }
    
    // MARK: - Video Processing Indicators
    
    @objc private func videoSaveStarted(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.showVideoProcessingIndicator(notification: notification)
        }
    }
    
    @objc private func videoSaveCompleted(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.hideVideoProcessingIndicator()
        }
    }
    
    // NUOVO: Gestisce i video salvati nell'app dalla camera
    @objc private func videoSavedToApp(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self,
                  let userInfo = notification.userInfo,
                  let videoURL = userInfo["videoURL"] as? URL,
                  let thumbnail = userInfo["thumbnail"] as? UIImage else {
                print("❌ Errore: dati mancanti nella notifica VideoSavedToApp")
                return
            }
            
            print("📱 HomeViewController: Ricevuto video salvato nell'app: \(videoURL.lastPathComponent)")
            
            // Crea un nuovo ImageItem per il video
            let videoItem = ImageItem(videoURL: videoURL, thumbnail: thumbnail, originalIdentifier: nil)
            
            // Aggiungi il video all'inizio della collezione
            self.selectedImages.insert(videoItem, at: 0)
            
            // Salva la collezione aggiornata
            self.saveImages()
            
            // Aggiorna la UI
            self.collectionView.reloadData()
            self.updateEmptyStateVisibility()
            
            // Mostra un toast di conferma
            self.showToast(message: "Video aggiunto alla collezione")
            
            print("✅ Video aggiunto alla collezione HomeViewController")
        }
    }
    
    private func showVideoProcessingIndicator(notification: Notification) {
        // Se l'indicatore è già visibile, non fare nulla
        guard videoProcessingIndicator == nil else { return }
        
        let userInfo = notification.userInfo
        let isOriginal = userInfo?["isOriginal"] as? Bool ?? false
        let estimatedDuration = userInfo?["estimatedDuration"] as? TimeInterval ?? 0
        
        // Spinner semplice senza background circolare
        let spinner = UIActivityIndicatorView(style: .large)
        spinner.color = UIColor(red: 0.9, green: 0.7, blue: 0.5, alpha: 1.0) // Marroncino chiaro e visibile
        
        // Trova una cella video nella collection view per posizionare lo spinner
        var targetFrame = CGRect(x: view.bounds.midX - 25, y: view.bounds.midY - 25, width: 50, height: 50)
        var foundTargetCell = false
        
        // MIGLIORATO: Cerca il video specifico che sta elaborando con logica più robusta
        if let videoURL = userInfo?["videoURL"] as? URL {
            print("🎬 Cercando cella per video: \(videoURL.lastPathComponent)")
            
            // Metodo 1: Confronta per path completo
            if let videoIndex = selectedImages.firstIndex(where: { imageItem in
                guard imageItem.mediaType == .video else { return false }
                if let itemVideoURL = imageItem.videoURL {
                    let match = itemVideoURL.path == videoURL.path || 
                               itemVideoURL.lastPathComponent == videoURL.lastPathComponent
                    return match
                }
                return false
            }) {
                print("✅ Trovato video tramite path match all'indice \(videoIndex)")
                if let cell = collectionView.cellForItem(at: IndexPath(item: videoIndex, section: 0)) as? ImageCell {
                    let cellFrame = collectionView.convert(cell.frame, to: view)
                    targetFrame = CGRect(x: cellFrame.midX - 25, y: cellFrame.midY - 25, width: 50, height: 50)
                    foundTargetCell = true
                    
                    print("🎯 Posizionando spinner sulla cella video all'indice \(videoIndex)")
                    
                    // Aggiungi overlay scuro sull'imageView della cella
                    let overlay = UIView()
                    overlay.backgroundColor = UIColor.black.withAlphaComponent(0.5)
                    overlay.frame = cell.imageView.bounds
                    overlay.tag = 8888 // Tag per identificarlo
                    overlay.isUserInteractionEnabled = false
                    cell.imageView.addSubview(overlay)
                }
            }
        }
        
        // FALLBACK MIGLIORATO: Se non troviamo il video specifico
        if !foundTargetCell {
            print("⚠️ Video specifico non trovato, usando fallback intelligente")
            
            // Cerca il video più recentemente aggiunto (ultimo nell'array)
            let videoIndices = selectedImages.enumerated().compactMap { index, item in
                item.mediaType == .video ? index : nil
            }
            
            if let lastVideoIndex = videoIndices.last,
               let cell = collectionView.cellForItem(at: IndexPath(item: lastVideoIndex, section: 0)) as? ImageCell {
                let cellFrame = collectionView.convert(cell.frame, to: view)
                targetFrame = CGRect(x: cellFrame.midX - 25, y: cellFrame.midY - 25, width: 50, height: 50)
                foundTargetCell = true
                
                print("🎯 Fallback: Posizionando spinner sull'ultimo video all'indice \(lastVideoIndex)")
                
                // Aggiungi overlay scuro sull'imageView della cella
                let overlay = UIView()
                overlay.backgroundColor = UIColor.black.withAlphaComponent(0.5)
                overlay.frame = cell.imageView.bounds
                overlay.tag = 8888 // Tag per identificarlo
                overlay.isUserInteractionEnabled = false
                cell.imageView.addSubview(overlay)
            } else {
                print("❌ Nessuna cella video trovata, usando posizione centrale")
            }
        }
        
        spinner.frame = targetFrame
        spinner.alpha = 0.0
        spinner.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)
        
        view.addSubview(spinner)
        videoProcessingIndicator = spinner
        videoProcessingSpinner = spinner
        
        spinner.startAnimating()
        
        // Animazione di entrata semplice
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [.curveEaseOut], animations: {
            spinner.alpha = 1.0
            spinner.transform = .identity
        })
    }
    
    private func hideVideoProcessingIndicator() {
        guard let spinner = videoProcessingIndicator else { return }
        
        print("🏁 Nascondendo indicatore di elaborazione video")
        
        videoProcessingSpinner?.stopAnimating()
        
        // MIGLIORATO: Rimuovi l'overlay scuro da TUTTE le celle, non solo quelle visibili
        // Questo è più sicuro perché le celle potrebbero essere riciclate
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            
            // Controlla tutte le celle visibili
            for case let cell as ImageCell in self.collectionView.visibleCells {
                if let overlay = cell.imageView.viewWithTag(8888) {
                    print("🧹 Rimuovendo overlay da cella visibile")
                    overlay.removeFromSuperview()
                }
            }
            
            // Extra sicurezza: ricarica le celle per rimuovere eventuali overlay rimasti
            self.collectionView.reloadData()
        }
        
        // Animazione di uscita semplice
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseIn], animations: {
            spinner.alpha = 0.0
            spinner.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        }, completion: { _ in
            spinner.removeFromSuperview()
            self.videoProcessingIndicator = nil
            self.videoProcessingSpinner = nil
            self.videoProcessingLabel = nil
            print("✅ Indicatore di elaborazione video rimosso completamente")
        })
    }
    
    private func updateEmptyStateColors() {
        // Aggiorna i colori dell'empty state view quando cambia il tema
        emptyStateTitleLabel?.textColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements : MOYAColors.titleText
        emptyStateSubtitleLabel?.textColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements.withAlphaComponent(0.7) : MOYAColors.titleText.withAlphaComponent(0.8)
        
        for label in emptyStateArrowLabels {
            label.textColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements : MOYAColors.titleText.withAlphaComponent(0.9)
        }
        
        for icon in emptyStateArrowIcons {
            icon.tintColor = ThemeManager.shared.isDarkMode ? MOYAColors.uiElements : MOYAColors.titleText
        }
    }
    
    private func updateDarkModeButtonIcon(_ button: UIButton) {
        let iconName = ThemeManager.shared.isDarkMode ? "sun.max.fill" : "moon.fill"
        button.setImage(UIImage(systemName: iconName), for: .normal)
    }
    
    // MARK: - Theme Transition Animation
    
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
            
            // Aggiorna i pulsanti delle impostazioni se esistono
            if let settingsButton = self.view.subviews.compactMap({ $0 as? UIButton }).first(where: { 
                ($0.imageView?.image == UIImage(systemName: "gearshape.fill"))
            }) {
                settingsButton.tintColor = MOYAColors.uiElements
            }
            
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
    
    // Metodo per aprire la galleria
    private func openGallery() {
        let galleryVC = GalleryViewController()
        galleryVC.modalPresentationStyle = .fullScreen
        galleryVC.onImagesImported = { [weak self] importedImages in
            guard let self = self else { return }
            for image in importedImages {
                // 🔧 FIX: Non ricomprimere le immagini dalla galleria per evitare linee verdi
                let imageItem = ImageItem(image: image, skipCompression: true)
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
        
        galleryVC.onVideosImported = { [weak self] importedVideoURLs in
            guard let self = self else { return }
            for videoURL in importedVideoURLs {
                // Genera thumbnail per il video
                let asset = AVAsset(url: videoURL)
                let imageGenerator = AVAssetImageGenerator(asset: asset)
                imageGenerator.appliesPreferredTrackTransform = true
                
                do {
                    let cgImage = try imageGenerator.copyCGImage(at: CMTime.zero, actualTime: nil)
                    let thumbnail = UIImage(cgImage: cgImage)
                    
                    // Crea ImageItem per il video
                    let videoItem = ImageItem(videoURL: videoURL, thumbnail: thumbnail)
                    self.selectedImages.insert(videoItem, at: 0)
                } catch {
                    print("❌ Errore nella generazione thumbnail: \(error)")
                }
            }
            self.saveImages()
            self.updateEmptyStateVisibility()
            self.collectionView.reloadData()
            if !self.selectedImages.isEmpty {
                self.collectionView.scrollToItem(at: IndexPath(item: 0, section: 0), at: .top, animated: true)
            }
        }
        
        // Nuovo callback per media misti (foto + video contemporaneamente)
        galleryVC.onMixedMediaImported = { [weak self] importedImages, importedVideoURLs in
            guard let self = self else { return }
            
            // Importa prima le immagini
            for image in importedImages {
                let imageItem = ImageItem(image: image, skipCompression: true)
                self.selectedImages.insert(imageItem, at: 0)
            }
            
            // Poi importa i video
            for videoURL in importedVideoURLs {
                let asset = AVAsset(url: videoURL)
                let imageGenerator = AVAssetImageGenerator(asset: asset)
                imageGenerator.appliesPreferredTrackTransform = true
                
                do {
                    let cgImage = try imageGenerator.copyCGImage(at: CMTime.zero, actualTime: nil)
                    let thumbnail = UIImage(cgImage: cgImage)
                    let videoItem = ImageItem(videoURL: videoURL, thumbnail: thumbnail)
                    self.selectedImages.insert(videoItem, at: 0)
                } catch {
                    print("❌ Errore nella generazione thumbnail per media misto: \(error)")
                }
            }
            
            self.saveImages()
            self.updateEmptyStateVisibility()
            self.collectionView.reloadData()
            if !self.selectedImages.isEmpty {
                self.collectionView.scrollToItem(at: IndexPath(item: 0, section: 0), at: .top, animated: true)
            }
        }
        
        present(galleryVC, animated: true)
    }
    
    private func openVideoEditViewController(with videoURL: URL, editingIndex: Int? = nil) {
        // 🎬 MOYA Style: Mostra barra di caricamento elegante
        showMOYALoadingBar(message: "Pre-caricamento filtri...") { [weak self] in
            // 🔥 PRE-CACHE: Pre-compila TUTTI i filtri per performance ottimali
            self?.ensureAllFiltersPreCompiled { [weak self] in
                DispatchQueue.main.async {
                    // Nascondi la barra di caricamento
                    self?.hideMOYALoadingBar()
                    
                    // Ora apri VideoEditViewController con filtri già pronti
                    let videoAsset = AVAsset(url: videoURL)
                    
                    // Determina l'identifier del video per il caricamento delle modifiche
                    var videoIdentifier: String?
                    if let index = editingIndex, let strongSelf = self {
                        let imageItem = strongSelf.selectedImages[index]
                        videoIdentifier = imageItem.originalIdentifier ?? imageItem.imagePath
                    }
                    
                    let videoEditVC = VideoEditViewController(videoAsset: videoAsset, identifier: videoIdentifier)
                    videoEditVC.modalPresentationStyle = UIModalPresentationStyle.fullScreen
                    
                    // Callback per quando il video viene modificato e salvato
                    videoEditVC.onVideoEdited = { [weak self] (editedVideoURL: URL, thumbnail: UIImage) in
                        guard let self = self else { return }
                        
                        DispatchQueue.main.async {
                            if let index = editingIndex {
                                // 🔄 SOVRASCRIVI il video esistente (comportamento VSCO-style)
                                print("🔄 Sovrascrivendo video esistente all'indice \(index)")
                                
                                // Ottieni l'identifier originale per preservare le impostazioni
                                let oldItem = self.selectedImages[index]
                                let originalIdentifier = oldItem.originalIdentifier ?? oldItem.imagePath
                                print("🎬 PRESERVING video identifier: \(originalIdentifier)")
                                
                                // Rimuovi il file video precedente se esiste
                                if let oldVideoURL = oldItem.videoURL {
                                    self.removeVideoFile(at: oldVideoURL)
                                }
                                
                                // Crea ImageItem per il video PRESERVANDO l'identifier originale
                                let videoItem = ImageItem(videoURL: editedVideoURL, thumbnail: thumbnail, originalIdentifier: originalIdentifier)
                                print("🎬 Created new video item with preserved identifier: \(videoItem.originalIdentifier ?? "nil")")
                                
                                // Sostituisci l'elemento esistente
                                self.selectedImages[index] = videoItem
                                
                                // Aggiorna solo quella cella specifica per performance migliori
                                let indexPath = IndexPath(item: index, section: 0)
                                self.collectionView.reloadItems(at: [indexPath])
                                
                                print("✅ Video esistente sostituito con successo all'indice \(index)")
                            } else {
                                // ➕ AGGIUNGI nuovo video (quando importato da gallery)
                                let newVideoItem = ImageItem(videoURL: editedVideoURL, thumbnail: thumbnail, originalIdentifier: nil)
                                self.selectedImages.insert(newVideoItem, at: 0)
                                self.collectionView.reloadData()
                                print("✅ Nuovo video aggiunto alla collezione: \(editedVideoURL)")
                            }
                            
                            self.saveImages()
                        }
                    }
                    
                    self?.present(videoEditVC, animated: true)
                }
            }
        }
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
                    // 🔧 FIX: Crea un nuovo ImageItem SENZA compressione per evitare linee verdi
                    let imageItem = ImageItem(image: selectedImage, skipCompression: true)
                    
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
    
    // NUOVO: Carica i video esistenti dalla directory Videos all'avvio
    private func loadExistingVideosFromDirectory() {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let videosDirectory = documentsPath.appendingPathComponent("Videos")
        
        guard FileManager.default.fileExists(atPath: videosDirectory.path) else {
            print("📁 Directory Videos non esiste ancora")
            return
        }
        
        do {
            let videoFiles = try FileManager.default.contentsOfDirectory(at: videosDirectory, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles])
            
            print("📱 Trovati \(videoFiles.count) video nella directory Videos")
            
            for videoURL in videoFiles {
                // Controlla se questo video è già nella collezione
                let videoExists = selectedImages.contains { item in
                    item.isVideo && item.videoURL?.lastPathComponent == videoURL.lastPathComponent
                }
                
                if !videoExists {
                    print("➕ Aggiungendo video mancante: \(videoURL.lastPathComponent)")
                    
                    // Genera thumbnail per il video
                    generateThumbnailForExistingVideo(from: videoURL) { [weak self] thumbnail in
                        DispatchQueue.main.async {
                            guard let self = self, let thumbnail = thumbnail else { return }
                            
                            // Crea un nuovo ImageItem per il video
                            let videoItem = ImageItem(videoURL: videoURL, thumbnail: thumbnail, originalIdentifier: nil)
                            
                            // Aggiungi il video alla collezione
                            self.selectedImages.append(videoItem)
                            
                            // Ordina per data di creazione (più recenti prima)
                            self.selectedImages.sort { item1, item2 in
                                // Per i video, usa la data di modifica del file
                                if item1.isVideo && item2.isVideo {
                                    let url1 = item1.videoURL
                                    let url2 = item2.videoURL
                                    
                                    let date1 = url1?.creationDate ?? Date.distantPast
                                    let date2 = url2?.creationDate ?? Date.distantPast
                                    
                                    return date1 > date2
                                }
                                // Altri casi: mantieni l'ordine esistente
                                return false
                            }
                            
                            // Salva la collezione aggiornata
                            self.saveImages()
                            
                            // Aggiorna la UI
                            self.collectionView.reloadData()
                            self.updateEmptyStateVisibility()
                        }
                    }
                }
            }
        } catch {
            print("❌ Errore nel caricare i video dalla directory: \(error)")
        }
    }
    
    // NUOVO: Genera thumbnail per video esistenti
    private func generateThumbnailForExistingVideo(from videoURL: URL, completion: @escaping (UIImage?) -> Void) {
        let asset = AVAsset(url: videoURL)
        let imageGenerator = AVAssetImageGenerator(asset: asset)
        imageGenerator.appliesPreferredTrackTransform = true
        imageGenerator.maximumSize = CGSize(width: 300, height: 300)
        
        let time = CMTime(seconds: 1, preferredTimescale: 60)
        
        imageGenerator.generateCGImagesAsynchronously(forTimes: [NSValue(time: time)]) { _, image, _, _, _ in
            if let image = image {
                let thumbnail = UIImage(cgImage: image)
                completion(thumbnail)
            } else {
                completion(nil)
            }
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
                title: "Errore di salvataggio".loc,
                message: "Non è stato possibile salvare le modifiche. Dettaglio: \(error.localizedDescription)",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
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
            
            // 🚀 VSCO-style: Applica compressione intelligente anche qui
            let optimizedImage = ImageItem.vscoStyleCompression(image: image)
            let adaptiveQuality = ImageItem.getAdaptiveCompressionQuality()
            
            // 🔧 FIX: Converti l'immagine in dati JPEG senza canale alpha per evitare artefatti
            var data: Data?
            
            // Prima prova senza alpha per evitare problemi
            if let jpegData = optimizedImage.jpegData(compressionQuality: adaptiveQuality) {
                data = jpegData
            } else {
                print("⚠️ Fallback: conversione JPEG fallita, uso PNG")
                data = optimizedImage.pngData()
            }
            
            guard let imageData = data else {
                print("❌ Errore: Impossibile convertire l'immagine in dati")
                return false
            }
            
            // Scrivi i dati su disco
            try imageData.write(to: fileURL)
            print("✅ Immagine ottimizzata salvata: \(fileURL.path), qualità: \(adaptiveQuality)")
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

        // 🚀 VSCO-style: LIVELLO 1 - Thumbnail immediata (se in cache)
        if let thumbnail = thumbnailCache.object(forKey: cacheKey) {
            cell.configure(with: thumbnail, isModified: imageItem.isModified)
        } else {
            // Mostra placeholder elegante mentre carica
            cell.configure(with: createPlaceholderImage(), isModified: imageItem.isModified)
            
            // 🚀 VSCO-style: LIVELLO 2 - Carica thumbnail in background
            cacheQueue.async { [weak self] in
                guard let self = self else { return }
                
                if let image = imageItem.image {
                    // Crea thumbnail ottimizzata VSCO-style
                    let thumbnail = self.createVSCOThumbnail(from: image)
                    self.thumbnailCache.setObject(thumbnail, forKey: cacheKey)
                    
                    DispatchQueue.main.async {
                        // Aggiorna solo se la cella è ancora visibile (performance VSCO)
                        if let visibleCell = collectionView.cellForItem(at: indexPath) as? ImageCell {
                            visibleCell.configure(with: thumbnail, isModified: imageItem.isModified)
                        }
                    }
                }
            }
        }

        // Imposta lo stato di selezione della cella
        let isSelected = selectedImageIndices.contains(indexPath.item)
        cell.setSelected(isSelected)
        
        // 📹 Mostra icona play per i video
        if imageItem.isVideo {
            cell.showVideoIndicator(duration: imageItem.duration)
        } else {
            cell.hideVideoIndicator()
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
    
    // 🚀 VSCO-style: Crea thumbnail ottimizzate con dimensioni fisse usando aspect fill
    private func createVSCOThumbnail(from image: UIImage) -> UIImage {
        // Dimensione ottimale per thumbnail come VSCO (quadrate e fisse)
        let thumbnailSize = CGSize(width: 300, height: 300)
        
        let renderer = UIGraphicsImageRenderer(size: thumbnailSize)
        return renderer.image { context in
            // Usa aspect fill per riempire completamente la thumbnail (niente barre laterali)
            let imageAspectRatio = image.size.width / image.size.height
            let thumbnailAspectRatio = thumbnailSize.width / thumbnailSize.height
            
            let rect: CGRect
            
            if imageAspectRatio > thumbnailAspectRatio {
                // L'immagine è più larga rispetto alla thumbnail -> crop lateralmente
                let scaledWidth = thumbnailSize.height * imageAspectRatio
                rect = CGRect(
                    x: (thumbnailSize.width - scaledWidth) / 2,
                    y: 0,
                    width: scaledWidth,
                    height: thumbnailSize.height
                )
            } else {
                // L'immagine è più alta rispetto alla thumbnail -> crop verticalmente
                let scaledHeight = thumbnailSize.width / imageAspectRatio
                rect = CGRect(
                    x: 0,
                    y: (thumbnailSize.height - scaledHeight) / 2,
                    width: thumbnailSize.width,
                    height: scaledHeight
                )
            }
            
            // Clip per evitare che l'immagine esca dai bordi
            context.cgContext.clip(to: CGRect(origin: .zero, size: thumbnailSize))
            image.draw(in: rect)
        }
    }
    
    // 🚀 VSCO-style: Placeholder elegante durante il caricamento
    private func createPlaceholderImage() -> UIImage {
        let size = CGSize(width: 300, height: 300)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            // Sfondo con texture MOYA
            MOYAColors.texture.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            
            // Gradient subtile per depth
            let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    MOYAColors.texture.withAlphaComponent(0.3).cgColor,
                    MOYAColors.texture.withAlphaComponent(0.1).cgColor
                ] as CFArray,
                locations: [0.0, 1.0]
            )
            
            if let gradient = gradient {
                context.cgContext.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: size.width, y: size.height),
                    options: []
                )
            }
            
            // Icona placeholder centrata
            let iconSize: CGFloat = 60
            let iconRect = CGRect(
                x: (size.width - iconSize) / 2,
                y: (size.height - iconSize) / 2,
                width: iconSize,
                height: iconSize
            )
            
            if let icon = UIImage(systemName: "photo")?.withTintColor(
                MOYAColors.uiElements.withAlphaComponent(0.3),
                renderingMode: .alwaysOriginal
            ) {
                icon.draw(in: iconRect)
            }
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
        let imageItem = selectedImages[indexPath.item]
        guard imageItem.image != nil else { return }
        
        if isSelectionMode {
            // Toggle della selezione per l'immagine corrente
            if selectedImageIndices.contains(indexPath.item) {
                // Deseleziona l'immagine
                selectedImageIndices.remove(indexPath.item)
                if let cell = collectionView.cellForItem(at: indexPath) as? ImageCell {
                    cell.setSelected(false)
                }
                
                // Se non ci sono più immagini selezionate, esci dalla modalità selezione
                if selectedImageIndices.isEmpty {
                    isSelectionMode = false
                    updateActionBar(visible: false)
                } else {
                    // Aggiorna solo il contenuto della barra delle azioni senza ricrearla
                    refreshActionBar()
                }
            } else {
                // Seleziona la nuova immagine
                selectedImageIndices.insert(indexPath.item)
                if let cell = collectionView.cellForItem(at: indexPath) as? ImageCell {
                    cell.setSelected(true)
                }
                
                // Se è la prima immagine selezionata, mostra l'action bar
                if selectedImageIndices.count == 1 {
                    updateActionBar(visible: true)
                } else {
                    // Altrimenti aggiorna solo il contenuto
                    refreshActionBar()
                }
            }
        } else {
            // Entra in modalità selezione
            isSelectionMode = true
            selectedImageIndices.insert(indexPath.item)
            if let cell = collectionView.cellForItem(at: indexPath) as? ImageCell {
                cell.setSelected(true)
            }
            updateActionBar(visible: true)
        }
        
        // Assicurati che tutte le immagini selezionate rimangano visibilmente selezionate
        updateSelectedCellsVisibility()
    }
    
    private func updateSelectedCellsVisibility() {
        // Aggiorna la visualizzazione di tutte le celle selezionate
        for index in selectedImageIndices {
            let indexPath = IndexPath(item: index, section: 0)
            if let cell = collectionView?.cellForItem(at: indexPath) as? ImageCell {
                cell.setSelected(true)
            }
        }
    }
    
    // Nuovo metodo per aggiornare la barra delle azioni
    private func updateActionBar(visible: Bool) {
        if visible {
            showActionBar(recreate: true) // Prima volta che mostra, deve creare
        } else {
            hideActionBar()
        }
    }

    // Calcola l'altezza ideale (in pt) della Action Bar in base alla larghezza schermo
    private func calculatedActionBarHeight(for width: CGFloat) -> CGFloat {
        // stessa scala usata in ActionBarView (baseline 430pt ~ Pro Max)
        let designWidth: CGFloat = 430
        let s = max(0.82, min(1.0, width / designWidth))
        let barHeight = round(72 * s + 4) // ~76 a 430pt, ~64 a 353pt
        return barHeight
    }

    // Calcola l'altezza ideale (in pt) della Tab Bar in base alla larghezza schermo
    private func calculatedTabBarHeight(for width: CGFloat) -> CGFloat {
        let designWidth: CGFloat = 430
        let s = max(0.82, min(1.0, width / designWidth))
        return round(72 * s + 4)
    }
    
    // Mostra la barra delle azioni
    private func showActionBar(recreate: Bool = false) {
        // Se non è recreate e l'action bar già esiste, aggiorna solo il contenuto
        if !recreate && actionBarController != nil {
            refreshActionBar()
            return
        }
        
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
        let selectedCount = selectedImageIndices.count
        let actionBar = ActionBarView(
            selectedCount: selectedCount,
            onEdit: { [weak self] in self?.editSelectedImage() },
            onShare: { [weak self] in self?.shareSelectedImages() },
            onDelete: { [weak self] in self?.deleteSelectedImages() },
            onSave: { [weak self] in self?.saveSelectedImagesToGallery() },
            onCancel: { [weak self] in self?.cancelSelection() }
        )
        
        // Crea un hosting controller per la barra delle azioni
        let hostingController = UIHostingController(rootView: actionBar)
        actionBarController = hostingController
        
        // Configura il controller
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.isOpaque = false
        
        // Aggiungi il controller come figlio
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Configura il layout
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        // Allinea sempre l'altezza del contenitore alla Tab Bar (100pt)
        let targetHeight: CGFloat = 100
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: 0),
            hostingController.view.heightAnchor.constraint(equalToConstant: targetHeight)
        ])
        
        // Anima l'apparizione della action bar
        hostingController.view.alpha = 0
        UIView.animate(withDuration: 0.3, delay: 0.1) {
            hostingController.view.alpha = 1
        }
    }
    
    private func refreshActionBar() {
        // Aggiorna solo il contenuto dell'action bar esistente
        guard let hostingController = actionBarController else { return }
        
        let selectedCount = selectedImageIndices.count
        let newActionBar = ActionBarView(
            selectedCount: selectedCount,
            onEdit: { [weak self] in self?.editSelectedImage() },
            onShare: { [weak self] in self?.shareSelectedImages() },
            onDelete: { [weak self] in self?.deleteSelectedImages() },
            onSave: { [weak self] in self?.saveSelectedImagesToGallery() },
            onCancel: { [weak self] in self?.cancelSelection() }
        )
        
        hostingController.rootView = newActionBar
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
        // L'editing è disponibile solo per un singolo media
        guard selectedImageIndices.count == 1,
              let index = selectedImageIndices.first else { return }

        let imageItem = selectedImages[index]
        
        // Salva l'indice in una variabile locale per evitare problemi di cancellazione
        let editingIndex = index
        
        // 📹 Se è un video, apri VideoEditViewController
        if imageItem.isVideo {
            if let videoURL = imageItem.videoURL {
                // NUOVO: Debug logging per verificare l'URL del video
                print("🎬 DEBUG: Tentativo di aprire video per editing")
                print("   📁 Video URL: \(videoURL)")
                print("   📄 Video path: \(imageItem.videoPath ?? "nil")")
                print("   ✅ File esiste: \(FileManager.default.fileExists(atPath: videoURL.path))")
                
                // Verifica che il file esista prima di aprire l'editor
                guard FileManager.default.fileExists(atPath: videoURL.path) else {
                    print("❌ ERRORE: Il file video non esiste al percorso: \(videoURL.path)")
                    showToast(message: "Video non trovato")
                    return
                }
                
                openVideoEditViewController(with: videoURL, editingIndex: editingIndex)
            } else {
                print("❌ ERRORE: videoURL è nil per il video all'indice \(editingIndex)")
                showToast(message: "Errore nel caricamento del video")
            }
            return
        }
        
        // 📸 Se è un'immagine, continua con PhotoEditViewController
        guard let image = imageItem.image else { return }
        
        let imagePath = imageItem.imagePath

        // Usa l'originalIdentifier se disponibile, altrimenti l'imagePath senza estensione
        let identifier: String
        if let originalId = imageItem.originalIdentifier {
            identifier = originalId
            print("🔑 Aprendo editor per foto GIÀ MODIFICATA con original ID: \(originalId), path: \(imagePath)")
            print("🔍 DEBUG: imageItem ha originalIdentifier = \(originalId)")
        } else {
            identifier = imagePath.replacingOccurrences(of: ".jpg", with: "")
            print("🔑 Aprendo editor per foto ORIGINALE con ID: \(identifier), path: \(imagePath)")
            print("🔍 DEBUG: imageItem NON ha originalIdentifier")
        }

        print("🔍 DEBUG: Passando identifier '\(identifier)' al PhotoEditViewController")

        // Crea un controller per l'editing delle foto - CON identificatore per caricare modifiche salvate
        let editVC = PhotoEditViewController(image: image, identifier: identifier)

        // Configura il callback per quando l'immagine viene modificata
        editVC.onImageEdited = { [weak self] editedImage in
            guard let self = self else { return }

            let currentImageItem = self.selectedImages[editingIndex]
            let originalPath = currentImageItem.imagePath
            
            // Determina l'identifier originale: se già presente lo usa, altrimenti usa l'identifier corrente
            let originalIdentifier = currentImageItem.originalIdentifier ?? identifier
            
            print("🔄 Immagine modificata - Original identifier: \(originalIdentifier)")
            print("🔍 DEBUG Callback:")
            print("   📝 currentImageItem.originalIdentifier = \(currentImageItem.originalIdentifier?.description ?? "nil")")
            print("   🆔 identifier corrente = \(identifier)")
            print("   🎯 originalIdentifier finale = \(originalIdentifier)")

            // 🔧 FIX: Salva l'immagine editata SENZA ricompressione per evitare linee verdi
            // L'immagine editata è già ottimizzata da PhotoEditViewController
            let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let fileURL = documentsDirectory.appendingPathComponent(originalPath)
            
            if let data = editedImage.jpegData(compressionQuality: 0.95) {
                do {
                    try data.write(to: fileURL)
                    print("✅ Immagine modificata salvata SENZA ricompressione: \(originalPath)")
                } catch {
                    print("❌ Errore nel salvare l'immagine modificata: \(error)")
                }
            }
            
            // Aggiorna la cache della thumbnail (se presente)
            let cacheKey = originalPath as NSString
            self.thumbnailCache.removeObject(forKey: cacheKey)

            // Crea un nuovo ImageItem SENZA compressione aggiuntiva
            let newImageItem = ImageItem(image: editedImage, savePath: originalPath, originalIdentifier: originalIdentifier, skipCompression: true)
            self.selectedImages[editingIndex] = newImageItem
            self.saveImages()

            print("✅ Immagine modificata salvata con successo al path: \(originalPath), original ID: \(originalIdentifier)")

            // Aggiorna la visualizzazione della cella modificata
            DispatchQueue.main.async {
                self.collectionView.reloadItems(at: [IndexPath(item: editingIndex, section: 0)])
            }
        }

        // Presenta il controller di modifica a schermo intero
        editVC.modalPresentationStyle = UIModalPresentationStyle.fullScreen
        present(editVC, animated: true)
    }
    
    private func shareSelectedImages() {
        let selectedItems = selectedImageIndices.compactMap { index in
            selectedImages[index]
        }
        
        guard !selectedItems.isEmpty else { return }
        
        // Crea un array di elementi da condividere (immagini e video)
        var itemsToShare: [Any] = []
        
        for item in selectedItems {
            if item.isVideo {
                // 📹 Per i video, condividi l'URL del file video
                if let videoURL = item.videoURL {
                    itemsToShare.append(videoURL)
                }
            } else {
                // 📸 Per le immagini, condividi l'immagine
                if let image = item.image {
                    itemsToShare.append(image)
                }
            }
        }
        
        guard !itemsToShare.isEmpty else { return }
        
        // Implementazione della condivisione per immagini e video
        let activityVC = UIActivityViewController(activityItems: itemsToShare, applicationActivities: nil)
        present(activityVC, animated: true)
    }
    
    private func deleteSelectedImages() {
        guard !selectedImageIndices.isEmpty else { return }
        
        // 🔧 FIX: Evita chiamate multiple se un popup è già visibile
        if view.viewWithTag(999) != nil {
            return // Popup già visibile, evita duplicati
        }
        
        let selectedCount = selectedImageIndices.count
        
        // 🔧 FIX: Salva gli indici selezionati PRIMA di mostrare il popup
        let indicesToDelete = Array(selectedImageIndices)
        
        // Analizza i tipi di media selezionati
        let selectedItems = indicesToDelete.map { selectedImages[$0] }
        let videoCount = selectedItems.filter { $0.isVideo }.count
        let imageCount = selectedCount - videoCount
        
        let messageText: String
        let titleText: String
        
        if selectedCount == 1 {
            // Un solo elemento
            if selectedItems.first?.isVideo == true {
                titleText = "Elimina video".loc
                messageText = "Questa azione non può essere annullata.\nIl video verrà rimosso dalla tua collezione ma rimarrà nella galleria del dispositivo.".loc
            } else {
                titleText = "Elimina immagine".loc
                messageText = "Questa azione non può essere annullata.\nL'immagine verrà rimossa dalla tua collezione ma rimarrà nella galleria del dispositivo.".loc
            }
        } else {
            // Più elementi
            if videoCount == selectedCount {
                // Solo video
                titleText = "Elimina video".loc
                messageText = String(format: "Questa azione non può essere annullata.\nI %d video verranno rimossi dalla tua collezione ma rimarranno nella galleria del dispositivo.".loc, videoCount)
            } else if imageCount == selectedCount {
                // Solo immagini
                titleText = "Elimina immagini".loc
                messageText = String(format: "Questa azione non può essere annullata.\nLe %d immagini verranno rimosse dalla tua collezione ma rimarranno nella galleria del dispositivo.".loc, imageCount)
            } else {
                // Mix di video e immagini
                titleText = "Elimina file".loc
                messageText = "Questa azione non può essere annullata.\nI file selezionati verranno rimossi dalla tua collezione ma rimarranno nella galleria del dispositivo.".loc
            }
        }
        
        // Crea il popup personalizzato in stile MOYA
        showMOYADeleteConfirmation(title: titleText, message: messageText) { [weak self] confirmed in
            guard confirmed, let self = self else { return }
            
            // Ordina gli indici in ordine decrescente per rimuovere dal fondo verso l'alto
            let sortedIndices = indicesToDelete.sorted(by: >)
            
            // Rimuovi le immagini dall'array e pulisci i file associati
            for index in sortedIndices {
                let imageItem = self.selectedImages[index]
                
                // 🗑️ PULIZIA: Rimuovi file video e immagini salvati
                let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                
                // Rimuovi il file principale (immagine o video)
                let mainFileURL = documentsDirectory.appendingPathComponent(imageItem.imagePath)
                if FileManager.default.fileExists(atPath: mainFileURL.path) {
                    try? FileManager.default.removeItem(at: mainFileURL)
                }
                
                // Per i video, rimuovi anche il file video originale se esiste
                if imageItem.isVideo, let videoPath = imageItem.videoPath {
                    let videoFileURL = documentsDirectory.appendingPathComponent(videoPath)
                    if FileManager.default.fileExists(atPath: videoFileURL.path) {
                        try? FileManager.default.removeItem(at: videoFileURL)
                    }
                }
                
                // 🗑️ PULIZIA: Rimuovi anche il file originale se esiste (per immagini modificate)
                if let originalId = imageItem.originalIdentifier {
                    let originalImageURL = documentsDirectory.appendingPathComponent("original_\(originalId).jpg")
                    
                    if FileManager.default.fileExists(atPath: originalImageURL.path) {
                        try? FileManager.default.removeItem(at: originalImageURL)
                    }

                    // Anche le modifiche salvate (edit_<id>.json e la vecchia voce in UserDefaults)
                    PhotoEditStore.delete(identifier: originalId)
                }
                
                self.selectedImages.remove(at: index)
            }
            
            print("🗑️ Deletion completed. Saving changes...")
            
            // 🔧 FIX: Nascondi l'indicatore di elaborazione video se presente
            self.hideVideoProcessingIndicator()
            
            // Salva le modifiche
            self.saveImages()
            
            // Aggiorna la collezione
            self.collectionView.reloadData()
            
            // Esci dalla modalità selezione
            self.cancelSelection()
            
            // Aggiorna la visibilità dell'empty state
            self.updateEmptyStateVisibility()
        }
    }
    
    @objc private func handleBackgroundTap(_ gesture: UITapGestureRecognizer) {
        let tapLocation = gesture.location(in: collectionView)
        
        // Controlla se il tap è su una cella
        if let indexPath = collectionView.indexPathForItem(at: tapLocation) {
            // Il tap è su una cella, lascia che la collection view gestisca
            return
        }
        
        // Il tap è fuori dalle celle, deseleziona se in modalità selezione
        if isSelectionMode {
            cancelSelection()
        }
    }
    
    private func cancelSelection() {
        // Deseleziona tutte le immagini correntemente selezionate
        for index in selectedImageIndices {
            if let cell = collectionView.cellForItem(at: IndexPath(item: index, section: 0)) as? ImageCell {
                cell.setSelected(false)
            }
        }
        
        // Resetta lo stato
        selectedImageIndices.removeAll()
        isSelectionMode = false
        
        // Nascondi la barra delle azioni e mostra la tab bar normale
        hideActionBar()
    }

    // Salva le immagini e video selezionati nel rullino foto
    private func saveSelectedImagesToGallery() {
        let selectedItems = selectedImageIndices.compactMap { index in
            selectedImages[index]
        }
        
        guard !selectedItems.isEmpty else { return }
        
        // Conta i media da salvare
        var savedCount = 0
        let totalCount = selectedItems.count
        
        // Itera attraverso tutti gli elementi selezionati
        for item in selectedItems {
            if item.isVideo {
                // 📹 Per i video, salva il file video originale
                if let videoURL = item.videoURL {
                    print("📹 Salvando video: \(videoURL.lastPathComponent)")
                    UISaveVideoAtPathToSavedPhotosAlbum(videoURL.path, self, #selector(video(_:didFinishSavingWithError:contextInfo:)), nil)
                    savedCount += 1
                } else {
                    print("❌ Errore: Video URL non trovato per item")
                }
            } else {
                // 📸 Per le immagini, usa il metodo tradizionale
                if let image = item.image {
                    print("📸 Salvando immagine")
                    UIImageWriteToSavedPhotosAlbum(image, self, #selector(image(_:didFinishSavingWithError:contextInfo:)), nil)
                    savedCount += 1
                } else {
                    print("❌ Errore: Immagine non trovata per item")
                }
            }
        }
        
        // Mostra popup di successo se almeno un elemento è stato processato
        if savedCount > 0 {
            showSuccessPopup()
        } else {
            showToast(message: "Errore: Nessun elemento da salvare")
        }
    }

    // Callback per il salvataggio delle immagini
    @objc private func image(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        if let error = error {
            print("❌ Errore nel salvataggio immagine: \(error.localizedDescription)")
            showToast(message: "Errore nel salvataggio immagine: \(error.localizedDescription)")
        } else {
            print("✅ Immagine salvata con successo nel rullino foto")
        }
    }
    
    // Callback per il salvataggio dei video
    @objc private func video(_ videoPath: String, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        if let error = error {
            print("❌ Errore nel salvataggio video: \(error.localizedDescription)")
            showToast(message: "Errore nel salvataggio video: \(error.localizedDescription)")
        } else {
            print("✅ Video salvato con successo nel rullino foto")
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
    func didCapture(_ result: CaptureResult) {
        // Il JPEG dello scatto (metadati e profilo colore inclusi) va su disco così com'è
        let imageItem = ImageItem(image: result.image, encodedData: result.jpegData)
        
        // Aggiungi la nuova immagine all'INIZIO dell'array (in alto nella collection)
        selectedImages.insert(imageItem, at: 0)
        
        // Salva le immagini aggiornate in UserDefaults
        saveImages()
        
        // Aggiorna la collezione di immagini e la visibilità dell'empty state con animazione
        DispatchQueue.main.async {
            // Prima aggiorna la visibilità con animazione
            self.updateEmptyStateVisibility()
            
            // Se era vuoto prima, evita l'animazione di inserimento perché è già gestita da updateEmptyStateVisibility
            if self.selectedImages.count == 1 {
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
            
            // Scroll fluido all'inizio della collezione
            if !self.selectedImages.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    self.collectionView.scrollToItem(at: IndexPath(item: 0, section: 0),
                                                   at: .top,
                                                   animated: true)
                }
            }
        }
    }
    
    func openPhotoEditFromGallery(_ image: UIImage) {
        // Controlla se questa immagine è stata già modificata in precedenza
        let identifier = checkIfPhotoWasEdited(image)
        
        if let existingIdentifier = identifier {
            print("🔍 Foto riconosciuta, usando identificatore esistente: \(existingIdentifier)")
        } else {
            print("🆕 Nuova foto dalla galleria")
        }
        
        let photoEditor = PhotoEditViewController(image: image, identifier: identifier)
        
        photoEditor.onImageEdited = { [weak self] editedImage in
            // Gestisci l'immagine modificata dalla galleria
            // Aggiungi l'immagine modificata alla collezione se non è già presente
            if let identifier = identifier {
                // Controlla se l'immagine è già nella collezione
                let alreadyInCollection = self?.selectedImages.contains { imageItem in
                    return imageItem.originalIdentifier == identifier
                } ?? false
                
                if !alreadyInCollection {
                    // 🔧 FIX: Aggiungi la nuova immagine modificata SENZA ricompressione
                    let newImageItem = ImageItem(image: editedImage, originalIdentifier: identifier, skipCompression: true)
                    self?.selectedImages.insert(newImageItem, at: 0)
                    self?.saveImages()
                    
                    DispatchQueue.main.async {
                        self?.updateEmptyStateVisibility()
                        self?.collectionView.reloadData()
                        
                        // Scroll all'inizio per mostrare la nuova immagine
                        if !(self?.selectedImages.isEmpty ?? true) {
                            self?.collectionView.scrollToItem(at: IndexPath(item: 0, section: 0), at: .top, animated: true)
                        }
                    }
                    
                    print("✅ Immagine dalla galleria aggiunta alla collezione con original ID: \(identifier)")
                }
            }
            
            self?.refreshLatestPhotos()
        }
        
        photoEditor.modalPresentationStyle = .fullScreen
        present(photoEditor, animated: true)
    }
    
    // Controlla se questa foto è stata modificata in precedenza
    private func checkIfPhotoWasEdited(_ image: UIImage) -> String? {
        // Scorri tutte le immagini nella collezione per vedere se ce n'è una con originalIdentifier
        for imageItem in selectedImages {
            // Se l'immagine corrente ha lo stesso aspetto ratio e dimensioni approssimative
            if let storedImage = imageItem.image,
               abs(storedImage.size.width - image.size.width) < 10 && 
               abs(storedImage.size.height - image.size.height) < 10 {
                
                // Se ha un originalIdentifier, questa è un'immagine già modificata
                if let originalId = imageItem.originalIdentifier {
                    print("🔍 Trovata immagine già modificata con original ID: \(originalId)")
                    return originalId
                }
            }
        }
        
        // Se non trova corrispondenze, potrebbe essere una nuova immagine dalla galleria
        // Genera un hash dell'immagine per creare un identifier univoco
        if let imageData = image.jpegData(compressionQuality: 0.8) {
            let hash = imageData.hashValue
            let newIdentifier = "gallery_\(abs(hash))_\(Int(Date().timeIntervalSince1970))"
            print("🆕 Creato nuovo identifier per immagine galleria: \(newIdentifier)")
            return newIdentifier
        }
        
        return nil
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

    /// 🚀 Pre-carica le autorizzazioni della fotocamera in background per migliorare l'apertura
    private func preloadCameraPermissions() {
        DispatchQueue.global(qos: .background).async {
            // Controlla le autorizzazioni in background senza richiedere l'accesso
            let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
            
            // Pre-carica alcune risorse della fotocamera se abbiamo già l'autorizzazione
            if cameraStatus == .authorized {
                // Enumera i dispositivi disponibili in background per velocizzare l'apertura
                let devices = AVCaptureDevice.DiscoverySession(
                    deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera],
                    mediaType: .video,
                    position: .unspecified
                ).devices
                
                print("🚀 Pre-caricati \(devices.count) dispositivi camera per apertura veloce")
            }
        }
    }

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
    
    // 🧪 DEBUG: Mostra i benefici delle ottimizzazioni implementate
    private func showOptimizationBenefits() {
        let usage = calculateStorageUsage()
        let quality = ImageItem.getAdaptiveCompressionQuality()
        let freeSpace = ImageItem.getAvailableSpace()
        let freeGB = freeSpace != nil ? Double(freeSpace!) / (1024 * 1024 * 1024) : 0
        
        let alert = UIAlertController(
            title: "🚀 Ottimizzazioni VSCO-style Attive",
            message: """
            📊 Stato attuale:
            • Foto salvate: \(usage.fileCount)
            • Spazio usato: \(usage.totalSize)
            • Spazio libero: \(String(format: "%.1f GB", freeGB))
            • Qualità adattiva: \(Int(quality * 100))%
            
            ✨ Ottimizzazioni attive:
            • Compressione intelligente: -60-80% spazio
            • Risoluzione max: 2K (VSCO-style)
            • Cache a due livelli per velocità
            • Pulizia automatica file orfani
            • Qualità adattiva in base allo spazio
            """,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Fantastico! 🎉", style: .default))
        present(alert, animated: true)
    }
    
    // MARK: - 🚀 VSCO-style Smart Cleanup System
    
    private func performSmartCleanup() {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        
        do {
            let allFiles = try FileManager.default.contentsOfDirectory(
                at: documentsDirectory,
                includingPropertiesForKeys: [.fileSizeKey, .creationDateKey]
            )
            let imageFiles = allFiles.filter { $0.pathExtension.lowercased() == "jpg" }
            
            // File attualmente referenziati nell'app
            let activeFiles = Set(selectedImages.map { $0.imagePath })
            
            var totalCleaned: Int64 = 0
            var cleanedCount = 0
            
            for fileURL in imageFiles {
                let fileName = fileURL.lastPathComponent
                
                // ❌ SKIP: Non rimuovere MAI i file originali (necessari per re-editing)
                if fileName.hasPrefix("original_") {
                    continue
                }
                
                // Rimuovi file orfani (non più referenziati)
                if !activeFiles.contains(fileName) {
                    if let fileSize = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                        try? FileManager.default.removeItem(at: fileURL)
                        totalCleaned += Int64(fileSize)
                        cleanedCount += 1
                    }
                }
            }
            
            if cleanedCount > 0 {
                let cleanedMB = Double(totalCleaned) / (1024 * 1024)
                print("🧹 VSCO-style cleanup: \(cleanedCount) file rimossi, \(String(format: "%.1f", cleanedMB)) MB liberati")
                
                // Mostra notifica solo se significativo (>10MB)
                if cleanedMB > 10 {
                    DispatchQueue.main.async {
                        let message = String(format: "Liberati %.1f MB di spazio".loc, cleanedMB)
                        self.showToast(message: message)
                    }
                }
            }
            
            // Monitora lo spazio totale usato
            monitorStorageUsage()
            
        } catch {
            print("❌ Errore durante smart cleanup: \(error)")
        }
    }
    
    // MARK: - Video File Management
    
    private func removeVideoFile(at url: URL) {
        do {
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
                print("🗑️ File video precedente rimosso: \(url.lastPathComponent)")
            }
        } catch {
            print("❌ Errore rimozione video precedente: \(error.localizedDescription)")
        }
    }
    
    private func monitorStorageUsage() {
        let usage = calculateStorageUsage()
        print("📊 Spazio utilizzato: \(usage.fileCount) foto, \(usage.totalSize)")
        
        // Se supera una soglia (es. 1GB), avvisa l'utente
        if usage.totalSize.contains("GB") {
            if let gbValue = extractGBValue(from: usage.totalSize), gbValue > 1.0 {
                DispatchQueue.main.async {
                    self.showStorageWarningIfNeeded()
                }
            }
        }
    }
    
    private func calculateStorageUsage() -> (fileCount: Int, totalSize: String) {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        
        do {
            let fileURLs = try FileManager.default.contentsOfDirectory(
                at: documentsDirectory,
                includingPropertiesForKeys: [.fileSizeKey]
            )
            let jpgFiles = fileURLs.filter { $0.pathExtension.lowercased() == "jpg" }
            
            var totalSize: Int64 = 0
            for fileURL in jpgFiles {
                let resourceValues = try fileURL.resourceValues(forKeys: [.fileSizeKey])
                totalSize += Int64(resourceValues.fileSize ?? 0)
            }
            
            let totalMB = Double(totalSize) / (1024 * 1024)
            let sizeString = totalMB >= 1000 ? 
                String(format: "%.2f GB", totalMB / 1024) : 
                String(format: "%.2f MB", totalMB)
            
            return (jpgFiles.count, sizeString)
        } catch {
            print("❌ Errore nel calcolare lo spazio: \(error)")
            return (0, "0 MB")
        }
    }
    
    private func extractGBValue(from sizeString: String) -> Double? {
        let components = sizeString.replacingOccurrences(of: " GB", with: "")
        return Double(components)
    }
    
    private func showStorageWarningIfNeeded() {
        let lastWarning = UserDefaults.standard.double(forKey: "lastStorageWarning")
        let now = Date().timeIntervalSince1970
        
        // Mostra avviso solo una volta al giorno (86400 secondi)
        if now - lastWarning > 86400 {
            UserDefaults.standard.set(now, forKey: "lastStorageWarning")
            
            let usage = calculateStorageUsage()
            let alert = UIAlertController(
                title: "Spazio di archiviazione".loc,
                message: "La tua collezione occupa \(usage.totalSize). Considera di salvare le foto nel rullino e rimuoverle dall'app per liberare spazio.".loc,
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
            alert.addAction(UIAlertAction(title: "Libera spazio".loc, style: .destructive) { _ in
                self.showSpaceCleanupOptions()
            })
            present(alert, animated: true)
        }
    }
    
    private func showSpaceCleanupOptions() {
        let usage = calculateStorageUsage()
        let alert = UIAlertController(
            title: "Ottimizza spazio".loc,
            message: "Scegli come liberare spazio (\(usage.totalSize) utilizzati):".loc,
            preferredStyle: .actionSheet
        )
        
        // Opzione per salvare tutto nel rullino e pulire
        alert.addAction(UIAlertAction(title: "Salva tutto nel rullino e pulisci app".loc, style: .default) { _ in
            self.saveAllToGalleryAndClean()
        })
        
        // Opzione per ricomprimere le foto
        alert.addAction(UIAlertAction(title: "Ricomprimi foto per risparmiare spazio".loc, style: .default) { _ in
            self.recompressAllImages()
        })
        
        alert.addAction(UIAlertAction(title: "Annulla".loc, style: .cancel))
        
        present(alert, animated: true)
    }
    
    private func saveAllToGalleryAndClean() {
        // Implementazione per salvare tutto nel rullino (immagini e video)
        for item in selectedImages {
            if item.isVideo {
                // 📹 Salva video
                if let videoURL = item.videoURL {
                    UISaveVideoAtPathToSavedPhotosAlbum(videoURL.path, nil, nil, nil)
                }
            } else {
                // 📸 Salva immagine
                if let image = item.image {
                    UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                }
            }
        }
        
        // Pulisci tutto dopo il salvataggio
        selectedImages.removeAll()
        saveImages()
        collectionView.reloadData()
        updateEmptyStateVisibility()
        
        showToast(message: "Foto e video salvati nel rullino e app pulita!".loc)
    }
    
    private func recompressAllImages() {
        // Ricomprimi tutte le immagini con qualità più bassa
        DispatchQueue.global(qos: .background).async {
            var spaceFreed: Int64 = 0
            
            for (_, imageItem) in self.selectedImages.enumerated() {
                if let image = imageItem.image {
                    // Comprimi con qualità più bassa (0.6 invece della normale)
                    let compressedImage = ImageItem.vscoStyleCompression(image: image)
                    if let data = compressedImage.jpegData(compressionQuality: 0.6) {
                        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                        let fileURL = documentsDirectory.appendingPathComponent(imageItem.imagePath)
                        
                        // Calcola spazio liberato
                        let oldSize = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? Int64) ?? 0
                        
                        try? data.write(to: fileURL)
                        
                        let newSize = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? Int64) ?? 0
                        spaceFreed += (oldSize - newSize)
                    }
                }
            }
            
            DispatchQueue.main.async {
                let freedMB = Double(spaceFreed) / (1024 * 1024)
                self.showToast(message: String(format: "Liberati %.1f MB ricomprimendo".loc, freedMB))
                
                // Pulisci cache per ricaricare le immagini ricompresse
                self.thumbnailCache.removeAllObjects()
                self.collectionView.reloadData()
            }
        }
    }
    
    // MARK: - MOYA Style Delete Confirmation Popup
    
    private func showMOYADeleteConfirmation(title: String? = nil, message: String? = nil, completion: @escaping (Bool) -> Void) {
        // Calcola le dimensioni responsive del popup
        let screenWidth = view.bounds.width
        let _ = view.bounds.height
        
        // Dimensioni responsive basate sulla larghezza dello schermo
        let popupWidthRatio: CGFloat
        let cornerRadius: CGFloat
        let iconSize: CGFloat
        let titleFontSize: CGFloat
        let messageFontSize: CGFloat
        let buttonHeight: CGFloat
        let verticalPadding: CGFloat
        
        if screenWidth >= 430 { // iPhone Pro Max
            popupWidthRatio = 0.74 // 320pt su 430pt
            cornerRadius = 24
            iconSize = 28
            titleFontSize = 24
            messageFontSize = 16
            buttonHeight = 48
            verticalPadding = 32
        } else if screenWidth >= 414 { // iPhone Plus/Pro
            popupWidthRatio = 0.77 // 320pt su 414pt
            cornerRadius = 22
            iconSize = 26
            titleFontSize = 22
            messageFontSize = 15
            buttonHeight = 46
            verticalPadding = 28
        } else if screenWidth >= 390 { // iPhone 14/15
            popupWidthRatio = 0.82 // 320pt su 390pt
            cornerRadius = 20
            iconSize = 24
            titleFontSize = 20
            messageFontSize = 14
            buttonHeight = 44
            verticalPadding = 24
        } else { // iPhone SE e dispositivi più piccoli
            popupWidthRatio = 0.88 // Massimizza l'uso dello spazio
            cornerRadius = 18
            iconSize = 22
            titleFontSize = 18
            messageFontSize = 13
            buttonHeight = 42
            verticalPadding = 20
        }
        
        let popupWidth = screenWidth * popupWidthRatio
        
        // Crea l'overlay semi-trasparente
        let overlayView = UIView(frame: view.bounds)
        overlayView.backgroundColor = UIColor.black.withAlphaComponent(0.4)
        overlayView.alpha = 0
        view.addSubview(overlayView)
        
        // Container principale del popup
        let popupContainer = UIView()
        popupContainer.backgroundColor = MOYAColors.background
        popupContainer.layer.cornerRadius = cornerRadius
        popupContainer.layer.shadowColor = UIColor.black.cgColor
        popupContainer.layer.shadowOffset = CGSize(width: 0, height: 8)
        popupContainer.layer.shadowRadius = 16
        popupContainer.layer.shadowOpacity = 0.3
        popupContainer.translatesAutoresizingMaskIntoConstraints = false
        overlayView.addSubview(popupContainer)
        
        // Icona di eliminazione (responsive)
        let iconContainer = UIView()
        iconContainer.backgroundColor = UIColor.systemRed.withAlphaComponent(0.15)
        iconContainer.layer.cornerRadius = 30
        iconContainer.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(iconContainer)
        
        let deleteIcon = UIImageView(image: UIImage(systemName: "trash.fill"))
        deleteIcon.tintColor = UIColor.systemRed
        deleteIcon.contentMode = .scaleAspectFit
        deleteIcon.translatesAutoresizingMaskIntoConstraints = false
        iconContainer.addSubview(deleteIcon)
        
        // Titolo principale (responsive)
        let titleLabel = UILabel()
        titleLabel.text = title ?? "Elimina immagine".loc
        
        // Usa il font Playfair Display se disponibile
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: titleFontSize) {
            titleLabel.font = playfairFont
        } else if let playfairFont = UIFont(name: "Playfair Display-Bold", size: titleFontSize) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont.boldSystemFont(ofSize: titleFontSize)
        }
        
        titleLabel.textColor = MOYAColors.mainText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(titleLabel)
        
        // Messaggio descrittivo (responsive)
        let messageLabel = UILabel()
        messageLabel.text = message ?? "Questa azione non può essere annullata.\nL'immagine verrà rimossa definitivamente dalla tua collezione.".loc
        messageLabel.font = UIFont.systemFont(ofSize: messageFontSize, weight: .medium)
        messageLabel.textColor = MOYAColors.uiElements.withAlphaComponent(0.8)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(messageLabel)
        
        // Container per i pulsanti
        let buttonsContainer = UIView()
        buttonsContainer.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(buttonsContainer)
        
        // Pulsante Annulla (responsive)
        let cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla".loc, for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: messageFontSize, weight: .semibold)
        cancelButton.setTitleColor(MOYAColors.uiElements, for: .normal)
        cancelButton.backgroundColor = MOYAColors.texture
        cancelButton.layer.cornerRadius = 12
        cancelButton.layer.borderWidth = 1
        cancelButton.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.2).cgColor
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        buttonsContainer.addSubview(cancelButton)
        
        // Pulsante Elimina (responsive)
        let deleteButton = UIButton(type: .system)
        deleteButton.setTitle("Elimina".loc, for: .normal)
        deleteButton.titleLabel?.font = UIFont.systemFont(ofSize: messageFontSize, weight: .semibold)
        deleteButton.setTitleColor(.white, for: .normal)
        deleteButton.backgroundColor = UIColor.systemRed
        deleteButton.layer.cornerRadius = 12
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        buttonsContainer.addSubview(deleteButton)
        
        // Layout constraints (responsive)
        NSLayoutConstraint.activate([
            // Popup container - larghezza dinamica
            popupContainer.centerXAnchor.constraint(equalTo: overlayView.centerXAnchor),
            popupContainer.centerYAnchor.constraint(equalTo: overlayView.centerYAnchor),
            popupContainer.leadingAnchor.constraint(greaterThanOrEqualTo: overlayView.leadingAnchor, constant: 20),
            popupContainer.trailingAnchor.constraint(lessThanOrEqualTo: overlayView.trailingAnchor, constant: -20),
            popupContainer.widthAnchor.constraint(equalToConstant: popupWidth),
            
            // Icon container - dimensioni responsive
            iconContainer.topAnchor.constraint(equalTo: popupContainer.topAnchor, constant: verticalPadding),
            iconContainer.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            iconContainer.widthAnchor.constraint(equalToConstant: 60),
            iconContainer.heightAnchor.constraint(equalToConstant: 60),
            
            // Delete icon - dimensioni responsive
            deleteIcon.centerXAnchor.constraint(equalTo: iconContainer.centerXAnchor),
            deleteIcon.centerYAnchor.constraint(equalTo: iconContainer.centerYAnchor),
            deleteIcon.widthAnchor.constraint(equalToConstant: iconSize),
            deleteIcon.heightAnchor.constraint(equalToConstant: iconSize),
            
            // Title - spaziatura responsive
            titleLabel.topAnchor.constraint(equalTo: iconContainer.bottomAnchor, constant: verticalPadding * 0.6),
            titleLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Message - spaziatura responsive
            messageLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: verticalPadding * 0.4),
            messageLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            messageLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Buttons container - altezza responsive
            buttonsContainer.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: verticalPadding),
            buttonsContainer.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            buttonsContainer.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            buttonsContainer.bottomAnchor.constraint(equalTo: popupContainer.bottomAnchor, constant: -20),
            buttonsContainer.heightAnchor.constraint(equalToConstant: buttonHeight),
            
            // Cancel button
            cancelButton.leadingAnchor.constraint(equalTo: buttonsContainer.leadingAnchor),
            cancelButton.centerYAnchor.constraint(equalTo: buttonsContainer.centerYAnchor),
            cancelButton.heightAnchor.constraint(equalTo: buttonsContainer.heightAnchor),
            
            // Delete button
            deleteButton.trailingAnchor.constraint(equalTo: buttonsContainer.trailingAnchor),
            deleteButton.centerYAnchor.constraint(equalTo: buttonsContainer.centerYAnchor),
            deleteButton.heightAnchor.constraint(equalTo: buttonsContainer.heightAnchor),
            deleteButton.leadingAnchor.constraint(equalTo: cancelButton.trailingAnchor, constant: 12),
            deleteButton.widthAnchor.constraint(equalTo: cancelButton.widthAnchor)
        ])
        
        // Gestori dei tap
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissDeletePopup))
        overlayView.addGestureRecognizer(tapGesture)
        
        cancelButton.addTarget(self, action: #selector(dismissDeletePopup), for: .touchUpInside)
        
        deleteButton.addAction(UIAction { [weak self] _ in
            guard let self = self else { return }
            guard let overlayView = self.view.viewWithTag(999) else { return }
            
            // 🔧 FIX: Rimuovi immediatamente il tag e il completion per evitare chiamate multiple
            overlayView.tag = 0
            objc_setAssociatedObject(overlayView, "completion", nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            
            // Animazione di scomparsa
            UIView.animate(withDuration: 0.3, animations: {
                overlayView.alpha = 0
                if let popupContainer = overlayView.subviews.first {
                    popupContainer.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
                }
            }) { _ in
                overlayView.removeFromSuperview()
            }
            
            // Chiama il completion SOLO dopo aver rimosso il popup
            completion(true)
        }, for: .touchUpInside)
        
        // Salva i riferimenti per il dismiss
        overlayView.tag = 999 // Tag per identificare l'overlay
        
        // Animazione di apparizione
        popupContainer.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.2) {
            overlayView.alpha = 1
            popupContainer.transform = .identity
        }
        
        // Salva il completion handler
        objc_setAssociatedObject(overlayView, "completion", completion, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
    
    @objc private func dismissDeletePopup() {
        guard let overlayView = view.viewWithTag(999) else { return }
        
        // 🔧 FIX: Rimuovi immediatamente il tag per evitare chiamate multiple
        overlayView.tag = 0
        
        // Recupera il completion handler SOLO se è il primo dismiss (annullamento)
        if let completion = objc_getAssociatedObject(overlayView, "completion") as? (Bool) -> Void {
            // Rimuovi il completion per evitare chiamate multiple
            objc_setAssociatedObject(overlayView, "completion", nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            completion(false) // Chiamato solo se annullato
        }
        
        // Animazione di scomparsa
        UIView.animate(withDuration: 0.3, animations: {
            overlayView.alpha = 0
            if let popupContainer = overlayView.subviews.first {
                popupContainer.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
            }
        }) { _ in
            overlayView.removeFromSuperview()
        }
    }
}

// Cella personalizzata per mostrare le immagini nella collezione
class ImageCell: UICollectionViewCell {
    let imageView = UIImageView() // Cambiato da private a public
    private let selectionBorder = UIView()
    private let checkmarkIcon = UIImageView()
    private let videoIndicatorView = UIView()
    private let playIcon = UIImageView()
    private let durationLabel = UILabel()
    private let modifiedIndicator = UIView() // Indicatore per video/immagini modificati
    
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
        
        // Setup video indicator
        setupVideoIndicator()
        
        // Setup modified indicator
        setupModifiedIndicator()
    }
    
    private func setupModifiedIndicator() {
        modifiedIndicator.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.9)
        modifiedIndicator.layer.cornerRadius = 10
        modifiedIndicator.isHidden = true
        modifiedIndicator.translatesAutoresizingMaskIntoConstraints = false
        
        // Icona per indicare che è modificato
        let modifiedIcon = UIImageView(image: UIImage(systemName: "wand.and.stars"))
        modifiedIcon.tintColor = MOYAColors.uiElements
        modifiedIcon.contentMode = .scaleAspectFit
        modifiedIcon.translatesAutoresizingMaskIntoConstraints = false
        
        modifiedIndicator.addSubview(modifiedIcon)
        contentView.addSubview(modifiedIndicator)
        
        NSLayoutConstraint.activate([
            modifiedIndicator.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            modifiedIndicator.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 8),
            modifiedIndicator.widthAnchor.constraint(equalToConstant: 30),
            modifiedIndicator.heightAnchor.constraint(equalToConstant: 20),
            
            modifiedIcon.centerXAnchor.constraint(equalTo: modifiedIndicator.centerXAnchor),
            modifiedIcon.centerYAnchor.constraint(equalTo: modifiedIndicator.centerYAnchor),
            modifiedIcon.widthAnchor.constraint(equalToConstant: 16),
            modifiedIcon.heightAnchor.constraint(equalToConstant: 16)
        ])
    }
    
    // Configura la cella con l'immagine e informazioni se è modificato
    func configure(with image: UIImage?, isModified: Bool = false) {
        imageView.image = image
        modifiedIndicator.isHidden = !isModified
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
    
    // MARK: - Video Indicator
    
    private func setupVideoIndicator() {
        // Video indicator background
        videoIndicatorView.backgroundColor = MOYAColors.texture.withAlphaComponent(0.88)
        videoIndicatorView.layer.cornerRadius = 11
        videoIndicatorView.layer.borderWidth = 1
        videoIndicatorView.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.18).cgColor
        videoIndicatorView.layer.shadowColor = UIColor.black.cgColor
        videoIndicatorView.layer.shadowOpacity = 0.18
        videoIndicatorView.layer.shadowRadius = 6
        videoIndicatorView.layer.shadowOffset = CGSize(width: 0, height: 2)
        videoIndicatorView.layer.masksToBounds = false
        videoIndicatorView.isHidden = true
        videoIndicatorView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(videoIndicatorView)
        
        // Play icon
        playIcon.image = UIImage(
            systemName: "play.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .bold)
        )
        playIcon.tintColor = MOYAColors.uiElements
        playIcon.contentMode = .scaleAspectFit
        playIcon.translatesAutoresizingMaskIntoConstraints = false
        videoIndicatorView.addSubview(playIcon)
        
        // Duration label
        durationLabel.textColor = UIColor.white.withAlphaComponent(0.94)
        durationLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        durationLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        durationLabel.setContentHuggingPriority(.required, for: .horizontal)
        durationLabel.translatesAutoresizingMaskIntoConstraints = false
        videoIndicatorView.addSubview(durationLabel)
        
        NSLayoutConstraint.activate([
            // Video indicator positioning
            videoIndicatorView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -7),
            videoIndicatorView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 7),
            videoIndicatorView.heightAnchor.constraint(equalToConstant: 22),
            
            // Play icon
            playIcon.leadingAnchor.constraint(equalTo: videoIndicatorView.leadingAnchor, constant: 8),
            playIcon.centerYAnchor.constraint(equalTo: videoIndicatorView.centerYAnchor),
            playIcon.widthAnchor.constraint(equalToConstant: 9),
            playIcon.heightAnchor.constraint(equalToConstant: 9),
            
            // Duration label
            durationLabel.leadingAnchor.constraint(equalTo: playIcon.trailingAnchor, constant: 6),
            durationLabel.trailingAnchor.constraint(equalTo: videoIndicatorView.trailingAnchor, constant: -8),
            durationLabel.centerYAnchor.constraint(equalTo: videoIndicatorView.centerYAnchor)
        ])
    }
    
    func showVideoIndicator(duration: TimeInterval?) {
        videoIndicatorView.isHidden = false
        
        if let duration = duration {
            let minutes = Int(duration) / 60
            let seconds = Int(duration) % 60
            durationLabel.text = String(format: "%d:%02d", minutes, seconds)
        } else {
            durationLabel.text = "0:00"
        }
    }
    
    func hideVideoIndicator() {
        videoIndicatorView.isHidden = true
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
        modifiedIndicator.isHidden = true
        hideVideoIndicator()
        // Reset della trasformazione
        transform = .identity
    }
}

// Vista SwiftUI per la barra delle azioni
fileprivate struct ActionBarView: View {
    @ObservedObject private var themeManager = ThemeManager.shared
    let selectedCount: Int
    var onEdit: () -> Void
    var onShare: () -> Void
    var onDelete: () -> Void
    var onSave: () -> Void
    var onCancel: () -> Void

    private struct ActionItemButton: View {
        let title: String
        let systemName: String
        let color: Color
        let iconSize: CGFloat
        let fontSize: CGFloat
        let isEnabled: Bool
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                VStack(spacing: 4) {
                    Image(systemName: systemName)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: iconSize, height: iconSize)
                    Text(title)
                        .font(.system(size: fontSize, weight: .medium))
                        .lineLimit(1)
                        .allowsTightening(true)
                }
                .frame(maxWidth: .infinity)
            }
            .foregroundColor(isEnabled ? color : color.opacity(0.3))
            .contentShape(Rectangle())
            .disabled(!isEnabled)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            // Scala tutto proporzionalmente rispetto a un width "di progetto" (430pt ~ Pro Max)
            let designWidth: CGFloat = 430
            let s = max(0.82, min(1.0, width / designWidth)) // clamp 0.82...1.0

            let deviceW = UIScreen.main.bounds.width
            let barHeight: CGFloat = deviceW >= 414 ? 82 : 72 // allinea esattamente alla Tab Bar su iPhone 16
            let iconSizeBase: CGFloat = round(25 * s)           // 20–25pt
            let baseFontSize: CGFloat = round(12 * s)           // 10–12pt
            let hSpacing: CGFloat = round(20 * s)               // 16–20pt
            let sidePadding: CGFloat = deviceW >= 414 ? 24 : max(18, round(width * 0.06))   // 24 sui device grandi
            let innerPadding: CGFloat = max(12, min(22, round(width * 0.045))) // 4.5% interno

            // Calcola una dimensione font uniforme che entri nello slot di ciascun bottone
            let titles = ["Annulla".loc, "Modifica".loc, "Condividi".loc, "Salva".loc, "Elimina".loc]
            let uiFont = UIFont.systemFont(ofSize: baseFontSize, weight: .medium)
            let maxTitleWidth = titles.map { (s) -> CGFloat in
                (s as NSString).size(withAttributes: [.font: uiFont]).width
            }.max() ?? 0

            let totalHorizontalPadding = sidePadding * 2 + innerPadding * 2
            let contentWidth = width - totalHorizontalPadding
            let totalSpacing = hSpacing * 4
            let slotWidth = max(1, (contentWidth - totalSpacing) / 5)

            let scale = min(1.0, slotWidth / maxTitleWidth)
            let uniformFontSize = max(9, baseFontSize * scale) // non scendere sotto 9pt

            let adjustedIconSize: CGFloat = (s < 0.92 && scale < 0.95) ? max(20, iconSizeBase - 2) : iconSizeBase

            ZStack {
                HStack(spacing: hSpacing) {
                    ActionItemButton(
                        title: "Annulla".loc, 
                        systemName: "xmark.circle", 
                        color: Color(MOYAColors.uiElements), 
                        iconSize: adjustedIconSize, 
                        fontSize: uniformFontSize, 
                        isEnabled: true,
                        action: onCancel
                    )
                    ActionItemButton(
                        title: "Modifica".loc, 
                        systemName: "pencil", 
                        color: Color(MOYAColors.uiElements), 
                        iconSize: adjustedIconSize, 
                        fontSize: uniformFontSize, 
                        isEnabled: selectedCount == 1, // Abilita solo per una singola immagine
                        action: onEdit
                    )
                    ActionItemButton(
                        title: "Condividi".loc, 
                        systemName: "square.and.arrow.up", 
                        color: Color(MOYAColors.uiElements), 
                        iconSize: adjustedIconSize, 
                        fontSize: uniformFontSize, 
                        isEnabled: true,
                        action: onShare
                    )
                    ActionItemButton(
                        title: "Salva".loc, 
                        systemName: "tray.and.arrow.down", 
                        color: Color(MOYAColors.uiElements), 
                        iconSize: adjustedIconSize, 
                        fontSize: uniformFontSize, 
                        isEnabled: true,
                        action: onSave
                    )
                    ActionItemButton(
                        title: "Elimina".loc, 
                        systemName: "trash", 
                        color: .red, 
                        iconSize: adjustedIconSize, 
                        fontSize: uniformFontSize, 
                        isEnabled: true,
                        action: onDelete
                    )
                }
                .padding(.horizontal, innerPadding)
                .padding(.vertical, max(4, round(6 * s)))
            }
            .frame(height: barHeight)
            .background(Color(MOYAColors.buttons.withAlphaComponent(0.2)))
            .cornerRadius(barHeight / 2)
            .padding(.horizontal, sidePadding) // padding esterno
        }
    }
}

// NUOVO: Estensione per ottenere la data di creazione del file
extension URL {
    var creationDate: Date? {
        return (try? resourceValues(forKeys: [.creationDateKey]))?.creationDate
    }
}
