import UIKit
import AVFoundation
import CoreImage
import SwiftUI
import Darwin.Mach
import Photos


// MARK: - PortraitNavController
/// Navigation controller che propaga l’orientamento “portrait‑only” del suo topViewController (CameraViewController).
/// Usalo così quando presenti la camera:
/// ```
/// let cameraVC = CameraViewController()
/// let nav = PortraitNavController(rootViewController: cameraVC)
/// nav.modalPresentationStyle = .fullScreen
/// present(nav, animated: true)
/// ```
class PortraitNavController: UINavigationController {
    override var shouldAutorotate: Bool {
        return false
    }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .portrait
    }

    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation {
        return .portrait
    }
}

// Nuovo protocollo per comunicare le foto scattate alla HomeViewController
protocol CameraViewControllerDelegate: AnyObject {
    func didCaptureImage(_ image: UIImage)
}

// Add this extension at the top of the file, before the class definition
extension CGFloat {
    var clean: String {
        let intVal = Int(self)
        if self == CGFloat(intVal) { return "\(intVal)" }
        return String(format: "%.1f", self)
    }
}

// Utility per crop 3:2
extension UIImage {
    func croppedToAspect(_ aspect: CGFloat) -> UIImage? {
        let imgAspect = size.width / size.height
        var rect: CGRect
        if imgAspect > aspect {
            // troppo largo → taglia i lati
            let newW = size.height * aspect
            let x = (size.width - newW) / 2
            rect = CGRect(x: x, y: 0, width: newW, height: size.height)
        } else {
            // troppo alto → taglia sopra/sotto
            let newH = size.width / aspect
            let y = (size.height - newH) / 2
            rect = CGRect(x: 0, y: y, width: size.width, height: newH)
        }
        guard let cg = cgImage?.cropping(to: rect) else { return nil }
        return UIImage(cgImage: cg, scale: scale, orientation: imageOrientation)
    }
}

class CameraViewController: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate, UIScrollViewDelegate, AVCaptureFileOutputRecordingDelegate {
    /// Aggiorna l'UI della pillola zoom (centralizzato)
    func updateZoomButtonsLayout(force: Bool = false) {
        // Assicurati che il metodo sia eseguito sul main thread
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.updateZoomButtonsLayout(force: force)
            }
            return
        }
        
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let screenHeight = UIScreen.main.bounds.height
            let zoomButtonsHeight: CGFloat = max(40, min(screenHeight * 0.08, 60))
            let zoomButtonsY = self.calculateZoomButtonsY(zoomButtonsHeight: zoomButtonsHeight)
            for btn in self.zoomButtons { btn.removeFromSuperview() }
            self.zoomButtons.removeAll()
            self.zoomContainerView?.removeFromSuperview()
            self.zoomContainerView = nil
            if self.availableZoomFactors.count > 1 {
                // CORRETTO: Usa il calcolo dinamico della larghezza, ma gestisci caso speciale frontale
                var zoomButtonsWidth: CGFloat
                
                if self.isFrontCamera, let leftButton = self.showFiltersButton, let rightButton = self.switchCameraButton {
                    // Per camera frontale: calcola spazio disponibile tra i bottoni laterali
                    let leftFrame = leftButton.superview?.convert(leftButton.frame, to: self.view) ?? leftButton.frame
                    let rightFrame = rightButton.superview?.convert(rightButton.frame, to: self.view) ?? rightButton.frame
                    let leftEdge = leftFrame.maxX + 10  // Aggiungi margine
                    let rightEdge = rightFrame.minX - 10 // Aggiungi margine
                    let availableSpace = rightEdge - leftEdge
                    
                    // Usa il minimo tra spazio disponibile e larghezza ottimale calcolata
                    let optimalWidth = self.calculateOptimalPillWidth(for: zoomButtonsHeight)
                    zoomButtonsWidth = min(availableSpace, optimalWidth)
                    
                    let centerX = (leftEdge + rightEdge) / 2
                    self.zoomPillCenterX = centerX
                } else {
                    // Per camera posteriore: usa larghezza ottimale calcolata
                    zoomButtonsWidth = self.calculateOptimalPillWidth(for: zoomButtonsHeight)
                }
                
                self.createMainZoomButton(y: zoomButtonsY, height: zoomButtonsHeight, width: zoomButtonsWidth)
                if self.isFrontCamera, let centerX = self.zoomPillCenterX, let zoomContainerView = self.zoomContainerView {
                    zoomContainerView.center.x = centerX
                    self.zoomPillCenterX = nil
                }
            }
        }
    }
    // Per centrare la pillola della frontale tra i due side button
    private var zoomPillCenterX: CGFloat? = nil
    // Funzione per calcolare la posizione Y della pillola zoom in modo coerente
    private func calculateZoomButtonsY(zoomButtonsHeight: CGFloat) -> CGFloat {
        // FISSO: Mantieni sempre la stessa posizione sopra il bottone di scatto
        // indipendentemente dalla modalità foto/video
        guard let captureButton = self.captureButton else {
            // Fallback se il bottone di scatto non esiste ancora - usa dimensioni schermo sicure
            let screenHeight = UIScreen.main.bounds.height
            let buttonDiameter: CGFloat = isMaxDevice ? 100 : 80
            let buttonY = screenHeight - buttonDiameter - 40
            let spacing: CGFloat = isMaxDevice ? 25 : 20
            return buttonY - zoomButtonsHeight - spacing
        }
        
        let captureButtonTop = captureButton.frame.minY
        let spacing: CGFloat = isMaxDevice ? 25 : 20
        
        return captureButtonTop - zoomButtonsHeight - spacing
    }

    // NUOVO: Funzione per calcolare la larghezza ottimale della pillola in base al numero di telecamere
    private func calculateOptimalPillWidth(for height: CGFloat) -> CGFloat {
        let availableZooms = computedAvailableZoomLevels()
        let displayZooms = displayZoomLevels(from: availableZooms)
        let buttonsCount = displayZooms.count
        
        // Calcola dimensioni dei bottoni (stessa logica di createMainZoomButton)
        let isMax = self.isMaxDevice
        let containerPadding: CGFloat = isMax ? 10 : 6
        let selectedButtonSize: CGFloat = height
        let spacing: CGFloat = isMax ? 15 : 10
        
        // Calcola larghezza necessaria: bottoni + spaziature + padding
        let totalButtonsWidth = CGFloat(buttonsCount) * selectedButtonSize
        let totalSpacingWidth = CGFloat(buttonsCount - 1) * spacing
        let minRequiredWidth = totalButtonsWidth + totalSpacingWidth + (containerPadding * 2)
        
        // CORRETTO: Usa la larghezza esatta senza margini extra per un fit perfetto
        let finalWidth = minRequiredWidth
        
        return finalWidth
    }

    private func primaryWideCamera() -> AVCaptureDevice? {
        availableCameras.first(where: { $0.deviceType == .builtInWideAngleCamera }) ?? backCamera
    }

    private func telephotoCamera() -> AVCaptureDevice? {
        availableCameras.first(where: { $0.deviceType == .builtInTelephotoCamera })
    }

    private func computedTelephotoNativeEquivalent() -> CGFloat? {
        guard !isFrontCamera, telephotoCamera() != nil else { return nil }

        let telephotoMaxZoom = availableCameras
            .filter { $0.deviceType == .builtInTelephotoCamera }
            .map(\.activeFormat.videoMaxZoomFactor)
            .max() ?? 0

        if telephotoMaxZoom >= 4.5 {
            return 5.0
        }

        if telephotoMaxZoom >= 2.8 {
            return 3.0
        }

        if telephotoMaxZoom >= 1.8 {
            return 2.0
        }

        return nil
    }

    private func computedTeleToggleZooms() -> [CGFloat] {
        guard let teleNativeZoom = computedTelephotoNativeEquivalent() else { return [] }

        var zooms: [CGFloat] = []

        switch teleNativeZoom {
        case 5.0:
            zooms = [2.0, 4.0, 5.0, 8.0]
        case 3.0:
            zooms = [2.0, 3.0, 5.0]
        default:
            zooms = [2.0, 4.0]
        }

        let maxSupportedZoom = max(
            primaryWideCamera()?.activeFormat.videoMaxZoomFactor ?? 1.0,
            telephotoCamera()?.activeFormat.videoMaxZoomFactor ?? 1.0
        )

        zooms = zooms.filter { $0 <= max(maxSupportedZoom, teleNativeZoom) }

        if !zooms.contains(teleNativeZoom) {
            zooms.append(teleNativeZoom)
        }

        return Array(Set(zooms)).sorted()
    }

    private func computedAvailableZoomLevels() -> [CGFloat] {
        if availableCameras.isEmpty, !availableZoomFactors.isEmpty {
            return Array(Set(availableZoomFactors)).sorted()
        }

        var zooms: [CGFloat] = []

        if isFrontCamera {
            zooms = [1.0]
            if let device = backCamera, device.activeFormat.videoMaxZoomFactor >= 1.5 {
                zooms.append(1.5)
            }
            return Array(Set(zooms)).sorted()
        }

        let cameraTypes = availableCameras.map(\.deviceType)

        if cameraTypes.contains(.builtInUltraWideCamera) {
            zooms.append(0.5)
        }

        if cameraTypes.contains(.builtInWideAngleCamera) || isVirtualBackCamera || !availableCameras.isEmpty {
            zooms.append(1.0)
        }

        if let wideCamera = primaryWideCamera(), wideCamera.activeFormat.videoMaxZoomFactor >= 1.5 {
            zooms.append(1.5)
        }

        zooms.append(contentsOf: computedTeleToggleZooms())

        return Array(Set(zooms)).sorted()
    }

    private func teleToggleAnchorZoom(in availableZooms: [CGFloat]? = nil) -> CGFloat? {
        let zooms = availableZooms ?? availableZoomFactors
        let teleToggleZooms = computedTeleToggleZooms().filter { zooms.contains($0) }
        return teleToggleZooms.first
    }

    private func displayZoomLevels(from availableZooms: [CGFloat]) -> [CGFloat] {
        guard !isFrontCamera else { return availableZooms }

        let teleAnchor = teleToggleAnchorZoom(in: availableZooms)

        return availableZooms.filter { zoom in
            if zoom == 1.5 {
                return false
            }

            if computedTeleToggleZooms().contains(zoom), let teleAnchor {
                return zoom == teleAnchor
            }

            return true
        }
    }

    private func isTeleToggleZoom(_ zoom: CGFloat, in availableZooms: [CGFloat]? = nil) -> Bool {
        guard let teleAnchor = teleToggleAnchorZoom(in: availableZooms) else { return false }
        return abs(zoom - teleAnchor) < 0.001
    }

    private func currentTeleToggleLabel() -> String {
        guard availableZoomFactors.indices.contains(currentZoomIndex) else { return "2×" }
        return "\(availableZoomFactors[currentZoomIndex].clean)×"
    }

    private func configureModeButton(_ button: UIButton, title: String, systemImageName: String) {
        let iconConfig = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        let icon = UIImage(systemName: systemImageName, withConfiguration: iconConfig)

        button.setImage(icon, for: .normal)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.tintColor = .white
        button.backgroundColor = .clear
        button.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        button.titleLabel?.lineBreakMode = .byClipping
        button.titleLabel?.adjustsFontSizeToFitWidth = false
        button.semanticContentAttribute = .forceLeftToRight
        button.contentHorizontalAlignment = .center
        button.contentVerticalAlignment = .center
        button.imageView?.contentMode = .scaleAspectFit
        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: -3, bottom: 0, right: 3)
        button.titleEdgeInsets = UIEdgeInsets(top: 0, left: 3, bottom: 0, right: -3)
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
        button.adjustsImageWhenHighlighted = false
    }

    private func isUsingTelephotoLens() -> Bool {
        backCamera?.deviceType == .builtInTelephotoCamera
    }
    // Helper per rilevare se il dispositivo è un iPhone Max (es: 14 Pro Max, 15 Pro Max, ecc.)
    private var isMaxDevice: Bool {
        // iPhone Max hanno larghezza schermo ≥ 428pt in portrait (include 12/13/14/15 Pro Max)
        return UIScreen.main.bounds.width >= 428
    }
    // MARK: - Debug Mode
    private let isDebugLayoutMode = false // 🔧 DEBUG: Disabilitato - Non mostra più il contorno della pillola
    
    // MARK: - Orientation Lock
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        return .portrait
    }
    
    override var shouldAutorotate: Bool {
        return false
    }
    
    // Aggiungi il delegato
    weak var delegate: CameraViewControllerDelegate?
    
    var captureSession: AVCaptureSession!
    var videoOutput: AVCaptureVideoDataOutput!
    var photoOutput: AVCapturePhotoOutput!
    
    var previewLayer: AVCaptureVideoPreviewLayer!
    private let cameraConfigurationQueue = DispatchQueue(label: "simplecamera.camera.configuration", qos: .userInitiated)
    
    var cameraView: UIImageView?
    
    // CIContext ottimizzato per la massima qualità delle foto
    /// Applica i filtri della fotocamera senza render intermedi (preview, foto e video).
    private let framePipeline = FramePipeline()

    /// Ultimo valore di `previewLayer.isHidden` inviato al main (letto/scritto sulla coda video).
    private var lastPreviewLayerHidden: Bool?

    lazy var ciContext: CIContext = {
        let options: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!,
            .cacheIntermediates: false, // Disabilita cache per evitare artefatti di qualità
            .useSoftwareRenderer: false // Usa hardware rendering per performance migliori
        ]
        return CIContext(options: options)
    }()
    
    var isApplyingLUT = false  // 🔥 Stato: filtro attivo o no?
    
    // MARK: - Video Preview Properties
    private var videoPreviewOverlay: UIView?
    private var videoPlayerLayer: AVPlayerLayer?
    private var videoPlayer: AVPlayer?
    private var videoURL: URL?
    private var isShowingVideoPreview: Bool = false
    

    var backCamera: AVCaptureDevice? // Salva riferimento per focus/exposure

    // Helper per sapere se la camera posteriore è una virtual-camera (triple/dual)
    private var isVirtualBackCamera: Bool {
        if let dev = backCamera {
            return dev.deviceType == .builtInTripleCamera ||
                   dev.deviceType == .builtInDualWideCamera ||
                   dev.deviceType == .builtInDualCamera
        }
        return false
    }

    // Overlay per il quadrato di focus
    var focusView: UIView?

    // Variabili per slider esposizione verticale
    var exposureSlider: UISlider?
    var exposureValueLabel: UILabel?
    var exposureIcon: UIImageView?
    var exposureBar: UIView?
    var lastExposureTargetBias: Float = 0.0

    // Variabili per pan esposizione
    var exposurePanGesture: UIPanGestureRecognizer?
    var exposurePanStartValue: Float = 0.0
    
    // NUOVO: Variabile per tracciare se il focus è attivo e permette esposizione
    private var isFocusActive: Bool = false
    private var focusActiveTimer: Timer?

    var savePhotoButton: UIButton? // Button to save the processed photo
    var processedImage: UIImage? // Store the processed image for saving

    var currentZoomFactor: CGFloat = 1.0
    private var lastZoomUpdateTime: TimeInterval = 0

    // Barra filtri stile VSCO
    var filterCollectionView: UICollectionView?
    
    // NUOVO: Variabile per prevenire processing multipli simultanei
    private var isProcessingFrame = false
    private var isLandscapeDevice = false
    
    // NUOVO: Variabile per prevenire scatti multipli simultanei
    private var isCapturingPhoto = false
    
    // NUOVO: Timestamp dell'ultimo scatto per implementare debounce aggressivo
    private var lastCaptureTime: Date = Date.distantPast
    
    // NUOVO: Intervallo minimo tra scatti (in secondi) - configurabile
    private var minimumCaptureInterval: TimeInterval = 1.0 {
        didSet {
            // Limita l'intervallo tra 0.5 e 3.0 secondi per ragioni di usabilità
            minimumCaptureInterval = max(0.5, min(minimumCaptureInterval, 3.0))
            print("📷 Intervallo minimo scatti aggiornato a \(minimumCaptureInterval)s")
        }
    }

    // MARK: - Video Recording Properties
    var movieOutput: AVCaptureMovieFileOutput?
    private var isRecordingVideo = false
    private var videoRecordingStartTime: Date?
    private var recordingTimer: Timer?
    
    // NUOVO: Properties per registrazione video con filtri
    private var assetWriter: AVAssetWriter?
    private var assetWriterVideoInput: AVAssetWriterInput?
    private var assetWriterInputPixelBufferAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var videoWritingQueue = DispatchQueue(label: "videoWritingQueue", qos: .userInitiated)
    private var currentVideoURL: URL?
    
    // MARK: - Camera Mode Properties
    enum CameraMode {
        case photo
        case video
    }
    
    private var currentCameraMode: CameraMode = .photo {
        didSet {
            if oldValue != currentCameraMode { updateAudioInputForCurrentMode() }
        }
    }

    /// Input del microfono: presente nella sessione solo in modalità Video.
    private var audioInput: AVCaptureDeviceInput?

    /// Elaborazione della foto ancora in corso (es. grana): finché non è nil "Salva" è disabilitato.
    private var pendingPhotoProcessingID: UUID?

    /// La sessione è stata fermata perché la schermata non è più visibile.
    private var sessionStoppedForDisappearance = false

    /// Vista mostrata sopra la preview quando la fotocamera è interrotta.
    private var cameraInterruptionView: UIView?

    /// Bounds della preview per cui è stata disegnata la griglia.
    private var gridOverlayBounds: CGRect = .null
    var modeToggleButton: UIButton?
    private var modeTogglePill: UIView?
    private var photoModeButton: UIButton?
    private var videoModeButton: UIButton?
    private var recordingTimeLabel: UILabel?
    private var recordingTimePill: UIView?

    private let previewMaxZoom: CGFloat = 4.0
    private var previewCurrentZoom: CGFloat = 1.0
    private var previewInitialCenter: CGPoint = .zero
    
    var availableCameras: [AVCaptureDevice] = []
    var currentCameraIndex: Int = 0
    var availableZoomFactors: [CGFloat] = [1.0]
    var currentZoomIndex: Int = 0
    /// Ultimo fattore di zoom visualizzato (usato per animare la transizione)
    var lastZoomFactor: CGFloat = 1.0
    var zoomButtons: [UIButton] = [] // Array di bottoni zoom (0.5x, 1x, 2x, 5x)
    /// Contenitore a pillola che fa da sfondo ai bottoni di zoom
    var zoomContainerView: UIView?
    var zoomSwitchButton: UIButton? // Questo verrà rimosso, mantenuto per compatibilità
    var mainZoomButton: UIButton? // Nuovo bottone principale per il cambio telecamere
    private var isAnimatingCameraControls = false

    var isFrontCamera = false // Flag per tenere traccia della fotocamera attuale

    // Proprietà per decidere se avviare direttamente con i filtri film
    var startWithFilmFilter = false
    
    // Aggiungi un bottone per tornare alla home
    var backButton: UIButton?
    /// Pulsante per alternare tra camera frontale / posteriore
    var switchCameraButton: UIButton?
    /// Pulsante di scatto
    var captureButton: UIButton?

    // NUOVO: Proprietà per il menu camera
    var menuButton: UIButton?
    var currentFlashMode: AVCaptureDevice.FlashMode = .off
    var isGridEnabled: Bool = false
    var currentResolutionIndex: Int = 0
    
    // NUOVO: Memorizza il crop precedente per ripristinarlo quando si esce dalla modalità video
    private var previousResolutionIndex: Int = 0
    
    // NUOVO: Gestione megapixel dinamica
    var currentMegapixelIndex: Int = 0 // Default al primo disponibile
    var availableMegapixels: [String] = ["12MP"] // Verrà popolato dinamicamente
    private let baseMegapixelOptions = ["12MP", "48MP"]
    
    // NUOVO: Gestione risoluzione video (rimosso 4K, aggiunto 60fps)
    var currentVideoResolutionIndex: Int = 1 // Default 1080p
    let availableVideoResolutions = [
        "720p",   // 1280x720 @ 60fps
        "1080p"   // 1920x1080 @ 60fps
    ]
    
    // Menu overlay e controlli
    var menuOverlay: UIView?
    private var cameraStatusFeedbackView: UIView?
    var gridOverlayView: UIView?
    var isMenuOpen: Bool = false
    
    // Available resolution options
    let availableResolutions = [
        "3:4", 
        "9:16"
    ]

    // NUOVO: Overlay per mostrare la foto scattata
    var photoPreviewOverlay: UIView?
    var isShowingPhotoPreviewOverlay: Bool = false
    var photoPreviewImageView: UIImageView?
    var savePhotoActionButton: UIButton?
    var discardPhotoButton: UIButton?
    var capturedPhotoImage: UIImage?

    // Overlay ri‑utilizzabile per il blur durante le transizioni
    private var blurOverlayView: UIVisualEffectView = {
        // Modificato: usa un UIBlurEffect con stile .dark invece di nil
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
        blur.alpha = 0.0
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        return blur
    }()

    // Nuova proprietà per il FiltersBarView SwiftUI hosting controller
    private var filtersBarHostingController: UIHostingController<AnyView>?
    
    // Nuova proprietà per tenere traccia dell'indice del filtro selezionato
    private var selectedFilterIndex = 0
    
    // SOSTITUITO: FiltersBar specifico per CameraViewController
    private var cameraFiltersBarHostingController: UIHostingController<AnyView>?
    private var cameraSelectedFilterName: String? = nil
    private var cameraFilterIntensity: CGFloat = 1.0
    
    // NUOVO: Flag per evitare animazioni durante la configurazione iniziale
    private var isCameraFullyConfigured: Bool = false
    
    // NUOVO: Filtri specifici per camera (senza "Normale" e "LomoChrome 92")
    private let cameraFilters = [
        "Kodak Ektar",
        "KodakGold200", 
        "KodakPortra400",
        "KodakPortra800",
        "CineStill800T",
        "Ilford HP5",
        "Fuji Velvia"
    ]
    
    // MARK: - NEW Film Grain VSCO System Properties
    
    /// Nuove proprietà per il sistema Film Grain VSCO con controlli Intensità e Dimensione
    private var filmGrainIntensity: CGFloat = 0.0  // Grana disattivata di default
    private var filmGrainSize: CGFloat = 1.0
    private var isFilmGrainControlsVisible = false
    private var filmGrainControlsHostingController: UIHostingController<FilmGrainControlsViewWrapper>?
    
    // Bottone per attivare/disattivare la grana
    private var grainButton: UIButton!
    
    // Pillola unificata per grana e blur (se necessaria)
    private var effectsPillContainer: UIView?
    
    // Dizionario locale per i nomi dei PNG dei filtri
    private let cameraFilterThumbnailNames: [String: String] = [
        "Kodak Ektar": "kodakektar",
        "KodakGold200": "kodakgold200",
        "KodakPortra400": "kodakportra400",
        "KodakPortra800": "kodakportra800",
        "CineStill800T": "cinestill800t",
        "Ilford HP5": "ilfordhp5",
        "Fuji Velvia": "fujivelvia"
    ]
    
    // NUOVO: Override per forzare sempre la modalità scura
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        // Forza sempre la modalità scura
        if #available(iOS 13.0, *) {
            overrideUserInterfaceStyle = .dark
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        
        // NUOVO: Inizializza il flag di configurazione camera
        isCameraFullyConfigured = false
        
        // NUOVO: Forza modalità scura per tutti i bottoni - ignora le impostazioni di sistema
        if #available(iOS 13.0, *) {
            overrideUserInterfaceStyle = .dark
        }
        // --- AGGIUNGI: focusView per indicatore di focus ---
        let focusSize: CGFloat = 70
        let focus = UIView(frame: CGRect(x: 0, y: 0, width: focusSize, height: focusSize))
        focus.layer.borderColor = UIColor.systemYellow.cgColor
        focus.layer.borderWidth = 2
        focus.layer.cornerRadius = 8
        focus.backgroundColor = .clear
        focus.alpha = 0
        focus.isHidden = true
        self.focusView = focus
        view.addSubview(focus)

        // Configura la barra dell'esposizione stile MOYA - dimensioni originali
        let barHeight: CGFloat = 150  // Torna alle dimensioni originali
        let barWidth: CGFloat = 50
        
        let exposureBar = UIView(frame: CGRect(x: 0, y: 0, width: barWidth, height: barHeight))
        exposureBar.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.9)
        exposureBar.layer.cornerRadius = 25
        exposureBar.layer.borderColor = UIColor.systemYellow.withAlphaComponent(0.4).cgColor
        exposureBar.layer.borderWidth = 1.5
        exposureBar.isHidden = true
        // Aggiungi ombra per profondità
        exposureBar.layer.shadowColor = UIColor.black.cgColor
        exposureBar.layer.shadowOffset = CGSize(width: 0, height: 3)
        exposureBar.layer.shadowRadius = 8
        exposureBar.layer.shadowOpacity = 0.3
        view.addSubview(exposureBar)
        self.exposureBar = exposureBar

        // Aggiungi linea gialla verticale per il percorso dello slider - dimensioni originali
        let trackLine = UIView(frame: CGRect(x: (barWidth - 2) / 2, y: 35, width: 2, height: 80))  // Torna alle dimensioni originali
        trackLine.backgroundColor = UIColor.systemYellow.withAlphaComponent(0.6)
        trackLine.layer.cornerRadius = 1
        exposureBar.addSubview(trackLine)

        let exposureSlider = UISlider(frame: CGRect(x: (barWidth - 100) / 2, y: 65, width: 100, height: 20))  // Y aumentato per far partire il pallino dal limite inferiore
        exposureSlider.transform = CGAffineTransform(rotationAngle: .pi / 2)
        exposureSlider.minimumValue = 0.0  // Range normale per controllo preciso
        exposureSlider.maximumValue = 10.0  // Torna al range normale
        exposureSlider.value = 5.0  // 5.0 = centro (0 di esposizione reale)
        exposureSlider.minimumTrackTintColor = .clear
        exposureSlider.maximumTrackTintColor = .clear
        exposureSlider.thumbTintColor = .systemYellow
        exposureSlider.addTarget(self, action: #selector(exposureSliderChanged(_:)), for: .valueChanged)
        exposureBar.addSubview(exposureSlider)
        self.exposureSlider = exposureSlider

        let exposureValueLabel = UILabel(frame: CGRect(x: 0, y: barHeight - 25, width: barWidth, height: 18))
        exposureValueLabel.textAlignment = .center
        exposureValueLabel.textColor = .systemYellow
        exposureValueLabel.font = UIFont.systemFont(ofSize: 12, weight: .bold)
        exposureValueLabel.text = ""  // Nascosto
        exposureValueLabel.isHidden = true  // Completamente nascosto
        exposureBar.addSubview(exposureValueLabel)
        self.exposureValueLabel = exposureValueLabel

        let exposureIcon = UIImageView(frame: CGRect(x: 0, y: 8, width: barWidth, height: 18))
        exposureIcon.image = UIImage(systemName: "sun.max.fill")
        exposureIcon.tintColor = .systemYellow
        exposureIcon.contentMode = .scaleAspectFit
        exposureBar.addSubview(exposureIcon)
        self.exposureIcon = exposureIcon

        // Aggiungi icona luna nella parte inferiore della barra
        let moonIcon = UIImageView(frame: CGRect(x: 0, y: barHeight - 26, width: barWidth, height: 18))
        moonIcon.image = UIImage(systemName: "moon.fill")
        moonIcon.tintColor = .systemYellow
        moonIcon.contentMode = .scaleAspectFit
        exposureBar.addSubview(moonIcon)

        // Begin listening for device orientation changes so we can rotate only the buttons
        // L'observer dell'orientamento si registra in viewWillAppear (e si rimuove in
        // viewWillDisappear), così funziona anche dopo ogni ritorno sulla schermata.
        registerCaptureSessionObservers()
        
        // Cambiamo lo sfondo per un colore più scuro
        view.backgroundColor = UIColor.black
        // Aggiungi il blur overlay come subview permanente (nascosto)
        blurOverlayView.frame = view.bounds
        view.addSubview(blurOverlayView)
        setupCamera()
        
        // --- AGGIUNGI: Bottone per tornare alla home con stile MOYA ---
        let backButton = UIButton(type: .system)
        backButton.translatesAutoresizingMaskIntoConstraints = false
        backButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25) // RIPRISTINATO: colore MOYA
        backButton.layer.cornerRadius = 25
        backButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        backButton.layer.borderWidth = 1
        let backIcon = UIImage(systemName: "xmark") ?? UIImage(systemName: "multiply") ?? UIImage()
        backButton.setImage(backIcon, for: .normal)
        backButton.tintColor = .white
        backButton.addTarget(self, action: #selector(dismissCamera), for: .touchUpInside)
        // Aggiungi ombra per migliorare la visibilità
        backButton.layer.shadowColor = UIColor.black.cgColor
        backButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        backButton.layer.shadowRadius = 4
        backButton.layer.shadowOpacity = 0.25
        view.addSubview(backButton)
        self.backButton = backButton
        
        // Applica effetto blur al bottone back
        applyBlurEffect(to: backButton)

        // --- AGGIUNGI: Bottone menu con stile MOYA ---
        let menuButton = UIButton(type: .system)
        menuButton.translatesAutoresizingMaskIntoConstraints = false
        menuButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25) // RIPRISTINATO: colore MOYA
        menuButton.layer.cornerRadius = 25
        menuButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        menuButton.layer.borderWidth = 1
        let menuIcon = UIImage(systemName: "ellipsis.circle") ?? UIImage(systemName: "ellipsis") ?? UIImage()
        menuButton.setImage(menuIcon, for: .normal)
        menuButton.tintColor = .white
        menuButton.addTarget(self, action: #selector(toggleCameraMenu), for: .touchUpInside)
        // Aggiungi ombra per migliorare la visibilità
        menuButton.layer.shadowColor = UIColor.black.cgColor
        menuButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        menuButton.layer.shadowRadius = 4
        menuButton.layer.shadowOpacity = 0.25
        view.addSubview(menuButton)
        self.menuButton = menuButton
        
        // Applica effetto blur al bottone menu
        applyBlurEffect(to: menuButton)

        // Constraints per allineamento perfetto dei bottoni superiori
        NSLayoutConstraint.activate([
            // Bottone back - sinistra
            backButton.widthAnchor.constraint(equalToConstant: 50),
            backButton.heightAnchor.constraint(equalToConstant: 50),
            backButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            backButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            
            // Bottone menu - destra, STESSO topAnchor del bottone back
            menuButton.widthAnchor.constraint(equalToConstant: 50),
            menuButton.heightAnchor.constraint(equalToConstant: 50),
            menuButton.topAnchor.constraint(equalTo: backButton.topAnchor), // ALLINEATO al bottone back
            menuButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20)
        ])

        // --- AGGIUNGI: Toggle modalità FOTO/VIDEO centrato in alto con stile pillola ---
        let modeTogglePill = UIView()
        modeTogglePill.translatesAutoresizingMaskIntoConstraints = false
        modeTogglePill.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.18)
        modeTogglePill.layer.cornerRadius = 25
        modeTogglePill.layer.borderColor = UIColor.white.withAlphaComponent(0.14).cgColor
        modeTogglePill.layer.borderWidth = 1
        modeTogglePill.layer.shadowColor = UIColor.black.cgColor
        modeTogglePill.layer.shadowOffset = CGSize(width: 0, height: 8)
        modeTogglePill.layer.shadowRadius = 18
        modeTogglePill.layer.shadowOpacity = 0.26
        modeTogglePill.clipsToBounds = false // Cambiato per permettere l'ombra
        view.addSubview(modeTogglePill)
        self.modeTogglePill = modeTogglePill
        
        // Applica effetto blur alla pillola mode toggle
        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
        blur.tag = 8888
        blur.clipsToBounds = true
        blur.layer.cornerRadius = 25
        blur.isUserInteractionEnabled = false
        blur.translatesAutoresizingMaskIntoConstraints = false
        modeTogglePill.insertSubview(blur, at: 0)
        
        NSLayoutConstraint.activate([
            blur.leadingAnchor.constraint(equalTo: modeTogglePill.leadingAnchor),
            blur.trailingAnchor.constraint(equalTo: modeTogglePill.trailingAnchor),
            blur.topAnchor.constraint(equalTo: modeTogglePill.topAnchor),
            blur.bottomAnchor.constraint(equalTo: modeTogglePill.bottomAnchor)
        ])
        
        // Riduci l'opacità del background per far emergere il blur
        modeTogglePill.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.12)

        // Bottone FOTO
        let photoModeButton = UIButton(type: .system)
        configureModeButton(photoModeButton, title: "Foto", systemImageName: "camera.fill")
        photoModeButton.addTarget(self, action: #selector(selectPhotoMode), for: .touchUpInside)
        photoModeButton.translatesAutoresizingMaskIntoConstraints = false
        modeTogglePill.addSubview(photoModeButton)
        self.photoModeButton = photoModeButton
        

        
        // Bottone VIDEO
        let videoModeButton = UIButton(type: .system)
        configureModeButton(videoModeButton, title: "Video", systemImageName: "video.fill")
        videoModeButton.addTarget(self, action: #selector(selectVideoMode), for: .touchUpInside)
        videoModeButton.translatesAutoresizingMaskIntoConstraints = false
        modeTogglePill.addSubview(videoModeButton)
        self.videoModeButton = videoModeButton

        let modeDivider = UIView()
        modeDivider.translatesAutoresizingMaskIntoConstraints = false
        modeDivider.backgroundColor = UIColor.white.withAlphaComponent(0.10)
        modeDivider.isUserInteractionEnabled = false
        modeDivider.tag = 1002
        modeTogglePill.addSubview(modeDivider)
        
        // Constraints per la pillola
        NSLayoutConstraint.activate([
            modeTogglePill.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            modeTogglePill.topAnchor.constraint(equalTo: backButton.topAnchor),
            modeTogglePill.heightAnchor.constraint(equalToConstant: 50),
            modeTogglePill.widthAnchor.constraint(equalToConstant: 192),
            
            // Bottone FOTO a sinistra
            photoModeButton.leadingAnchor.constraint(equalTo: modeTogglePill.leadingAnchor, constant: 8),
            photoModeButton.topAnchor.constraint(equalTo: modeTogglePill.topAnchor, constant: 4),
            photoModeButton.bottomAnchor.constraint(equalTo: modeTogglePill.bottomAnchor, constant: -4),
            photoModeButton.widthAnchor.constraint(equalToConstant: 82),
            
            // Bottone VIDEO a destra
            videoModeButton.trailingAnchor.constraint(equalTo: modeTogglePill.trailingAnchor, constant: -8),
            videoModeButton.topAnchor.constraint(equalTo: modeTogglePill.topAnchor, constant: 4),
            videoModeButton.bottomAnchor.constraint(equalTo: modeTogglePill.bottomAnchor, constant: -4),
            videoModeButton.widthAnchor.constraint(equalToConstant: 88),

            modeDivider.centerXAnchor.constraint(equalTo: modeTogglePill.centerXAnchor),
            modeDivider.centerYAnchor.constraint(equalTo: modeTogglePill.centerYAnchor),
            modeDivider.widthAnchor.constraint(equalToConstant: 1),
            modeDivider.heightAnchor.constraint(equalToConstant: 18)
        ])
        
        // Mantieni riferimento al vecchio modeToggleButton per compatibilità (sarà la pillola)
        let dummyButton = UIButton()
        view.addSubview(dummyButton)
        dummyButton.isHidden = true
        self.modeToggleButton = dummyButton

        // --- AGGIUNGI: Pillola per il tempo di registrazione (nascosta inizialmente) - Stile PhotoEdit ---
        let recordingTimePill = UIView()
        recordingTimePill.translatesAutoresizingMaskIntoConstraints = false
        recordingTimePill.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.8)
        recordingTimePill.layer.cornerRadius = 16
        recordingTimePill.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        recordingTimePill.layer.borderWidth = 1
        recordingTimePill.layer.shadowColor = UIColor.black.cgColor
        recordingTimePill.layer.shadowOffset = CGSize(width: 0, height: 2)
        recordingTimePill.layer.shadowRadius = 4
        recordingTimePill.layer.shadowOpacity = 0.3
        recordingTimePill.isHidden = true
        view.addSubview(recordingTimePill)
        self.recordingTimePill = recordingTimePill
        
        // Applica effetto blur alla pillola recording time
        let recordingBlur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
        recordingBlur.tag = 8888
        recordingBlur.clipsToBounds = true
        recordingBlur.layer.cornerRadius = 16
        recordingBlur.isUserInteractionEnabled = false
        recordingBlur.translatesAutoresizingMaskIntoConstraints = false
        recordingTimePill.insertSubview(recordingBlur, at: 0)
        
        NSLayoutConstraint.activate([
            recordingBlur.leadingAnchor.constraint(equalTo: recordingTimePill.leadingAnchor),
            recordingBlur.trailingAnchor.constraint(equalTo: recordingTimePill.trailingAnchor),
            recordingBlur.topAnchor.constraint(equalTo: recordingTimePill.topAnchor),
            recordingBlur.bottomAnchor.constraint(equalTo: recordingTimePill.bottomAnchor)
        ])
        
        // Riduci l'opacità del background per far emergere il blur
        recordingTimePill.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.15)
        
        let recordingTimeLabel = UILabel()
        recordingTimeLabel.translatesAutoresizingMaskIntoConstraints = false
        recordingTimeLabel.text = "00:00"
        recordingTimeLabel.textColor = .white
        recordingTimeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .bold)
        recordingTimeLabel.textAlignment = .center
        recordingTimeLabel.backgroundColor = UIColor.clear
        recordingTimePill.addSubview(recordingTimeLabel)
        self.recordingTimeLabel = recordingTimeLabel
        
        // Constraints per la pillola del timer - sotto il modeTogglePill
        NSLayoutConstraint.activate([
            recordingTimePill.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            recordingTimePill.topAnchor.constraint(equalTo: modeTogglePill.bottomAnchor, constant: 12),
            recordingTimePill.widthAnchor.constraint(equalToConstant: 70),
            recordingTimePill.heightAnchor.constraint(equalToConstant: 32),
            
            recordingTimeLabel.centerXAnchor.constraint(equalTo: recordingTimePill.centerXAnchor),
            recordingTimeLabel.centerYAnchor.constraint(equalTo: recordingTimePill.centerYAnchor)
        ])

        // --- AGGIUNGI: Toggle per mostrare/nascondere la barra filtri con stile MOYA ---
        let showFiltersButton = UIButton(type: .system) // UNIFICATO: Stesso tipo di switchButton
        showFiltersButton.translatesAutoresizingMaskIntoConstraints = false

        // RIPRISTINATO: Colore MOYA
        let sideButtonSize: CGFloat = isMaxDevice ? 70 : 56
        showFiltersButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        // Rendi il bottone perfettamente rotondo in base alla dimensione
        showFiltersButton.layer.cornerRadius = sideButtonSize / 2
        showFiltersButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        showFiltersButton.layer.borderWidth = 1

        // CORRETTO: Usa un'icona più moderna in stile iOS per i filtri con dimensioni maggiori
        let filmIcon = UIImage(systemName: "camera.filters", withConfiguration: UIImage.SymbolConfiguration(pointSize: 24, weight: .semibold)) ?? 
                      UIImage(systemName: "line.horizontal.3.decrease", withConfiguration: UIImage.SymbolConfiguration(pointSize: 24, weight: .semibold)) ??
                      UIImage()
        showFiltersButton.setImage(filmIcon, for: .normal)
        showFiltersButton.tintColor = .white
        showFiltersButton.imageView?.contentMode = .scaleAspectFit

        showFiltersButton.addTarget(self, action: #selector(toggleCameraFilterBar), for: .touchUpInside)
        // Aggiungi ombra per migliorare la visibilità
        showFiltersButton.layer.shadowColor = UIColor.black.cgColor
        showFiltersButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        showFiltersButton.layer.shadowRadius = 4
        showFiltersButton.layer.shadowOpacity = 0.25
        view.addSubview(showFiltersButton)
        self.showFiltersButton = showFiltersButton
        
        // Applica effetto blur al bottone filtri
        applyBlurEffect(to: showFiltersButton, radius: sideButtonSize / 2)

    // Bottone per scattare foto: stile MOYA ripristinato
    // Usa dimensioni diverse per dispositivi non Max
    let buttonDiameter: CGFloat = isMaxDevice ? 100 : 80
    let screenBounds = UIScreen.main.bounds
    let viewBounds = view.bounds.width > 0 && view.bounds.height > 0 ? view.bounds : screenBounds
    let buttonY = max(screenBounds.height, viewBounds.height) - buttonDiameter - 40
    let buttonX = (max(screenBounds.width, viewBounds.width) - buttonDiameter) / 2
    let captureButton = UIButton(type: .custom)
    captureButton.frame = CGRect(x: buttonX, y: buttonY, width: buttonDiameter, height: buttonDiameter)
    // RIPRISTINATO: Colore MOYA
    captureButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
    captureButton.layer.cornerRadius = buttonDiameter / 2
    captureButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
    captureButton.layer.borderWidth = 1
    
    // Applica effetto blur al bottone di scatto
    let captureBlur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    captureBlur.tag = 8888
    captureBlur.clipsToBounds = true
    captureBlur.layer.cornerRadius = buttonDiameter / 2
    captureBlur.isUserInteractionEnabled = false
    captureBlur.frame = CGRect(x: 0, y: 0, width: buttonDiameter, height: buttonDiameter)
    captureButton.insertSubview(captureBlur, at: 0)
    
    // Riduci l'opacità del background per far emergere il blur
    captureButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.15)
    
    // ———  Inner yellow ring  ———
    let innerRing = CAShapeLayer()
    innerRing.name = "photoInnerRing"
    let innerRadius: CGFloat = buttonDiameter / 2 - (isMaxDevice ? 10 : 8)
    let center = CGPoint(x: buttonDiameter/2, y: buttonDiameter/2)
    let innerPath = UIBezierPath(arcCenter: center,
                                 radius: innerRadius,
                                 startAngle: 0,
                                 endAngle: .pi*2,
                                 clockwise: true)
    innerRing.path = innerPath.cgPath
    innerRing.strokeColor = UIColor.systemYellow.cgColor
    innerRing.fillColor = UIColor.clear.cgColor
    innerRing.lineWidth = isMaxDevice ? 6 : 4
    captureButton.layer.addSublayer(innerRing)

    // ———  Outer dashed ring  ———
    let outerRing = CAShapeLayer()
    outerRing.name = "photoOuterRing"
    let outerRadius: CGFloat = innerRadius + (isMaxDevice ? 8 : 6)
    let outerPath = UIBezierPath(arcCenter: center,
                                 radius: outerRadius,
                                 startAngle: 0,
                                 endAngle: .pi*2,
                                 clockwise: true)
    outerRing.path = outerPath.cgPath
    outerRing.strokeColor = UIColor(white: 1, alpha: 0.35).cgColor
    outerRing.fillColor = UIColor.clear.cgColor
    outerRing.lineWidth = isMaxDevice ? 4 : 3
    outerRing.lineDashPattern = [2, 4]   // 2 pt dash, 4 pt gap
    captureButton.layer.addSublayer(outerRing)

    // UNIFORMATO: Stessa ombra degli altri bottoni
    captureButton.layer.shadowColor = UIColor.black.cgColor
    captureButton.layer.shadowOffset = CGSize(width: 0, height: 2)
    captureButton.layer.shadowRadius = 4
    captureButton.layer.shadowOpacity = 0.25

        // NUOVO: Rimuovi tutti i target esistenti per evitare duplicazioni
        captureButton.removeTarget(nil, action: nil, for: .allEvents)
        
        // Aggiungi i target in ordine specifico
        captureButton.addTarget(self, action: #selector(pressDown(_:)), for: .touchDown)
        captureButton.addTarget(self, action: #selector(pressUp(_:)), for: [.touchUpInside, .touchDragExit, .touchCancel])
        captureButton.addTarget(self, action: #selector(capturePhoto), for: .touchUpInside) // AGGIUNTO: azione per scattare la foto

        // Aggiungi il pulsante alla gerarchia e mantieni il riferimento
        view.addSubview(captureButton)
        self.captureButton = captureButton
        view.bringSubviewToFront(captureButton)

        // --- CREA: Container per i bottoni di zoom con stile MOYA (DOPO aver creato captureButton) ---
        // Calcola dimensioni proporzionate per la pillola zoom
        let screenHeight = UIScreen.main.bounds.height
        let zoomButtonsHeight: CGFloat = max(40, min(screenHeight * 0.08, 60))
        let zoomButtonsY = calculateZoomButtonsY(zoomButtonsHeight: zoomButtonsHeight)
        // CORRETTO: Calcola larghezza dinamicamente in base al numero di telecamere
        let zoomButtonsWidth = calculateOptimalPillWidth(for: zoomButtonsHeight)
        createMainZoomButton(y: zoomButtonsY, height: zoomButtonsHeight, width: zoomButtonsWidth)

        // SPOSTO QUI: Posiziona il bottone filtri DOPO aver creato il bottone di scatto
        // MODIFICATO: Posiziona a sinistra del bottone di scatto con Auto Layout
        let sideButtonSpacing: CGFloat = isMaxDevice ? -30 : -18
        NSLayoutConstraint.activate([
            showFiltersButton.widthAnchor.constraint(equalToConstant: sideButtonSize),
            showFiltersButton.heightAnchor.constraint(equalToConstant: sideButtonSize),
            showFiltersButton.centerYAnchor.constraint(equalTo: captureButton.centerYAnchor),
            showFiltersButton.trailingAnchor.constraint(equalTo: captureButton.leadingAnchor, constant: sideButtonSpacing)
        ])

        // --- AGGIUNGI: Bottone switch camera con stile MOYA ---
        let switchButton = UIButton(type: .system)
        switchButton.translatesAutoresizingMaskIntoConstraints = false
        switchButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        switchButton.layer.cornerRadius = sideButtonSize / 2
        switchButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        switchButton.layer.borderWidth = 1
        let switchIcon = UIImage(systemName: "arrow.triangle.2.circlepath.camera", withConfiguration: UIImage.SymbolConfiguration(pointSize: isMaxDevice ? 20 : 16, weight: .semibold)) ??
                        UIImage(systemName: "arrow.2.circlepath.circle", withConfiguration: UIImage.SymbolConfiguration(pointSize: isMaxDevice ? 20 : 16, weight: .semibold)) ??
                        UIImage(systemName: "camera.rotate", withConfiguration: UIImage.SymbolConfiguration(pointSize: isMaxDevice ? 20 : 16, weight: .semibold)) ??
                        UIImage()
        switchButton.setImage(switchIcon, for: .normal)
        switchButton.tintColor = .white
        // Aggiungi ombra per migliorare la visibilità
        switchButton.layer.shadowColor = UIColor.black.cgColor
        switchButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        switchButton.layer.shadowRadius = 4
        switchButton.layer.shadowOpacity = 0.25
        switchButton.addTarget(self, action: #selector(switchCameraAction), for: .touchUpInside)
        view.addSubview(switchButton)
        self.switchCameraButton = switchButton
        
        // Applica effetto blur al bottone switch camera
        applyBlurEffect(to: switchButton, radius: sideButtonSize / 2)

        // Posiziona a destra del bottone di scatto con Auto Layout, stesso allineamento del bottone filtri
        NSLayoutConstraint.activate([
            switchButton.widthAnchor.constraint(equalToConstant: sideButtonSize),
            switchButton.heightAnchor.constraint(equalToConstant: sideButtonSize),
            switchButton.centerYAnchor.constraint(equalTo: captureButton.centerYAnchor),
            switchButton.leadingAnchor.constraint(equalTo: captureButton.trailingAnchor, constant: abs(sideButtonSpacing))
        ])

        // Porta in primo piano nel caso venga coperto da altre subview
        view.bringSubviewToFront(switchButton)
        view.bringSubviewToFront(backButton)
        
        // NUOVO: La preview viene creata solo in setupCameraSession per evitare ridimensionamenti doppi

let cameraFiltersBarView = FiltersBarView(
    filters: cameraFilters,
    filterThumbnailNames: cameraFilters.map { cameraFilterThumbnailNames[$0] ?? "placeholder" },
    selectedIndex: Binding(
        get: { 0 },
        set: { _ in }
    ),
    filterIntensity: Binding(
        get: { [weak self] in
            guard let self = self else { return 1.0 }
            return self.cameraFilterIntensity
        },
        set: { [weak self] newIntensity in
            guard let self = self else { return }
            let safeIntensity = max(0.0, min(newIntensity, 1.0))
            self.cameraFilterIntensity = safeIntensity
        }
    ),
    onFilterSelected: { [weak self] (index, filterName) in
        guard let self = self else { return }
        self.handleCameraFilterSelected(index, filterName)
    },
    onIntensityChanged: { [weak self] newIntensity in
        guard let self = self else { return }
        let safeIntensity = max(0.0, min(newIntensity, 1.0))
        self.cameraFilterIntensity = safeIntensity
        self.isApplyingLUT = (self.cameraSelectedFilterName != nil)
    },
    onCloseSlider: { [weak self] in
        guard let self = self else { return }
        DispatchQueue.main.async {
            self.hideCameraFilterBar()
        }
    },
    onCloseFilters: { [weak self] in
        guard let self = self else { return }
        DispatchQueue.main.async {
            self.hideCameraFilterBar()
        }
    },
    onPremiumRequired: {
        DispatchQueue.main.async {
            UserDefaults.standard.set(true, forKey: "isPremiumUser")
        }
    }
)

let hostingController = UIHostingController(rootView: AnyView(cameraFiltersBarView))
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.backgroundColor = .clear
        hostingController.view.isOpaque = false
        hostingController.view.isHidden = true
        view.addSubview(hostingController.view)
        
        // CORRETTO: Ridefinisci screenHeightLocal per la configurazione filtri
        let screenHeightLocal = UIScreen.main.bounds.height
        var barHeightFilterBar: CGFloat
        var filterBarBottom: CGFloat
        if screenHeightLocal <= 667 {
            barHeightFilterBar = 228
            filterBarBottom = -6
        } else {
            barHeightFilterBar = isMaxDevice ? 278 : 248
            filterBarBottom = isMaxDevice ? -10 : -8
        }
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: filterBarBottom),
            hostingController.view.heightAnchor.constraint(equalToConstant: barHeightFilterBar)
        ])
        self.cameraFiltersBarHostingController = hostingController
        
        // MARK: - Film Grain Button Setup (moved here for immediate visibility)
        setupFilmGrainButton()
        setupFilmGrainControls()
        
        // Se l'app è avviata in modalità filtri film, mostra subito la barra dei filtri
        if startWithFilmFilter {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.showCameraFilterBar()
                self.isApplyingLUT = true
            }
        }
        
        // Inizializza componenti del menu
        DispatchQueue.main.async {
            // NUOVO: Forza il layout delle view prima di creare la cameraView
            self.view.layoutIfNeeded()
            
            self.createGridOverlay()
            self.updateMenuButtonAppearance()
            // NUOVO: Applica sempre il formato 3:4 all'avvio per sincronizzare tutto
            self.applyResolutionChange()
            
            // NUOVO: Inizializza l'aspetto dei controlli modalità camera
            self.updateModeToggleAppearance()
            self.updateCaptureButtonForCurrentMode()
        }
    }

func handleCameraFilterSelected(_ index: Int, _ filterName: String?) {
    // Se il nome filtro è nil o vuoto, rimuovi il filtro
    guard let filterName = filterName, !filterName.isEmpty else {
        cameraSelectedFilterName = nil
        isApplyingLUT = false
        return
    }
    // Applica sempre il nome filtro selezionato, anche se non è nei filtri base
    cameraSelectedFilterName = filterName
    isApplyingLUT = true
}

// Helper per mostrare/nascondere i controlli della camera quando la barra filtri è aperta/chiusa
private func updateCameraControlsVisibility(hide: Bool) {
    print("🎞️ [DEBUG] updateCameraControlsVisibility called with hide: \(hide)")
    print("🎞️ [DEBUG] isFilmGrainControlsVisible: \(isFilmGrainControlsVisible)")
    
    // IMPORTANTE: Se i controlli film grain sono visibili e stiamo tentando di mostrare i controlli, ignora
    if !hide && isFilmGrainControlsVisible {
        print("🎞️ [DEBUG] IGNORING show controls - film grain controls are visible")
        return
    }
    
    // CORRETTO: Verifica che gli elementi esistano prima di accedervi
    DispatchQueue.main.async { [weak self] in
        guard let self = self else { return }
        
        print("🎞️ [DEBUG] Before hiding - captureButton.isHidden: \(self.captureButton?.isHidden ?? true)")
        print("🎞️ [DEBUG] Before hiding - zoomContainerView.isHidden: \(self.zoomContainerView?.isHidden ?? true)")
        
        // NUOVO: Nascondi SEMPRE il bottone di scatto e la pillola delle fotocamere quando hide = true
        if hide {
            print("🎞️ [DEBUG] Hiding all camera controls")
            self.captureButton?.isHidden = true
            self.switchCameraButton?.isHidden = true
            self.showFiltersButton?.isHidden = true
            self.zoomContainerView?.isHidden = true
            self.zoomContainerView?.alpha = 0.0
            self.recordingTimePill?.isHidden = true
            // MARK: - NEW Film Grain System Integration
            self.grainButton?.isHidden = true
        } else {
            print("🎞️ [DEBUG] Showing camera controls")
            // Mostra i controlli solo se non siamo in modalità grana
            self.captureButton?.isHidden = false
            self.switchCameraButton?.isHidden = false
            self.showFiltersButton?.isHidden = false
            // Mostra il bottone grana insieme agli altri controlli
            self.grainButton?.isHidden = false
            
            // Per la pillola zoom, controlla anche lo stato della grana
            if !self.isMenuOpen && !self.isFilmGrainControlsVisible {
                self.zoomContainerView?.isHidden = false
                self.zoomContainerView?.alpha = 1.0
                self.zoomContainerView?.transform = .identity  // Reset del transform
            }
            
            // Per il timer, mostra solo se siamo in modalità video e stiamo registrando
            if self.currentCameraMode == .video && self.isRecordingVideo {
                self.recordingTimePill?.isHidden = false
            }
        }
        
        print("🎞️ [DEBUG] After hiding - captureButton.isHidden: \(self.captureButton?.isHidden ?? true)")
        print("🎞️ [DEBUG] After hiding - zoomContainerView.isHidden: \(self.zoomContainerView?.isHidden ?? true)")
        print("🎞️ [DEBUG] After hiding - grainButton.isHidden: \(self.grainButton?.isHidden ?? true)")
    }
}

// MARK: - Glass Effect helper (iOS 26+)
@available(iOS 26.0, *)
private func applyGlassEffect(to view: UIView, radius: CGFloat = 16,
                              material: UIBlurEffect.Style = .systemThinMaterial) {
    // Viene chiamata da viewDidLayoutSubviews: se l'effetto c'è già aggiorna solo il raggio,
    // invece di ricreare la vista a ogni passaggio di layout.
    if let existing = view.subviews.first(where: { $0 is UIVisualEffectView && $0.tag == 9999 }) {
        existing.layer.cornerRadius = radius
        return
    }

    let blur = UIVisualEffectView(effect: UIBlurEffect(style: material))
    blur.tag = 9999
    blur.clipsToBounds = true
    blur.layer.cornerRadius = radius
    blur.isUserInteractionEnabled = false
    blur.translatesAutoresizingMaskIntoConstraints = false

    view.insertSubview(blur, at: 0)

    NSLayoutConstraint.activate([
        blur.leadingAnchor.constraint(equalTo: view.leadingAnchor),
        blur.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        blur.topAnchor.constraint(equalTo: view.topAnchor),
        blur.bottomAnchor.constraint(equalTo: view.bottomAnchor)
    ])
}

// MARK: - Button Blur Effect Helper
private func applyBlurEffect(to button: UIButton, radius: CGFloat? = nil, material: UIBlurEffect.Style = .systemThinMaterial) {
    // Rimuovi eventuali effetti blur precedenti
    button.subviews
        .filter { $0 is UIVisualEffectView && $0.tag == 8888 }
        .forEach { $0.removeFromSuperview() }
    
    let blur = UIVisualEffectView(effect: UIBlurEffect(style: material))
    blur.tag = 8888
    blur.clipsToBounds = true
    blur.layer.cornerRadius = radius ?? button.layer.cornerRadius
    blur.isUserInteractionEnabled = false
    blur.translatesAutoresizingMaskIntoConstraints = false
    
    // Inserisci il blur sempre come primo subview (dietro tutto il contenuto)
    button.insertSubview(blur, at: 0)
    
    NSLayoutConstraint.activate([
        blur.leadingAnchor.constraint(equalTo: button.leadingAnchor),
        blur.trailingAnchor.constraint(equalTo: button.trailingAnchor),
        blur.topAnchor.constraint(equalTo: button.topAnchor),
        blur.bottomAnchor.constraint(equalTo: button.bottomAnchor)
    ])
    
    // Mantieni il background con più opacità per preservare la visibilità delle icone
    button.backgroundColor = button.backgroundColor?.withAlphaComponent(0.3)
    
    // Assicurati che l'icona del bottone sia visibile sopra il blur
    if let imageView = button.imageView {
        button.bringSubviewToFront(imageView)
    }
    
    // Assicurati che il testo del bottone sia visibile sopra il blur
    if let titleLabel = button.titleLabel {
        button.bringSubviewToFront(titleLabel)
    }
}

    // Forza il device in portrait quando la camera appare
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)

        // Orientamento: osserva i cambi del dispositivo solo mentre la schermata è visibile
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(deviceOrientationDidChange),
                                               name: UIDevice.orientationDidChangeNotification,
                                               object: nil)
        // Allinea subito i controlli all'orientamento attuale
        deviceOrientationDidChange()

        // Blocca la UI in portrait (API pubblica di iOS 16+, deployment target dell'app)
        if let windowScene = view.window?.windowScene {
            let geometryRequest = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: .portrait)
            windowScene.requestGeometryUpdate(geometryRequest) { error in
                print("⚠️ Errore forzatura orientamento: \(error)")
            }
        }

        // Se la sessione era stata fermata uscendo dalla schermata, riavviala
        restartSessionAfterDisappearanceIfNeeded()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        NotificationCenter.default.removeObserver(self,
                                                  name: UIDevice.orientationDidChangeNotification,
                                                  object: nil)
        UIDevice.current.endGeneratingDeviceOrientationNotifications()

        // Ferma la fotocamera quando la schermata non è più visibile
        stopSessionForDisappearance()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        // Ridisegna la griglia solo se è cambiata la dimensione della preview
        if isGridEnabled, let cameraView = cameraView, cameraView.bounds != gridOverlayBounds {
            createGridOverlay()
        }

        // Apply the new glass effect on iOS 26+
        if #available(iOS 26.0, *) {
            if let cb = captureButton {
                applyGlassEffect(to: cb, radius: cb.bounds.height / 2)
            }
            if let sb = switchCameraButton {
                applyGlassEffect(to: sb, radius: sb.bounds.height / 2)
            }
            // RIMOSSO: zoomContainerView per avere stesso stile trasparente degli altri bottoni
            // (non più effetto glass/blur)
        }
    }

    // NUOVO: Metodi per gestire la barra filtri della camera
    @objc func showCameraFilterBar() {
        guard let hostingController = cameraFiltersBarHostingController else { return }
        
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // MARK: - NEW Film Grain System Integration
        // Nascondi i controlli grana se sono visibili
        if isFilmGrainControlsVisible {
            hideFilmGrainControls()
        }
        
        // Show filter bar with elegant animation
        hostingController.view.isHidden = false
        hostingController.view.alpha = 0
        hostingController.view.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [.curveEaseOut], animations: {
            hostingController.view.alpha = 1
            hostingController.view.transform = .identity
        })
        
        // Nascondi i controlli con animazione fluida
        animateCameraControlsVisibility(show: false)

        // Dopo che la barra è visibile, forza snap al filtro selezionato
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            // Se serve scrollare la collectionView su un filtro, aggiorna qui la logica usando il nome filtro

            // Esempio: puoi calcolare l'indice dal nome se necessario
            // if let filterName = self.cameraSelectedFilterName, let idx = cameraFilters.firstIndex(of: filterName) {
            //     let indexPath = IndexPath(item: idx, section: 0)
            //     collectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: true)
            // }
        }
        updateFilterButtonAppearance(isFilterBarVisible: true)
        
        // Nascondi completamente la pillola zoom quando la barra filtri è visibile
        zoomContainerView?.isHidden = true
        zoomContainerView?.alpha = 0.0
    }
    
    @objc func hideCameraFilterBar() {
        guard let hostingController = cameraFiltersBarHostingController else { return }
        
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // Animazione di chiusura con fade + scale elegante
        UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseIn], animations: {
            hostingController.view.alpha = 0
            hostingController.view.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        }) { _ in
            hostingController.view.isHidden = true
            hostingController.view.transform = .identity
            self.updateFilterButtonAppearance(isFilterBarVisible: false)
            self.zoomButtons.forEach { $0.isHidden = false }
            
            // Ripristina i controlli normali della camera con animazione fluida coordinata
            self.animateCameraControlsVisibility(show: true)
        }
    }

    private func updateFilterButtonAppearance(isFilterBarVisible: Bool) {
        guard let button = showFiltersButton else { return }

        button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(isFilterBarVisible ? 0.45 : 0.25)
        button.layer.borderColor = (isFilterBarVisible
            ? UIColor.systemYellow.withAlphaComponent(0.5)
            : UIColor.white.withAlphaComponent(0.25)
        ).cgColor
        button.tintColor = isFilterBarVisible ? .systemYellow : .white
    }
    
    // NUOVO: Metodo per animare la ricomparsa dei controlli camera
    private func animateCameraControlsVisibility(show: Bool) {
        // IMPORTANTE: Se i controlli film grain sono visibili e stiamo tentando di mostrare i controlli, ignora
        if show && isFilmGrainControlsVisible {
            print("🎞️ [DEBUG] IGNORING animateCameraControlsVisibility(show: true) - film grain controls are visible")
            return
        }

        if isAnimatingCameraControls {
            return
        }
        isAnimatingCameraControls = true
        
        let duration: TimeInterval = show ? 0.35 : 0.2
        let delay: TimeInterval = show ? 0.1 : 0
        let options: UIView.AnimationOptions = show ? [.curveEaseOut] : [.curveEaseIn]
        
        if show {
            // Prima imposta i controlli con stato iniziale per l'animazione di entrata
            setupControlsForShowAnimation()
        }
        
        UIView.animate(withDuration: duration, delay: delay, options: options, animations: {
            if show {
                self.animateControlsEntrance()
            } else {
                self.animateControlsExit()
            }
        }) { _ in
            if !show {
                self.hideControlsAfterAnimation()
            }
            self.isAnimatingCameraControls = false
        }
    }
    
    private func setupControlsForShowAnimation() {
        // IMPORTANTE: Se i controlli film grain sono visibili, non configurare nessun controllo
        if isFilmGrainControlsVisible {
            print("🎞️ [DEBUG] IGNORING setupControlsForShowAnimation - film grain controls are visible")
            return
        }
        
        let controlsToShow: [UIView?] = [
            captureButton, switchCameraButton, showFiltersButton, grainButton
        ]
        
        for control in controlsToShow {
            guard let control = control else { continue }
            control.isHidden = false
            control.alpha = 0
            // Effetto più elegante: scala più piccola e leggera traslazione dal basso
            control.transform = CGAffineTransform(scaleX: 0.6, y: 0.6).concatenating(
                CGAffineTransform(translationX: 0, y: 15)
            )
        }
        
        // Pillola zoom con animazione speciale dall'alto
        if  !isMenuOpen && availableZoomFactors.count > 1 {
            zoomButtons.forEach { $0.isHidden = false }
            zoomContainerView?.isHidden = false
            zoomContainerView?.alpha = 0
            zoomContainerView?.transform = CGAffineTransform(scaleX: 0.7, y: 0.7).concatenating(
                CGAffineTransform(translationX: 0, y: -25)
            )
        }
    }
    
    private func animateControlsEntrance() {
        // Controlli da animare contemporaneamente
        let controlsToShow: [UIView?] = [
            captureButton,
            switchCameraButton,
            showFiltersButton,
            grainButton
        ]
        
        // Anima tutti i controlli principali contemporaneamente con fade elegante
        for control in controlsToShow {
            guard let control = control else { continue }
            
            // Grain system removed - condition removed
            
            UIView.animate(
                withDuration: 0.5,
                delay: 0.0,
                options: [.curveEaseOut, .allowUserInteraction],
                animations: {
                    control.alpha = 1.0
                    control.transform = .identity
                },
                completion: nil
            )
        }
        
        // Pillola zoom con fade contemporaneo
        if  !isMenuOpen && availableZoomFactors.count > 1 {
            UIView.animate(
                withDuration: 0.5,
                delay: 0.0,
                options: [.curveEaseOut, .allowUserInteraction],
                animations: {
                    self.zoomContainerView?.alpha = 1.0
                    self.zoomContainerView?.transform = .identity
                },
                completion: nil
            )
        }
        
        // Timer se necessario
        if currentCameraMode == .video && isRecordingVideo {
            recordingTimePill?.isHidden = false
            UIView.animate(
                withDuration: 0.5,
                delay: 0.0,
                options: [.curveEaseOut],
                animations: {
                    self.recordingTimePill?.alpha = 1.0
                },
                completion: nil
            )
        }
    }
    
    private func animateControlsExit() {
        // Animazione di uscita più fluida e coordinata
        let controlsToHide: [UIView?] = [
            captureButton, switchCameraButton, showFiltersButton, grainButton
        ]
        
        for control in controlsToHide {
            control?.alpha = 0
            // Uscita più dolce: scala leggermente più grande e movimento verso il basso
            control?.transform = CGAffineTransform(scaleX: 1.1, y: 1.1).concatenating(
                CGAffineTransform(translationX: 0, y: 10)
            )
        }
        
        // Pillola zoom esce verso l'alto con scala ridotta
        zoomContainerView?.alpha = 0
        zoomContainerView?.transform = CGAffineTransform(scaleX: 0.7, y: 0.7).concatenating(
            CGAffineTransform(translationX: 0, y: -15)
        )
        recordingTimePill?.alpha = 0
    }
    
    private func hideControlsAfterAnimation() {
        let controlsToHide: [UIView?] = [
            captureButton, switchCameraButton, showFiltersButton, grainButton
        ]
        
        for control in controlsToHide {
            control?.isHidden = true
            control?.transform = .identity
        }
        
        zoomContainerView?.isHidden = true
        zoomContainerView?.transform = .identity
        recordingTimePill?.isHidden = true
    }

    @objc func dismissCamera() {
        // Feedback haptico per dismissal
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // La sessione viene fermata in viewWillDisappear (stopSessionForDisappearance)
        dismiss(animated: true)
    }

    func setupCamera() {
        // NUOVO: Controlla prima i permessi della camera
        let cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)
        
        switch cameraStatus {
        case .notDetermined:
            // Richiedi il permesso se non è mai stato richiesto
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.setupCameraSession()
                    } else {
                        self?.showCameraPermissionAlert()
                    }
                }
            }
            return
        case .denied, .restricted:
            // Permesso negato o limitato
            showCameraPermissionAlert()
            return
        case .authorized:
            // Permesso già concesso, procedi con la configurazione
            setupCameraSession()
        @unknown default:
            print("⚠️ Stato autorizzazione camera sconosciuto")
            showCameraPermissionAlert()
            return
        }
    }
    
    private func setupCameraSession() {
        captureSession = AVCaptureSession()
        
        // Preset fisso in base al formato (come in applyResolutionChange):
        // 3:4 → .photo, 9:16 → 1080p. Non dipende più dalla memoria libera.
        let desiredPreset: AVCaptureSession.Preset = currentResolutionIndex == 1 ? .hd1920x1080 : .photo
        if captureSession.canSetSessionPreset(desiredPreset) {
            captureSession.sessionPreset = desiredPreset
        } else if captureSession.canSetSessionPreset(.high) {
            captureSession.sessionPreset = .high
        }

        // Determina la posizione desiderata della fotocamera (frontale o posteriore)
        let position: AVCaptureDevice.Position = isFrontCamera ? .front : .back

        // Prima cerca se il dispositivo ha una camera "virtuale" (triple / dual)
        var deviceTypes: [AVCaptureDevice.DeviceType] = []
        
        // CORREZIONE IPHONE 16: Aggiungi supporto per i nuovi tipi di camera dell'iPhone 16
        if #available(iOS 17.0, *) {
            // iPhone 16 Pro ha nuovi tipi di camera
            deviceTypes.append(contentsOf: [.builtInTripleCamera, .builtInDualWideCamera])
        }
        if #available(iOS 13.0, *) {
            deviceTypes.append(contentsOf: [.builtInTripleCamera, .builtInDualWideCamera])
        }
        deviceTypes.append(contentsOf: [.builtInDualCamera,           // vecchi iPhone dual
                                        .builtInWideAngleCamera,
                                        .builtInUltraWideCamera,      // IMPORTANTE: includi ultra-wide
                                        .builtInTelephotoCamera])

        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: deviceTypes,
            mediaType: .video,
            position: position
        )

        // Ottieni le fotocamere disponibili
        availableCameras = discoverySession.devices
        
        // NUOVO: Gestione specifica per iPhone 16 - verifica che le camere siano effettivamente utilizzabili
        availableCameras = availableCameras.filter { device in
            // Verifica che il dispositivo sia configurabile
            do {
                let input = try AVCaptureDeviceInput(device: device)
                return true
            } catch {
                print("⚠️ Camera \(device.deviceType.rawValue) non utilizzabile: \(error.localizedDescription)")
                return false
            }
        }
        
        // SIMULATORE: Aggiungi fotocamere fittizie se non ci sono fotocamere reali
        #if targetEnvironment(simulator)
        if availableCameras.isEmpty {
            // Crea array di fotocamere fittizie per il simulatore
            // Per il simulatore, creiamo un array di zoom factors fittizi
            if !isFrontCamera {
                availableZoomFactors = [0.5, 1.0, 2.0, 5.0] // Camera posteriore: ultra-wide, wide, tele, super-tele
            } else {
                availableZoomFactors = [1.0] // Camera frontale: solo wide
            }
            
            // Forza la creazione dell'interfaccia zoom anche senza fotocamere reali
            DispatchQueue.main.async {
                let screenHeight = UIScreen.main.bounds.height
                let zoomButtonsHeight: CGFloat = max(40, min(screenHeight * 0.08, 60))
                let zoomButtonsY = self.calculateZoomButtonsY(zoomButtonsHeight: zoomButtonsHeight)
                let zoomButtonsWidth = self.calculateOptimalPillWidth(for: zoomButtonsHeight)
                self.createMainZoomButton(y: zoomButtonsY, height: zoomButtonsHeight, width: zoomButtonsWidth)
            }
            
            // Crea una preview fittizia per il simulatore
            self.createSimulatorPreview()
            return
        }
        #endif
        
        // DEBUG: Stampa le camere disponibili
        print("📱 Camere disponibili:")
        for (index, camera) in availableCameras.enumerated() {
            print("  \(index): \(camera.deviceType.rawValue)")
        }

        // Se è la prima volta, forza la wide camera (1×) come default
        if !isFrontCamera {
            if let wideIndex = availableCameras.firstIndex(where: { $0.deviceType == .builtInWideAngleCamera }) {
                currentCameraIndex = wideIndex
            }
        }

        guard !availableCameras.isEmpty else {
            print("⚠️ No camera available at position: \(position)")
            // Fallback: crea una cameraView vuota per evitare crash nel simulatore
            let previewAspect: CGFloat = 4.0 / 3.0   // width / height
            let screenHeightLocal = UIScreen.main.bounds.height
            var previewWidth  = view.bounds.width * 0.9   // default: 90 % larghezza schermo
            var previewYOffset: CGFloat = isMaxDevice ? 120 : 90 // default offset
            // Solo per dispositivi con tasto Home (es. SE, 8, 7, 6s)
            if screenHeightLocal <= 667 {
                previewWidth = view.bounds.width * 0.78 // più stretta
                previewYOffset = 150 // ancora più in basso
            }
            let previewHeight = previewWidth / previewAspect
            let previewY = view.safeAreaLayoutGuide.layoutFrame.minY + previewYOffset
            let previewFrame = CGRect(x: (view.bounds.width - previewWidth) / 2,
                                      y: previewY,
                                      width: previewWidth,
                                      height: previewHeight)
            cameraView = UIImageView(frame: previewFrame)
            cameraView?.contentMode = .scaleAspectFill
            cameraView?.isUserInteractionEnabled = true
            cameraView?.transform = .identity
            cameraView?.layer.cornerRadius = 20
            cameraView?.layer.masksToBounds = true
            cameraView?.layer.borderWidth = 2
            cameraView?.layer.borderColor = UIColor.white.withAlphaComponent(0.1).cgColor
            if let cameraView = cameraView {
                view.addSubview(cameraView)
                view.sendSubviewToBack(cameraView)
            }

            // Fallback: simula le lenti in base al modello simulato
            // Usa UIDevice.current.model, UIDevice.current.name, oppure dimensioni schermo per dedurre il modello
            let screenWidth = UIScreen.main.bounds.width
            // Esempio: iPhone 14 Pro Max (simulatore) ha screenHeight ~932, screenWidth ~430 (pt)
            // Puoi aggiungere altri modelli se vuoi
            if screenHeightLocal >= 926 { // iPhone 14/15 Pro Max
                availableZoomFactors = [0.5, 1.0, 5.0]
                print("📱 Simulatore: pillola 0.5x, 1x, 5x (Pro Max)")
            } else if screenHeightLocal >= 844 { // iPhone 14/15 Pro
                availableZoomFactors = [0.5, 1.0, 3.0]
                print("📱 Simulatore: pillola 0.5x, 1x, 3x (Pro)")
            } else if screenHeightLocal >= 812 { // iPhone 11/12/13/14
                availableZoomFactors = [0.5, 1.0]
                print("📱 Simulatore: pillola 0.5x, 1x (Dual Wide)")
            } else if screenHeightLocal >= 736 { // iPhone 8 Plus
                availableZoomFactors = [1.0, 2.0]
                print("📱 Simulatore: pillola 1x, 2x (Wide + Tele)")
            } else {
                availableZoomFactors = [1.0]
                print("📱 Simulatore: pillola 1x (Solo Wide)")
            }
            currentZoomIndex = availableZoomFactors.firstIndex(of: 1.0) ?? 0
            let zoomButtonsHeight: CGFloat = max(40, min(screenHeightLocal * 0.08, 60))
            let zoomButtonsY = calculateZoomButtonsY(zoomButtonsHeight: zoomButtonsHeight)
            // CORRETTO: Usa calcolo dinamico anche nel simulatore
            let zoomButtonsWidth = calculateOptimalPillWidth(for: zoomButtonsHeight)
            createMainZoomButton(y: zoomButtonsY, height: zoomButtonsHeight, width: zoomButtonsWidth)
            // Forza la visibilità della pillola zoom nel simulatore
            zoomContainerView?.isHidden = false
            for zoomButton in zoomButtons { zoomButton.isHidden = false }
            return
        }
        
        let backCamera = availableCameras[currentCameraIndex]
        self.backCamera = backCamera

        // --- Determina i fattori di zoom disponibili basati sulle lenti fisiche ---
        availableZoomFactors = computedAvailableZoomLevels()
        currentZoomIndex = availableZoomFactors.firstIndex(of: 1.0) ?? 0
        print("📱 Fattori zoom finali: \(availableZoomFactors)")
        
        // Aggiorna il testo del bottone zoom
        if let zoomButton = zoomSwitchButton {
            zoomButton.setTitle("\(availableZoomFactors[currentZoomIndex].clean)x", for: .normal)
            zoomButton.isEnabled = !isFrontCamera && availableZoomFactors.count > 1
        }

        // --- Rimuovi la preview precedente se presente ---
        cameraView?.removeFromSuperview()

        // NUOVO: Non creare più la cameraView qui - verrà creata in updatePreviewForAspectRatio()
        // con dimensioni corrette quando view.bounds è disponibile
        print("📸 Setup camera completato - cameraView verrà creata in applyResolutionChange()")
        
        do {
            // Rimuovi input/output precedenti se presenti
            for input in captureSession.inputs { captureSession.removeInput(input) }
            for output in captureSession.outputs { captureSession.removeOutput(output) }
            let input = try AVCaptureDeviceInput(device: backCamera)
            if captureSession.canAddInput(input) { captureSession.addInput(input) }
            
            // NUOVO: Configura framerate camera a 60fps per video fluidi
            configureCamera30FPS(backCamera)
            
            videoOutput = AVCaptureVideoDataOutput()
            videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "videoQueue"))
            if captureSession.canAddOutput(videoOutput) { captureSession.addOutput(videoOutput) }
            
            // NUOVO: Configurazione rapida per iPhone 16 (ottimizzata per velocità)
            photoOutput = AVCapturePhotoOutput()
            
            if captureSession.canAddOutput(photoOutput) {
                captureSession.addOutput(photoOutput)
                
                // NUOVO: Configurazione qualità differita per non rallentare l'avvio
                DispatchQueue.global(qos: .utility).async { [weak self] in
                    guard let self = self else { return }
                    if #available(iOS 13.0, *) {
                        // Imposta la qualità massima solo se non è già impostata a un valore valido
                        let currentMaxQuality = self.photoOutput.maxPhotoQualityPrioritization
                        if currentMaxQuality != .quality {
                            self.photoOutput.maxPhotoQualityPrioritization = .quality
                            print("✅ Priorità qualità massima impostata a .quality (era \(currentMaxQuality.rawValue), ora \(self.photoOutput.maxPhotoQualityPrioritization.rawValue)) (differita)")
                        } else {
                            print("✅ Priorità qualità massima già impostata correttamente (differita)")
                        }
                    }
                    
                    if #available(iOS 16.0, *) {
                        // iOS 16+: Configura maxPhotoDimensions in modo sicuro
                        if let camera = self.backCamera {
                            let supportedDimensions = camera.activeFormat.supportedMaxPhotoDimensions
                            if let maxDimensions = supportedDimensions.max(by: { $0.width * $0.height < $1.width * $1.height }) {
                                // Verifica che le dimensioni siano valide prima di impostarle
                                if maxDimensions.width > 0 && maxDimensions.height > 0 {
                                    self.photoOutput.maxPhotoDimensions = maxDimensions
                                    print("✅ Dimensioni foto massime impostate: \(maxDimensions.width)x\(maxDimensions.height) (differito)")
                                } else {
                                    print("⚠️ Dimensioni massime non valide: \(maxDimensions.width)x\(maxDimensions.height)")
                                }
                            } else {
                                print("⚠️ Nessuna dimensione massima supportata trovata")
                            }
                        }
                    } else {
                        // iOS 15 e precedenti: Usa il metodo deprecato
                        if self.photoOutput.isHighResolutionCaptureEnabled {
                            self.photoOutput.isHighResolutionCaptureEnabled = true
                            print("✅ Cattura ad alta risoluzione abilitata")
                        }
                    }
                }
            }
            
            // NUOVO: Configurazione Movie Output per registrazione video
            movieOutput = AVCaptureMovieFileOutput()
            if captureSession.canAddOutput(movieOutput!) {
                captureSession.addOutput(movieOutput!)
                
                // L'input audio NON si aggiunge qui: in modalità Foto il microfono deve restare
                // spento. Lo gestisce updateAudioInputForCurrentMode() quando si passa a Video.

                // Configurazione qualità video
                if let connection = movieOutput!.connection(with: .video) {
                    if connection.isVideoOrientationSupported {
                        connection.videoOrientation = .portrait
                    }
                    if connection.isVideoStabilizationSupported {
                        connection.preferredVideoStabilizationMode = .auto
                    }
                }
                
                print("✅ Movie output configurato per registrazione video")
            } else {
                print("⚠️ Impossibile aggiungere movie output")
            }
            
            // RIMUOVERE: Non ricreare la cameraView qui, è già stata creata sopra con placeholder
            // La cameraView già esiste con le dimensioni corrette e placeholder nero

            // Porta la focusView sempre in primo piano sopra la cameraView (NON crearla qui!)
            if let focusView = self.focusView {
                view.bringSubviewToFront(focusView)
            }

            // Imposta l'orientamento della connessione video in portrait
            if let connection = videoOutput.connection(with: .video) {
                if connection.isVideoOrientationSupported {
                    connection.videoOrientation = .portrait
                }
            }

            // Applica lo zoom appropriato (differito per non rallentare l'avvio)
            DispatchQueue.global(qos: .utility).async { [weak self] in
                guard let self = self else { return }
                self.applyZoomFactor(self.availableZoomFactors[self.currentZoomIndex])
            }

            // NUOVO: Avvio della sessione ottimizzato per massima velocità
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self, let session = self.captureSession else { return }
                
                // Avvio immediato della sessione per ridurre il delay
                session.startRunning()
                
                // Verifica rapida che la sessione sia effettivamente attiva (tempo ridotto)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    if !session.isRunning {
                        print("❌ La sessione camera non si è avviata correttamente")
                        // Secondo tentativo con configurazione ridotta
                        DispatchQueue.global(qos: .userInitiated).async {
                            session.sessionPreset = .medium
                            session.startRunning()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                                print(session.isRunning ? "✅ Camera avviata con preset ridotto" : "❌ Errore critico camera")
                            }
                        }
                    } else {
                        print("✅ Camera avviata velocemente")
                        // NUOVO: Rileva le capacità del dispositivo e configura i megapixel
                        DispatchQueue.main.async { [weak self] in
                            self?.detectAndConfigureDeviceCapabilities()
                            self?.updatePhotoOutputForCurrentMegapixelSetting()
                        }
                    }
                }
            }
        } catch {
            print("⚠️ Error setting up camera: \(error.localizedDescription)")
            handleCameraStartupFailure()
        }

            // Aggiorna l'UI della pillola zoom
            self.updateZoomButtonsLayout()
    }

    /// Ri‑configura la `captureSession` sostituendo l'input video con quello della fotocamera corrente (`isFrontCamera`)
    private func reconfigureSessionForCurrentCamera() {
        guard let session = captureSession else { return }

        // Trova il nuovo dispositivo
        let position: AVCaptureDevice.Position = isFrontCamera ? .front : .back
        guard let newDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else {
            print("❌ Impossibile trovare camera \(position.rawValue)")
            return
        }
        backCamera = newDevice
        
        do {
            let newInput = try AVCaptureDeviceInput(device: newDevice)
            
            session.beginConfiguration()
            // Rimuovi tutti gli input video esistenti
            for input in session.inputs where (input as? AVCaptureDeviceInput)?.device.hasMediaType(.video) == true {
                session.removeInput(input)
            }
            // Aggiungi il nuovo input se possibile
            if session.canAddInput(newInput) {
                session.addInput(newInput)
                
                // NUOVO: Configura 30fps per la nuova camera
                configureCamera30FPS(newDevice)
                
                // NUOVO: Aggiorna le dimensioni massime supportate per la nuova fotocamera
                updatePhotoOutputMaxDimensions(for: newDevice)
            } else {
                print("❌ Impossibile aggiungere il nuovo input camera")
            }
            session.commitConfiguration()
            
            // Aggiorna l'orientamento della connessione video
            if let connection = videoOutput.connection(with: .video),
               connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
        } catch {
            print("❌ Errore creando nuovo input camera: \(error)")
        }
    }

    /// Sostituisce l'input video con `newDevice` senza fermare la sessione.
    private func reconfigureSession(to newDevice: AVCaptureDevice) {
        guard let session = captureSession else { return }
        do {
            let newInput = try AVCaptureDeviceInput(device: newDevice)

            session.beginConfiguration()
            // Rimuovi l'input video corrente
            for input in session.inputs where (input as? AVCaptureDeviceInput)?.device.hasMediaType(.video) == true {
                session.removeInput(input)
            }
            // Aggiungi il nuovo input se possibile
            if session.canAddInput(newInput) {
                session.addInput(newInput)
                backCamera = newDevice
                print("✅ Camera cambiata a: \(newDevice.deviceType.rawValue)")
                
                // NUOVO: Configura 30fps per la nuova camera
                configureCamera30FPS(newDevice)
                
                // NUOVO: Aggiorna le dimensioni massime supportate per la nuova fotocamera
                updatePhotoOutputMaxDimensions(for: newDevice)
                
                // NUOVO: Rileva le capacità della nuova camera e riapplica le impostazioni
                DispatchQueue.main.async { [weak self] in
                    self?.detectAndConfigureDeviceCapabilities()
                    self?.updatePhotoOutputForCurrentMegapixelSetting()
                }
            } else {
                print("❌ Impossibile aggiungere nuovo input video")
            }
            session.commitConfiguration()

            // Mantieni orientamento
            if let connection = videoOutput.connection(with: .video),
               connection.isVideoOrientationSupported {
                connection.videoOrientation = .portrait
            }
        } catch {
            print("❌ Errore switch input camera: \(error)")
        }
    }
    
    /// NUOVO: Aggiorna le dimensioni massime del photoOutput per il dispositivo corrente
    private func updatePhotoOutputMaxDimensions(for device: AVCaptureDevice) {
        if #available(iOS 16.0, *) {
            // Trova le dimensioni massime supportate dal formato attivo della nuova fotocamera
            let supportedDimensions = device.activeFormat.supportedMaxPhotoDimensions
            guard !supportedDimensions.isEmpty else {
                print("⚠️ Nessuna dimensione supportata per \(device.deviceType.rawValue)")
                return
            }
            
            if let maxDimensions = supportedDimensions.max(by: { $0.width * $0.height < $1.width * $1.height }) {
                // Configura sempre per la massima qualità possibile
                photoOutput.maxPhotoDimensions = maxDimensions
                photoOutput.maxPhotoQualityPrioritization = .quality
                
                let maxMP = Double(maxDimensions.width * maxDimensions.height) / 1_000_000
                print("✅ Camera configurata per QUALITÀ MASSIMA: \(maxDimensions.width)x\(maxDimensions.height) (\(String(format: "%.1f", maxMP))MP)")
            } else {
                print("⚠️ Nessuna dimensione massima trovata per \(device.deviceType.rawValue)")
            }
        }
    }
    
    // NUOVO: Crea preview fittizia per il simulatore
    /// NUOVO: Crea una preview per il simulatore con informazioni sul dispositivo
    private func createSimulatorPreview() {
        // Rimuovi la preview precedente se presente
        cameraView?.removeFromSuperview()
        
        // Crea una UIImageView fittizia con un'immagine di placeholder
        let simulatorImageView = UIImageView()
        simulatorImageView.backgroundColor = UIColor.systemGray5
        simulatorImageView.contentMode = .scaleAspectFill
        simulatorImageView.clipsToBounds = true
        
        // Aggiungi testo di placeholder con informazioni dispositivo
        let deviceName = UIDevice.current.name
        let screenSize = UIScreen.main.bounds
        let placeholderLabel = UILabel()
        
        // Mostra informazioni del dispositivo simulato
        let placeholderText = """
        📷 SIMULATORE
        \(deviceName)
        
        🎯 Megapixel disponibili:
        \(availableMegapixels.joined(separator: ", "))
        
        📱 Risoluzione schermo:
        \(Int(screenSize.width)) x \(Int(screenSize.height))
        
        ✅ Opzioni semplificate:
        12MP + 48MP (24MP rimosso)
        """
        
        placeholderLabel.text = placeholderText
        placeholderLabel.textAlignment = .center
        placeholderLabel.numberOfLines = 0
        placeholderLabel.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        placeholderLabel.textColor = UIColor.systemGray
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        simulatorImageView.addSubview(placeholderLabel)
        
        // Centra il testo
        NSLayoutConstraint.activate([
            placeholderLabel.centerXAnchor.constraint(equalTo: simulatorImageView.centerXAnchor),
            placeholderLabel.centerYAnchor.constraint(equalTo: simulatorImageView.centerYAnchor)
        ])
        
        // Posiziona la preview fittizia con le stesse dimensioni della preview reale
        // SIMULATORE: Applica il formato corrente (default 3:4)
        let currentAspectRatio: CGFloat = 4.0 / 3.0   // default 3:4
        let screenWidthLocal = view.bounds.width
        let screenHeightLocal = view.bounds.height
        let safeAreaTop = view.safeAreaLayoutGuide.layoutFrame.minY
        
        var previewWidth: CGFloat
        var previewHeight: CGFloat
        var previewYOffset: CGFloat
        
        // Usa la stessa logica della preview reale
        if currentResolutionIndex == 1 { // 9:16
            let isMax = self.isMaxDevice
            let maxWidth = isMax ? screenWidthLocal * 0.9 * 0.95 : screenWidthLocal * 0.9 * 0.95 // RIDOTTO sui Max
            let maxHeight = isMax ? screenHeightLocal * 0.58 : screenHeightLocal * 0.6 // RIDOTTO sui Max
            previewWidth = maxWidth
            previewHeight = maxWidth / (9.0/16.0)
            if previewHeight > maxHeight {
                previewHeight = maxHeight
                previewWidth = previewHeight * (9.0/16.0)
            }
            // SIMULATORE: Stesso offset della preview reale
            previewYOffset = isMax ? 80 : 70 // SPOSTATA PIÙ IN BASSO (era 60/50)
        } else { // 3:4
            previewWidth = screenWidthLocal * 0.9
            previewHeight = previewWidth / currentAspectRatio
            previewYOffset = isMaxDevice ? 90 : 80
        }
        
        // Adattamenti per dispositivi piccoli (iPhone SE, 8, 7, 6s con bottone Home)
        if screenHeightLocal <= 667 {
            if currentResolutionIndex == 1 { // 9:16 su dispositivi con bottone Home
                // SIMULATORE: INGRANDISCI ANCORA DI PIÙ e SPOSTA PIÙ IN BASSO (come nella preview reale)
                previewWidth *= 1.05  // MOLTO PIÙ GRANDE (era 0.98)
                previewHeight *= 1.05  // MOLTO PIÙ GRANDE (era 0.98)
                previewYOffset = 80  // SPOSTATO MOLTO PIÙ IN BASSO (era 60)
            } else { // 3:4 su dispositivi con bottone Home
                previewWidth *= 1.05  // INGRANDITO (era 0.92)
                previewHeight *= 1.05  // INGRANDITO (era 0.92)
                previewYOffset = 100  // SPOSTATO ANCORA PIÙ IN BASSO (era 70)
            }
        }
        
        let previewY = safeAreaTop + previewYOffset
        let previewFrame = CGRect(x: (screenWidthLocal - previewWidth) / 2,
                                  y: previewY,
                                  width: previewWidth,
                                  height: previewHeight)
        simulatorImageView.frame = previewFrame
        
        view.addSubview(simulatorImageView)
        self.cameraView = simulatorImageView
        
        // Aggiungi gesture per focus (simulato)
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTapToFocus(_:)))
        simulatorImageView.addGestureRecognizer(tapGesture)
        simulatorImageView.isUserInteractionEnabled = true
        
        // NUOVO: Aggiungi gesture per controllo esposizione verticale
        let panGesture = UIPanGestureRecognizer(target: self, action: #selector(handleExposurePan(_:)))
        panGesture.maximumNumberOfTouches = 1
        simulatorImageView.addGestureRecognizer(panGesture)
        
        print("📱 SIMULATORE: Preview fittizia creata - Frame: \(previewFrame)")
    }
    
    // Sostituisci con riferimento al nuovo bottone toggle (se serve in futuro)
    var showFiltersButton: UIButton?



    // MARK: - Delegate frame live
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        autoreleasepool {
            guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
            
            var processedImage: CIImage = ciImage

            // Aggiorna la visibilità del previewLayer solo quando cambia, non a ogni frame
            let shouldHidePreviewLayer = isApplyingLUT
            if shouldHidePreviewLayer != lastPreviewLayerHidden {
                lastPreviewLayerHidden = shouldHidePreviewLayer
                DispatchQueue.main.async { [weak self] in
                    self?.previewLayer?.isHidden = shouldHidePreviewLayer
                }
            }
            
            // Se la camera è frontale, applica SEMPRE il flip orizzontale per la preview (sia con che senza filtro)
            if isFrontCamera {
                processedImage = processedImage.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -processedImage.extent.width, y: 0))
            }

            // Applica filtro solo se il nome filtro è valido
            if isApplyingLUT, let filterName = cameraSelectedFilterName, !filterName.isEmpty {
                processedImage = applyFilter(named: filterName, to: processedImage)
            }
            
            // MARK: - NEW Film Grain System Integration
            // Applica la grana cinematografica all'immagine processata
            if filmGrainIntensity > 0.01 {
                processedImage = applyFilmGrainToFrame(processedImage)
            }
            
            // Salva una copia dell'immagine finale (con grana) per la registrazione video
            let imageForVideo = processedImage
            
            // Se stiamo registrando video, scrivi il frame con grana già applicata
            if isRecordingVideo && currentVideoURL != nil {
                writeVideoFrame(processedImage: imageForVideo, originalSampleBuffer: sampleBuffer)
            }

            autoreleasepool {
                guard let cgImage = self.ciContext.createCGImage(processedImage, from: processedImage.extent) else { return }
                let frameImage = UIImage(cgImage: cgImage)

                DispatchQueue.main.async { [weak self] in
                    self?.cameraView?.image = frameImage
                }
            }
        }
    }

    private func applyFilter(named filterName: String, to ciImage: CIImage) -> CIImage {
        // Percorso veloce: grafo CIImage puro, nessun render intermedio (vedi FramePipeline)
        if framePipeline.supportsFilter(named: filterName) {
            return framePipeline.applyFilter(named: filterName, intensity: cameraFilterIntensity, to: ciImage)
        }
        return applyFilterViaFilterManager(named: filterName, to: ciImage)
    }

    /// Vecchio percorso (3 render e passaggi UIImage): resta solo per filtri senza una
    /// ricetta in `CameraFilmLook`. Oggi tutti i filtri della fotocamera ce l'hanno.
    private func applyFilterViaFilterManager(named filterName: String, to ciImage: CIImage) -> CIImage {
        let context = CIContext()
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else {
            print("❌ Impossibile creare CGImage da CIImage per filtro \(filterName)")
            return ciImage
        }
        let tempUIImage = UIImage(cgImage: cgImage)
        guard let filteredUIImage = FilterManager.shared.applyFilter(named: filterName, to: tempUIImage) else {
            return ciImage
        }
        // Blend manuale: output = original * (1 - intensity) + filtered * intensity
        let resultCIImage = filteredUIImage.ciImage ?? CIImage(cgImage: filteredUIImage.cgImage!)
        let outputImage = createBlendedImage(original: ciImage, filtered: resultCIImage, intensity: cameraFilterIntensity) ?? resultCIImage
        return outputImage
    }

    // NUOVO: Metodo per scrivere frame video con filtri applicati
    // MARK: - Video Frame Writing (Corrected)
    private var lastVideoTimestamp: CMTime = CMTime.zero
    private var videoFrameCount: Int64 = 0
    private var videoRecordingStartTimestamp: CMTime = CMTime.zero
    
    private func writeVideoFrame(processedImage: CIImage, originalSampleBuffer: CMSampleBuffer) {
        guard let assetWriter = assetWriter,
              let assetWriterVideoInput = assetWriterVideoInput,
              let pixelBufferAdaptor = assetWriterInputPixelBufferAdaptor,
              assetWriter.status == .writing else {
            return
        }
        
        // CORREZIONE FPS COSTANTI: Forza timestamp perfettamente uniformi a 30fps
        let timestamp = CMTime(value: Int64(videoFrameCount), timescale: 30)
        
        // Se è il primo frame, salva il timestamp di inizio per riferimento
        if videoFrameCount == 0 {
            let originalTimestamp = CMSampleBufferGetPresentationTimeStamp(originalSampleBuffer)
            videoRecordingStartTimestamp = originalTimestamp
        }
        
        videoFrameCount += 1
        
        videoWritingQueue.async { [weak self] in
            guard let self = self else { return }
            
            if assetWriterVideoInput.isReadyForMoreMediaData {
                // L'immagine arriva già con grana applicata se necessaria
                let finalProcessedImage = processedImage
                
                // Crea pixel buffer
                var pixelBuffer: CVPixelBuffer?
                
                guard let outputSettings = assetWriterVideoInput.outputSettings,
                      let videoWidth = outputSettings[AVVideoWidthKey] as? Int,
                      let videoHeight = outputSettings[AVVideoHeightKey] as? Int else {
                    return
                }
                
                let pixelBufferAttributes: [String: Any] = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                    kCVPixelBufferWidthKey as String: videoWidth,
                    kCVPixelBufferHeightKey as String: videoHeight,
                    kCVPixelBufferIOSurfacePropertiesKey as String: [:]
                ]
                
                let result = CVPixelBufferCreate(
                    kCFAllocatorDefault,
                    videoWidth,
                    videoHeight,
                    kCVPixelFormatType_32BGRA,
                    pixelBufferAttributes as CFDictionary,
                    &pixelBuffer
                )
                
                guard result == kCVReturnSuccess, let buffer = pixelBuffer else {
                    return
                }
                
                // Pulisci il buffer
                CVPixelBufferLockBaseAddress(buffer, CVPixelBufferLockFlags(rawValue: 0))
                let bufferWidth = CVPixelBufferGetWidth(buffer)
                let bufferHeight = CVPixelBufferGetHeight(buffer)
                let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
                
                if let baseAddress = CVPixelBufferGetBaseAddress(buffer) {
                    memset(baseAddress, 0, bytesPerRow * bufferHeight)
                }
                CVPixelBufferUnlockBaseAddress(buffer, CVPixelBufferLockFlags(rawValue: 0))
                
                // CORRETTO: Scala l'immagine mantenendo aspect ratio e cropping se necessario
                let targetSize = CGSize(width: bufferWidth, height: bufferHeight)
                let sourceSize = finalProcessedImage.extent.size
                
                // Calcola il crop per mantenere l'aspect ratio del video
                let targetAspect = targetSize.width / targetSize.height
                let sourceAspect = sourceSize.width / sourceSize.height
                
                let croppedImage: CIImage
                if abs(sourceAspect - targetAspect) < 0.01 {
                    // Aspect ratio già corretto
                    croppedImage = finalProcessedImage
                } else if sourceAspect > targetAspect {
                    // Sorgente più larga, croppa ai lati
                    let newWidth = sourceSize.height * targetAspect
                    let offsetX = (sourceSize.width - newWidth) / 2
                    let cropRect = CGRect(x: finalProcessedImage.extent.minX + offsetX, 
                                        y: finalProcessedImage.extent.minY, 
                                        width: newWidth, 
                                        height: sourceSize.height)
                    croppedImage = finalProcessedImage.cropped(to: cropRect)
                } else {
                    // Sorgente più alta, croppa sopra/sotto
                    let newHeight = sourceSize.width / targetAspect
                    let offsetY = (sourceSize.height - newHeight) / 2
                    let cropRect = CGRect(x: finalProcessedImage.extent.minX, 
                                        y: finalProcessedImage.extent.minY + offsetY, 
                                        width: sourceSize.width, 
                                        height: newHeight)
                    croppedImage = finalProcessedImage.cropped(to: cropRect)
                }
                
                // Scala al target size
                let scaleX = targetSize.width / croppedImage.extent.width
                let scaleY = targetSize.height / croppedImage.extent.height
                
                let transform = CGAffineTransform.identity
                    .scaledBy(x: scaleX, y: scaleY)
                    .translatedBy(x: -croppedImage.extent.minX, y: -croppedImage.extent.minY)
                
                let finalImage = croppedImage.transformed(by: transform)
                
                // Renderizza
                let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
                let renderBounds = CGRect(origin: .zero, size: targetSize)
                
                self.ciContext.render(finalImage, to: buffer, bounds: renderBounds, colorSpace: colorSpace)
                
                // CORREZIONE: Scrivi con timestamp incrementale
                let success = pixelBufferAdaptor.append(buffer, withPresentationTime: timestamp)
                
                if !success {
                    print("❌ Errore scrittura frame \(self.videoFrameCount)")
                }
            }
        }
    }

    // MARK: - Capture photo  
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        Task { @MainActor in
            // Converti a main thread usando Task moderna
            
            if let error = error {
                print("❌ Errore catturando la foto: \(error)")
                self.isCapturingPhoto = false
                self.restoreCaptureButtonState()
                return
            }

            guard let photoData = photo.fileDataRepresentation(),
                  let uiImage = UIImage(data: photoData) else {
                print("❌ Impossibile convertire i dati della foto")
                self.isCapturingPhoto = false
                self.restoreCaptureButtonState()
                return
            }

            print("📷 DEBUG Foto catturata:")
            print("   📐 Dimensioni originali: \(uiImage.size)")
            print("   🔄 Orientamento originale: \(uiImage.imageOrientation.rawValue)")

            var finalImage = uiImage

            // CORRETTO: Gestione orientamento per entrambe le fotocamere
            if self.isFrontCamera {
            // Per la camera frontale, prima normalizza l'orientamento poi applica flip orizzontale
            finalImage = normalizeImageOrientation(uiImage)
            
            if let cgImage = finalImage.cgImage {
                let ciImage = CIImage(cgImage: cgImage)
                // Flip orizzontale per effetto specchio
                let flipped = ciImage.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -ciImage.extent.width, y: 0))
                if let flippedCG = CIContext().createCGImage(flipped, from: flipped.extent) {
                    finalImage = UIImage(cgImage: flippedCG, scale: finalImage.scale, orientation: .up)
                }
            }
        } else {
            // Per la camera posteriore, normalizza l'orientamento 
            finalImage = normalizeImageOrientation(uiImage)
        }

        // CORRETTO: Applica SOLO il crop per la risoluzione selezionata
        finalImage = cropPhotoForCurrentResolution(finalImage)
        
        print("📷 DEBUG Dopo elaborazione:")
        print("   📐 Dimensioni finali: \(finalImage.size)")
        print("   🔄 Orientamento finale: \(finalImage.imageOrientation.rawValue)")

        // Applica il filtro solo se il nome filtro è valido
        if self.isApplyingLUT, let filterName = self.cameraSelectedFilterName, !filterName.isEmpty {
            guard let ciImage = CIImage(image: finalImage) else {
                self.capturedPhotoImage = finalImage
                self.isCapturingPhoto = false
                self.restoreCaptureButtonState()
                self.showPhotoPreviewOverlay()
                return
            }
            let filteredCIImage = self.applyFilter(named: filterName, to: ciImage)
            if let cgImage = self.ciContext.createCGImage(filteredCIImage, from: filteredCIImage.extent) {
                finalImage = UIImage(cgImage: cgImage, scale: finalImage.scale, orientation: finalImage.imageOrientation)
            }
        }

        // OPTIMIZED: Processing in background per ridurre ritardo dell'UI
        if self.filmGrainIntensity > 0.01 {
            // Mostra subito il preview senza grana per responsività,
            // ma "Salva" resta disabilitato finché la grana non è applicata.
            let processingID = UUID()
            self.pendingPhotoProcessingID = processingID
            self.capturedPhotoImage = finalImage
            self.isCapturingPhoto = false
            self.restoreCaptureButtonState()
            self.showPhotoPreviewOverlay()
            self.savePhotoActionButton?.isEnabled = false
            
            // Applica la grana in background
            DispatchQueue.global(qos: .userInitiated).async {
                let grainedImage = self.applyFilmGrainToPhoto(finalImage)
                DispatchQueue.main.async {
                    // Ignora il risultato se nel frattempo la foto è stata scartata o salvata
                    guard self.pendingPhotoProcessingID == processingID else { return }
                    self.pendingPhotoProcessingID = nil
                    self.capturedPhotoImage = grainedImage
                    self.photoPreviewImageView?.image = grainedImage
                    self.savePhotoActionButton?.isEnabled = true
                }
            }
        } else {
            // Nessuna grana - mostra immediatamente
            self.pendingPhotoProcessingID = nil
            self.capturedPhotoImage = finalImage
            self.isCapturingPhoto = false
            self.restoreCaptureButtonState()
            self.showPhotoPreviewOverlay()
        }
        }
    }
    
    // NUOVO: Helper per ripristinare lo stato del bottone di scatto
    private func restoreCaptureButtonState() {
        // Animazione fluida per ripristinare lo stato del bottone
        UIView.animate(withDuration: 0.2, animations: {
            self.captureButton?.alpha = 1.0
        }) { _ in
            self.captureButton?.isUserInteractionEnabled = true
        }
    }
    
    // 2️⃣: Sostituisci *tutta* la tua showPhotoPreviewOverlay() con questa
    private func showPhotoPreviewOverlay() {
        guard let capturedImage = capturedPhotoImage else { return }

        // NUOVO: Nascondi completamente la camera live per evitare interferenze visive
        hideCameraLiveView()

        // Overlay sfondo - COMPLETAMENTE OPACO per nascondere la camera live
        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = UIColor.black // CORRETTO: Completamente opaco
        overlay.alpha = 0
        overlay.tag = 8888 // Tag per identificare l'overlay
        view.addSubview(overlay)
        photoPreviewOverlay = overlay

        // NUOVO: Usa UIScrollView per zoom naturale come nell'app Foto di iOS
        let scrollView = UIScrollView()
        scrollView.delegate = self
        scrollView.minimumZoomScale = 1.0
        scrollView.maximumZoomScale = 4.0
        scrollView.zoomScale = 1.0
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.backgroundColor = UIColor.clear
        scrollView.layer.cornerRadius = 20
        scrollView.clipsToBounds = true
        scrollView.layer.borderWidth = 2
        scrollView.layer.borderColor = UIColor.white.withAlphaComponent(0.3).cgColor

        // NUOVO: Se siamo in formato 9:16, usa le stesse dimensioni della camera preview (come nei video)
        let is916Format = currentResolutionIndex == 1
        
        let scrollViewFrame: CGRect
        let targetSize: (w: CGFloat, h: CGFloat)
        
        if is916Format {
            // Usa la stessa logica di calculateCameraViewFrame per dimensioni identiche alla camera preview
            let aspectRatio: CGFloat = 9.0/16.0
            let cameraFrame = calculateCameraViewFrame(for: aspectRatio)
            scrollViewFrame = cameraFrame
            targetSize = (cameraFrame.width, cameraFrame.height)
            
            print("📸 Preview foto formato 9:16 - Dimensioni camera: \(Int(targetSize.w))x\(Int(targetSize.h))")
        } else {
            // Usa il layout tradizionale per altri formati
            let maxWidth  = view.bounds.width  * 0.9
            let maxHeight = view.bounds.height * 0.6
            let aspectImg = capturedImage.size.width / capturedImage.size.height

            let calculatedSize: (w: CGFloat, h: CGFloat) = {
                if aspectImg > maxWidth / maxHeight {          // troppo larga
                    let w = maxWidth
                    return (w, w / aspectImg)
                } else {                                      // troppo alta
                    let h = maxHeight
                    return (h * aspectImg, h)
                }
            }()

            // Posiziona il ScrollView con layout tradizionale
            let isMax = self.isMaxDevice
            let previewYOffset: CGFloat = isMax ? -60 : -50
            scrollViewFrame = CGRect(
                x: (view.bounds.width  - calculatedSize.w) / 2,
                y: (view.bounds.height - calculatedSize.h) / 2 + previewYOffset,
                width:  calculatedSize.w,
                height: calculatedSize.h
            )
            targetSize = calculatedSize
        }

        // Posiziona il ScrollView
        scrollView.frame = scrollViewFrame

        // ImageView che va dentro il ScrollView
        let imageView = UIImageView(frame: CGRect(x: 0, y: 0, width: targetSize.w, height: targetSize.h))
        imageView.image = capturedImage
        
        // NUOVO: Usa scaleAspectFill per formato 9:16 (come camera preview), scaleAspectFit per altri
        if is916Format {
            imageView.contentMode = .scaleAspectFill  // Usa scaleAspectFill come la camera preview
            imageView.clipsToBounds = true
        } else {
            imageView.contentMode = .scaleAspectFit   // Layout tradizionale
        }
        
        imageView.isUserInteractionEnabled = true
        
        // Aggiungi l'ImageView al ScrollView
        scrollView.addSubview(imageView)
        scrollView.contentSize = imageView.frame.size
        
        // Aggiungi il ScrollView all'overlay
        overlay.addSubview(scrollView)
        
        // Salva i riferimenti
        photoPreviewImageView = imageView
        previewInitialCenter = scrollView.center
        previewCurrentZoom = 1.0

        // NUOVO: Aggiungi doppio tap al ScrollView per zoom automatico
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleScrollViewDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)

        // --- Bottoni circolari ---
        let buttonSize: CGFloat = 80
        let buttonsY = view.bounds.height - 150
        let spacing  = view.bounds.width * 0.25

        // Scarta
        let discardButton = UIButton(type: .system)
        discardButton.frame = CGRect(
            x: (view.bounds.width / 2) - spacing - (buttonSize / 2),
            y: buttonsY,
            width: buttonSize,
            height: buttonSize
        )
        configureCircularButton(discardButton,
                            iconName: "xmark",
                            selector: #selector(discardPhotoFromPreview))
        discardButton.transform = CGAffineTransform(translationX: 0, y: 100)
        overlay.addSubview(discardButton)
        self.discardPhotoButton = discardButton

        // Salva
        let saveButton = UIButton(type: .system)
        saveButton.frame = CGRect(
            x: (view.bounds.width / 2) + spacing - (buttonSize / 2),
            y: buttonsY,
            width: buttonSize,
            height: buttonSize
        )
        configureCircularButton(saveButton,
                            iconName: "checkmark",
                            selector: #selector(savePhotoFromPreview))
    saveButton.transform = CGAffineTransform(translationX: 0, y: 100)
    overlay.addSubview(saveButton)
    self.savePhotoActionButton = saveButton

    // Animazione di entrata
    UIView.animate(withDuration: 0.3,
                   delay: 0,
                   options: [.curveEaseOut],
                   animations: {
        overlay.alpha = 1
        imageView.transform = .identity
        saveButton.transform = .identity
        discardButton.transform = .identity
    }) { _ in
        // allinea preview & bottoni all’orientamento attuale
        self.deviceOrientationDidChange()
    }

    // Nascondi altri controlli
    self.captureButton?.isHidden = true
    self.switchCameraButton?.isHidden = true
    self.backButton?.isHidden = true
    self.menuButton?.isHidden = true
    self.zoomContainerView?.isHidden = true
    self.showFiltersButton?.isHidden = true
    self.recordingTimePill?.isHidden = true
    
    // NUOVO: Nascondi anche la barra dei filtri se è visibile
    if let filtersBarView = self.cameraFiltersBarHostingController?.view, !filtersBarView.isHidden {
        hideCameraFilterBar()
    }
    
    // MARK: - NEW Film Grain System Integration
    // Nascondi i controlli Film Grain se sono visibili
    if isFilmGrainControlsVisible {
        hideFilmGrainControls()
    }
    
    // OLD GRAIN SYSTEM: Hide grain indicators removed
    /*
    if let grainContainer = grainContainer, !grainContainer.isHidden {
        grainContainer.isHidden = true
        grainContainer.alpha = 0.0
    }
    */
    }

// 3️⃣: Helper per configurare i bottoni
private func configureCircularButton(_ button: UIButton,
                                     iconName: String,
                                     selector: Selector) {
    button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25) // RIPRISTINATO: colore MOYA
    button.layer.cornerRadius = button.bounds.width / 2
    button.layer.shadowColor   = UIColor.black.cgColor
    button.layer.shadowOffset  = CGSize(width: 0, height: 3)
    button.layer.shadowRadius  = 8
    button.layer.shadowOpacity = 0.3

    let icon = UIImage(systemName: iconName,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 22,
            weight: .semibold))
    button.setImage(icon, for: .normal)
    button.tintColor = .white // Cambiato da .black a .white per contrasto
    button.addTarget(self, action: selector, for: .touchUpInside)
}

// 4️⃣: Handlers per zoom fluido e naturale nella preview

// MARK: - UIScrollViewDelegate continuato
func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
    // Aggiorna il bordo alla fine dello zoom
    updatePreviewBorder(for: photoPreviewImageView)
}

@objc private func handleScrollViewDoubleTap(_ gesture: UITapGestureRecognizer) {
    guard let scrollView = gesture.view as? UIScrollView else { return }
    
    if scrollView.zoomScale > 1.0 {
        // Zoom out
        scrollView.setZoomScale(1.0, animated: true)
    } else {
        // Zoom in al punto tappato
        let tapPoint = gesture.location(in: scrollView)
        let zoomScale: CGFloat = 2.5
        let zoomRect = CGRect(
            x: tapPoint.x - (scrollView.frame.width / (2 * zoomScale)),
            y: tapPoint.y - (scrollView.frame.height / (2 * zoomScale)),
            width: scrollView.frame.width / zoomScale,
            height: scrollView.frame.height / zoomScale
        )
        scrollView.zoom(to: zoomRect, animated: true)
    }
}

// MARK: - UIScrollViewDelegate
func viewForZooming(in scrollView: UIScrollView) -> UIView? {
    return photoPreviewImageView
}

func scrollViewDidZoom(_ scrollView: UIScrollView) {
    previewCurrentZoom = scrollView.zoomScale
    updatePreviewBorder(for: photoPreviewImageView)
}

// Helper per aggiornare il bordo dinamicamente
    private func updatePreviewBorder(for imageView: UIImageView?) {
        guard let imageView = imageView else { return }
    
    // Trova il parent ScrollView
    guard let scrollView = imageView.superview as? UIScrollView else { return }
    
    let borderAlpha: CGFloat = previewCurrentZoom > 1.2 ? 0.6 : 0.3
    let borderWidth: CGFloat = previewCurrentZoom > 1.5 ? 3.0 : 2.0
    
    UIView.animate(withDuration: 0.2) {
        scrollView.layer.borderColor = UIColor.white.withAlphaComponent(borderAlpha).cgColor
        scrollView.layer.borderWidth = borderWidth
        }
    }

    private func normalizedFocusPoint(for tapLocation: CGPoint, in previewView: UIView) -> CGPoint {
        let bounds = previewView.bounds
        guard bounds.width > 0, bounds.height > 0 else {
            return CGPoint(x: 0.5, y: 0.5)
        }

        let defaultPoint = CGPoint(
            x: min(max(tapLocation.x / bounds.width, 0), 1),
            y: min(max(tapLocation.y / bounds.height, 0), 1)
        )

        guard let imageView = previewView as? UIImageView,
              let image = imageView.image else {
            return defaultPoint
        }

        let imageSize = image.size
        guard imageSize.width > 0, imageSize.height > 0 else {
            return defaultPoint
        }

        let widthScale = bounds.width / imageSize.width
        let heightScale = bounds.height / imageSize.height

        let scale: CGFloat
        switch imageView.contentMode {
        case .scaleAspectFit:
            scale = min(widthScale, heightScale)
        case .scaleAspectFill:
            scale = max(widthScale, heightScale)
        default:
            return defaultPoint
        }

        let scaledImageWidth = imageSize.width * scale
        let scaledImageHeight = imageSize.height * scale
        let xOffset = (scaledImageWidth - bounds.width) / 2
        let yOffset = (scaledImageHeight - bounds.height) / 2

        var normalizedX = (tapLocation.x + xOffset) / scaledImageWidth
        let normalizedY = (tapLocation.y + yOffset) / scaledImageHeight

        if isFrontCamera {
            normalizedX = 1 - normalizedX
        }

        return CGPoint(
            x: min(max(normalizedX, 0), 1),
            y: min(max(normalizedY, 0), 1)
        )
    }

    private func currentCaptureDevice() -> AVCaptureDevice? {
        let videoInput = captureSession?.inputs
            .compactMap { $0 as? AVCaptureDeviceInput }
            .first { $0.device.hasMediaType(.video) }

        return videoInput?.device ?? backCamera
    }

    // Helper per mantenere l'immagine nei limiti visibili
    private func constrainPreviewCenter(_ center: CGPoint, for imageView: UIImageView) -> CGPoint {
    guard let superview = imageView.superview else { return center }
    
    // CORRETTO: Usa le dimensioni originali dell'imageView per calcoli più precisi
    let originalImageFrame = imageView.frame
    let superBounds = superview.bounds
    
    // Calcola le dimensioni effettive dell'immagine ingrandita
    let scaledWidth = originalImageFrame.width * previewCurrentZoom
    let scaledHeight = originalImageFrame.height * previewCurrentZoom
    
    // Se l'immagine è più piccola dello schermo, mantienila centrata
    guard scaledWidth > superBounds.width || scaledHeight > superBounds.height else {
        return previewInitialCenter
    }
    
    // Calcola i limiti per impedire che l'immagine esca dallo schermo
    let minX = superBounds.minX + scaledWidth / 2
    let maxX = superBounds.maxX - scaledWidth / 2
    let minY = superBounds.minY + scaledHeight / 2
    let maxY = superBounds.maxY - scaledHeight / 2
    
    // Applica i vincoli con margini di sicurezza
    let constrainedX = scaledWidth <= superBounds.width ? previewInitialCenter.x : min(max(center.x, minX), maxX)
    let constrainedY = scaledHeight <= superBounds.height ? previewInitialCenter.y : min(max(center.y, minY), maxY)
    
    return CGPoint(x: constrainedX, y: constrainedY)
}

// Anima l'immagine verso una posizione valida
private func animatePreviewToValidPosition(_ imageView: UIImageView) {
    let validCenter = constrainPreviewCenter(imageView.center, for: imageView)
    
    // Solo se necessario, anima verso la posizione valida
    if imageView.center != validCenter {
        UIView.animate(
            withDuration: 0.3,
            delay: 0,
            usingSpringWithDamping: 0.8,
            initialSpringVelocity: 0.3,
            options: [.allowUserInteraction, .curveEaseOut],
            animations: {
                imageView.center = validCenter
            }
        )
    }
}

    // NUOVO: Metodo per croppare la foto in modo che corrisponda alla preview
    private func cropPhotoToMatchPreview(_ image: UIImage) -> UIImage {
        // Calcola le dimensioni della preview
        let previewAspect: CGFloat = 4.0 / 3.0 // width / height della preview
        
        let imageSize = image.size
        let imageAspect = imageSize.width / imageSize.height
        
        // Prima applica il crop per il rapporto d'aspetto della preview SOLAMENTE
        var cropRect: CGRect
        
        if imageAspect > previewAspect {
            // L'immagine è più larga della preview - croppa i lati
            let targetWidth = imageSize.height * previewAspect
            let cropX = (imageSize.width - targetWidth) / 2
            cropRect = CGRect(x: cropX, y: 0, width: targetWidth, height: imageSize.height)
        } else {
            // L'immagine è più alta della preview - croppa sopra e sotto
            let targetHeight = imageSize.width / previewAspect
            let cropY = (imageSize.height - targetHeight) / 2
            cropRect = CGRect(x: 0, y: cropY, width: imageSize.width, height: targetHeight)
        }
        
        print("🔍 DEBUG Crop: Applicando solo crop aspetto 4:3, crop: \(cropRect)")
        
        // Applica il crop finale
        guard let cgImage = image.cgImage?.cropping(to: cropRect) else {
            print("⚠️ Impossibile applicare crop alla foto")
            return image
        }
        
        let croppedImage = UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        print("✅ Foto croppata per corrispondere alla preview (solo aspetto 3:4)")
        return croppedImage
    }

    // NUOVO: Metodo per croppare la foto in base alla risoluzione selezionata con ottimizzazione qualità
    private func cropPhotoForCurrentResolution(_ image: UIImage) -> UIImage {
        let imageSize = image.size
        let imageAspect = imageSize.width / imageSize.height
        
        var targetAspect: CGFloat
        var cropRect: CGRect
        var resolutionLabel: String
        
        // Determina l'aspect ratio target e la strategia di crop per massima risoluzione
        switch currentResolutionIndex {
        case 0: // 3:4 (12MP) - Portrait format
            targetAspect = 3.0 / 4.0  // 0.75 - più alto che largo (portrait)
            resolutionLabel = "3:4 (12MP)"
        case 1: // 9:16 - Portrait video format (OTTIMIZZATO per massima risoluzione)
            targetAspect = 9.0 / 16.0 // 0.5625 - molto più alto che largo (portrait)
            resolutionLabel = "9:16 (Max Quality)"
        default:
            targetAspect = 3.0 / 4.0
            resolutionLabel = "3:4 (12MP)"
        }
        
        // CORREZIONE: Usa una tolleranza per evitare crop inutili su aspect ratio molto simili
        let tolerance: CGFloat = 0.01
        if abs(imageAspect - targetAspect) < tolerance {
            print("🔍 DEBUG Crop: Aspect ratio già corretto (diff: \(abs(imageAspect - targetAspect)))")
            return image
        }
        
        // Calcola il crop necessario ottimizzando per massima risoluzione
        if imageAspect > targetAspect {
            // L'immagine è più larga del target - croppa i lati mantenendo massima altezza
            let targetWidth = imageSize.height * targetAspect
            let cropX = (imageSize.width - targetWidth) / 2
            cropRect = CGRect(x: cropX, y: 0, width: targetWidth, height: imageSize.height)
        } else {
            // L'immagine è più alta del target - croppa sopra e sotto mantenendo massima larghezza
            let targetHeight = imageSize.width / targetAspect
            let cropY = (imageSize.height - targetHeight) / 2
            cropRect = CGRect(x: 0, y: cropY, width: imageSize.width, height: targetHeight)
        }
        
        // NUOVO: Calcola la risoluzione finale in megapixel
        let finalWidth = cropRect.width
        let finalHeight = cropRect.height
        let finalMegapixels = (finalWidth * finalHeight) / 1_000_000
        let selectedMegapixel = availableMegapixels[currentMegapixelIndex]
        
        print("🔍 DEBUG Crop \(resolutionLabel) (\(selectedMegapixel)):")
        print("   📐 Originale: \(Int(imageSize.width))x\(Int(imageSize.height)) (\(String(format: "%.1f", (imageSize.width * imageSize.height) / 1_000_000))MP)")
        print("   📐 Finale: \(Int(finalWidth))x\(Int(finalHeight)) (\(String(format: "%.1f", finalMegapixels))MP)")
        print("   🎯 AspectRatio: \(String(format: "%.3f", imageAspect)) → \(String(format: "%.3f", targetAspect))")
        print("   📍 CropRect: \(cropRect)")
        
        // Applica il crop
        guard let cgImage = image.cgImage?.cropping(to: cropRect) else {
            print("⚠️ Impossibile applicare crop alla foto per risoluzione")
            return image
        }
        
        let croppedImage = UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        print("✅ Foto croppata per \(resolutionLabel) - Risoluzione finale: \(String(format: "%.1f", finalMegapixels))MP")
        return croppedImage
    }

    @objc func handleTapToFocus(_ gesture: UITapGestureRecognizer) {
        guard let tappedView = gesture.view else { return }
        let localPoint = gesture.location(in: tappedView)
        let convertedPoint = tappedView.convert(localPoint, to: self.view)
        guard let device = currentCaptureDevice() else { return }

        let focusPoint = normalizedFocusPoint(for: localPoint, in: tappedView)

        // Mostra il quadrato giallo
        if let focusView = self.focusView {
            focusView.center = convertedPoint
            focusView.alpha = 1.0
            focusView.isHidden = false

            // Animazione più leggera per non far percepire scatti al tap
            UIView.animate(withDuration: 0.10, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: {
                focusView.transform = CGAffineTransform(scaleX: 1.08, y: 1.08)
            }) { _ in
                UIView.animate(withDuration: 0.14, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: {
                    focusView.transform = .identity
                }) { _ in
                    UIView.animate(withDuration: 0.25, delay: 0.55, options: [.curveEaseOut, .allowUserInteraction], animations: {
                        focusView.alpha = 0
                    }, completion: { _ in
                        focusView.isHidden = true
                    })
                }
            }
        }

        // NUOVO: Attiva il focus e permetti controllo esposizione
        isFocusActive = true
        focusActiveTimer?.invalidate()
        focusActiveTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: false) { [weak self] _ in
            self?.isFocusActive = false
            print("📸 Focus disattivato - controllo esposizione non più disponibile")
        }

        cameraConfigurationQueue.async { [weak self] in
            guard let self = self else { return }

            do {
                try device.lockForConfiguration()

                if device.isFocusPointOfInterestSupported {
                    device.focusPointOfInterest = focusPoint
                    if device.isFocusModeSupported(.autoFocus) {
                        device.focusMode = .autoFocus
                    } else if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                }

                if device.isExposurePointOfInterestSupported {
                    device.exposurePointOfInterest = focusPoint
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    } else if device.isExposureModeSupported(.autoExpose) {
                        device.exposureMode = .autoExpose
                    }
                }

                device.isSubjectAreaChangeMonitoringEnabled = true
                device.unlockForConfiguration()
            } catch {
                // Errore nella configurazione focus/exposure - fail silently
            }

            print("📸 Focus attivato su punto: \(localPoint) -> normalized: \(focusPoint) - Controllo esposizione disponibile per 3 secondi")
        }

    }

    @objc func handleExposurePan(_ gesture: UIPanGestureRecognizer) {
        guard let device = backCamera else { return }
        
        // NUOVO: Verifica che il focus sia attivo prima di permettere il controllo esposizione
        guard isFocusActive else { 
            print("📸 Controllo esposizione ignorato - devi prima toccare per il focus")
            return 
        }
        
        let translation = gesture.translation(in: cameraView)
        
        switch gesture.state {
        case .began:
            // MIGLIORATO: Verifica che sia un movimento prevalentemente verticale
            let velocity = gesture.velocity(in: cameraView)
            guard abs(velocity.y) > abs(velocity.x) * 1.5 else { return } // Solo se movimento verticale
            
            // CORRETTO: Converte l'esposizione reale della camera al valore dello slider (0-10) con inversione
            let realExposure = device.exposureTargetBias
            let sliderValue = (realExposure + 2.0) * 2.5 // Converte da [-2,2] a [0,10]
            exposurePanStartValue = 10.0 - sliderValue // Inverti per corrispondere alla logica dello slider
            
            // MIGLIORATO: Animazione di entrata più fluida per la barra esposizione
            if let slider = self.exposureSlider,
               let label = self.exposureValueLabel,
               let bar = self.exposureBar,
               let icon = self.exposureIcon {
                
                // Posiziona la barra fissa sulla destra della preview
                guard let cameraView = self.cameraView else { return }
                let barHeight: CGFloat = 150
                let barX = cameraView.frame.maxX - 50 // Aumentato leggermente per migliore visibilità
                let barY = cameraView.center.y - (barHeight / 2)
                bar.frame = CGRect(x: barX, y: barY, width: 50, height: barHeight)
                
                // Configurazione iniziale
                slider.value = exposurePanStartValue
                lastExposureTargetBias = realExposure
                label.text = ""
                label.isHidden = true
                
                // MIGLIORATO: Animazione di entrata fluida
                bar.alpha = 0.0
                bar.isHidden = false
                slider.isHidden = false
                icon.isHidden = false
                
                // Porta in primo piano
                view.bringSubviewToFront(bar)
                view.bringSubviewToFront(slider)
                view.bringSubviewToFront(label)
                view.bringSubviewToFront(icon)
                
                UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [], animations: {
                    bar.alpha = 1.0
                })
            }
            updateExposureUI()
            
        case .changed:
            // MIGLIORATO: Sensibilità migliorata per controllo più preciso
            let sensitivity: CGFloat = 25.0 // Ridotto per maggiore precisione
            let delta = Float(translation.y / sensitivity) * 2.5
            var newSliderValue = exposurePanStartValue + delta
            newSliderValue = min(max(newSliderValue, 0.0), 10.0)
            
            // CORRETTO: Usa la stessa logica di inversione
            let invertedValue = 10.0 - newSliderValue
            let realExposureValue = (invertedValue - 5.0) / 2.5
            
            exposureSlider?.value = newSliderValue
            
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(realExposureValue, completionHandler: nil)
                lastExposureTargetBias = realExposureValue
                device.unlockForConfiguration()
            } catch {
                print("❌ Impossibile regolare esposizione: \(error)")
            }
            updateExposureUI()
            
        case .ended, .cancelled, .failed:
            // MIGLIORATO: Animazione di uscita fluida con delay
            UIView.animate(withDuration: 0.3, delay: 1.5, options: [], animations: {
                self.exposureBar?.alpha = 0.0
            }, completion: { _ in
                self.exposureBar?.isHidden = true
                self.exposureSlider?.isHidden = true
                self.exposureValueLabel?.isHidden = true
                self.exposureIcon?.isHidden = true
            })
            
        default:
            break
        }
    }

    @objc func exposureSliderChanged(_ sender: UISlider) {
        guard let device = backCamera else { return }
        // CORRETTO: Inverti la direzione per comportamento intuitivo (su = più luminoso, giù = più scuro)
        let invertedValue = 10.0 - sender.value
        // Converte dal range dello slider (0-10) al range reale (-2.0 a +2.0)
        let realExposureValue = (invertedValue - 5.0) / 2.5 // Converte da [0,10] a [-2,2]
        do {
            try device.lockForConfiguration()
            device.setExposureTargetBias(realExposureValue, completionHandler: nil)
            lastExposureTargetBias = realExposureValue
            device.unlockForConfiguration()
            
            // Feedback haptico molto leggero per regolazione esposizione
            let generator = UISelectionFeedbackGenerator()
            generator.selectionChanged()
            
            // Non mostrare più numeri nella label
            exposureValueLabel?.text = ""
            updateExposureUI()
            NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hideExposureSlider), object: nil)
            self.perform(#selector(hideExposureSlider), with: nil, afterDelay: 3.0)
        } catch {
            print("❌ Impossibile regolare esposizione: \(error)")
        }
    }

    @objc func hideExposureSlider() {
        self.exposureSlider?.isHidden = true
        self.exposureValueLabel?.isHidden = true
        self.exposureBar?.isHidden = true
        self.exposureIcon?.isHidden = true
    }

    @objc func loadPhoto() {
        let picker = UIImagePickerController()
        picker.delegate = self
        picker.sourceType = .photoLibrary
        present(picker, animated: true, completion: nil)
    }

    @objc func savePhoto() {
        guard let imageToSave = processedImage else {
            print("❌ Nessuna immagine da salvare.")
            return
        }
        
        // Feedback haptico per salvataggio
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        UIImageWriteToSavedPhotosAlbum(imageToSave, nil, nil, nil)
        print("✅ Foto salvata con successo!")
        savePhotoButton?.isHidden = true // Hide the save button after saving
    }

    @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        guard let device = backCamera else { return }
        
        switch gesture.state {
        case .began:
            currentZoomFactor = device.videoZoomFactor
            gesture.scale = 1.0 // Reset per evitare accumuli
            
        case .changed:
            // MIGLIORATO: Zoom super fluido con calcoli ultra-ottimizzati
            let scaleFactor = gesture.scale
            var newZoom = currentZoomFactor * scaleFactor
            
            // Limita lo zoom tra 1.0 e il massimo supportato dal dispositivo
            let maxZoom = min(device.activeFormat.videoMaxZoomFactor, 10.0) // Ridotto a 10x per fluidità
            newZoom = max(1.0, min(newZoom, maxZoom))
            
            // ULTRA-MIGLIORATO: Zoom istantaneo con controllo frequenza
            let currentTime = CACurrentMediaTime()
            let currentZoom = device.videoZoomFactor
            
            // Limita aggiornamenti a 60fps per performance ottimali
            if abs(newZoom - currentZoom) > 0.005 && (currentTime - lastZoomUpdateTime) > 0.016 {
                do {
                    try device.lockForConfiguration()
                    // ISTANTANEO: Assegnazione diretta senza ramp per fluidità totale
                    device.videoZoomFactor = newZoom
                    device.unlockForConfiguration()
                    lastZoomUpdateTime = currentTime
                } catch {
                    // Errore nello zoom - fail silently
                }
            }
            
        case .ended, .cancelled:
            // MIGLIORATO: Snap più preciso con tolleranza ridotta
            let currentZoom = device.videoZoomFactor
            let snapThreshold: CGFloat = 0.1 // Ridotto da 0.15 a 0.1
            
            // Punti di snap ottimizzati
            let snapPoints: [CGFloat] = [1.0, 2.0, 3.0, 5.0]
            
            for snapPoint in snapPoints {
                if abs(currentZoom - snapPoint) < snapThreshold && snapPoint <= device.activeFormat.videoMaxZoomFactor {
                    do {
                        try device.lockForConfiguration()
                        device.ramp(toVideoZoomFactor: snapPoint, withRate: 8.0) // Rate più alto per snap veloce
                        device.unlockForConfiguration()
                    } catch {
                        // Errore nello snap zoom - fail silently
                    }
                    break
                }
            }
            // Reset gesture scale per il prossimo ciclo
            gesture.scale = 1.0
            
        default:
            break
        }
    }

    // RINOMINATO: da switchCamera a switchCameraAction
    @objc func switchCameraAction() {
        // Feedback haptico per cambio camera
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // Disabilita temporaneamente l'interazione per evitare tocchi multipli
        view.isUserInteractionEnabled = false
        
        // CORRETTO: Assicuriamoci che il blur overlay sia configurato correttamente
        blurOverlayView.frame = view.bounds
        view.bringSubviewToFront(blurOverlayView)
        
        // Animazione di blur mentre cambiamo la camera
        UIView.animate(withDuration: 0.3, animations: {
            self.blurOverlayView.alpha = 0.7
        }) { _ in
            // Cambia la fotocamera
            self.isFrontCamera.toggle()
            self.reconfigureSessionForCurrentCamera()
            
            // NUOVO: Aggiorna la pillola zoom con la logica centralizzata
            DispatchQueue.main.async {
                print("🔄 DEBUG: Cambio camera, isFrontCamera = \(self.isFrontCamera)")
                self.updateZoomButtonsLayout(force: true)
            }
            
            // Aspetta un attimo, poi ri‑mostra la preview con la nuova camera
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                // CORRETTO: Rimuovi il blur overlay e riabilita l'interazione
                UIView.animate(withDuration: 0.3, animations: {
                    self.blurOverlayView.alpha = 0.0
                }) { _ in
                    self.view.isUserInteractionEnabled = true
                }
            }
        }
        
        print("Cambio camera: \(isFrontCamera ? "frontale" : "posteriore")")
    }

    // RINOMINATO: da setZoomFactor a applyZoomFactor
    func applyZoomFactor(_ zoom: CGFloat) {
        guard let device = backCamera else { return }
        do {
            try device.lockForConfiguration()
            
            // MASSIMA REATTIVITÀ: Approccio ibrido per eliminare il delay
            let validZoom = min(max(zoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
            let currentZoom = device.videoZoomFactor
            let zoomDifference = abs(validZoom - currentZoom)
            
            if zoomDifference < 1.5 {
                // Piccoli aggiustamenti: assegnazione diretta istantanea
                device.videoZoomFactor = validZoom
            } else {
                // Grandi salti: ramp ultra veloce per evitare disorientamento
                device.ramp(toVideoZoomFactor: validZoom, withRate: 40.0) // Rate massimo
            }
            
            device.unlockForConfiguration()
        } catch {
            // Errore nello zoom - fail silently
        }
    }

    private func applyZoomFactorSmoothly(_ zoom: CGFloat) {
        guard let device = backCamera else { return }

        do {
            try device.lockForConfiguration()

            let validZoom = min(max(zoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
            device.cancelVideoZoomRamp()

            let currentZoom = device.videoZoomFactor
            let zoomDifference = abs(validZoom - currentZoom)

            if zoomDifference < 0.08 {
                device.videoZoomFactor = validZoom
            } else {
                let rampRate: Float = zoomDifference > 1.2 ? 10.0 : 16.0
                device.ramp(toVideoZoomFactor: validZoom, withRate: rampRate)
            }

            device.unlockForConfiguration()
        } catch {
            // Errore nello zoom - fail silently
        }
    }

    // RINOMINATO: Metodo per toggle della barra filtri
    @objc func toggleCameraFilterBar() {
        // NUOVO: Blocca l'apertura della barra filtri durante la registrazione video
        if isRecordingVideo {
            print("⚠️ Impossibile aprire barra filtri durante registrazione video")
            // Feedback haptico per indicare che l'azione non è permessa
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.warning)
            return
        }
        
        guard let hostingController = cameraFiltersBarHostingController else { return }
        
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        let isFilterBarCurrentlyHidden = hostingController.view.isHidden
        
        // Se il menu è aperto, chiudilo prima di aprire la barra filtri
        if isMenuOpen {
            hideCameraMenu()
            // Se la barra filtri è nascosta, aprila dopo aver chiuso il menu
            if isFilterBarCurrentlyHidden {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.showCameraFilterBar()
                }
            }
            return
        }
        
        // Comportamento normale di toggle
        if isFilterBarCurrentlyHidden {
            showCameraFilterBar()
        } else {
            hideCameraFilterBar()
        }
        
        updateFilterButtonAppearance(isFilterBarVisible: !isFilterBarCurrentlyHidden)
    }

    // MARK: - Camera Mode Toggle
    @objc func toggleCameraMode() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // Se stiamo registrando video, interrompi la registrazione prima di cambiare modalità
        if isRecordingVideo {
            stopVideoRecording()
            return
        }
        
        // Se il menu è aperto, chiudilo prima
        if isMenuOpen {
            hideCameraMenu()
        }
        
        // Se la barra filtri è aperta, chiudila prima
        if let hostingController = cameraFiltersBarHostingController, !hostingController.view.isHidden {
            hideCameraFilterBar()
        }
        
        // Cambia modalità
        currentCameraMode = (currentCameraMode == .photo) ? .video : .photo
        
        // Aggiorna l'UI del toggle
        updateModeToggleAppearance()
        
        // Aggiorna l'aspetto del bottone di scatto
        updateCaptureButtonForCurrentMode()
        
        print("📱 Modalità camera cambiata a: \(currentCameraMode)")
    }
    
    @objc func selectPhotoMode() {
        guard currentCameraMode != .photo else { return }
        
        // Se stiamo registrando video, ferma la registrazione
        if isRecordingVideo {
            stopVideoRecording()
        }
        
        // MIGLIORATO: Transizione super fluida con blur temporaneo
        UIView.animate(withDuration: 0.1, animations: {
            self.blurOverlayView.alpha = 0.3 // Blur leggero per mascherare il cambio
        }) { _ in
            self.currentCameraMode = .photo
            self.updateModeToggleAppearance()
            self.updateCaptureButtonForCurrentMode()
            
            // NUOVO: Ripristina il crop precedente quando si torna alla modalità foto
            if self.currentResolutionIndex == 1 && self.previousResolutionIndex != 1 {
                self.currentResolutionIndex = self.previousResolutionIndex
                
                // MIGLIORATO: Applica il cambio risoluzione in modo fluido e riposiziona la pillola
                UIView.animate(withDuration: 0.2, animations: {
                    self.applyResolutionChange()
                }) { _ in
                    // NUOVO: Riposiziona la pillola zoom per la modalità foto
                    self.updateZoomButtonsLayout(force: true)
                    
                    // Rimuovi il blur dopo la transizione
                    UIView.animate(withDuration: 0.15) {
                        self.blurOverlayView.alpha = 0.0
                    }
                }
                
                print("📱 Crop ripristinato a \(self.availableResolutions[self.currentResolutionIndex]) per modalità foto")
            } else {
                // NUOVO: Anche senza cambio crop, riposiziona la pillola per la modalità foto
                self.updateZoomButtonsLayout(force: true)
                
                // Nessun cambio di crop necessario, rimuovi solo il blur
                UIView.animate(withDuration: 0.15) {
                    self.blurOverlayView.alpha = 0.0
                }
            }
            
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            
            print("📸 Modalità foto selezionata")
        }
    }
    
    @objc func selectVideoMode() {
        guard currentCameraMode != .video else { return }
        
        // MIGLIORATO: Transizione super fluida con blur temporaneo
        UIView.animate(withDuration: 0.1, animations: {
            self.blurOverlayView.alpha = 0.3 // Blur leggero per mascherare il cambio
        }) { _ in
            self.currentCameraMode = .video
            self.updateModeToggleAppearance()
            self.updateCaptureButtonForCurrentMode()
            
            // NUOVO: Memorizza il crop attuale e imposta automaticamente il crop 9:16 per i video
            if self.currentResolutionIndex != 1 {
                self.previousResolutionIndex = self.currentResolutionIndex // Memorizza il crop precedente
                self.currentResolutionIndex = 1 // 9:16 format
                
                // MIGLIORATO: Applica il cambio risoluzione in modo fluido e riposiziona la pillola
                UIView.animate(withDuration: 0.2, animations: {
                    self.applyResolutionChange()
                }) { _ in
                    // NUOVO: Riposiziona la pillola zoom per la modalità video
                    self.updateZoomButtonsLayout(force: true)
                    
                    // Rimuovi il blur dopo la transizione
                    UIView.animate(withDuration: 0.15) {
                        self.blurOverlayView.alpha = 0.0
                    }
                }
                
                print("📱 Crop automaticamente impostato su 9:16 per modalità video (precedente: \(self.availableResolutions[self.previousResolutionIndex]))")
            } else {
                // NUOVO: Anche senza cambio crop, riposiziona la pillola per la modalità video
                self.updateZoomButtonsLayout(force: true)
                
                // Nessun cambio di crop necessario, rimuovi solo il blur
                UIView.animate(withDuration: 0.15) {
                    self.blurOverlayView.alpha = 0.0
                }
            }
            
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            
            print("🎥 Modalità video selezionata")
        }
    }
    
    private func updateModeToggleAppearance() {
        guard let photoButton = photoModeButton,
              let videoButton = videoModeButton,
              let pillContainer = modeTogglePill else { return }

        pillContainer.subviews.filter { $0.tag == 1001 }.forEach { $0.removeFromSuperview() }

        let isVideoActive = currentCameraMode == .video
        let selectionOverlay = UIView()
        selectionOverlay.translatesAutoresizingMaskIntoConstraints = false
        selectionOverlay.tag = 1001
        selectionOverlay.alpha = 0.0
        selectionOverlay.layer.cornerRadius = 19
        selectionOverlay.layer.borderWidth = 1
        selectionOverlay.layer.shadowColor = UIColor.black.cgColor
        selectionOverlay.layer.shadowOffset = CGSize(width: 0, height: 5)
        selectionOverlay.layer.shadowRadius = 10
        selectionOverlay.layer.shadowOpacity = 0.16

        if isVideoActive {
            selectionOverlay.backgroundColor = UIColor(red: 0.69, green: 0.22, blue: 0.19, alpha: 0.95)
            selectionOverlay.layer.borderColor = UIColor(red: 1.0, green: 0.57, blue: 0.53, alpha: 0.45).cgColor
            pillContainer.layer.borderColor = UIColor(red: 1.0, green: 0.52, blue: 0.48, alpha: 0.24).cgColor
        } else {
            selectionOverlay.backgroundColor = UIColor(red: 0.55, green: 0.44, blue: 0.33, alpha: 0.95)
            selectionOverlay.layer.borderColor = UIColor(red: 0.96, green: 0.83, blue: 0.64, alpha: 0.40).cgColor
            pillContainer.layer.borderColor = UIColor.white.withAlphaComponent(0.14).cgColor
        }

        if let blurView = pillContainer.subviews.first(where: { $0.tag == 8888 }) {
            pillContainer.insertSubview(selectionOverlay, aboveSubview: blurView)
        } else {
            pillContainer.insertSubview(selectionOverlay, at: 0)
        }

        let activeButton = isVideoActive ? videoButton : photoButton
        NSLayoutConstraint.activate([
            selectionOverlay.leadingAnchor.constraint(equalTo: activeButton.leadingAnchor, constant: -2),
            selectionOverlay.trailingAnchor.constraint(equalTo: activeButton.trailingAnchor, constant: 2),
            selectionOverlay.topAnchor.constraint(equalTo: pillContainer.topAnchor, constant: 6),
            selectionOverlay.bottomAnchor.constraint(equalTo: pillContainer.bottomAnchor, constant: -6)
        ])

        let activeTitleColor = UIColor.white
        let inactiveTitleColor = UIColor.white.withAlphaComponent(0.68)

        photoButton.setTitleColor(isVideoActive ? inactiveTitleColor : activeTitleColor, for: .normal)
        photoButton.tintColor = isVideoActive ? inactiveTitleColor : activeTitleColor
        photoButton.alpha = isVideoActive ? 0.82 : 1.0

        videoButton.setTitleColor(isVideoActive ? activeTitleColor : inactiveTitleColor, for: .normal)
        videoButton.tintColor = isVideoActive ? activeTitleColor : inactiveTitleColor
        videoButton.alpha = isVideoActive ? 1.0 : 0.82

        UIView.animate(
            withDuration: 0.28,
            delay: 0,
            usingSpringWithDamping: 0.82,
            initialSpringVelocity: 0.6,
            options: [.curveEaseOut, .allowUserInteraction],
            animations: {
                selectionOverlay.alpha = 1.0
                selectionOverlay.transform = CGAffineTransform(scaleX: 1.03, y: 1.03)
                pillContainer.layoutIfNeeded()
            },
            completion: { _ in
                UIView.animate(withDuration: 0.14, delay: 0, options: [.curveEaseOut, .allowUserInteraction], animations: {
                    selectionOverlay.transform = .identity
                })
            }
        )
    }
    
    // MARK: - Layer Management Helper
    // ✅ CRASH FIX: Gestione sicura dei layer per evitare il crash 'NSInvalidArgumentException'
    // Problema risolto: `-[__NSArrayM convertPoint:fromLayer:]: unrecognized selector sent to instance`
    // Causa: Manipolazione non sicura dei layer durante le animazioni e transizioni
    // Soluzione: Thread safety, CATransaction atomiche, rimozione sicura dei layer
    private func safelyManageCaptureButtonLayers(configure: @escaping () -> Void) {
        // Assicurati che siamo sul main thread
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let captureButton = self.captureButton else { return }
            
            // Usa CATransaction per rendere le operazioni atomiche
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            
            configure()
            
            CATransaction.commit()
        }
    }
    
    private func removeCaptureButtonShapeLayers() {
        guard let captureButton = captureButton else { return }
        
        if let sublayers = captureButton.layer.sublayers {
            for layer in sublayers.reversed() {
                if layer is CAShapeLayer {
                    layer.removeFromSuperlayer()
                }
            }
        }
    }
    
    // MARK: - Debug Layer Validation
    private func validateLayerHierarchy() {
        guard let captureButton = captureButton else {
            print("⚠️ CaptureButton è nil")
            return
        }
        
        print("🔍 Validazione Layer Hierarchy:")
        print("   📐 Button frame: \(captureButton.frame)")
        print("   🔢 Layer count: \(captureButton.layer.sublayers?.count ?? 0)")
        
        if let sublayers = captureButton.layer.sublayers {
            for (index, layer) in sublayers.enumerated() {
                let type = String(describing: type(of: layer))
                let name = layer.name ?? "unnamed"
                print("   🎭 Layer \(index): \(type) - '\(name)'")
            }
        }
    }

    private func updateCaptureButtonForCurrentMode() {
        safelyManageCaptureButtonLayers { [weak self] in
            guard let self = self, let captureButton = self.captureButton else { return }
            
            // Animazione fade+scale durante il cambio modalità
            UIView.animate(withDuration: 0.2, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0, options: [.curveEaseOut]) {
                captureButton.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
                captureButton.alpha = 0.7
            } completion: { _ in
                // Rimuovi solo i nostri layer personalizzati
                self.removeCaptureButtonShapeLayers()
                
                if self.currentCameraMode == .video {
                    // Modalità video: cerchio rosso interno per indicare registrazione
                    let buttonDiameter = captureButton.bounds.width
                    let center = CGPoint(x: buttonDiameter/2, y: buttonDiameter/2)
                    
                    // Ring esterno con dashes
                    let outerRing = CAShapeLayer()
                    outerRing.name = "videoOuterRing"
                    let outerRadius: CGFloat = buttonDiameter/2 - (self.isMaxDevice ? 10 : 8)
                    let outerPath = UIBezierPath(arcCenter: center,
                                               radius: outerRadius,
                                               startAngle: 0,
                                               endAngle: .pi*2,
                                               clockwise: true)
                    outerRing.path = outerPath.cgPath
                    outerRing.strokeColor = UIColor(white: 1, alpha: 0.35).cgColor
                    outerRing.fillColor = UIColor.clear.cgColor
                    outerRing.lineWidth = self.isMaxDevice ? 4 : 3
                    outerRing.lineDashPattern = [2, 4]
                    captureButton.layer.addSublayer(outerRing)
                    
                    // Cerchio interno rosso
                    let innerCircle = CAShapeLayer()
                    innerCircle.name = "videoInnerCircle"
                    let innerRadius: CGFloat = self.isMaxDevice ? 30 : 24
                    let innerPath = UIBezierPath(arcCenter: center,
                                               radius: innerRadius,
                                               startAngle: 0,
                                               endAngle: .pi*2,
                                               clockwise: true)
                    innerCircle.path = innerPath.cgPath
                    innerCircle.fillColor = UIColor.red.cgColor
                    captureButton.layer.addSublayer(innerCircle)
                    
                } else {
                    // Modalità foto: ripristina l'aspetto originale
                    let buttonDiameter = captureButton.bounds.width
                    let center = CGPoint(x: buttonDiameter/2, y: buttonDiameter/2)
                    
                    // Inner yellow ring
                    let innerRing = CAShapeLayer()
                    innerRing.name = "photoInnerRing"
                    let innerRadius: CGFloat = buttonDiameter / 2 - (self.isMaxDevice ? 10 : 8)
                    let innerPath = UIBezierPath(arcCenter: center,
                                                 radius: innerRadius,
                                                 startAngle: 0,
                                                 endAngle: .pi*2,
                                                 clockwise: true)
                    innerRing.path = innerPath.cgPath
                    innerRing.strokeColor = UIColor.systemYellow.cgColor
                    innerRing.fillColor = UIColor.clear.cgColor
                    innerRing.lineWidth = self.isMaxDevice ? 6 : 4
                    captureButton.layer.addSublayer(innerRing)

                    // Outer dashed ring
                    let outerRing = CAShapeLayer()
                    outerRing.name = "photoOuterRing"
                    let outerRadius: CGFloat = innerRadius + (self.isMaxDevice ? 8 : 6)
                    let outerPath = UIBezierPath(arcCenter: center,
                                                 radius: outerRadius,
                                                 startAngle: 0,
                                                 endAngle: .pi*2,
                                                 clockwise: true)
                    outerRing.path = outerPath.cgPath
                    outerRing.strokeColor = UIColor(white: 1, alpha: 0.35).cgColor
                    outerRing.fillColor = UIColor.clear.cgColor
                    outerRing.lineWidth = self.isMaxDevice ? 4 : 3
                    outerRing.lineDashPattern = [2, 4]
                    captureButton.layer.addSublayer(outerRing)
                }
                
                // Animazione di ritorno alla scala normale
                UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0, options: [.curveEaseOut]) {
                    captureButton.transform = .identity
                    captureButton.alpha = 1.0
                }
            }
        }
    }

    // --- CREA: Container per i bottoni di zoom con stile MOYA ---
    private func createMainZoomButton(y: CGFloat, height: CGFloat, width: CGFloat) {
        // Assicurati che il metodo sia eseguito sul main thread
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.createMainZoomButton(y: y, height: height, width: width)
            }
            return
        }
        
        // RIMOSSO: La pillola ora appare su tutti i dispositivi e simulatori
        // per una migliore esperienza utente e testing
        
        // OTTIMIZZAZIONE: Evita ricreazione se la pillola esiste già con le stesse dimensioni
        if let existingContainer = zoomContainerView,
           abs(existingContainer.frame.width - width) < 5,
           abs(existingContainer.frame.height - height) < 5,
           abs(existingContainer.frame.minY - y) < 5 {
            return
        }
        
        // Rimuovi eventuali bottoni esistenti
        for button in zoomButtons {
            button.removeFromSuperview()
        }
        zoomButtons.removeAll()
        
        // Rimuovi il bottone principale esistente se presente
        mainZoomButton?.removeFromSuperview()

        // Rimuovi il contenitore se presente
        zoomContainerView?.removeFromSuperview()
        zoomContainerView = nil
        
        let availableZooms = computedAvailableZoomLevels()

        // Se non ci sono almeno due livelli di zoom, non creare l'interfaccia
        if availableZooms.count <= 1 {
            return
        }
        
        // Aggiorna l'array delle zoom disponibili
        availableZoomFactors = availableZooms

        // All'avvio vogliamo che il bottone 1× risulti selezionato
        if let idx1x = availableZoomFactors.firstIndex(of: 1.0) {
            currentZoomIndex = idx1x
        } else {
            currentZoomIndex = 0
        }

        let displayZooms = displayZoomLevels(from: availableZooms)

        // --- Crea il contenitore pill con spaziatura uniforme ---
        // Dimensioni pillola e bottoni: più piccola solo su dispositivi non max
        let isMax = self.isMaxDevice
        let containerPadding: CGFloat = isMax ? 10 : 6
        let baseButtonSize: CGFloat = isMax ? height : height * 0.82
        let selectedButtonSize: CGFloat = height
        let spacing: CGFloat = isMax ? 15 : 10
        let containerHeight = selectedButtonSize + containerPadding * 2

        // Calcola la larghezza minima necessaria per contenere tutti i bottoni e la spaziatura
        let buttonsCount = displayZooms.count
        let minContainerWidth = CGFloat(buttonsCount) * selectedButtonSize + CGFloat(buttonsCount - 1) * spacing + containerPadding * 2
        // CORRETTO: Usa la larghezza passata se è ragionevole, altrimenti calcola il minimo necessario
        let containerWidth = max(width, minContainerWidth)
        
        // DEBUG: Confronto tra larghezza passata e calcolata localmente
        if abs(width - minContainerWidth) > 5 {
            print("⚠️ DEBUG: Differenza larghezza - Passata: \(width.clean), Calcolata: \(minContainerWidth.clean), Usata: \(containerWidth.clean)")
        }
        let containerFrame = CGRect(
            x: (view.bounds.width - containerWidth) / 2,
            y: y - containerPadding,
            width: containerWidth,
            height: containerHeight
        )

        let container = UIView(frame: containerFrame)
        
        // MODALITÀ DEBUG: Mostra sempre il contorno per orientamento layout
        if isDebugLayoutMode {
            container.backgroundColor = UIColor.clear
            // Contorno tratteggiato arancione per distinguere dalla modalità normale
            let dashBorder = CAShapeLayer()
            dashBorder.strokeColor = UIColor.systemOrange.withAlphaComponent(0.7).cgColor
            dashBorder.lineDashPattern = [6, 4] // Linea tratteggiata
            dashBorder.frame = CGRect(x: 0, y: 0, width: containerFrame.width, height: containerFrame.height)
            dashBorder.fillColor = nil
            dashBorder.lineWidth = 2
            dashBorder.path = UIBezierPath(roundedRect: CGRect(x: 0, y: 0, width: containerFrame.width, height: containerFrame.height), 
                                         cornerRadius: containerHeight / 2).cgPath
            container.layer.addSublayer(dashBorder)
        } else {
            // NUOVO: Leggero effetto blur per la pillola zoom
            let blurEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
            let blurView = UIVisualEffectView(effect: blurEffect)
            blurView.frame = CGRect(x: 0, y: 0, width: containerWidth, height: containerHeight)
            blurView.layer.cornerRadius = containerHeight / 2
            blurView.clipsToBounds = true
            blurView.isUserInteractionEnabled = false
            container.addSubview(blurView)
            
            // Mantieni un leggero sfondo scuro sopra il blur per consistenza
            container.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.15)
            container.layer.cornerRadius = containerHeight / 2
            container.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
            container.layer.borderWidth = 1
            // Ombra uniforme come gli altri bottoni
            container.layer.shadowColor = UIColor.black.cgColor
            container.layer.shadowOffset = CGSize(width: 0, height: 2)
            container.layer.shadowRadius = 4
            container.layer.shadowOpacity = 0.25
        }
        view.addSubview(container)
        zoomContainerView = container
        
        // MODALITÀ DEBUG: Aggiungi etichetta con dimensioni per debug layout
        if isDebugLayoutMode {
            let debugLabel = UILabel()
            debugLabel.text = "\(Int(containerWidth))×\(Int(containerHeight))"
            debugLabel.font = UIFont.monospacedSystemFont(ofSize: 10, weight: .medium)
            debugLabel.textColor = UIColor.systemOrange
            debugLabel.backgroundColor = UIColor.black.withAlphaComponent(0.7)
            debugLabel.textAlignment = .center
            debugLabel.layer.cornerRadius = 4
            debugLabel.clipsToBounds = true
            debugLabel.sizeToFit()
            debugLabel.frame.size.width += 8 // Padding orizzontale
            debugLabel.frame.size.height += 4 // Padding verticale
            debugLabel.center = CGPoint(x: containerWidth / 2, y: -15) // Sopra la pillola
            container.addSubview(debugLabel)
        }
        
        // CORRETTO: Distribuisci i bottoni uniformemente all'interno della pillola
        let availableWidth = containerWidth - (containerPadding * 2)
        let buttonSpacing = buttonsCount > 1 ? (availableWidth - CGFloat(buttonsCount) * selectedButtonSize) / CGFloat(buttonsCount - 1) : 0
        
        var currentX: CGFloat = containerPadding
        for (index, zoom) in displayZooms.enumerated() {
            let currentZoom = availableZoomFactors[currentZoomIndex]
            let isSelected = (zoom == currentZoom) ||
                           (zoom == 1.0 && currentZoom == 1.5) ||
                           (isTeleToggleZoom(zoom, in: availableZooms) && computedTeleToggleZooms().contains(currentZoom))
            // RIPRISTINATO: Dimensioni variabili - più grandi per i bottoni selezionati
            let buttonSize = isSelected ? selectedButtonSize : baseButtonSize

            // Calcola Y per centrare il bottone nel contenitore
            let buttonY = containerPadding + (containerHeight - containerPadding * 2 - buttonSize) / 2

            let button = UIButton(type: .system)
            let buttonX = currentX + (selectedButtonSize - buttonSize) / 2
            button.frame = CGRect(x: buttonX, y: buttonY, width: buttonSize, height: buttonSize)
            
            // STILE CIRCOLARE - DIFFERENZIATO: Colore diverso per bottone selezionato
            button.backgroundColor = isSelected ? MOYAColors.buttons.withAlphaComponent(0.4) : MOYAColors.uiElements.withAlphaComponent(0.25)
            button.layer.cornerRadius = buttonSize / 2
            button.layer.borderColor = (isSelected ? MOYAColors.buttons.withAlphaComponent(0.8) : UIColor.white.withAlphaComponent(0.25)).cgColor
            button.layer.borderWidth = isSelected ? 2 : 1
            
            // Gestione del titolo
            var title: String
            if zoom == 1.0 && availableZoomFactors.contains(1.5) && !isFrontCamera {
                // Solo per la camera posteriore: usa il toggle 1x/35mm
                if currentZoom == 1.5 {
                    title = "35mm"
                } else {
                    title = "1×"
                }
            } else if isTeleToggleZoom(zoom, in: availableZooms) {
                title = computedTeleToggleZooms().contains(currentZoom) ? currentTeleToggleLabel() : "\(zoom.clean)×"
            } else {
                title = "\(zoom.clean)×"
            }
            
            button.setTitle(title, for: .normal)
            // RIPRISTINATO: Dimensioni font variabili - più grandi per i bottoni selezionati
            button.setTitleColor(isSelected ? UIColor.systemYellow : .white, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: isSelected ? 18 : 15, weight: .semibold)
            button.titleLabel?.textAlignment = .center
            
            // DEBUG: Stampa dettagli per ogni bottone creato
            print("📸 DEBUG CREATE: Bottone \(zoom)x creato - isSelected: \(isSelected), colore: \(isSelected ? "GIALLO" : "BIANCO"), currentZoomIndex: \(currentZoomIndex), zoom corrente: \(availableZoomFactors[currentZoomIndex])x")
            
            // Aggiungi ombra per migliorare la visibilità
            button.layer.shadowColor = UIColor.black.cgColor
            button.layer.shadowOffset = CGSize(width: 0, height: 2)
            button.layer.shadowRadius = 4
            button.layer.shadowOpacity = 0.25
            
            // Applica effetto blur al bottone zoom
            applyBlurEffect(to: button, radius: buttonSize / 2)
            
            // NUOVO: Aggiungi due pallini al bottone 1x solo per la camera posteriore
            if zoom == 1.0 && availableZoomFactors.contains(1.5) && !isFrontCamera {
                addToggleDotsToButton(button: button, buttonSize: buttonSize, zoomOptions: [1.0, 1.5], currentZoom: currentZoom)
            } else if isTeleToggleZoom(zoom, in: availableZooms) {
                let currentTeleZoom = computedTeleToggleZooms().contains(currentZoom) ? currentZoom : zoom
                addToggleDotsToButton(button: button, buttonSize: buttonSize, zoomOptions: computedTeleToggleZooms(), currentZoom: currentTeleZoom)
            }
            
            if zoom == 1.0 && availableZoomFactors.contains(1.5) && !isFrontCamera {
                button.addTarget(self, action: #selector(handleToggleOneXTo35mm(_:)), for: .touchUpInside)
            } else if isTeleToggleZoom(zoom, in: availableZooms) {
                button.addTarget(self, action: #selector(handleToggleTeleZoom(_:)), for: .touchUpInside)
            } else {
                button.addTarget(self, action: #selector(handleZoomButtonTap(_:)), for: .touchUpInside)
            }
            
            container.addSubview(button)
            zoomButtons.append(button)
            
            // CORRETTO: Avanza usando la spaziatura calcolata uniformemente
            currentX += selectedButtonSize + buttonSpacing
        }
        
        // Mantieni il riferimento al bottone principale per compatibilità
        if !zoomButtons.isEmpty {
            mainZoomButton = zoomButtons.first { button in
                let zoom = displayZooms[zoomButtons.firstIndex(of: button) ?? 0]
                let currentZoom = availableZoomFactors[currentZoomIndex]
                return zoom == currentZoom ||
                       (zoom == 1.0 && currentZoom == 1.5) ||
                       (isTeleToggleZoom(zoom, in: availableZooms) && computedTeleToggleZooms().contains(currentZoom))
            }
        }
        
        print("📸 DEBUG: Creati \(zoomButtons.count) bottoni zoom per: \(displayZooms)")
    }

    // NUOVO: Metodo per aggiungere due pallini al bottone 1x
    private func addToggleDotsToButton(button: UIButton, buttonSize: CGFloat, zoomOptions: [CGFloat], currentZoom: CGFloat) {
        button.subviews.forEach { subview in
            if subview.tag >= 980 {
                subview.removeFromSuperview()
            }
        }

        guard !zoomOptions.isEmpty else { return }

        let dotCount = zoomOptions.count
        let compactDots = dotCount > 2
        let dotSize: CGFloat = compactDots ? 2.6 : 3.0
        let dotSpacing: CGFloat = compactDots ? 1.8 : 2.0
        let totalDotsWidth = (CGFloat(dotCount) * dotSize) + (CGFloat(max(0, dotCount - 1)) * dotSpacing)
        let startX = (buttonSize - totalDotsWidth) / 2
        let dotY = buttonSize - dotSize - (compactDots ? 6.5 : 6.0)
        let baseColor = button.titleColor(for: .normal) ?? .white

        for (index, zoomValue) in zoomOptions.enumerated() {
            let dotX = startX + CGFloat(index) * (dotSize + dotSpacing)
            let dot = UIView(frame: CGRect(x: dotX, y: dotY, width: dotSize, height: dotSize))
            dot.backgroundColor = abs(currentZoom - zoomValue) < 0.001 ? MOYAColors.buttons : baseColor.withAlphaComponent(0.4)
            dot.layer.cornerRadius = dotSize / 2
            dot.tag = 980 + index
            dot.isUserInteractionEnabled = false
            button.addSubview(dot)
        }
    }

    // Nuovo metodo per aggiornare l'aspetto visivo di tutti i bottoni zoom
    private func updateAllZoomButtonsAppearance() {
        print("📸 DEBUG: updateAllZoomButtonsAppearance chiamato - currentZoomIndex: \(currentZoomIndex), zoom corrente: \(availableZoomFactors.count > currentZoomIndex ? availableZoomFactors[currentZoomIndex] : -1)x")
        
        let displayZooms = displayZoomLevels(from: availableZoomFactors)
        let currentZoom = availableZoomFactors[currentZoomIndex]
        
        // CORRETTO: Usa le stesse dimensioni dinamiche del metodo createMainZoomButton
        let screenHeight = UIScreen.main.bounds.height
        let height: CGFloat = max(40, min(screenHeight * 0.08, 60))
        let isMax = self.isMaxDevice
        let containerPadding: CGFloat = isMax ? 10 : 6
        let baseButtonSize: CGFloat = isMax ? height : height * 0.82
        let selectedButtonSize: CGFloat = height
        let spacing: CGFloat = isMax ? 15 : 10
        
        for (index, button) in zoomButtons.enumerated() {
            guard index < displayZooms.count else { continue }
            
            let zoom = displayZooms[index]
            let isSelected = (zoom == currentZoom)
                || (zoom == 1.0 && currentZoom == 1.5 && !isFrontCamera)
                || (isTeleToggleZoom(zoom) && computedTeleToggleZooms().contains(currentZoom))
            // RIPRISTINATO: Dimensioni variabili - più grandi per i bottoni selezionati
            let buttonSize = isSelected ? selectedButtonSize : baseButtonSize
            
            // CORRETTO: Prima rimuovi TUTTI i pallini da TUTTI i bottoni
            button.subviews.forEach { subview in
                if subview.tag >= 980 {
                    subview.removeFromSuperview()
                }
            }
            
            // CORRETTO: Usa la stessa logica di spaziatura dinamica di createMainZoomButton
            guard let containerView = zoomContainerView else { continue }
            let containerWidth = containerView.bounds.width
            let buttonsCount = displayZooms.count
            let availableWidth = containerWidth - (containerPadding * 2)
            let buttonSpacing = buttonsCount > 1 ? (availableWidth - CGFloat(buttonsCount) * selectedButtonSize) / CGFloat(buttonsCount - 1) : 0
            
            let buttonX = containerPadding + CGFloat(index) * (selectedButtonSize + buttonSpacing) + (selectedButtonSize - buttonSize) / 2
            
            // CORRETTO: Calcola Y rispetto al contenitore padre, non alla view principale
            let containerHeight = containerView.bounds.height
            let buttonY = (containerHeight - buttonSize) / 2
            
            // ANIMAZIONE: Aggiorna frame e stile con animazione fluida
            UIView.animate(withDuration: 0.2, animations: {
                button.frame = CGRect(x: buttonX, y: buttonY, width: buttonSize, height: buttonSize)
                button.layer.cornerRadius = buttonSize / 2
                button.titleLabel?.font = UIFont.systemFont(ofSize: isSelected ? 18 : 15, weight: .semibold)
                // CORRETTO: Aggiorna i colori anche nell'animazione per effetto immediato
                button.setTitleColor(isSelected ? MOYAColors.buttons : .white, for: .normal)
                button.backgroundColor = isSelected ? MOYAColors.buttons.withAlphaComponent(0.4) : MOYAColors.uiElements.withAlphaComponent(0.25)
                button.layer.borderColor = (isSelected ? MOYAColors.buttons.withAlphaComponent(0.8) : UIColor.white.withAlphaComponent(0.25)).cgColor
                button.layer.borderWidth = isSelected ? 2 : 1
            })
            
            // CORRETTO: Aggiorna stile IMMEDIATAMENTE senza aspettare l'animazione
            button.frame = CGRect(x: buttonX, y: buttonY, width: buttonSize, height: buttonSize)
            button.layer.cornerRadius = buttonSize / 2
            button.backgroundColor = isSelected ? MOYAColors.buttons.withAlphaComponent(0.4) : MOYAColors.uiElements.withAlphaComponent(0.25)
            button.setTitleColor(isSelected ? MOYAColors.buttons : .white, for: .normal)
            button.layer.borderColor = (isSelected ? MOYAColors.buttons.withAlphaComponent(0.8) : UIColor.white.withAlphaComponent(0.25)).cgColor
            button.layer.borderWidth = isSelected ? 2 : 1
            
            // FORZA l'aggiornamento dell'interfaccia
            button.setNeedsLayout()
            button.layoutIfNeeded()
            
            // Aggiorna il titolo e aggiungi pallini solo per la camera posteriore
            if zoom == 1.0 && availableZoomFactors.contains(1.5) && !isFrontCamera {
                let title = currentZoom == 1.5 ? "35mm" : "1×"
                button.setTitle(title, for: .normal)
                
                // CORRETTO: Aggiungi pallini SOLO al bottone 1x della camera posteriore con dimensione corretta
                addToggleDotsToButton(button: button, buttonSize: buttonSize, zoomOptions: [1.0, 1.5], currentZoom: currentZoom)
            } else if isTeleToggleZoom(zoom) {
                button.setTitle(computedTeleToggleZooms().contains(currentZoom) ? currentTeleToggleLabel() : "\(zoom.clean)×", for: .normal)
                let currentTeleZoom = computedTeleToggleZooms().contains(currentZoom) ? currentZoom : zoom
                addToggleDotsToButton(button: button, buttonSize: buttonSize, zoomOptions: computedTeleToggleZooms(), currentZoom: currentTeleZoom)
            } else {
                // Per la camera frontale o altri bottoni, usa il titolo normale
                button.setTitle("\(zoom.clean)×", for: .normal)
            }
            
            print("📸 DEBUG: Aggiornato bottone \(zoom)x - selezionato: \(isSelected), colore: \(isSelected ? "GIALLO" : "BIANCO"), frame: \(button.frame)")
        }
    }

    // MARK: - Device Orientation Handling
    @objc private func deviceOrientationDidChange() {
        let orientation = UIDevice.current.orientation
        var angle: CGFloat = 0
        
        switch orientation {
        case .portrait:            angle = 0
        case .portraitUpsideDown:  angle = .pi
        case .landscapeLeft:       angle = .pi / 2
        case .landscapeRight:      angle = -.pi / 2
        default:                   return   // Ignore face‑up/face‑down/unknown
        }

        // Lista di tutti i controlli da ruotare
        let viewsToRotate: [UIView?] = [
            backButton, menuButton, captureButton, showFiltersButton, switchCameraButton
        ] + zoomButtons + [savePhotoActionButton, discardPhotoButton]

        UIView.animate(withDuration: 0.25) {
            for view in viewsToRotate {
                view?.transform = CGAffineTransform(rotationAngle: angle)
            }
        }
    }

    // MARK: - Flash Mode Toggle
    @objc private func toggleFlashMode() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        switch currentFlashMode {
        case .off:
            currentFlashMode = .auto
        case .auto:
            currentFlashMode = .on
        case .on:
            currentFlashMode = .off
        @unknown default:
            currentFlashMode = .off
        }
        
        updateMenuButtonAppearance()
    }
    
    // MARK: - Camera Menu Toggle
    @objc private func toggleCameraMenu() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        if menuOverlay?.isHidden == false {
            hideCameraMenu()
        } else {
            showCameraMenu()
        }
    }
    
    private func showCameraMenu() {
        isMenuOpen = true
        
        // PRIMO: Chiudi la barra filtri se è visibile
        let isFilterBarVisible = !(self.cameraFiltersBarHostingController?.view.isHidden ?? true)
        if isFilterBarVisible {
            hideCameraFilterBar()
        }
        
        // SECONDO: Nascondi completamente la pillola zoom (sia visibilità che alpha)
        zoomContainerView?.isHidden = true
        zoomContainerView?.alpha = 0.0
        
        // TERZO: Mostra il menu
        showMenuOverlay()
    }
    
    private func showMenuOverlay() {
        // Se il menu overlay non esiste, crealo
        if menuOverlay == nil {
            createCameraMenuPill()
        }
        
        guard let overlay = menuOverlay else { return }
        updateMenuPillButtons()
        
        overlay.isHidden = false
        overlay.alpha = 0
        
        UIView.animate(withDuration: 0.3, animations: {
            overlay.alpha = 1
        })
    }
    
    private func hideCameraMenu() {
        isMenuOpen = false
        
        guard let overlay = menuOverlay else { return }
        
        UIView.animate(withDuration: 0.3, animations: {
            overlay.alpha = 0
        }) { _ in
            overlay.isHidden = true
            // CORRETTO: Riabilita completamente la pillola zoom (visibilità, alpha e transform)
            self.zoomContainerView?.isHidden = false
            self.zoomContainerView?.alpha = 1.0
            self.zoomContainerView?.transform = .identity
        }
    }

    private enum CameraMenuItem: Int {
        case flash = 1001
        case grid = 1002
        case resolution = 1003
        case megapixel = 1004
    }

    private func cameraMenuTitle(for item: CameraMenuItem) -> String {
        switch item {
        case .flash:
            return "Flash".loc
        case .grid:
            return "Griglia".loc
        case .resolution:
            return "Formato".loc
        case .megapixel:
            return "Qualità".loc
        }
    }

    private func cameraMenuValue(for item: CameraMenuItem) -> String {
        switch item {
        case .flash:
            switch currentFlashMode {
            case .off:
                return "Off".loc
            case .auto:
                return "Auto".loc
            case .on:
                return "On".loc
            @unknown default:
                return "On".loc
            }
        case .grid:
            return isGridEnabled ? "On" : "Off"
        case .resolution:
            return availableResolutions[currentResolutionIndex]
        case .megapixel:
            return availableMegapixels[currentMegapixelIndex]
        }
    }

    private func cameraMenuIcon(for item: CameraMenuItem) -> String {
        switch item {
        case .flash:
            return getFlashIconName()
        case .grid:
            return isGridEnabled ? "grid.circle.fill" : "grid"
        case .resolution:
            return "rectangle.portrait.and.arrow.right"
        case .megapixel:
            return "circle.hexagongrid.fill"
        }
    }

    private func cameraMenuAccentColor(for item: CameraMenuItem) -> UIColor {
        switch item {
        case .flash:
            return currentFlashMode == .off
                ? UIColor.white.withAlphaComponent(0.92)
                : UIColor(red: 0.95, green: 0.82, blue: 0.59, alpha: 1.0)
        case .grid:
            return isGridEnabled
                ? UIColor(red: 0.94, green: 0.80, blue: 0.56, alpha: 1.0)
                : UIColor.white.withAlphaComponent(0.92)
        case .resolution:
            return UIColor(red: 0.92, green: 0.76, blue: 0.52, alpha: 1.0)
        case .megapixel:
            return UIColor(red: 0.97, green: 0.86, blue: 0.66, alpha: 1.0)
        }
    }

    private func cameraMenuButtonBackgroundColor(for item: CameraMenuItem) -> UIColor {
        switch item {
        case .flash:
            return currentFlashMode == .off
                ? UIColor.white.withAlphaComponent(0.045)
                : UIColor(red: 0.95, green: 0.82, blue: 0.59, alpha: 0.10)
        case .grid:
            return isGridEnabled
                ? UIColor(red: 0.94, green: 0.80, blue: 0.56, alpha: 0.10)
                : UIColor.white.withAlphaComponent(0.045)
        case .resolution:
            return UIColor(red: 0.92, green: 0.76, blue: 0.52, alpha: 0.08)
        case .megapixel:
            return UIColor(red: 0.97, green: 0.86, blue: 0.66, alpha: 0.09)
        }
    }

    private func cameraMenuButtonBorderColor(for item: CameraMenuItem) -> UIColor {
        switch item {
        case .flash:
            return currentFlashMode == .off
                ? UIColor.white.withAlphaComponent(0.08)
                : UIColor(red: 0.95, green: 0.82, blue: 0.59, alpha: 0.20)
        case .grid:
            return isGridEnabled
                ? UIColor(red: 0.94, green: 0.80, blue: 0.56, alpha: 0.20)
                : UIColor.white.withAlphaComponent(0.08)
        case .resolution:
            return UIColor(red: 0.92, green: 0.76, blue: 0.52, alpha: 0.16)
        case .megapixel:
            return UIColor(red: 0.97, green: 0.86, blue: 0.66, alpha: 0.18)
        }
    }

    private func makeCameraMenuButton(item: CameraMenuItem, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.tag = item.rawValue
        button.addTarget(self, action: action, for: .touchUpInside)
        button.addTarget(self, action: #selector(menuPillButtonTouchDown(_:)), for: .touchDown)
        button.addTarget(self, action: #selector(menuPillButtonTouchUp(_:)), for: [.touchUpInside, .touchDragExit, .touchCancel])
        button.layer.cornerRadius = 16
        button.clipsToBounds = true
        button.backgroundColor = cameraMenuButtonBackgroundColor(for: item)
        button.layer.borderWidth = 1
        button.layer.borderColor = cameraMenuButtonBorderColor(for: item).cgColor

        let iconView = UIImageView()
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.tag = 9001
        iconView.contentMode = .scaleAspectFit
        iconView.isUserInteractionEnabled = false

        let valueLabel = UILabel()
        valueLabel.translatesAutoresizingMaskIntoConstraints = false
        valueLabel.tag = 9002
        valueLabel.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        valueLabel.textAlignment = .left
        valueLabel.numberOfLines = 1
        valueLabel.adjustsFontSizeToFitWidth = true
        valueLabel.minimumScaleFactor = 0.82
        valueLabel.isUserInteractionEnabled = false

        let titleLabel = UILabel()
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.tag = 9003
        titleLabel.font = UIFont.systemFont(ofSize: 10, weight: .medium)
        titleLabel.textColor = UIColor.white.withAlphaComponent(0.56)
        titleLabel.textAlignment = .left
        titleLabel.numberOfLines = 1
        titleLabel.isUserInteractionEnabled = false

        let labelsStack = UIStackView(arrangedSubviews: [valueLabel, titleLabel])
        labelsStack.translatesAutoresizingMaskIntoConstraints = false
        labelsStack.axis = .vertical
        labelsStack.alignment = .leading
        labelsStack.spacing = 1
        labelsStack.isUserInteractionEnabled = false

        let contentStack = UIStackView(arrangedSubviews: [iconView, labelsStack])
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.spacing = 9
        contentStack.isUserInteractionEnabled = false

        button.addSubview(contentStack)

        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 12),
            contentStack.trailingAnchor.constraint(lessThanOrEqualTo: button.trailingAnchor, constant: -10),
            contentStack.centerYAnchor.constraint(equalTo: button.centerYAnchor, constant: -1),

            iconView.widthAnchor.constraint(equalToConstant: 22),
            iconView.heightAnchor.constraint(equalToConstant: 22)
        ])

        updateCameraMenuButtonContent(button, item: item)
        return button
    }

    private func updateCameraMenuButtonContent(_ button: UIButton, item: CameraMenuItem) {
        let accentColor = cameraMenuAccentColor(for: item)
        button.backgroundColor = cameraMenuButtonBackgroundColor(for: item)
        button.layer.borderColor = cameraMenuButtonBorderColor(for: item).cgColor

        if let iconView = button.viewWithTag(9001) as? UIImageView {
            iconView.image = UIImage(
                systemName: cameraMenuIcon(for: item),
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
            )
            iconView.tintColor = accentColor
        }

        if let valueLabel = button.viewWithTag(9002) as? UILabel {
            valueLabel.text = cameraMenuValue(for: item)
            valueLabel.textColor = accentColor
        }

        if let titleLabel = button.viewWithTag(9003) as? UILabel {
            titleLabel.text = cameraMenuTitle(for: item)
            titleLabel.textColor = UIColor.white.withAlphaComponent(0.62)
        }
    }

    private func createCameraMenuPill() {
        // Container trasparente per posizionamento
        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = .clear
        overlay.isHidden = true
        overlay.tag = 9998 // Tag per identificarlo
        
        // Gesture per chiudere toccando fuori dal menu
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(hideCameraMenuFromTap))
        overlay.addGestureRecognizer(tapGesture)
        
        view.addSubview(overlay)
        menuOverlay = overlay
        
        let isMax = self.isMaxDevice
        let pillHeight: CGFloat = isMax ? 108 : 96
        let horizontalInset: CGFloat = isMax ? 58 : 46
        let totalWidth = min(view.bounds.width - (horizontalInset * 2), isMax ? 316 : 284)
        let pillY = calculateZoomButtonsY(zoomButtonsHeight: pillHeight) - (isMax ? 28 : 24)
        
        let menuPill = UIView()
        menuPill.tag = 9999 // Tag per identificarlo
        menuPill.frame = CGRect(
            x: (view.bounds.width - totalWidth) / 2,
            y: pillY,
            width: totalWidth,
            height: pillHeight
        )
        menuPill.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.08)
        menuPill.layer.cornerRadius = 24
        menuPill.layer.borderColor = UIColor.white.withAlphaComponent(0.10).cgColor
        menuPill.layer.borderWidth = 1
        menuPill.layer.shadowColor = UIColor.black.cgColor
        menuPill.layer.shadowOffset = CGSize(width: 0, height: 10)
        menuPill.layer.shadowRadius = 14
        menuPill.layer.shadowOpacity = 0.16
        
        overlay.addSubview(menuPill)

        let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterialDark))
        blurView.frame = menuPill.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        blurView.layer.cornerRadius = 24
        blurView.clipsToBounds = true
        blurView.isUserInteractionEnabled = false
        menuPill.insertSubview(blurView, at: 0)

        let flashButton = makeCameraMenuButton(item: .flash, action: #selector(toggleFlashFromPill))
        let gridButton = makeCameraMenuButton(item: .grid, action: #selector(toggleGridFromPill))
        let resolutionButton = makeCameraMenuButton(item: .resolution, action: #selector(toggleResolutionFromPill))
        let megapixelButton = makeCameraMenuButton(item: .megapixel, action: #selector(toggleMegapixelFromPill))

        let firstRow = UIStackView(arrangedSubviews: [flashButton, gridButton])
        firstRow.axis = .horizontal
        firstRow.spacing = 8
        firstRow.distribution = .fillEqually

        let secondRow = UIStackView(arrangedSubviews: [resolutionButton, megapixelButton])
        secondRow.axis = .horizontal
        secondRow.spacing = 8
        secondRow.distribution = .fillEqually

        let contentStack = UIStackView(arrangedSubviews: [firstRow, secondRow])
        contentStack.axis = .vertical
        contentStack.spacing = 8
        contentStack.distribution = .fillEqually
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        menuPill.addSubview(contentStack)

        NSLayoutConstraint.activate([
            contentStack.leadingAnchor.constraint(equalTo: menuPill.leadingAnchor, constant: 10),
            contentStack.trailingAnchor.constraint(equalTo: menuPill.trailingAnchor, constant: -10),
            contentStack.topAnchor.constraint(equalTo: menuPill.topAnchor, constant: 10),
            contentStack.bottomAnchor.constraint(equalTo: menuPill.bottomAnchor, constant: -10)
        ])
    }
    
    private func getFlashIconName() -> String {
        switch currentFlashMode {
        case .off: return "bolt.slash.fill"
        case .auto: return "bolt.badge.a.fill"
        case .on: return "bolt.fill"
        @unknown default: return "bolt.fill"
        }
    }
    
    @objc private func menuPillButtonTouchDown(_ sender: UIButton) {
        UIView.animate(withDuration: 0.12) {
            sender.transform = CGAffineTransform(scaleX: 0.97, y: 0.97)
            sender.alpha = 0.92
        }
    }
    
    @objc private func menuPillButtonTouchUp(_ sender: UIButton) {
        UIView.animate(withDuration: 0.14) {
            sender.transform = .identity
            sender.alpha = 1.0
        }
    }
    
    @objc private func toggleFlashFromPill() {
        toggleFlashMode()
        updateMenuPillButtons()
    }
    
    @objc private func toggleGridFromPill() {
        isGridEnabled.toggle()
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        updateGridOverlay()
        updateMenuPillButtons()
    }
    
    @objc private func toggleResolutionFromPill() {
        currentResolutionIndex = (currentResolutionIndex + 1) % availableResolutions.count
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        cameraStatusFeedbackView?.removeFromSuperview()
        cameraStatusFeedbackView = nil
        applyResolutionChange()
        updateMenuPillButtons()
    }
    
    @objc private func toggleMegapixelFromPill() {
        currentMegapixelIndex = (currentMegapixelIndex + 1) % availableMegapixels.count
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // NUOVO: Aggiorna le dimensioni del photoOutput per la nuova impostazione
        updatePhotoOutputForCurrentMegapixelSetting()
        
        cameraStatusFeedbackView?.removeFromSuperview()
        cameraStatusFeedbackView = nil
        updateMenuPillButtons()
    }
    
    private func updateMenuPillButtons() {
        guard let menuOverlay = self.menuOverlay,
              let menuPill = menuOverlay.viewWithTag(9999) else { return }

        for item in [CameraMenuItem.flash, .grid, .resolution, .megapixel] {
            if let button = menuPill.viewWithTag(item.rawValue) as? UIButton {
                updateCameraMenuButtonContent(button, item: item)
            }
        }
    }
    
    private func showResolutionFeedback() {
        showCameraStatusFeedback(
            title: "Formato".loc,
            value: availableResolutions[currentResolutionIndex],
            accentColor: UIColor(red: 0.90, green: 0.72, blue: 0.47, alpha: 1.0),
            topOffset: 84
        )
    }
    
    private func showMegapixelFeedback() {
        let selectedMegapixel = availableMegapixels[currentMegapixelIndex]
        showCameraStatusFeedback(
            title: "Qualità".loc,
            value: selectedMegapixel,
            accentColor: UIColor(red: 0.95, green: 0.84, blue: 0.62, alpha: 1.0),
            topOffset: 128
        )
    }

    private func showCameraStatusFeedback(title: String, value: String, accentColor: UIColor, topOffset: CGFloat) {
        cameraStatusFeedbackView?.removeFromSuperview()

        let container = UIView()
        container.alpha = 0
        container.frame = CGRect(
            x: (view.bounds.width - 154) / 2,
            y: view.safeAreaLayoutGuide.layoutFrame.minY + topOffset,
            width: 154,
            height: 54
        )
        container.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.14)
        container.layer.cornerRadius = 18
        container.layer.borderWidth = 1
        container.layer.borderColor = accentColor.withAlphaComponent(0.22).cgColor
        container.layer.shadowColor = UIColor.black.cgColor
        container.layer.shadowOffset = CGSize(width: 0, height: 8)
        container.layer.shadowRadius = 16
        container.layer.shadowOpacity = 0.18

        let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterialDark))
        blurView.frame = container.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        blurView.layer.cornerRadius = 18
        blurView.clipsToBounds = true
        blurView.isUserInteractionEnabled = false
        container.addSubview(blurView)

        let titleLabel = UILabel(frame: CGRect(x: 14, y: 10, width: container.bounds.width - 28, height: 12))
        titleLabel.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
        titleLabel.textColor = UIColor.white.withAlphaComponent(0.70)
        titleLabel.textAlignment = .center
        titleLabel.text = title.uppercased()
        container.addSubview(titleLabel)

        let valueLabel = UILabel(frame: CGRect(x: 14, y: 22, width: container.bounds.width - 28, height: 22))
        valueLabel.font = UIFont.systemFont(ofSize: 19, weight: .bold)
        valueLabel.textColor = accentColor
        valueLabel.textAlignment = .center
        valueLabel.text = value
        container.addSubview(valueLabel)

        view.addSubview(container)
        cameraStatusFeedbackView = container

        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut], animations: {
            container.alpha = 1.0
            container.transform = CGAffineTransform(scaleX: 1.02, y: 1.02)
        }) { _ in
            UIView.animate(withDuration: 0.18, delay: 1.15, options: [.curveEaseIn], animations: {
                container.alpha = 0
                container.transform = CGAffineTransform(scaleX: 0.96, y: 0.96)
            }) { _ in
                if self.cameraStatusFeedbackView === container {
                    self.cameraStatusFeedbackView = nil
                }
                container.removeFromSuperview()
            }
        }
    }
    
    @objc private func hideCameraMenuFromTap() {
        hideCameraMenu()
    }
    
    private func updateGridOverlay() {
        if isGridEnabled {
            // Ricrea sempre la griglia per assicurarsi che abbia le dimensioni corrette
            createGridOverlay()
            showGridOverlay()
        } else {
            hideGridOverlay()
        }
    }
    
    private func showGridOverlay() {
        if gridOverlayView == nil {
            createGridOverlay()
        }
        gridOverlayView?.isHidden = false
    }
    
    private func hideGridOverlay() {
        gridOverlayView?.isHidden = true
    }
    
    private func createGridOverlay() {
        guard let cameraView = self.cameraView else { return }
        
        // Rimuovi griglia esistente se presente
        gridOverlayView?.removeFromSuperview()
        gridOverlayBounds = cameraView.bounds
        
        let gridView = UIView(frame: cameraView.bounds)
        gridView.backgroundColor = .clear
        gridView.isUserInteractionEnabled = false
        
        // Linee verticali
        for i in 1...2 {
            let line = UIView()
            line.backgroundColor = UIColor.white.withAlphaComponent(0.5)
            line.frame = CGRect(
                x: CGFloat(i) * gridView.bounds.width / 3,
                y: 0,
                width: 1,
                height: gridView.bounds.height
            )
            gridView.addSubview(line)
        }
        
        // Linee orizzontali
        for i in 1...2 {
            let line = UIView()
            line.backgroundColor = UIColor.white.withAlphaComponent(0.5)
            line.frame = CGRect(
                x: 0,
                y: CGFloat(i) * gridView.bounds.height / 3,
                width: gridView.bounds.width,
                height: 1
            )
            gridView.addSubview(line)
        }
        
        cameraView.addSubview(gridView)
        gridOverlayView = gridView
        gridView.isHidden = !isGridEnabled
    }
    
    private func applyResolutionChange() {
        // Qui implementiamo il cambio effettivo della risoluzione e dimensioni preview
        print("📸 Risoluzione cambiata a: \(availableResolutions[currentResolutionIndex])")
        
        guard let session = captureSession else { return }
        
        session.beginConfiguration()
        
        // Cambia il preset della sessione in base alla risoluzione selezionata
        switch currentResolutionIndex {
        case 0: // 3:4 (12MP) - Portrait format
            if session.canSetSessionPreset(.photo) {
                session.sessionPreset = .photo
            }
            updatePreviewForAspectRatio(3.0/4.0, label: "3:4")
            
        case 1: // 9:16 (9MP) - Portrait video format
            if session.canSetSessionPreset(.hd1920x1080) {
                session.sessionPreset = .hd1920x1080
            }
            updatePreviewForAspectRatio(9.0/16.0, label: "9:16")
            
        default:
            break
        }
        
        session.commitConfiguration()
    }
    
    // NUOVO: Funzione helper per calcolare le coordinate della cameraView
    private func calculateCameraViewFrame(for aspectRatio: CGFloat) -> CGRect {
        let screenWidth = view.bounds.width
        let screenHeight = view.bounds.height
        let isMax = self.isMaxDevice
        let safeAreaTop = view.safeAreaLayoutGuide.layoutFrame.minY
        let isVideoMode = currentCameraMode == .video
        // NUOVO: Tratta il formato 9:16 in modalità foto come se fosse in modalità video
        let shouldUseVideoLayout = isVideoMode || (currentCameraMode == .photo && aspectRatio < 0.7)
        
        var newWidth: CGFloat
        var newHeight: CGFloat
        var newY: CGFloat
        
        if aspectRatio < 0.7 {
            // FORMATO 9:16 - Usa layout video sia per modalità video che per foto 9:16
            if shouldUseVideoLayout {
                // LAYOUT VIDEO/9:16 FOTO: Preview più grande che va fino alla pillola zoom
                let maxWidth = screenWidth * 0.98 // Quasi a schermo intero
                let maxHeight = screenHeight * 0.72 // Più alto, lascia spazio per pillola e controlli
                newWidth = maxWidth
                newHeight = maxWidth / aspectRatio
                if newHeight > maxHeight {
                    newHeight = maxHeight
                    newWidth = newHeight * aspectRatio
                }
                // Posiziona più in alto per massimizzare la preview
                newY = safeAreaTop + (isMax ? 40 : 35)
                
                print("📱 Layout video applicato per formato 9:16 - Modalità: \(currentCameraMode == .video ? "Video" : "Foto 9:16")")
            } else {
                // MODALITÀ FOTO (non dovrebbe mai arrivare qui con aspectRatio < 0.7)
                let maxWidth = isMax ? screenWidth * 0.9 : screenWidth * 0.9
                let maxHeight = isMax ? screenHeight * 0.58 : screenHeight * 0.6
                newWidth = maxWidth
                newHeight = maxWidth / aspectRatio
                if newHeight > maxHeight {
                    newHeight = maxHeight
                    newWidth = newHeight * aspectRatio
                }
                newY = safeAreaTop + (isMax ? 80 : 70)
            }
            
        } else {
            // FORMATO 3:4 - Layout standard basato sulla modalità
            if shouldUseVideoLayout {
                // In modalità video con formato 3:4, mantieni dimensioni generose
                newWidth = screenWidth * 0.95
                newHeight = newWidth / aspectRatio
                let maxHeight = screenHeight * 0.65
                if newHeight > maxHeight {
                    newHeight = maxHeight
                    newWidth = newHeight * aspectRatio
                }
                newY = safeAreaTop + (isMax ? 50 : 45)
            } else {
                // MODALITÀ FOTO: Dimensioni normali
                newWidth = screenWidth * 0.9
                newHeight = newWidth / aspectRatio
                let maxHeight = screenHeight * 0.55
                if newHeight > maxHeight {
                    newHeight = maxHeight
                    newWidth = newHeight * aspectRatio
                }
                newY = safeAreaTop + (isMax ? 90 : 80)
            }
        }
        
        // Adattamenti per dispositivi piccoli
        let screenHeightLocal = UIScreen.main.bounds.height
        if screenHeightLocal <= 667 {
            if aspectRatio < 0.7 {
                if shouldUseVideoLayout {
                    newWidth *= 1.1  // Più grande in layout video/9:16 foto
                    newHeight *= 1.1
                    newY = safeAreaTop + 60  // Più in alto
                } else {
                    newWidth *= 1.05
                    newHeight *= 1.05
                    newY = safeAreaTop + 80
                }
            } else {
                if shouldUseVideoLayout {
                    newWidth *= 1.08
                    newHeight *= 1.08
                    newY = safeAreaTop + 80
                } else {
                    newWidth *= 1.05
                    newHeight *= 1.05
                    newY = safeAreaTop + 100
                }
            }
        }
        
        let newX = (view.bounds.width - newWidth) / 2
        return CGRect(x: newX, y: newY, width: newWidth, height: newHeight)
    }

    private func updatePreviewForAspectRatio(_ aspectRatio: CGFloat, label: String) {
        // NUOVO: Usa la funzione helper per calcolare le coordinate corrette
        let newFrame = calculateCameraViewFrame(for: aspectRatio)
        
        // PRIMO CONTROLLO: Se la cameraView esiste e il frame è già identico, non fare nulla
        if let cameraView = self.cameraView {
            let currentFrame = cameraView.frame
            let frameDistance = sqrt(pow(currentFrame.minX - newFrame.minX, 2) + 
                                    pow(currentFrame.minY - newFrame.minY, 2))
            let sizeDistance = abs(currentFrame.width - newFrame.width) + 
                              abs(currentFrame.height - newFrame.height)
            
            if frameDistance <= 1.0 && sizeDistance <= 1.0 {
                print("📸 Preview già in posizione corretta per \(label) - Nessuna operazione necessaria")
                // Aggiorna solo il previewLayer senza animazioni
                if let previewLayer = self.previewLayer {
                    previewLayer.frame = cameraView.bounds
                    previewLayer.videoGravity = .resizeAspect
                }
                return
            }
        }
        
        // NUOVO: Crea cameraView se non esiste (quando non c'era placeholder)
        if cameraView == nil {
            cameraView = UIImageView(frame: newFrame)
            cameraView?.backgroundColor = UIColor.black
            cameraView?.contentMode = .scaleAspectFill
            cameraView?.layer.masksToBounds = true
            cameraView?.layer.borderWidth = 2
            cameraView?.layer.borderColor = UIColor.white.withAlphaComponent(0.1).cgColor
            
            // IMPORTANTE: Aggiungi i bordi arrotondati
            cameraView?.layer.cornerRadius = 12
            
            // IMPORTANTE: Abilita le interazioni utente
            cameraView?.isUserInteractionEnabled = true
            
            if let cameraView = cameraView {
                view.addSubview(cameraView)
                view.sendSubviewToBack(cameraView)
                
                // NUOVO: Imposta il flag di configurazione completa quando crea la cameraView
                isCameraFullyConfigured = true
                
                // Aggiungi tutti i gesture recognizers necessari
                let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTapToFocus(_:)))
                cameraView.addGestureRecognizer(tapGesture)
                
                let panGesture = UIPanGestureRecognizer(target: self, action: #selector(handleExposurePan(_:)))
                cameraView.addGestureRecognizer(panGesture)
                
                let pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
                cameraView.addGestureRecognizer(pinchGesture)
            }
            
            print("📸 CameraView creata per \(label): \(Int(newFrame.width))x\(Int(newFrame.height)) (ratio: \(String(format: "%.2f", aspectRatio))), Y: \(Int(newFrame.minY))")
            return
        }
        
        guard let cameraView = self.cameraView else { return }
        
        // CORRETTO: Non animare mai durante la configurazione iniziale
        if !isCameraFullyConfigured {
            print("📸 Configurazione iniziale - Posiziona preview senza animazione: \(label)")
            cameraView.frame = newFrame
            if let previewLayer = self.previewLayer {
                previewLayer.frame = cameraView.bounds
                previewLayer.videoGravity = .resizeAspect
            }
            return
        }
        
        // CORRETTO: Non animare se il frame è già corretto (tolleranza di 1pt)
        let frameDistance = sqrt(pow(cameraView.frame.minX - newFrame.minX, 2) + 
                                pow(cameraView.frame.minY - newFrame.minY, 2))
        let sizeDistance = abs(cameraView.frame.width - newFrame.width) + 
                          abs(cameraView.frame.height - newFrame.height)
        
        if frameDistance > 1.0 || sizeDistance > 1.0 {
            print("📸 Animazione preview necessaria - Distanza: \(frameDistance.rounded())pt, Differenza size: \(sizeDistance.rounded())pt")
            UIView.animate(withDuration: 0.3, animations: {
                cameraView.frame = newFrame
                
                // CORREZIONE: Configura il previewLayer per mostrare esattamente quello che verrà salvato
                if let previewLayer = self.previewLayer {
                    previewLayer.frame = cameraView.bounds
                    // IMPORTANTE: Usa resizeAspect per vedere esattamente la porzione che verrà croppata
                    // Questo significa che vedrai delle bande nere, ma quello che vedi è quello che otterrai
                    previewLayer.videoGravity = .resizeAspect
                }
                
                // Ricrea la griglia se è attiva per adattarla alle nuove dimensioni
                if self.isGridEnabled {
                    self.createGridOverlay()
                }
            })
        } else {
            print("📸 Preview già in posizione corretta - Nessuna animazione")
            // Se il frame è già corretto, aggiorna solo il previewLayer senza animazioni
            if let previewLayer = self.previewLayer {
                previewLayer.frame = cameraView.bounds
                previewLayer.videoGravity = .resizeAspect
            }
        }
        
        print("📸 Preview aggiornata per \(label): \(Int(newFrame.width))x\(Int(newFrame.height)) (ratio: \(String(format: "%.2f", aspectRatio))), Y: \(Int(newFrame.minY))")
    }

    private func repositionZoomPill() {
        // Riposiziona la pillola zoom dopo il cambio di dimensioni della preview
        guard let cameraView = self.cameraView,
              let zoomContainer = self.zoomContainerView else { return }
        
        let screenHeight = UIScreen.main.bounds.height
        let zoomButtonsHeight: CGFloat = max(40, min(screenHeight * 0.08, 60))
        let newY = calculateZoomButtonsY(zoomButtonsHeight: zoomButtonsHeight)
        
        UIView.animate(withDuration: 0.3) {
            zoomContainer.frame.origin.y = newY
        }
    }

    // MARK: - Capture Button Animations
    @objc private func pressDown(_ sender: UIButton) {
        // NUOVO: Blocca animazione se è in corso una cattura
        guard !isCapturingPhoto else { return }
        sender.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
    }

    @objc private func pressUp(_ sender: UIButton) {
        // NUOVO: Blocca animazione se è in corso una cattura
        guard !isCapturingPhoto else { return }
        UIView.animate(withDuration: 0.15) {
            sender.transform = .identity
        }
    }

    @objc private func capturePhoto() {
        // Gestisci in base alla modalità corrente
        if currentCameraMode == .video {
            if isRecordingVideo {
                stopVideoRecording()
            } else {
                startVideoRecording()
            }
            return
        }
        
        // Modalità foto - logica esistente
        let currentTime = Date()
        
        // OPTIMIZED: Controllo semplificato per ridurre ritardo
        guard !isCapturingPhoto else {
            print("⚠️ Scatto già in corso")
            return
        }
        
        // OPTIMIZED: Feedback visivo immediato e leggero
        isCapturingPhoto = true
        lastCaptureTime = currentTime
        
        // Feedback haptico istantaneo (non bloccante)
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        let settings = AVCapturePhotoSettings()
        settings.flashMode = currentFlashMode
        
        // NUOVO: Configura le dimensioni in base alla selezione megapixel
        let selectedMegapixel = availableMegapixels[currentMegapixelIndex]
        
        if #available(iOS 16.0, *) {
            // SEMPRE usa la massima risoluzione disponibile per qualità ottimale
            guard let currentDevice = (isFrontCamera ? availableCameras.first(where: { $0.position == .front }) : backCamera) else {
                print("❌ Nessun dispositivo camera disponibile")
                return
            }
            
            // Ottieni le dimensioni supportate dal formato attivo corrente
            let supportedDimensions = currentDevice.activeFormat.supportedMaxPhotoDimensions
            guard !supportedDimensions.isEmpty else {
                print("❌ Nessuna dimensione supportata dal formato attivo")
                return
            }
            
            // FIXED: Usa la stessa logica migliorata per la selezione delle dimensioni
            print("🎯 DEBUG CATTURA: Target richiesto \(selectedMegapixel)")
            print("📱 Dimensioni supportate dal dispositivo:")
            for (i, dim) in supportedDimensions.enumerated() {
                let mp = Double(dim.width * dim.height) / 1_000_000
                print("   [\(i)] \(dim.width)x\(dim.height) = \(String(format: "%.1f", mp))MP")
            }
            
            // FIXED: Usa la stessa logica di updatePhotoOutputForCurrentMegapixelSetting
            let targetDimensions: CMVideoDimensions
            
            switch selectedMegapixel {
            case "12MP":
                // Per 12MP, cerca la dimensione più piccola che sia >= 10MP
                targetDimensions = supportedDimensions.filter { dim in
                    let mp = Double(dim.width * dim.height) / 1_000_000
                    return mp >= 10.0
                }.min { dim1, dim2 in
                    let mp1 = Double(dim1.width * dim1.height) / 1_000_000
                    let mp2 = Double(dim2.width * dim2.height) / 1_000_000
                    return mp1 < mp2
                } ?? supportedDimensions.first!
                
            case "24MP":
                // Per 24MP, cerca la dimensione tra 20-30MP, preferendo quella più vicina a 24
                let candidates = supportedDimensions.filter { dim in
                    let mp = Double(dim.width * dim.height) / 1_000_000
                    return mp >= 20.0 && mp <= 30.0
                }
                
                if !candidates.isEmpty {
                    targetDimensions = candidates.min { dim1, dim2 in
                        let mp1 = Double(dim1.width * dim1.height) / 1_000_000
                        let mp2 = Double(dim2.width * dim2.height) / 1_000_000
                        let diff1 = abs(mp1 - 24.0)
                        let diff2 = abs(mp2 - 24.0)
                        return diff1 < diff2
                    }!
                } else {
                    // Fallback: se non ci sono dimensioni nel range 20-30MP, prendi quella intermedia
                    let sortedByMP = supportedDimensions.sorted { dim1, dim2 in
                        let mp1 = Double(dim1.width * dim1.height) / 1_000_000
                        let mp2 = Double(dim2.width * dim2.height) / 1_000_000
                        return mp1 < mp2
                    }
                    let middleIndex = sortedByMP.count > 1 ? 1 : 0
                    targetDimensions = sortedByMP[middleIndex]
                }
                
            case "48MP":
                // Per 48MP, usa la dimensione massima
                targetDimensions = supportedDimensions.max { dim1, dim2 in
                    let mp1 = Double(dim1.width * dim1.height) / 1_000_000
                    let mp2 = Double(dim2.width * dim2.height) / 1_000_000
                    return mp1 < mp2
                }!
                
            default:
                targetDimensions = supportedDimensions.first!
            }
            
            // Imposta le dimensioni scelte dall'utente
            settings.maxPhotoDimensions = targetDimensions
            
            let actualMP = Double(targetDimensions.width * targetDimensions.height) / 1_000_000
            print("📷 ✅ SCATTO \(selectedMegapixel): \(targetDimensions.width)x\(targetDimensions.height) (\(String(format: "%.1f", actualMP))MP)")
            print("🎯 Impostazione richiesta: \(selectedMegapixel), Effettivo: \(String(format: "%.1f", actualMP))MP")
        } else {
            // Per iOS 15-, abilita sempre alta risoluzione se disponibile
            if photoOutput.isHighResolutionCaptureEnabled {
                settings.isHighResolutionPhotoEnabled = true
                print("📷 ✅ Alta risoluzione abilitata (iOS 15-)")
            }
        }
        
        // Prioritizza la qualità sulla velocità (con controllo di sicurezza)
        if #available(iOS 13.0, *) {
            // Verifica che il photoOutput supporti la qualità richiesta
            let maxSupportedQuality = photoOutput.maxPhotoQualityPrioritization
            let desiredQuality: AVCapturePhotoOutput.QualityPrioritization = .quality
            
            // Usa il livello più alto supportato senza superare il massimo
            if desiredQuality.rawValue <= maxSupportedQuality.rawValue {
                settings.photoQualityPrioritization = desiredQuality
                print("📷 DEBUG: Qualità impostata a \(desiredQuality.rawValue) (max supportato: \(maxSupportedQuality.rawValue))")
            } else {
                settings.photoQualityPrioritization = maxSupportedQuality
                print("⚠️ Qualità richiesta (\(desiredQuality.rawValue)) superiore al massimo supportato (\(maxSupportedQuality.rawValue)), uso massimo supportato")
            }
        }
        
        // OPTIMIZED: Scatto immediato senza controlli pesanti
        print("📷 🚀 SCATTO RAPIDO \(selectedMegapixel)")
        
        // Scatta immediatamente
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    // MARK: - Menu Button Appearance
    private func updateMenuButtonAppearance() {
        guard let button = menuButton else { return }
        
        // Il bottone menu mantiene sempre lo stesso aspetto
        // ma può cambiare colore se ci sono impostazioni attive
        let hasActiveSettings = currentFlashMode != .off || isGridEnabled
        let tintColor: UIColor = hasActiveSettings ? .systemYellow : .white
        
        let menuIcon = UIImage(systemName: "ellipsis.circle")
        button.setImage(menuIcon, for: .normal)
        button.tintColor = tintColor
    }

    // MARK: - Photo Preview Overlay
    private func hidePhotoPreviewOverlay() {
        guard let overlay = photoPreviewOverlay else { return }

        UIView.animate(withDuration: 0.3, animations: {
            overlay.alpha = 0
        }) { _ in
            overlay.removeFromSuperview()
            self.photoPreviewOverlay = nil
            self.photoPreviewImageView = nil
            self.savePhotoActionButton = nil
            self.discardPhotoButton = nil
            
            // Reset dello zoom per la prossima preview
            self.resetPreviewZoom()
            
            // NUOVO: Ripristina le proprietà video
            self.isShowingVideoPreview = false
            self.videoURL = nil
            
            // NUOVO: Ripristina la camera live
            self.showCameraLiveView()
            
            // NUOVO: Assicurati che il bottone grana sia sempre visibile dopo l'overlay
            // nil.isHidden = false // Grain system removed
            // nil.alpha = 1.0 // Grain system removed

            self.showAllCameraControls(animated: true)
        }
    }
    
    private func resetPreviewZoom() {
        previewCurrentZoom = 1.0
        previewInitialCenter = .zero
        
        // Se c'è un ScrollView, resetta anche quello
        if let imageView = photoPreviewImageView,
           let scrollView = imageView.superview as? UIScrollView {
            scrollView.setZoomScale(1.0, animated: false)
        }
    }
    
    // NUOVO: Helper per nascondere completamente la camera live durante la preview
    private func hideCameraLiveView() {
        cameraView?.isHidden = true
        previewLayer?.isHidden = true
    }
    
    // NUOVO: Helper per ripristinare la camera live dopo la preview
    private func showCameraLiveView() {
        cameraView?.isHidden = false
        previewLayer?.isHidden = false
    }

    // NUOVO: Metodo per mostrare preview video con dimensioni maggiori come la camera preview
    private func showVideoPreviewOverlay(videoURL: URL, thumbnail: UIImage?) {
        guard let thumbnail = thumbnail else {
            print("❌ Errore: Nessuna thumbnail disponibile per il video")
            return
        }
        
        // Rimuovi overlay esistenti
        hidePhotoPreviewOverlay()
        
        // Salva l'URL del video e l'immagine per le azioni successive
        self.videoURL = videoURL
        self.capturedPhotoImage = thumbnail
        self.isShowingVideoPreview = true
        
        // NUOVO: Usa dimensioni più grandi simili alla preview della camera
        showVideoPreviewOverlayWithLargeSize(isVideo: true)
        
        // AGGIUNTA SPECIFICA VIDEO: Aggiungi icona play al centro per indicare che è un video
        guard let overlay = self.photoPreviewOverlay,
              let imageView = self.photoPreviewImageView else { return }
        
        let playButton = UIButton(type: .system)
        let playIcon = UIImage(systemName: "play.circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 50, weight: .medium))
        playButton.setImage(playIcon, for: .normal)
        playButton.tintColor = .white
        playButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        playButton.layer.cornerRadius = 35
        playButton.layer.borderColor = UIColor.white.withAlphaComponent(0.3).cgColor
        playButton.layer.borderWidth = 1
        playButton.layer.shadowColor = UIColor.black.cgColor
        playButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        playButton.layer.shadowRadius = 8
        playButton.layer.shadowOpacity = 0.3
        playButton.tag = 9988 // Tag per identificare il play button
        playButton.translatesAutoresizingMaskIntoConstraints = false
        playButton.addTarget(self, action: #selector(playVideoFromPreview), for: .touchUpInside)
        overlay.addSubview(playButton)
        
        NSLayoutConstraint.activate([
            playButton.centerXAnchor.constraint(equalTo: imageView.centerXAnchor),
            playButton.centerYAnchor.constraint(equalTo: imageView.centerYAnchor),
            playButton.widthAnchor.constraint(equalToConstant: 70),
            playButton.heightAnchor.constraint(equalToConstant: 70)
        ])
        
        // NOTA: I bottoni hanno già i target corretti configurati in showVideoPreviewOverlayWithLargeSize(isVideo: true)
    }
    
    // NUOVO: Azione per riprodurre il video dalla preview
    @objc private func playVideoFromPreview() {
        guard let videoURL = self.videoURL else { return }
        
        print("🎥 Riproduzione video direttamente nella preview")
        
        // Se c'è già un player attivo, fermalo
        if let existingPlayer = self.videoPlayer {
            existingPlayer.pause()
            self.videoPlayerLayer?.removeFromSuperlayer()
        }
        
        // Crea e configura AVPlayer per riproduzione diretta
        let player = AVPlayer(url: videoURL)
        let playerLayer = AVPlayerLayer(player: player)
        
        // Trova l'imageView della preview per sovrapporre il player
        guard let imageView = self.photoPreviewImageView else {
            print("❌ Errore: ImageView non trovato")
            return
        }
        
        // Configura il player layer per coprire esattamente l'immagine
        playerLayer.frame = imageView.bounds
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.cornerRadius = imageView.layer.cornerRadius
        playerLayer.masksToBounds = true
        
        // Aggiungi il player layer sopra l'immagine
        imageView.layer.addSublayer(playerLayer)
        
        // Salva riferimenti per gestione
        self.videoPlayer = player
        self.videoPlayerLayer = playerLayer
        
        // Nascondi elegantemente il play button con animazione MOYA
        print("🔍 Debug: Iniziando ricerca del play button...")
        
        // Metodo 1: Ricerca diretta tramite tag
        var playButton: UIButton?
        if let overlay = view.subviews.first(where: { $0.tag == 8888 }) {
            print("✅ Overlay trovato!")
            playButton = overlay.subviews.first(where: { $0.tag == 9988 }) as? UIButton
            if playButton != nil {
                print("✅ Play button trovato tramite tag!")
            }
        }
        
        // Metodo 2: Fallback - ricerca in tutta la view hierarchy
        if playButton == nil {
            print("⚠️ Fallback: Ricerca del play button in tutta la hierarchy...")
            func findPlayButton(in view: UIView) -> UIButton? {
                for subview in view.subviews {
                    if let button = subview as? UIButton,
                       let image = button.currentImage,
                       image.accessibilityIdentifier == "play.fill" ||
                       button.tag == 9988 {
                        return button
                    }
                    if let found = findPlayButton(in: subview) {
                        return found
                    }
                }
                return nil
            }
            playButton = findPlayButton(in: view)
        }
        
        // Nascondi il play button se trovato
        if let button = playButton {
            print("✅ Play button trovato! Nascondendo...")
            UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseOut], animations: {
                button.alpha = 0
                button.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
            }, completion: { _ in
                button.isHidden = true
                print("✅ Play button nascosto completamente")
            })
        } else {
            print("❌ Play button NON trovato!")
        }
        
        // Observer per fine riproduzione - torna al thumbnail
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { [weak self] _ in
            // Quando finisce, rimuovi il player e mostra di nuovo il play button
            self?.videoPlayerLayer?.removeFromSuperlayer()
            self?.videoPlayer = nil
            self?.videoPlayerLayer = nil
            
            // Mostra di nuovo il play button con animazione elegante
            guard let strongSelf = self else { return }
            
            // Trova il play button con lo stesso metodo migliorato
            var playButton: UIButton?
            if let overlay = strongSelf.view.subviews.first(where: { $0.tag == 8888 }) {
                playButton = overlay.subviews.first(where: { $0.tag == 9988 }) as? UIButton
            }
            
            // Fallback search se non trovato
            if playButton == nil {
                func findPlayButton(in view: UIView) -> UIButton? {
                    for subview in view.subviews {
                        if let button = subview as? UIButton,
                           button.tag == 9988 {
                            return button
                        }
                        if let found = findPlayButton(in: subview) {
                            return found
                        }
                    }
                    return nil
                }
                playButton = findPlayButton(in: strongSelf.view)
            }
            
            // Mostra il play button se trovato
            if let button = playButton {
                button.isHidden = false
                button.alpha = 0
                button.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
                
                UIView.animate(withDuration: 0.4, delay: 0, options: [.curveEaseOut], animations: {
                    button.alpha = 1.0
                    button.transform = CGAffineTransform.identity
                })
                print("✅ Play button ripristinato alla fine del video")
            }
        }
        
        // RIPRODUZIONE AUTOMATICA: Il video parte immediatamente
        player.play()
        
        print("✅ Video in riproduzione automatica nella preview con dimensioni maggiori")
    }
    
    // NUOVO: Metodo specifico per mostrare la preview con dimensioni maggiori (foto o video)
    private func showVideoPreviewOverlayWithLargeSize(isVideo: Bool = false) {
        guard let capturedImage = capturedPhotoImage else { return }

        // Nascondi completamente la camera live per evitare interferenze visive
        hideCameraLiveView()

        // Overlay sfondo - COMPLETAMENTE OPACO per nascondere la camera live
        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = UIColor.black
        overlay.alpha = 0
        overlay.tag = 8888 // Tag per identificare l'overlay video
        view.addSubview(overlay)
        photoPreviewOverlay = overlay

        // NUOVO: Usa UIScrollView per zoom naturale come nell'app Foto di iOS
        let scrollView = UIScrollView()
        scrollView.delegate = self
        scrollView.minimumZoomScale = 1.0
        scrollView.maximumZoomScale = 4.0
        scrollView.zoomScale = 1.0
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.backgroundColor = UIColor.clear
        scrollView.layer.cornerRadius = 20
        scrollView.clipsToBounds = true
        scrollView.layer.borderWidth = 2
        scrollView.layer.borderColor = UIColor.white.withAlphaComponent(0.3).cgColor

        // NUOVO: Usa la stessa logica di calculateCameraViewFrame per dimensioni MOLTO più grandi
        let aspectRatio: CGFloat = currentResolutionIndex == 1 ? (9.0/16.0) : (3.0/4.0)
        let cameraFrame = calculateCameraViewFrame(for: aspectRatio)
        
        let previewWidth = cameraFrame.width
        let previewHeight = cameraFrame.height
        let previewY = cameraFrame.minY
        
        print("🎥 Preview video GRANDI dimensioni: \(Int(previewWidth))x\(Int(previewHeight)) (aspect: \(String(format: "%.2f", aspectRatio)))")
        
        // Posiziona il ScrollView usando le dimensioni ESATTE della camera preview
        scrollView.frame = cameraFrame

        // ImageView che va dentro il ScrollView
        let imageView = UIImageView(frame: CGRect(x: 0, y: 0, width: previewWidth, height: previewHeight))
        imageView.image = capturedImage
        imageView.contentMode = .scaleAspectFill  // Usa scaleAspectFill come la camera preview
        imageView.clipsToBounds = true
        imageView.isUserInteractionEnabled = true
        
        // Aggiungi l'ImageView al ScrollView
        scrollView.addSubview(imageView)
        scrollView.contentSize = imageView.frame.size
        
        // Aggiungi il ScrollView all'overlay
        overlay.addSubview(scrollView)
        
        // Salva i riferimenti
        photoPreviewImageView = imageView
        previewInitialCenter = scrollView.center
        previewCurrentZoom = 1.0

        // Aggiungi doppio tap al ScrollView per zoom automatico
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleScrollViewDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)

        // --- Bottoni circolari ---
        let buttonSize: CGFloat = 80
        let buttonsY = view.bounds.height - 150
        let spacing  = view.bounds.width * 0.25

        // Scarta
        let discardButton = UIButton(type: .system)
        discardButton.frame = CGRect(
            x: (view.bounds.width / 2) - spacing - (buttonSize / 2),
            y: buttonsY,
            width: buttonSize,
            height: buttonSize
        )
        // NUOVO: Configura azioni in base al tipo di contenuto
        let discardSelector = isVideo ? #selector(discardVideoFromPreview) : #selector(discardPhotoFromPreview)
        configureCircularButton(discardButton,
                            iconName: "xmark",
                            selector: discardSelector)
        discardButton.transform = CGAffineTransform(translationX: 0, y: 100)
        overlay.addSubview(discardButton)
        self.discardPhotoButton = discardButton

        // Salva
        let saveButton = UIButton(type: .system)
        saveButton.frame = CGRect(
            x: (view.bounds.width / 2) + spacing - (buttonSize / 2),
            y: buttonsY,
            width: buttonSize,
            height: buttonSize
        )
        // NUOVO: Configura azioni in base al tipo di contenuto
        let saveSelector = isVideo ? #selector(saveVideoFromPreview) : #selector(savePhotoFromPreview)
        configureCircularButton(saveButton,
                            iconName: "checkmark",
                            selector: saveSelector)
        saveButton.transform = CGAffineTransform(translationX: 0, y: 100)
        overlay.addSubview(saveButton)
        self.savePhotoActionButton = saveButton

        // Animazione di entrata
        UIView.animate(withDuration: 0.3,
                       delay: 0,
                       options: [.curveEaseOut],
                       animations: {
            overlay.alpha = 1
            imageView.transform = .identity
            saveButton.transform = .identity
            discardButton.transform = .identity
        }) { _ in
            // allinea preview & bottoni all'orientamento attuale
            self.deviceOrientationDidChange()
        }

        // Nascondi altri controlli
        self.captureButton?.isHidden = true
        self.switchCameraButton?.isHidden = true
        self.backButton?.isHidden = true
        self.menuButton?.isHidden = true
        self.zoomContainerView?.isHidden = true
        self.showFiltersButton?.isHidden = true
        self.recordingTimePill?.isHidden = true
        
        // Nascondi anche la barra dei filtri se è visibile
        if let filtersBarView = self.cameraFiltersBarHostingController?.view, !filtersBarView.isHidden {
            hideCameraFilterBar()
        }
        
        // Nascondi i controlli Film Grain se sono visibili
        if isFilmGrainControlsVisible {
            hideFilmGrainControls()
        }
    }


    
    // NUOVO: Funzione per chiudere il video player
    @objc private func closeVideoPlayer() {
        // Ferma e rimuovi il player se attivo
        if let player = self.videoPlayer {
            player.pause()
        }
        
        // Rimuovi il player layer
        self.videoPlayerLayer?.removeFromSuperlayer()
        self.videoPlayer = nil
        self.videoPlayerLayer = nil
        
        // Mostra di nuovo il play button con animazione se era nascosto
        var playButton: UIButton?
        if let overlay = view.subviews.first(where: { $0.tag == 8888 }) {
            playButton = overlay.subviews.first(where: { $0.tag == 9988 }) as? UIButton
        }
        
        // Fallback search se non trovato
        if playButton == nil {
            func findPlayButton(in view: UIView) -> UIButton? {
                for subview in view.subviews {
                    if let button = subview as? UIButton,
                       button.tag == 9988 {
                        return button
                    }
                    if let found = findPlayButton(in: subview) {
                        return found
                    }
                }
                return nil
            }
            playButton = findPlayButton(in: view)
        }
        
        // Mostra il play button se era nascosto
        if let button = playButton, button.isHidden {
            button.isHidden = false
            button.alpha = 0
            button.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
            
            UIView.animate(withDuration: 0.4, delay: 0, options: [.curveEaseOut], animations: {
                button.alpha = 1.0
                button.transform = CGAffineTransform.identity
            })
            print("✅ Play button ripristinato manualmente")
        }
        
        // Rimuovi observer
        NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: nil)
        
        print("✅ Video player chiuso, tornato al thumbnail")
    }
    
    // NUOVO: Azione per salvare il video dalla preview
    @objc private func saveVideoFromPreview() {
        guard let videoURL = self.videoURL else { return }
        
        // Mostra alert per scegliere dove salvare il video
        showSaveVideoLocationAlert(videoURL: videoURL)
    }
    
    // NUOVO: Mostra alert per scegliere dove salvare il video
    private func showSaveVideoLocationAlert(videoURL: URL) {
        let alert = UIAlertController(
            title: "Salva Video".loc,
            message: "Dove vuoi salvare il video?".loc,
            preferredStyle: .actionSheet
        )
        
        // Opzione 1: Salva in Galleria
        let saveToGalleryAction = UIAlertAction(title: "Salva in Galleria".loc, style: .default) { [weak self] _ in
            self?.saveVideoToPhotoLibrary(videoURL: videoURL)
            self?.hidePhotoPreviewOverlay()
        }
        
        // Opzione 2: Salva in App
        let saveToAppAction = UIAlertAction(title: "Salva in App".loc, style: .default) { [weak self] _ in
            self?.saveVideoToApp(videoURL: videoURL)
            self?.hidePhotoPreviewOverlay()
        }
        
        // Opzione 3: Annulla
        let cancelAction = UIAlertAction(title: "Annulla".loc, style: .cancel)
        
        alert.addAction(saveToGalleryAction)
        alert.addAction(saveToAppAction)
        alert.addAction(cancelAction)
        
        // Per iPad, imposta il popover
        if let popover = alert.popoverPresentationController {
            if let saveButton = self.savePhotoActionButton {
                popover.sourceView = saveButton
                popover.sourceRect = saveButton.bounds
            } else {
                popover.sourceView = self.view
                popover.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 0, height: 0)
            }
            popover.permittedArrowDirections = [.up, .down]
        }
        
        present(alert, animated: true)
    }
    
    // NUOVO: Salva il video nell'app (Documents directory)
    private func saveVideoToApp(videoURL: URL) {
        // Crea la directory "Videos" se non esiste
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let videosDirectory = documentsPath.appendingPathComponent("Videos")
        
        do {
            try FileManager.default.createDirectory(at: videosDirectory, withIntermediateDirectories: true, attributes: nil)
            
            // Genera un nome unico per il video
            let dateFormatter = DateFormatter()
            dateFormatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
            let timestamp = dateFormatter.string(from: Date())
            let filename = "SimpleCameraVideo_\(timestamp).mov"
            let destinationURL = videosDirectory.appendingPathComponent(filename)
            
            // Copia il video nella directory dell'app
            try FileManager.default.copyItem(at: videoURL, to: destinationURL)
            
            print("✅ Video salvato nell'app: \(destinationURL.path)")
            
            // Genera thumbnail per il video
            generateVideoThumbnailForApp(from: destinationURL) { [weak self] thumbnail in
                DispatchQueue.main.async {
                    guard let self = self, let thumbnail = thumbnail else {
                        print("❌ Errore nella generazione del thumbnail per l'app")
                        return
                    }
                    
                    // Notifica la HomeViewController tramite NotificationCenter
                    let userInfo: [String: Any] = [
                        "videoURL": destinationURL,
                        "thumbnail": thumbnail
                    ]
                    NotificationCenter.default.post(name: NSNotification.Name("VideoSavedToApp"), object: nil, userInfo: userInfo)
                    
                    // Feedback haptico di successo
                    let generator = UINotificationFeedbackGenerator()
                    generator.notificationOccurred(.success)
                    
                    // Mostra animazione di conferma
                    self.showVideoSaveSuccess(message: "Video salvato nell'app".loc)
                }
            }
            
            // Rimuovi il file temporaneo originale
            try? FileManager.default.removeItem(at: videoURL)
            
        } catch {
            print("❌ Errore nel salvare il video nell'app: \(error.localizedDescription)")
            showVideoSaveError("Errore nel salvare il video nell'app")
        }
    }
    
    // NUOVO: Genera thumbnail specifico per i video salvati nell'app
    private func generateVideoThumbnailForApp(from videoURL: URL, completion: @escaping (UIImage?) -> Void) {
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
    
    // NUOVO: Azione per scartare il video dalla preview
    @objc private func discardVideoFromPreview() {
        // Rimuovi il file video temporaneo
        if let videoURL = self.videoURL {
            try? FileManager.default.removeItem(at: videoURL)
        }
        
        hidePhotoPreviewOverlay()
    }

    // MARK: - Zoom Handling
    @objc private func discardPhotoFromPreview() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()

        UIView.animate(withDuration: 0.3, animations: {
            self.photoPreviewOverlay?.alpha = 0
        }, completion: { _ in
            self.photoPreviewOverlay?.removeFromSuperview()
            self.photoPreviewOverlay = nil
            self.photoPreviewImageView = nil
            self.savePhotoActionButton = nil
            self.discardPhotoButton = nil
            self.capturedPhotoImage = nil
            self.pendingPhotoProcessingID = nil
            self.videoURL = nil
            
            // Reset dello zoom per la prossima preview
            self.resetPreviewZoom()
            
            // Ripristina la camera live
            self.showCameraLiveView()
            
            // NUOVO: Assicurati che il bottone grana sia sempre visibile dopo l'annullamento
            // nil.isHidden = false // Grain system removed
            // nil.alpha = 1.0 // Grain system removed
        })

        showAllCameraControls(animated: true)
    }

    @objc private func savePhotoFromPreview() {
        // La foto è ancora in elaborazione (grana): non salvare la versione incompleta
        guard pendingPhotoProcessingID == nil else { return }
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)

        // Gestisci sia foto che video
        if let image = capturedPhotoImage {
            // Salva foto
            print("📷 DEBUG savePhotoFromPreview:")
            print("   📐 Dimensioni: \(image.size)")
            print("   🔄 Orientamento: \(image.imageOrientation.rawValue)")

            delegate?.didCaptureImage(image)
            print("✅ Foto salvata nell'app con successo!")
        } else if let videoURL = videoURL {
            // Salva video
            print("🎬 DEBUG saveVideoFromPreview:")
            print("   📁 URL: \(videoURL)")
            
            // Salva il video nella galleria
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: videoURL)
            }) { [weak self] success, error in
                DispatchQueue.main.async {
                    if success {
                        print("✅ Video salvato nella galleria con successo!")
                    } else {
                        print("❌ Errore nel salvataggio del video: \(error?.localizedDescription ?? "Unknown")")
                    }
                }
            }
        }

        // Nascondi l'overlay e ripristina la camera
        UIView.animate(withDuration: 0.3, animations: {
            self.photoPreviewOverlay?.alpha = 0
        }, completion: { _ in
            // Rimuovi l'overlay
            self.photoPreviewOverlay?.removeFromSuperview()
            self.photoPreviewOverlay = nil
            self.photoPreviewImageView = nil
            self.savePhotoActionButton = nil
            self.discardPhotoButton = nil
            self.capturedPhotoImage = nil
            self.pendingPhotoProcessingID = nil
            self.videoURL = nil
            
            // Reset dello zoom per la prossima preview
            self.resetPreviewZoom()
            
            // Ripristina la camera live
            self.showCameraLiveView()
            
            // Ripristina tutti i controlli della camera e torna alla home
            self.showAllCameraControls(animated: false)
            
            // Torna automaticamente alla home dopo aver salvato
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.dismissCamera()
            }
        })
    }
    
    // Metodo helper per normalizzare l'orientamento dell'immagine
    private func normalizeImageOrientation(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        
        UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
        image.draw(in: CGRect(origin: .zero, size: image.size))
        let normalizedImage = UIGraphicsGetImageFromCurrentImageContext() ?? image
        UIGraphicsEndImageContext()
        
        return normalizedImage
    }

    private func showAllCameraControls(animated: Bool) {
        // IMPORTANTE: Se i controlli film grain sono visibili, NON mostrar i controlli camera
        if isFilmGrainControlsVisible {
            print("🎞️ [DEBUG] showAllCameraControls called but film grain controls are visible - ignoring")
            return
        }
        
        let viewsToShow: [UIView?] = [
            backButton, menuButton, captureButton, showFiltersButton, switchCameraButton
        ] + zoomButtons

        let alpha: CGFloat = 1
        let duration: TimeInterval = animated ? 0.3 : 0.0

        UIView.animate(withDuration: duration) {
            for view in viewsToShow {
                view?.alpha = alpha
                view?.isHidden = false
            }
            
            // CORRETTO: Gestisci correttamente la pillola zoom in base allo stato della grana
            if self.availableZoomFactors.count > 1 {
                // Mostra la pillola zoom solo se la barra filtri è nascosta E non siamo in modalità grana
                let isFilterBarVisible = !(self.cameraFiltersBarHostingController?.view.isHidden ?? true)
                if !isFilterBarVisible { // && !self.isGrainMode // OLD GRAIN MODE REMOVED
                    self.zoomContainerView?.isHidden = false
                    self.zoomContainerView?.alpha = 1
                } else {
                    // Grain system removed - old zoom hiding logic removed
                    
                    // Grain system removed - old grain bar logic removed
                    /*
                    if let grainBar = grainIntensityBarHostingController?.view, grainType != .none {
                        grainBar.isHidden = false
                        grainBar.alpha = 1.0
                        self.view.bringSubviewToFront(grainBar)
                    }
                    */
                }
            }
        }
    }

    private func updateExposureUI() {
        guard let slider = exposureSlider, let label = exposureValueLabel else { return }
        label.text = "" // Nasconde i numeri dell'esposizione
    }

    @objc private func handleToggleOneXTo35mm(_ sender: UIButton) {
        if let index1x = availableZoomFactors.firstIndex(of: 1.0),
           let index35mm = availableZoomFactors.firstIndex(of: 1.5) {
            
            let newIndex = (currentZoomIndex == index1x) ? index35mm : index1x
            
            print("📸 DEBUG: Toggle 1x/35mm - da \(availableZoomFactors[currentZoomIndex])x a \(availableZoomFactors[newIndex])x")
            
            // CORRETTO: Usa switchToZoom per gestire correttamente il cambio camera
            switchToZoom(at: newIndex)
        }
    }

    @objc private func handleToggleTeleZoom(_ sender: UIButton) {
        let teleZooms = computedTeleToggleZooms().filter { availableZoomFactors.contains($0) }
        guard teleZooms.count > 1 else { return }

        let currentZoom = availableZoomFactors[currentZoomIndex]
        let currentFamilyIndex = teleZooms.firstIndex(of: currentZoom) ?? -1
        let nextFamilyIndex = (currentFamilyIndex + 1 + teleZooms.count) % teleZooms.count
        let nextZoom = teleZooms[nextFamilyIndex]

        guard let nextZoomIndex = availableZoomFactors.firstIndex(of: nextZoom) else { return }

        print("📸 DEBUG: Toggle tele - da \(currentZoom)x a \(nextZoom)x")
        switchToZoom(at: nextZoomIndex)
    }

    @objc private func handleZoomButtonTap(_ sender: UIButton) {
        // CORRETTO: Usa l'indice del bottone nell'array dei display zooms, non il tag
        let displayZooms = displayZoomLevels(from: availableZoomFactors)
        let buttonIndex = zoomButtons.firstIndex(of: sender) ?? 0
        
        guard buttonIndex < displayZooms.count else { return }
        
        let targetZoom = displayZooms[buttonIndex]
        
        // Trova l'indice reale nell'array availableZoomFactors
        guard let realIndex = availableZoomFactors.firstIndex(of: targetZoom) else { return }
        
        print("📸 DEBUG: Bottone \(buttonIndex) premuto, zoom \(targetZoom)x, indice reale \(realIndex)")
        
        // Usa il metodo switchToZoom che gestisce correttamente il cambio camera
        switchToZoom(at: realIndex)
    }
    
    // NUOVO: Metodo per animare il blur durante le transizioni
    func animateBlurAndSwitch(
        to targetZoom: CGFloat? = nil,
        peakAlpha: CGFloat = 0.24,
        preSwitchDuration: TimeInterval = 0.18,
        postSwitchDelay: TimeInterval = 0.04,
        postSwitchDuration: TimeInterval = 0.22,
        switchAction: @escaping () -> Void
    ) {
        // Feedback haptico per cambio camera o zoom
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()

        // Disabilita temporaneamente l'interazione per evitare tocchi multipli
        view.isUserInteractionEnabled = false

        // Configura il blur overlay
        blurOverlayView.frame = view.bounds
        view.bringSubviewToFront(blurOverlayView)

        // Transizione più morbida per evitare lo stacco secco tra lenti
        UIView.animate(withDuration: preSwitchDuration, delay: 0, options: [.curveEaseInOut], animations: {
            self.blurOverlayView.alpha = peakAlpha
        }) { _ in
            // Esegui l'azione di switch
            switchAction()

            // Aspetta un attimo, poi ri‑mostra la preview con la nuova configurazione
            DispatchQueue.main.asyncAfter(deadline: .now() + postSwitchDelay) {
                UIView.animate(withDuration: postSwitchDuration, delay: 0, options: [.curveEaseInOut], animations: {
                    self.blurOverlayView.alpha = 0.0
                }) { _ in
                    self.view.isUserInteractionEnabled = true
                }
            }
        }
    }

    private func applyZoomAfterLensSwitch(_ zoom: CGFloat, delay: TimeInterval = 0.035) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.applyZoomFactorSmoothly(zoom)
        }
    }

    private func switchToZoom(at index: Int) {
        guard index < availableZoomFactors.count else { 
            print("❌ Indice zoom non valido: \(index), disponibili: \(availableZoomFactors.count)")
            return 
        }
        let targetZoom = availableZoomFactors[index]
        currentZoomIndex = index
        
        print("📸 DEBUG: Switching to zoom \(targetZoom)x (indice \(index))")
        
        // IMMEDIATO: Aggiorna subito l'aspetto dei bottoni per feedback visivo istantaneo
        updateAllZoomButtonsAppearance()

        let teleNativeZoom = computedTelephotoNativeEquivalent()
        let currentUsesTele = isUsingTelephotoLens()
        let targetUsesTele = {
            guard let teleNativeZoom else { return false }
            return targetZoom >= teleNativeZoom
        }()
        let isCrossLensTransition = !isFrontCamera && currentUsesTele != targetUsesTele

        let performSwitch = {
            switch targetZoom {
            case 0.5:
                // CORRETTO: Cerca specificamente la camera ultra-wide
                if let ultraCamera = self.availableCameras.first(where: { $0.deviceType == .builtInUltraWideCamera }) {
                    print("📸 DEBUG: Trovata camera ultra-wide: \(ultraCamera.deviceType.rawValue)")
                    if self.backCamera?.uniqueID != ultraCamera.uniqueID {
                        self.reconfigureSession(to: ultraCamera)
                        self.applyZoomAfterLensSwitch(1.0)
                    } else {
                        self.applyZoomFactorSmoothly(1.0)
                    }
                    print("✅ Passato a camera ultra-wide per 0.5x")
                } else if self.isVirtualBackCamera {
                    // Se è una virtual camera, usa lo zoom digitale
                    print("📸 DEBUG: Virtual camera, usando zoom digitale 0.5x")
                    self.applyZoomFactorSmoothly(0.5)
                    print("✅ Usato zoom digitale 0.5x su virtual camera")
                } else {
                    print("❌ Camera ultra-wide non disponibile e non è virtual camera")
                    // Prova comunque lo zoom digitale
                    self.applyZoomFactorSmoothly(0.5)
                }
            case 1.0, 1.5:
                // Per la camera frontale, usa solo lo zoom digitale
                if self.isFrontCamera {
                    print("📸 DEBUG: Camera frontale, usando zoom digitale \(targetZoom)x")
                    self.applyZoomFactorSmoothly(targetZoom)
                    print("✅ Usato zoom digitale \(targetZoom)x su camera frontale")
                } else {
                    // Per la camera posteriore, assicurati di usare la camera wide principale
                    if let wideCamera = self.availableCameras.first(where: { $0.deviceType == .builtInWideAngleCamera }) {
                        print("📸 DEBUG: Passando a camera wide per \(targetZoom)x")
                        if self.backCamera?.uniqueID != wideCamera.uniqueID {
                            self.reconfigureSession(to: wideCamera)
                            self.applyZoomAfterLensSwitch(targetZoom)
                        } else {
                            self.applyZoomFactorSmoothly(targetZoom)
                        }
                        print("✅ Passato a camera wide per \(targetZoom)x")
                    } else {
                        print("📸 DEBUG: Camera wide non trovata, usando zoom digitale")
                        self.applyZoomFactorSmoothly(targetZoom)
                        print("✅ Usato zoom digitale \(targetZoom)x")
                    }
                }
            default:
                if let teleNativeZoom = self.computedTelephotoNativeEquivalent(),
                   let telephotoCamera = self.telephotoCamera() {
                    if targetZoom >= teleNativeZoom {
                        print("📸 DEBUG: Passando a camera telephoto per \(targetZoom)x")
                        let teleRelativeZoom = max(1.0, targetZoom / teleNativeZoom)
                        if self.backCamera?.uniqueID != telephotoCamera.uniqueID {
                            self.reconfigureSession(to: telephotoCamera)
                            self.applyZoomAfterLensSwitch(teleRelativeZoom)
                        } else {
                            self.applyZoomFactorSmoothly(teleRelativeZoom)
                        }
                        print("✅ Passato a camera telephoto per \(targetZoom)x con zoom relativo \(teleRelativeZoom)x")
                    } else if let wideCamera = self.primaryWideCamera() {
                        print("📸 DEBUG: Uso camera wide per \(targetZoom)x")
                        if self.backCamera?.uniqueID != wideCamera.uniqueID {
                            self.reconfigureSession(to: wideCamera)
                            self.applyZoomAfterLensSwitch(targetZoom)
                        } else {
                            self.applyZoomFactorSmoothly(targetZoom)
                        }
                        print("✅ Applicato \(targetZoom)x su camera wide")
                    } else {
                        print("📸 DEBUG: Zoom custom \(targetZoom)x")
                        self.applyZoomFactorSmoothly(targetZoom)
                        print("✅ Applicato zoom \(targetZoom)x")
                    }
                } else {
                    print("📸 DEBUG: Zoom custom \(targetZoom)x")
                    self.applyZoomFactorSmoothly(targetZoom)
                    print("✅ Applicato zoom \(targetZoom)x")
                }
            }
        }

        animateBlurAndSwitch(
            to: targetZoom,
            peakAlpha: isCrossLensTransition ? 0.30 : 0.24,
            preSwitchDuration: isCrossLensTransition ? 0.16 : 0.18,
            postSwitchDelay: isCrossLensTransition ? 0.12 : 0.04,
            postSwitchDuration: isCrossLensTransition ? 0.24 : 0.22,
            switchAction: performSwitch
        )
    }

    // NUOVO: Metodo helper per creare blend sicuro
private func createBlendedImage(original: CIImage, filtered: CIImage, intensity: CGFloat) -> CIImage? {
    return autoreleasepool { () -> CIImage? in
        guard let blendFilter = CIFilter(name: "CIBlendWithAlphaMask") else {
            print("⚠️ Impossibile creare filtro blend")
            return nil
        }
        
        blendFilter.setValue(filtered, forKey: kCIInputImageKey)
        blendFilter.setValue(original, forKey: kCIInputBackgroundImageKey)
        
        // Crea maschera per intensità
        let maskImage = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: intensity))
            .cropped(to: original.extent)
        blendFilter.setValue(maskImage, forKey: kCIInputMaskImageKey)
        
        return blendFilter.outputImage
    }
}

// NUOVO: Helper per ottenere la memoria disponibile
private func getAvailableMemory() -> UInt64 {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size)/4
    
    let kerr: kern_return_t = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
        }
    }
    
    if kerr == KERN_SUCCESS {
        // Stima approssimativa della memoria disponibile
        let totalMemory = ProcessInfo.processInfo.physicalMemory
        let usedMemory = UInt64(info.resident_size)
        return totalMemory - usedMemory
    }
    
    // Fallback: assumi 2GB se non riusciamo a leggere la memoria
    return 2 * 1024 * 1024 * 1024
}
}

// MARK: - NEW Film Grain VSCO System

extension CameraViewController {
    
    /// Configura il bottone per attivare/disattivare la grana cinematografica
    func setupFilmGrainButton() {
        let grainButton = UIButton(type: .system)
        grainButton.translatesAutoresizingMaskIntoConstraints = false
        
        // Usa lo stesso stile degli altri bottoni (come il blur)
        let buttonSize: CGFloat = 50
        grainButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        grainButton.layer.cornerRadius = buttonSize / 2
        grainButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        grainButton.layer.borderWidth = 1
        
        // Icona per la grana cinematografica - sparkles rappresenta meglio la grana del film
        let grainIcon = UIImage(systemName: "sparkles", 
                               withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)) ??
                       UIImage(systemName: "circle.dotted", 
                               withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)) ??
                       UIImage()
        grainButton.setImage(grainIcon, for: .normal)
        grainButton.tintColor = .white
        
        // Ombra per visibilità
        grainButton.layer.shadowColor = UIColor.black.cgColor
        grainButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        grainButton.layer.shadowRadius = 4
        grainButton.layer.shadowOpacity = 0.25
        
        grainButton.addTarget(self, action: #selector(filmGrainButtonTapped), for: .touchUpInside)
        
        view.addSubview(grainButton)
        self.grainButton = grainButton
        
        // Applica effetto blur al bottone grain
        applyBlurEffect(to: grainButton, radius: buttonSize / 2)
        
        // Posiziona il bottone più a sinistra e poco più in basso rispetto al bottone dei filtri
        NSLayoutConstraint.activate([
            grainButton.widthAnchor.constraint(equalToConstant: buttonSize),
            grainButton.heightAnchor.constraint(equalToConstant: buttonSize),
            grainButton.centerXAnchor.constraint(equalTo: showFiltersButton?.centerXAnchor ?? view.leadingAnchor, constant: -40),
            grainButton.bottomAnchor.constraint(equalTo: showFiltersButton?.topAnchor ?? view.safeAreaLayoutGuide.bottomAnchor, constant: 0)
        ])
        
        // Inizializza l'aspetto del bottone
        updateFilmGrainButtonAppearance()
    }
    
    /// Configura i controlli SwiftUI per intensità e dimensione della grana
    func setupFilmGrainControls() {
        let controlsView = FilmGrainControlsViewWrapper(
            initialIntensity: filmGrainIntensity,
            initialSize: filmGrainSize,
            onIntensityChanged: { [weak self] newIntensity in
                print("🎛️ BINDING: onIntensityChanged chiamato con valore: \(newIntensity)")
                self?.updateFilmGrainIntensity(newIntensity)
            },
            onSizeChanged: { [weak self] newSize in
                print("🎛️ BINDING: onSizeChanged chiamato con valore: \(newSize)")
                self?.updateFilmGrainSize(newSize)
            },
            onClose: { [weak self] in
                print("🎞️ Film Grain controls close button tapped")
                self?.hideFilmGrainControls()
            }
        )
        
        let hostingController = UIHostingController(rootView: controlsView)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.isHidden = true
        
        view.addSubview(hostingController.view)
        self.filmGrainControlsHostingController = hostingController
        
        // Posiziona i controlli nella parte inferiore dello schermo (più in basso)
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            hostingController.view.heightAnchor.constraint(equalToConstant: 150)
        ])
    }
    
    /// Azione del bottone grana cinematografica
    @objc func filmGrainButtonTapped() {
        print("🎞️ Film Grain button tapped")
        
        // Trigger haptic feedback
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
        
        if isFilmGrainControlsVisible {
            hideFilmGrainControls()
        } else {
            showFilmGrainControls()
        }
    }
    
    /// Mostra i controlli Film Grain
    private func showFilmGrainControls() {
        guard let controlsView = filmGrainControlsHostingController?.view else { 
            print("❌ [DEBUG] Film grain controls view is nil")
            return 
        }
        
        print("🎞️ [DEBUG] Showing film grain controls - START")
        isFilmGrainControlsVisible = true
        updateFilmGrainButtonAppearance()
        
        // Controlla che i controlli esistano prima di tentare di nasconderli
        print("🎞️ [DEBUG] Control states BEFORE hiding:")
        print("  captureButton exists: \(captureButton != nil)")
        print("  switchCameraButton exists: \(switchCameraButton != nil)")
        print("  zoomContainerView exists: \(zoomContainerView != nil)")
        
        if let captureBtn = captureButton {
            print("  captureButton isHidden: \(captureBtn.isHidden)")
        }
        if let zoomView = zoomContainerView {
            print("  zoomContainerView isHidden: \(zoomView.isHidden)")
        }
        
        // Nascondi altri controlli che potrebbero essere in conflitto
        hideCameraFilterBar()
        
        // PRIMO: Nascondi immediatamente i controlli prima dell'animazione
        print("🎞️ [DEBUG] Calling updateCameraControlsVisibility(hide: true)")
        updateCameraControlsVisibility(hide: true)
        
        // Controlla che i controlli siano effettivamente nascosti
        print("🎞️ [DEBUG] Control states AFTER hiding:")
        if let captureBtn = captureButton {
            print("  captureButton isHidden: \(captureBtn.isHidden)")
        }
        if let zoomView = zoomContainerView {
            print("  zoomContainerView isHidden: \(zoomView.isHidden)")
        }
        
        controlsView.isHidden = false
        controlsView.alpha = 0
        controlsView.transform = CGAffineTransform(translationX: 0, y: 50)
        
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0, options: .curveEaseOut) {
            controlsView.alpha = 1.0
            controlsView.transform = .identity
        }
        
        print("🎞️ [DEBUG] Showing film grain controls - END")
    }
    
    /// Nascondi i controlli Film Grain
    private func hideFilmGrainControls() {
        guard let controlsView = filmGrainControlsHostingController?.view else { return }
        
        isFilmGrainControlsVisible = false
        updateFilmGrainButtonAppearance()
        
        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseInOut) {
            controlsView.alpha = 0
            controlsView.transform = CGAffineTransform(translationX: 0, y: 50)
        } completion: { _ in
            controlsView.isHidden = true
            controlsView.transform = .identity
        }
        
        // Mostra altri elementi UI
        updateCameraControlsVisibility(hide: false)
    }
    
    /// Aggiorna l'intensità della grana cinematografica
    private func updateFilmGrainIntensity(_ newIntensity: CGFloat) {
        let oldIntensity = filmGrainIntensity
        filmGrainIntensity = max(0.0, min(2.0, newIntensity))  // Aumentato da 1.0 a 2.0
        print("🎞️ Film Grain intensity updated: \(oldIntensity) → \(filmGrainIntensity)")
        updateFilmGrainButtonAppearance()
        
        // IMPORTANTE: Forza aggiornamento immediato del preview se la grana è attiva
        if filmGrainIntensity != oldIntensity {
            print("🔄 Forzando aggiornamento preview per nuova intensità grana")
            // Il frame corrente verrà aggiornato automaticamente dal captureOutput
        }
    }
    
    /// Aggiorna la dimensione della grana cinematografica
    private func updateFilmGrainSize(_ newSize: CGFloat) {
        filmGrainSize = max(0.1, min(2.0, newSize))  // Ridotto da 0.1...5.0 a 0.1...2.0
        print("🎞️ Film Grain size updated: \(filmGrainSize)")
    }
    
    /// Aggiorna l'aspetto del bottone grana per riflettere lo stato corrente
    private func updateFilmGrainButtonAppearance() {
        guard let grainButton = grainButton else { return }
        
        let hasGrainEffect = filmGrainIntensity > 0.01
        let isActive = isFilmGrainControlsVisible
        
        UIView.animate(withDuration: 0.2) {
            if isActive {
                // Stato attivo (controlli visibili)
                grainButton.backgroundColor = MOYAColors.buttons
                grainButton.tintColor = .black
                grainButton.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
            } else if hasGrainEffect {
                // Ha effetto grana applicato
                grainButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.5)
                grainButton.tintColor = MOYAColors.buttons
                grainButton.transform = .identity
            } else {
                // Stato normale
                grainButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
                grainButton.tintColor = .white
                grainButton.transform = .identity
            }
        }
    }
    
    /// Applica la grana cinematografica al frame corrente (live preview)
    private func applyFilmGrainToFrame(_ ciImage: CIImage) -> CIImage {
        guard filmGrainIntensity > 0.01 else { return ciImage }

        // Stessi parametri della foto per coerenza visiva
        let grainConfig = CleanGrainConfig(
            intensity: filmGrainIntensity,
            size: filmGrainSize,
            shadowBias: 0.35,
            blend: .softLight
        )

        // Grafo CIImage puro: niente render intermedio né UIImage per frame.
        // I clamp riproducono i passaggi a 8 bit del vecchio percorso (render → UIImage).
        let extent = ciImage.extent
        return CleanGrainProcessor.shared
            .grainedImage(from: ciImage.clampedToUnitRange(), config: grainConfig)
            .clampedToUnitRange()
            .cropped(to: extent)
    }
    
    /// Applica la grana cinematografica alla foto ad alta risoluzione
    private func applyFilmGrainToPhoto(_ image: UIImage) -> UIImage {
        guard filmGrainIntensity > 0.01 else { return image }
        
        let originalSize = image.size
        let originalScale = image.scale
        let realPixelSize = CGSize(width: originalSize.width * originalScale, height: originalSize.height * originalScale)
        
        print("📸 Applicando grana ALTA QUALITÀ alla foto")
        print("   🖼️ Dimensioni logiche: \(originalSize)")
        print("   📱 Scala dispositivo: \(originalScale)x")
        print("   🔍 Pixel reali: \(realPixelSize)")
        print("   🎞️ Intensità grana: \(filmGrainIntensity)")
        print("   📏 Dimensione grana: \(filmGrainSize)")
        
        // Configurazione ottimizzata per foto ad alta risoluzione
        let grainConfig = CleanGrainConfig(
            intensity: filmGrainIntensity,
            size: filmGrainSize,
            shadowBias: 0.35, // Valore tipico VSCO per ombre naturali
            blend: .softLight // Blend mode morbido per effetto professionale
        )
        
        print("📊 CONFIG FOTO: intensità=\(filmGrainIntensity), size=\(filmGrainSize), shadowBias=0.35, blend=softLight")
        
        // Applica la grana usando CleanGrainProcessor ottimizzato
        guard let grainedImage = CleanGrainProcessor.shared.apply(to: image, config: grainConfig) else {
            print("⚠️ Fallback: impossibile applicare grana cinematografica")
            return image
        }
        
        // Verifica che la qualità sia stata preservata
        let finalSize = grainedImage.size
        let finalScale = grainedImage.scale
        print("✅ Grana applicata - Qualità preservata:")
        print("   📐 Dimensioni finali: \(finalSize) (scala: \(finalScale)x)")
        print("   🎯 Pixel finali: \(CGSize(width: finalSize.width * finalScale, height: finalSize.height * finalScale))")
        
        return grainedImage
    }
    
    /// Metodo pubblico per nascondere i controlli grana da altri controller
    func hideFilmGrainControlsIfVisible() {
        if isFilmGrainControlsVisible {
            hideFilmGrainControls()
        }
    }
}

// NUOVO: Alert per permessi camera
extension CameraViewController {
    private func showCameraPermissionAlert() {
        DispatchQueue.main.async { [weak self] in
            let alert = UIAlertController(
                title: "Accesso alla fotocamera richiesto",
                message: "L'app ha bisogno dell'accesso alla fotocamera per funzionare. Puoi abilitarlo nelle Impostazioni.",
                preferredStyle: .alert
            )
            
            alert.addAction(UIAlertAction(title: "Impostazioni", style: .default) { _ in
                if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(settingsUrl)
                }
            })
            
            alert.addAction(UIAlertAction(title: "Annulla", style: .cancel) { _ in
                self?.dismiss(animated: true)
            })
            
            self?.present(alert, animated: true)
        }
    }
    
    // NUOVO: Gestione fallimenti avvio camera per iPhone 16
    private func handleCameraStartupFailure() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            
            // Prova a riavviare con preset più conservativo
            self.retryWithLowerQuality()
            
            // Mostra un messaggio di errore dopo un tentativo fallito
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                if self.captureSession?.isRunning != true {
                    let alert = UIAlertController(
                        title: "Errore fotocamera",
                        message: "Impossibile avviare la fotocamera. Potrebbe essere dovuto alla memoria limitata del dispositivo. Prova a chiudere altre app.",
                        preferredStyle: .alert
                    )
                    
                    alert.addAction(UIAlertAction(title: "Riprova", style: .default) { _ in
                        self.setupCamera()
                    })
                    
                    alert.addAction(UIAlertAction(title: "Chiudi", style: .cancel) { _ in
                        self.dismiss(animated: true)
                    })
                    
                    self.present(alert, animated: true)
                }
            }
        }
    }
    
    // NUOVO: Riprova con qualità inferiore per dispositivi con poca memoria
    private func retryWithLowerQuality() {
        guard let session = captureSession else { return }
        
        session.beginConfiguration()
        
        // Prova con preset progressivamente più bassi
        let fallbackPresets: [AVCaptureSession.Preset] = [
            .high,
            .medium,
            .low,
            .cif352x288
        ]
        
        for preset in fallbackPresets {
            if session.canSetSessionPreset(preset) {
                session.sessionPreset = preset
                print("⚠️ Fallback a preset: \(preset.rawValue)")
                break
            }
        }
        
        session.commitConfiguration()
        
        // Prova ad avviare con il nuovo preset
        if !session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async {
                session.startRunning()
            }
        }
    }
    
    // MARK: - Premium Features Control
    private func showPremiumRequiredAlert() {
        UserDefaults.standard.set(true, forKey: "isPremiumUser")
    }
    
    private func showPremiumFromCamera() {
        UserDefaults.standard.set(true, forKey: "isPremiumUser")
    }
    
    private func showPremiumRequiredForFoldersAlert() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // Backdrop con blur
        let backdrop = UIView(frame: view.bounds)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        backdrop.alpha = 0
        
        // Blur effect
        let blurEffect = UIBlurEffect(style: ThemeManager.shared.isDarkMode ? .systemMaterialDark : .systemMaterial)
        let blurView = UIVisualEffectView(effect: blurEffect)
        blurView.frame = backdrop.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backdrop.addSubview(blurView)
        
        view.addSubview(backdrop)
        
        // Container del popup
        let popupContainer = UIView()
        popupContainer.backgroundColor = MOYAColors.texture
        popupContainer.layer.cornerRadius = 20
        popupContainer.layer.shadowColor = UIColor.black.cgColor
        popupContainer.layer.shadowOffset = CGSize(width: 0, height: 10)
        popupContainer.layer.shadowRadius = 20
        popupContainer.layer.shadowOpacity = 0.3
        popupContainer.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(popupContainer)
        
        // Icona premium
        let premiumIcon = UILabel()
        premiumIcon.text = "🗂️"
        premiumIcon.font = UIFont.systemFont(ofSize: 40)
        premiumIcon.textAlignment = .center
        premiumIcon.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(premiumIcon)
        
        // Titolo
        let titleLabel = UILabel()
        titleLabel.text = "Premium Richiesto".loc
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 24) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        }
        titleLabel.textColor = MOYAColors.titleText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(titleLabel)
        
        // Messaggio
        let messageLabel = UILabel()
        messageLabel.text = "Le cartelle dei filtri sono una funzionalità premium. Sblocca l'accesso a tutte le collezioni di filtri professionali.".loc
        messageLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        messageLabel.textColor = MOYAColors.uiElements
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(messageLabel)
        
        // Bottone Scopri Premium
        let premiumButton = createPremiumButton(
            title: "🌟 " + "Discover Premium".loc,
            subtitle: nil,
            isHighlighted: true
        )
        premiumButton.addTarget(self, action: #selector(premiumFoldersButtonTapped(_:)), for: .touchUpInside)
        popupContainer.addSubview(premiumButton)
        
        // Bottone Annulla
        let cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla".loc, for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        cancelButton.setTitleColor(MOYAColors.uiElements.withAlphaComponent(0.7), for: .normal)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.addTarget(self, action: #selector(dismissPremiumFoldersPopup(_:)), for: .touchUpInside)
        popupContainer.addSubview(cancelButton)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            // Popup container
            popupContainer.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            popupContainer.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            popupContainer.widthAnchor.constraint(equalToConstant: 320),
            
            // Premium icon
            premiumIcon.topAnchor.constraint(equalTo: popupContainer.topAnchor, constant: 24),
            premiumIcon.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            
            // Title
            titleLabel.topAnchor.constraint(equalTo: premiumIcon.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Message
            messageLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            messageLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            messageLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Premium button
            premiumButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 24),
            premiumButton.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            premiumButton.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            premiumButton.heightAnchor.constraint(equalToConstant: 56),
            
            // Cancel button
            cancelButton.topAnchor.constraint(equalTo: premiumButton.bottomAnchor, constant: 16),
            cancelButton.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            cancelButton.bottomAnchor.constraint(equalTo: popupContainer.bottomAnchor, constant: -20),
            cancelButton.heightAnchor.constraint(equalToConstant: 44)
        ])
        
        // Animazione di entrata
        popupContainer.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: []) {
            backdrop.alpha = 1
            popupContainer.transform = .identity
        }
        
        // Salva il riferimento per la dismissione
        backdrop.tag = 1001
        
        // Tap per chiudere
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissPremiumFoldersPopupGesture))
        backdrop.addGestureRecognizer(tapGesture)
    }
    
    // MARK: - Premium Folders Popup Support Methods
    
    private func createPremiumButton(title: String, subtitle: String?, isHighlighted: Bool) -> UIButton {
        let button = UIButton(type: .custom)
        button.backgroundColor = isHighlighted ? MOYAColors.buttons : MOYAColors.background
        button.layer.cornerRadius = 16
        button.layer.borderWidth = isHighlighted ? 0 : 1.5
        button.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.3).cgColor
        button.translatesAutoresizingMaskIntoConstraints = false
        
        // Container principale per tutto il contenuto
        let mainContainer = UIView()
        mainContainer.isUserInteractionEnabled = false
        mainContainer.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(mainContainer)
        
        // Container per emoji e testo (orizzontale)
        let contentContainer = UIStackView()
        contentContainer.axis = .horizontal
        contentContainer.spacing = 8
        contentContainer.alignment = .center
        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        mainContainer.addSubview(contentContainer)
        
        // Emoji separata (se presente nel titolo)
        if title.contains("🌟") || title.contains("📱") || title.contains("🔄") {
            let emojiLabel = UILabel()
            let emoji = title.contains("🌟") ? "🌟" : (title.contains("📱") ? "📱" : "🔄")
            emojiLabel.text = emoji
            emojiLabel.font = UIFont.systemFont(ofSize: 20)
            emojiLabel.translatesAutoresizingMaskIntoConstraints = false
            emojiLabel.widthAnchor.constraint(equalToConstant: 24).isActive = true
            contentContainer.addArrangedSubview(emojiLabel)
        }
        
        // Container per il testo (verticale)
        let textStack = UIStackView()
        textStack.axis = .vertical
        textStack.spacing = 2
        textStack.alignment = .leading
        textStack.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addArrangedSubview(textStack)
        
        // Titolo principale (senza emoji)
        let titleLabel = UILabel()
        let cleanTitle = title.replacingOccurrences(of: "🌟 ", with: "").replacingOccurrences(of: "📱 ", with: "").replacingOccurrences(of: "🔄 ", with: "")
        titleLabel.text = cleanTitle
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = isHighlighted ? .white : MOYAColors.uiElements
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        textStack.addArrangedSubview(titleLabel)
        
        // Sottotitolo se presente
        if let subtitle = subtitle {
            let subtitleLabel = UILabel()
            subtitleLabel.text = subtitle
            subtitleLabel.font = UIFont.systemFont(ofSize: 13, weight: .medium)
            subtitleLabel.textColor = isHighlighted ? UIColor.white.withAlphaComponent(0.9) : MOYAColors.buttons
            subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
            textStack.addArrangedSubview(subtitleLabel)
        }
        
        // Layout constraints
        NSLayoutConstraint.activate([
            mainContainer.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            mainContainer.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            contentContainer.topAnchor.constraint(equalTo: mainContainer.topAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: mainContainer.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: mainContainer.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: mainContainer.bottomAnchor)
        ])
        
        // Effetto di feedback al tocco
        button.addTarget(self, action: #selector(buttonTouchDown(_:)), for: .touchDown)
        button.addTarget(self, action: #selector(buttonTouchUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        
        return button
    }
    
    @objc private func buttonTouchDown(_ sender: UIButton) {
        UIView.animate(withDuration: 0.1) {
            sender.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }
    }
    
    @objc private func buttonTouchUp(_ sender: UIButton) {
        UIView.animate(withDuration: 0.1) {
            sender.transform = .identity
        }
    }
    
    @objc private func premiumFoldersButtonTapped(_ sender: UIButton) {
        dismissPremiumFoldersPopupByTag()
        showPremiumFromCamera()
    }
    
    @objc private func dismissPremiumFoldersPopup(_ sender: UIButton) {
        dismissPremiumFoldersPopupByTag()
    }
    
    @objc private func dismissPremiumFoldersPopupGesture() {
        dismissPremiumFoldersPopupByTag()
    }
    
    private func dismissPremiumFoldersPopupByTag() {
        guard let backdrop = view.subviews.first(where: { $0.tag == 1001 }) else { return }
        
        UIView.animate(withDuration: 0.25, animations: {
            backdrop.alpha = 0
            backdrop.subviews.last?.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        }) { _ in
            backdrop.removeFromSuperview()
        }
    }
    
    // MARK: - Video Recording Methods
    
    private func startVideoRecording() {
        // NUOVO: Chiudi automaticamente la barra filtri se aperta
        if let hostingController = cameraFiltersBarHostingController, !hostingController.view.isHidden {
            hideCameraFilterBar()
        }
        
        // Verifica che la sessione sia in esecuzione
        guard let captureSession = captureSession, captureSession.isRunning else {
            print("❌ Sessione camera non attiva")
            showVideoError("Sessione camera non attiva")
            return
        }
        
        guard !isRecordingVideo else {
            print("⚠️ Registrazione già in corso")
            return
        }
        
        // Verifica permessi microfono
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                if granted {
                    // Il microfono entra nella sessione solo in modalità Video: assicurati che
                    // sia configurato (serve se il permesso è stato appena concesso) e poi registra.
                    self.updateAudioInputForCurrentMode { [weak self] in
                        guard let self = self, !self.isRecordingVideo else { return }
                        // NOTA: con la sola grana (senza filtro) si usa ancora MovieOutput, che non
                        // registra la grana. Passare ad AVAssetWriter oggi farebbe perdere l'audio:
                        // si sistema nella Fase 5 (registratore unico con audio).
                        if (self.isApplyingLUT && self.cameraSelectedFilterName != nil) {
                            self.startVideoRecordingWithFilters()
                        } else {
                            self.proceedWithVideoRecording()
                        }
                    }
                } else {
                    self.showVideoError("Permessi microfono necessari per registrare video")
                }
            }
        }
    }
    
    private func proceedWithVideoRecording() {
        guard let movieOutput = movieOutput else { return }
        
        // Feedback haptico per inizio registrazione
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.impactOccurred()
        
        // Crea URL temporaneo per il video
        let documentsPath = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true)[0]
        let videoPath = documentsPath + "/temp_video_\(Int(Date().timeIntervalSince1970)).mov"
        let videoURL = URL(fileURLWithPath: videoPath)
        
        // Verifica che l'output sia connesso
        guard movieOutput.connections.count > 0 else {
            print("❌ Movie output non ha connessioni")
            showVideoError("Configurazione video non valida")
            return
        }
        
        // Inizia la registrazione
        movieOutput.startRecording(to: videoURL, recordingDelegate: self)
        
        isRecordingVideo = true
        videoRecordingStartTime = Date()
        
        // Aggiorna UI
        updateCaptureButtonForRecording(isRecording: true)
        showRecordingTimer()
        
        print("🎥 Inizio registrazione video: \(videoURL.lastPathComponent)")
    }
    
    private func showVideoError(_ message: String) {
        let alert = UIAlertController(title: "Errore Video", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    // NUOVO: Metodo per registrazione video con filtri usando AVAssetWriter
    private func startVideoRecordingWithFilters() {
        // Reset contatori per nuova registrazione
        videoFrameCount = 0
        lastVideoTimestamp = CMTime.zero
        
        // Feedback haptico per inizio registrazione
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.impactOccurred()
        
        // Crea URL temporaneo per il video
        let documentsPath = NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true)[0]
        let videoPath = documentsPath + "/filtered_video_\(Int(Date().timeIntervalSince1970)).mov"
        let videoURL = URL(fileURLWithPath: videoPath)
        currentVideoURL = videoURL
        
        // CORRETTO: Usa la risoluzione video selezionata dall'utente
        let videoDimensions: CGSize
        let aspectRatio: CGFloat = currentResolutionIndex == 0 ? (3.0/4.0) : (9.0/16.0)
        
        // Determina la risoluzione video in base alla selezione dell'utente
        let baseWidth: CGFloat
        let selectedVideoResolution = availableVideoResolutions[currentVideoResolutionIndex]
        
        switch selectedVideoResolution {
        case "720p":
            baseWidth = 1280
            print("📹 DEBUG: Usando risoluzione 720p @ 60fps per video (utente)")
        case "1080p":
            baseWidth = 1920
            print("📹 DEBUG: Usando risoluzione 1080p @ 60fps per video (utente)")
        default:
            baseWidth = 1920  // Default a 1080p
            print("📹 DEBUG: Risoluzione sconosciuta, usando 1080p @ 60fps")
        }
        
        let baseHeight = baseWidth / aspectRatio
        videoDimensions = CGSize(width: baseWidth, height: baseHeight)
        print("📹 DEBUG: Dimensioni video finali: \(videoDimensions) (ratio: \(aspectRatio))")
        
        // Assicurati che le dimensioni siano divisibili per 16 (requirement H.264)
        let alignedWidth = Int(videoDimensions.width / 16) * 16
        let alignedHeight = Int(videoDimensions.height / 16) * 16
        let finalDimensions = CGSize(width: alignedWidth, height: alignedHeight)
        
        print("📹 DEBUG: Dimensioni finali allineate: \(finalDimensions)")
        
        // Configura AVAssetWriter
        do {
            assetWriter = try AVAssetWriter(outputURL: videoURL, fileType: .mov)
            
            // Configura input video con qualità ottimizzata per risoluzione @ 60fps
            let videoBitRate: Int
            if finalDimensions.width >= 1920 {
                videoBitRate = 15000000 // 15 Mbps per 1080p @ 60fps
            } else {
                videoBitRate = 8000000  // 8 Mbps per 720p @ 60fps
            }
            
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(finalDimensions.width),
                AVVideoHeightKey: Int(finalDimensions.height),
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: videoBitRate,
                    AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                    AVVideoExpectedSourceFrameRateKey: 30,  // CORRETTO: Specifica 30fps per stabilità
                    AVVideoMaxKeyFrameIntervalKey: 30        // Keyframe ogni secondo a 30fps
                ]
            ]
            
            assetWriterVideoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            assetWriterVideoInput?.expectsMediaDataInRealTime = true
            
            // Configura pixel buffer adaptor con dimensioni reali
            let pixelBufferAttributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(finalDimensions.width),
                kCVPixelBufferHeightKey as String: Int(finalDimensions.height)
            ]
            
            assetWriterInputPixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
                assetWriterInput: assetWriterVideoInput!,
                sourcePixelBufferAttributes: pixelBufferAttributes
            )
            
            // Aggiungi input all'asset writer
            if assetWriter!.canAdd(assetWriterVideoInput!) {
                assetWriter!.add(assetWriterVideoInput!)
            }
            
            // Avvia la sessione di scrittura
            if assetWriter!.startWriting() {
                assetWriter!.startSession(atSourceTime: CMTime.zero)
                
                // Aggiorna stato
                isRecordingVideo = true
                videoRecordingStartTime = Date()
                updateCaptureButtonForRecording(isRecording: true)
                showRecordingTimer()
                
                print("🎬 Registrazione video con filtri avviata: \(videoURL.lastPathComponent)")
                print("📹 Aspect ratio video: \(finalDimensions.width / finalDimensions.height)")
            } else {
                print("❌ Errore avvio AVAssetWriter: \(assetWriter?.error?.localizedDescription ?? "Unknown")")
                showVideoError("Errore configurazione registrazione")
                resetVideoRecordingState()
            }
            
        } catch {
            print("❌ Errore creazione AVAssetWriter: \(error.localizedDescription)")
            showVideoError("Errore configurazione registrazione")
            resetVideoRecordingState()
        }
    }
    
    // NUOVO: Metodo per resettare lo stato di registrazione
    private func resetVideoRecordingState() {
        assetWriter = nil
        assetWriterVideoInput = nil
        assetWriterInputPixelBufferAdaptor = nil
        currentVideoURL = nil
        
        // Reset contatori video
        videoFrameCount = 0
        lastVideoTimestamp = CMTime.zero
        videoRecordingStartTimestamp = CMTime.zero
        
        isRecordingVideo = false
        videoRecordingStartTime = nil
        recordingTimer?.invalidate()
        recordingTimer = nil
    }
    
    private func stopVideoRecording() {
        guard isRecordingVideo else {
            print("⚠️ Nessuna registrazione in corso")
            return
        }
        
        // Feedback haptico per fine registrazione
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // NUOVO: Decide quale metodo di stop usare
        if currentVideoURL != nil && assetWriter != nil {
            // Ferma registrazione con AVAssetWriter (con filtri)
            stopVideoRecordingWithFilters()
        } else if let movieOutput = movieOutput {
            // Ferma registrazione standard
            movieOutput.stopRecording()
        }
        
        // Aggiorna UI comune
        isRecordingVideo = false
        videoRecordingStartTime = nil
        updateCaptureButtonForRecording(isRecording: false)
        hideRecordingTimer()
        
        print("🎥 Fine registrazione video")
    }
    
    // NUOVO: Metodo per fermare registrazione con filtri
    private func stopVideoRecordingWithFilters() {
        guard let assetWriter = assetWriter,
              let assetWriterVideoInput = assetWriterVideoInput else {
            return
        }
        
        videoWritingQueue.async { [weak self] in
            guard let self = self else { return }
            
            // Marca la fine dell'input
            assetWriterVideoInput.markAsFinished()
            
            // Finalizza la scrittura
            assetWriter.finishWriting { [weak self] in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    
                    if assetWriter.status == .completed {
                        print("✅ Registrazione video con filtri completata")
                        if let videoURL = self.currentVideoURL {
                            // Simula il callback del delegate
                            self.handleVideoRecordingCompletion(videoURL: videoURL)
                        }
                    } else {
                        print("❌ Errore finalizzazione video: \(assetWriter.error?.localizedDescription ?? "Unknown")")
                        self.showVideoError("Errore salvataggio video")
                    }
                    
                    // Reset stato
                    self.resetVideoRecordingState()
                }
            }
        }
    }
    
    // NUOVO: Handler unificato per completamento registrazione video
    private func handleVideoRecordingCompletion(videoURL: URL) {
        // Genera thumbnail del video
        generateVideoThumbnail(from: AVAsset(url: videoURL)) { [weak self] thumbnail in
            DispatchQueue.main.async {
                guard let self = self else { return }
                // Usa la stessa interfaccia di preview delle foto ma per video
                self.showVideoPreviewOverlay(videoURL: videoURL, thumbnail: thumbnail)
            }
        }
    }
    
    private func updateCaptureButtonForRecording(isRecording: Bool) {
        guard let captureButton = captureButton else { return }
        
        // NUOVO: Aggiorna anche l'aspetto del bottone filtri
        updateFiltersButtonForRecording(isRecording: isRecording)
        
        if isRecording {
            // Durante la registrazione: quadrato rosso
            UIView.animate(withDuration: 0.3) {
                self.safelyManageCaptureButtonLayers { [weak self] in
                    guard let self = self, let captureButton = self.captureButton else { return }
                    
                    // Rimuovi i layer esistenti
                    self.removeCaptureButtonShapeLayers()
                    
                    let buttonDiameter = captureButton.bounds.width
                    let center = CGPoint(x: buttonDiameter/2, y: buttonDiameter/2)
                    
                    // Ring esterno con dashes
                    let outerRing = CAShapeLayer()
                    outerRing.name = "recordingOuterRing"
                    let outerRadius: CGFloat = buttonDiameter/2 - (self.isMaxDevice ? 10 : 8)
                    let outerPath = UIBezierPath(arcCenter: center,
                                               radius: outerRadius,
                                               startAngle: 0,
                                               endAngle: .pi*2,
                                               clockwise: true)
                    outerRing.path = outerPath.cgPath
                    outerRing.strokeColor = UIColor.red.withAlphaComponent(0.8).cgColor
                    outerRing.fillColor = UIColor.clear.cgColor
                    outerRing.lineWidth = self.isMaxDevice ? 4 : 3
                    outerRing.lineDashPattern = [2, 4]
                    captureButton.layer.addSublayer(outerRing)
                    
                    // Quadrato interno rosso
                    let squareSize: CGFloat = self.isMaxDevice ? 32 : 26
                    let squareLayer = CAShapeLayer()
                    squareLayer.name = "recordingSquare"
                    let squareRect = CGRect(x: center.x - squareSize/2,
                                          y: center.y - squareSize/2,
                                          width: squareSize,
                                          height: squareSize)
                    let squarePath = UIBezierPath(roundedRect: squareRect, cornerRadius: 4)
                    squareLayer.path = squarePath.cgPath
                    squareLayer.fillColor = UIColor.red.cgColor
                    captureButton.layer.addSublayer(squareLayer)
                }
            }
        } else {
            // Ripristina aspetto video normale (cerchio rosso)
            updateCaptureButtonForCurrentMode()
        }
    }
    
    // NUOVO: Metodo per aggiornare l'aspetto del bottone filtri durante la registrazione
    private func updateFiltersButtonForRecording(isRecording: Bool) {
        guard let button = showFiltersButton else { return }
        
        UIView.animate(withDuration: 0.3) {
            if isRecording {
                // Durante registrazione: scurisci il bottone per indicare che è disabilitato
                button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.1) // Molto più scuro
                button.tintColor = UIColor.white.withAlphaComponent(0.3) // Icona sbiadita
                button.layer.borderColor = UIColor.white.withAlphaComponent(0.1).cgColor
                
                // NUOVO: Disabilita anche la pillola zoom durante la registrazione
                self.zoomContainerView?.isUserInteractionEnabled = false
                self.zoomContainerView?.alpha = 0.3 // Sbiadisci visualmente
                
                // NUOVO: Disabilita il bottone cambio camera durante la registrazione
                self.switchCameraButton?.isUserInteractionEnabled = false
                self.switchCameraButton?.alpha = 0.3 // Sbiadisci visivamente
                
                // NUOVO: Disabilita anche il bottone grana durante la registrazione
                self.grainButton?.isUserInteractionEnabled = false
                self.grainButton?.alpha = 0.3 // Sbiadisci visivamente
            } else {
                // Ripristina aspetto normale
                button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
                button.tintColor = .white
                button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
                
                // NUOVO: Riabilita la pillola zoom 
                self.zoomContainerView?.isUserInteractionEnabled = true
                self.zoomContainerView?.alpha = 1.0 // Ripristina opacità
                
                // NUOVO: Riabilita il bottone cambio camera
                self.switchCameraButton?.isUserInteractionEnabled = true
                self.switchCameraButton?.alpha = 1.0 // Ripristina opacità
                
                // NUOVO: Riabilita anche il bottone grana
                self.grainButton?.isUserInteractionEnabled = true
                self.grainButton?.alpha = 1.0 // Ripristina opacità
            }
        }
    }
    
    private func showRecordingTimer() {
        guard let recordingTimePill = recordingTimePill else { return }
        
        recordingTimePill.isHidden = false
        recordingTimePill.alpha = 0
        recordingTimePill.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        
        // Animazione di entrata elegante
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.5, options: [.curveEaseOut], animations: {
            recordingTimePill.alpha = 1.0
            recordingTimePill.transform = .identity
        })
        
        // Avvia il timer per aggiornare il tempo
        recordingTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateRecordingTime()
        }
    }
    
    private func hideRecordingTimer() {
        guard let recordingTimePill = recordingTimePill else { return }
        
        // Ferma il timer
        recordingTimer?.invalidate()
        recordingTimer = nil
        
        UIView.animate(withDuration: 0.3, animations: {
            recordingTimePill.alpha = 0
            recordingTimePill.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        }) { _ in
            recordingTimePill.isHidden = true
            recordingTimePill.transform = .identity
        }
    }
    
    private func updateRecordingTime() {
        guard let startTime = videoRecordingStartTime,
              let recordingTimeLabel = recordingTimeLabel else { return }
        
        let elapsedTime = Date().timeIntervalSince(startTime)
        let minutes = Int(elapsedTime) / 60
        let seconds = Int(elapsedTime) % 60
        
        recordingTimeLabel.text = String(format: "%02d:%02d", minutes, seconds)
    }
    
    // MARK: - Recording Timer Border Animation
    
    private func startRecordingBorderPulse() {
        guard let recordingTimeLabel = recordingTimeLabel else { return }
        
        let pulseAnimation = CABasicAnimation(keyPath: "borderColor")
        pulseAnimation.fromValue = UIColor.red.withAlphaComponent(0.8).cgColor
        pulseAnimation.toValue = UIColor.red.withAlphaComponent(0.3).cgColor
        pulseAnimation.duration = 1.0
        pulseAnimation.autoreverses = true
        pulseAnimation.repeatCount = .infinity
        pulseAnimation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        
        recordingTimeLabel.layer.add(pulseAnimation, forKey: "borderPulse")
    }
    
    private func stopRecordingBorderPulse() {
        guard let recordingTimeLabel = recordingTimeLabel else { return }
        recordingTimeLabel.layer.removeAnimation(forKey: "borderPulse")
    }
    
    // MARK: - AVCaptureFileOutputRecordingDelegate
    
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        print("✅ Registrazione video iniziata: \(fileURL.lastPathComponent)")
    }
    
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        if let error = error {
            print("❌ Errore durante registrazione video: \(error.localizedDescription)")
            DispatchQueue.main.async {
                self.showVideoSaveError("Errore durante la registrazione")
            }
            return
        }
        
        print("✅ Registrazione video completata: \(outputFileURL.lastPathComponent)")
        
        // Usa il nuovo handler unificato
        DispatchQueue.main.async {
            self.handleVideoRecordingCompletion(videoURL: outputFileURL)
        }
    }
    
    // MARK: - Video Thumbnail Generation
    private func generateVideoThumbnail(from asset: AVAsset, completion: @escaping (UIImage?) -> Void) {
        let imageGenerator = AVAssetImageGenerator(asset: asset)
        imageGenerator.appliesPreferredTrackTransform = true
        imageGenerator.maximumSize = CGSize(width: 300, height: 300)
        
        let time = CMTimeMakeWithSeconds(1.0, preferredTimescale: 600)
        
        imageGenerator.generateCGImagesAsynchronously(forTimes: [NSValue(time: time)]) { _, cgImage, _, _, _ in
            if let cgImage = cgImage {
                let thumbnail = UIImage(cgImage: cgImage)
                completion(thumbnail)
            } else {
                completion(nil)
            }
        }
    }
    
    private func saveVideoToPhotoLibrary(videoURL: URL) {
        PHPhotoLibrary.requestAuthorization { status in
            guard status == .authorized else {
                DispatchQueue.main.async {
                    self.showVideoSaveError("Permessi foto necessari per salvare il video")
                }
                return
            }
            
            // Salva il video
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: videoURL)
            }) { success, error in
                DispatchQueue.main.async {
                    if success {
                        print("✅ Video salvato nel rullino fotografico")
                        
                        // Feedback haptico di successo
                        let generator = UINotificationFeedbackGenerator()
                        generator.notificationOccurred(.success)
                        
                        // Animazione di conferma
                        self.showVideoSaveSuccess(message: "Video salvato in Galleria".loc)
                    } else {
                        print("❌ Errore nel salvare il video: \(error?.localizedDescription ?? "Sconosciuto")")
                        self.showVideoSaveError("Errore nel salvare il video")
                    }
                    
                    // Rimuovi il file temporaneo
                    try? FileManager.default.removeItem(at: videoURL)
                }
            }
        }
    }
    
    private func showVideoSaveSuccess(message: String? = nil) {
        // Animazione di conferma elegante stile MOYA
        let popupSize: CGFloat = 110
        let popupView = UIView(frame: CGRect(x: 0, y: 0, width: popupSize, height: popupSize))
        popupView.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.92)
        popupView.layer.cornerRadius = popupSize / 2
        popupView.layer.shadowColor = MOYAColors.uiElements.cgColor
        popupView.layer.shadowOffset = CGSize(width: 0, height: 4)
        popupView.layer.shadowRadius = 12
        popupView.layer.shadowOpacity = 0.18
        popupView.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        popupView.alpha = 0.0
        popupView.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)

        // Checkmark
        let checkmark = UIImageView(image: UIImage(systemName: "checkmark")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 38, weight: .bold)))
        checkmark.tintColor = MOYAColors.uiElements
        checkmark.contentMode = .scaleAspectFit
        checkmark.translatesAutoresizingMaskIntoConstraints = false
        popupView.addSubview(checkmark)

        NSLayoutConstraint.activate([
            checkmark.centerXAnchor.constraint(equalTo: popupView.centerXAnchor),
            checkmark.centerYAnchor.constraint(equalTo: popupView.centerYAnchor),
            checkmark.widthAnchor.constraint(equalToConstant: 44),
            checkmark.heightAnchor.constraint(equalToConstant: 44)
        ])

        view.addSubview(popupView)

        // Se è fornito un messaggio, mostra un toast con il messaggio
        if let message = message {
            showToastMessage(message)
        }

        UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 0.78, initialSpringVelocity: 0.45, options: [.curveEaseOut], animations: {
            popupView.alpha = 1.0
            popupView.transform = .identity
        }, completion: { _ in
            UIView.animate(withDuration: 0.22, delay: 0.7, options: [], animations: {
                popupView.alpha = 0.0
            }, completion: { _ in
                popupView.removeFromSuperview()
            })
        })
    }
    
    // NUOVO: Mostra un toast message elegante
    private func showToastMessage(_ message: String) {
        let toastView = UIView()
        toastView.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.9)
        toastView.layer.cornerRadius = 20
        toastView.layer.shadowColor = UIColor.black.cgColor
        toastView.layer.shadowOffset = CGSize(width: 0, height: 2)
        toastView.layer.shadowRadius = 8
        toastView.layer.shadowOpacity = 0.25
        toastView.translatesAutoresizingMaskIntoConstraints = false
        
        let messageLabel = UILabel()
        messageLabel.text = message
        messageLabel.textColor = .white
        messageLabel.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 2
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        
        toastView.addSubview(messageLabel)
        view.addSubview(toastView)
        
        NSLayoutConstraint.activate([
            messageLabel.leadingAnchor.constraint(equalTo: toastView.leadingAnchor, constant: 16),
            messageLabel.trailingAnchor.constraint(equalTo: toastView.trailingAnchor, constant: -16),
            messageLabel.topAnchor.constraint(equalTo: toastView.topAnchor, constant: 12),
            messageLabel.bottomAnchor.constraint(equalTo: toastView.bottomAnchor, constant: -12),
            
            toastView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toastView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -100),
            toastView.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 40),
            toastView.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -40)
        ])
        
        // Animazione di apparizione
        toastView.alpha = 0.0
        toastView.transform = CGAffineTransform(translationX: 0, y: 20)
        
        UIView.animate(withDuration: 0.3, delay: 0.5, options: .curveEaseOut, animations: {
            toastView.alpha = 1.0
            toastView.transform = .identity
        }, completion: { _ in
            UIView.animate(withDuration: 0.3, delay: 2.0, options: .curveEaseIn, animations: {
                toastView.alpha = 0.0
                toastView.transform = CGAffineTransform(translationX: 0, y: 20)
            }, completion: { _ in
                toastView.removeFromSuperview()
            })
        })
    }
    
    private func showVideoSaveError(_ message: String) {
        let alert = UIAlertController(title: "Errore", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    // NUOVO: Configura la camera per registrare a 30fps
    private func configureCamera30FPS(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            
            // Cerca un formato che supporti 30fps
            for format in device.formats {
                // Cerca un formato con risoluzione adeguata
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                let width = Int(dimensions.width)
                let height = Int(dimensions.height)
                
                // Considera formati 1080p o superiori
                if width >= 1920 && height >= 1080 {
                    // Controlla se il formato supporta 30fps
                    for range in format.videoSupportedFrameRateRanges {
                        if range.maxFrameRate >= 30.0 {
                            device.activeFormat = format
                            device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
                            device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
                            print("✅ Camera configurata a 30fps con formato \(width)x\(height)")
                            device.unlockForConfiguration()
                            return
                        }
                    }
                }
            }
            
            // Se non trova un formato adeguato, usa 30fps o il massimo disponibile
            if let firstRange = device.activeFormat.videoSupportedFrameRateRanges.first {
                let maxFPS = min(firstRange.maxFrameRate, 30.0)
                device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: Int32(maxFPS))
                device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: Int32(maxFPS))
                print("✅ Camera configurata a \(maxFPS)fps (massimo disponibile)")
            }
            
            device.unlockForConfiguration()
        } catch {
            print("❌ Errore configurazione camera 30fps: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Film Grain Methods
    
    /// Configura il bottone per la grana nella camera
    private func setupGrainButtonForCamera() {
        print("🎞️ [Debug] Setting up grain button for camera...")
        
        // grainButton removed = UIButton(type: .custom)
        // grainButton removed?.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        // grainButton removed?.layer.cornerRadius = 25
        // grainButton removed?.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        // grainButton removed?.layer.borderWidth = 1
        // grainButton removed?.layer.shadowColor = UIColor.black.cgColor
        // grainButton removed?.layer.shadowOffset = CGSize(width: 0, height: 2)
        // grainButton removed?.layer.shadowRadius = 4
        // grainButton removed?.layer.shadowOpacity = 0.25
        // grainButton removed?.translatesAutoresizingMaskIntoConstraints = false
        
        let grainIcon = UIImage(systemName: "sparkles", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold))
        // grainButton removed?.setImage(grainIcon, for: .normal)
        // grainButton removed?.tintColor = .white
        // grainButton removed?.addTarget(self, action: #selector(// grainButton removedTappedForCamera), for: .touchUpInside)
        
        // Debug per verificare che il bottone sia configurato correttamente
        // grainButton removed?.isUserInteractionEnabled = true
        // grainButton removed?.alpha = 1.0
        // grainButton removed?.isHidden = false
        
//         if let // grainButton removed = // grainButton removed {
//             view.addSubview(// grainButton removed)
//             
//             // Posiziona il bottone in basso a sinistra nella preview
//             NSLayoutConstraint.activate([
//                 // grainButton removed.widthAnchor.constraint(equalToConstant: 50),
//                 // grainButton removed.heightAnchor.constraint(equalToConstant: 50),
//                 // grainButton removed.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -80), // In basso
//                 // grainButton removed.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20) // A sinistra
//             ])
//             
//             // Assicurati che il bottone sia sopra tutti gli altri elementi
//             view.bringSubviewToFront(// grainButton removed)
//             
//             print("✅ [Debug] Grain button created and positioned")
//         } else {
//             print("❌ [Debug] Failed to create grain button")
//         }
    }
    
    @objc private func grainButtonTappedForCamera() {
        print("🎞️ [Camera] Grain button tapped - deprecated")
        
        // Feedback aptico
        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
        impactFeedback.impactOccurred()
        
        // Grain mode functionality removed - old grain system no longer used
        /*
        if !isGrainModeActive {
            // ENTRA in modalità grana
            isGrainModeActive = true
            
            // 1. NASCONDI specificamente la barra filtri se è aperta
            if let hostingController = cameraFiltersBarHostingController, !hostingController.view.isHidden {
                hideCameraFilterBar()
            }
            
            // 2. NASCONDI il menu se è aperto
            if isMenuOpen {
                hideCameraMenu()
            }
            
            // 3. NASCONDI SOLO la pillola zoom (non tutti i controlli!)
            for zoomButton in zoomButtons {
                zoomButton.isHidden = true
            }
            zoomContainerView?.isHidden = true
            zoomContainerView?.alpha = 0.0
            
            // Grain system removed
            
        } else {
            // ESCI dalla modalità grana - Grain system removed
            isGrainModeActive = false
        }
        */
    }
    
    private func showGrainIntensityBarForCamera() {
        print("🎞️ [Camera] Showing grain intensity bar - Grain system removed")
        return // Grain system removed
        
        // Grain system removed - animation disabled
        /*
        if let hostingController = grainIntensityBarHostingController {
            // IMPORTANTE: Assicura z-order massimo 
            view.bringSubviewToFront(hostingController.view)
            
            hostingController.view.alpha = 0
            hostingController.view.transform = .identity
            hostingController.view.isHidden = false
            
            // Animazione fade coerente con i controlli camera
            UIView.animate(
                withDuration: 0.5,
                delay: 0.0,
                options: [.curveEaseOut, .allowUserInteraction],
                animations: {
                    hostingController.view.alpha = 1.0
                },
                completion: nil
            )
        }
        */
    }
    
    private func hideGrainIntensityBarForCamera() {
        print("🎞️ [Camera] Hiding grain intensity bar - Grain system removed")
        // Grain system removed - function disabled
        /*
        // Nascondi con animazione fade coerente con i controlli camera
        if let hostingController = grainIntensityBarHostingController {
            UIView.animate(
                withDuration: 0.3,
                delay: 0.0,
                options: [.curveEaseOut],
                animations: {
                    hostingController.view.alpha = 0
                },
                completion: { _ in
                    hostingController.view.removeFromSuperview()
                    hostingController.removeFromParent()
                    // Old grain system cleanup removed
                    // self.grainIntensityBarView = nil
                }
            )
        } else {
            // grainIntensityBarView = nil
        }
        */
        
        print("🎞️ [Camera] Grain intensity bar hiding with animation")
    }
    
    /// Ricrea completamente la barra dell'intensità per forzare l'aggiornamento del binding
    private func recreateGrainIntensityBarForCamera() {
        print("🎞️ [Camera] Recreate grain intensity bar - Grain system removed")
        // Grain system removed - function disabled
        /*
        // Rimuovi la barra esistente
        grainIntensityBarHostingController?.view.removeFromSuperview()
        // grainIntensityBarView = nil
        
        // Crea una nuova barra con il binding corretto
        */
        /*
        // let grainIntensityBarView = GrainIntensityBarView(
            intensity: Binding(
                get: { [weak self] in 
                    let value = 0.5 // self?.grainIntensity ?? 0.5
                    print("🎞️ [Camera] Grain intensity getter: \(value)")
                    return value
                },
                set: { [weak self] newValue in 
                    print("🎞️ [Camera] Grain intensity setter: \(newValue)")
                    // self?.grainIntensity = newValue
                    self?.updateGrainIntensityForCamera(newValue)
                }
            ),
            isVisible: Binding(
                get: { [weak self] in false }, // self?.isGrainIntensityBarVisible ?? false
                set: { [weak self] _ in }
            )
        ) { [weak self] newIntensity in
            print("🎞️ [Camera] Grain intensity callback: \(newIntensity)")
            self?.updateGrainIntensityForCamera(newIntensity)
        }
        */
        
        // let hostingController = UIHostingController(rootView: grainIntensityBarView)
        // hostingController.view.backgroundColor = UIColor.clear
        // grainIntensityBarHostingController = hostingController
        
        // print("🔄 [Camera] Barra intensità grana ricreata con intensità: \(grainIntensity)")
        print("🔄 [Camera] Barra intensità grana ricreata - Grain system removed")
    }
    
    /// Aggiorna l'aspetto del bottone grana per riflettere lo stato corrente
    // MARK: - Grain System Removed
    
    // TEMPORARY STUB FUNCTIONS - TO BE REMOVED
    private func setupGrainNotificationObservers() {}
    private func setupGrainIntensityBar() {}
    private func updateGrainIntensityForCamera(_ intensity: CGFloat) {}
    
    private func applyGrainToImage(_ image: UIImage) -> UIImage {
        return image
    }
    
    /// NUOVO: Configura il photoOutput per la massima risoluzione possibile
    private func updatePhotoOutputForCurrentMegapixelSetting() {
        guard #available(iOS 16.0, *), let currentDevice = (isFrontCamera ? availableCameras.first(where: { $0.position == .front }) : backCamera) else {
            print("⚠️ Impossibile aggiornare photoOutput: dispositivo non disponibile")
            return
        }
        
        let supportedDimensions = currentDevice.activeFormat.supportedMaxPhotoDimensions
        guard !supportedDimensions.isEmpty else {
            print("⚠️ Nessuna dimensione supportata per aggiornamento megapixel")
            return
        }
        
        let selectedMegapixel = availableMegapixels[currentMegapixelIndex]
        
        // DEBUG: Mostra tutte le dimensioni supportate con identificazione dispositivo
        print("🔍 === DEBUG DIMENSIONI SUPPORTATE ===")
        print("📱 Dispositivo: \(currentDevice.deviceType.rawValue)")
        print("📱 Modello: \(UIDevice.current.name)")
        print("📱 Risoluzione schermo: \(UIScreen.main.bounds.size)")
        print("🎯 Impostazione richiesta: \(selectedMegapixel)")
        print("📐 Dimensioni supportate:")
        for (i, dim) in supportedDimensions.enumerated() {
            let mp = Double(dim.width * dim.height) / 1_000_000
            print("   [\(i)] \(dim.width)x\(dim.height) = \(String(format: "%.1f", mp))MP")
        }
        
        // NUOVO: Rilevamento dispositivo specifico per iPhone 15 Pro Max
        let isModernProDevice = supportedDimensions.contains { dim in
            let mp = Double(dim.width * dim.height) / 1_000_000
            return mp >= 24.0
        }
        print("📱 Dispositivo moderno Pro (24MP+): \(isModernProDevice)")
        
        // NUOVO: Mostra il formato attivo della camera
        print("📷 Formato attivo camera: \(currentDevice.activeFormat)")
        print("📷 Zoom massimo supportato: \(currentDevice.activeFormat.videoMaxZoomFactor)")
        print("🔍 === FINE DEBUG ===")
        print("")
        
        // FIXED: Logica più robusta per la selezione delle dimensioni
        let targetDimensions: CMVideoDimensions
        
        switch selectedMegapixel {
        case "12MP":
            // Per 12MP, cerca la dimensione più piccola che sia >= 10MP
            targetDimensions = supportedDimensions.filter { dim in
                let mp = Double(dim.width * dim.height) / 1_000_000
                return mp >= 10.0
            }.min { dim1, dim2 in
                let mp1 = Double(dim1.width * dim1.height) / 1_000_000
                let mp2 = Double(dim2.width * dim2.height) / 1_000_000
                return mp1 < mp2
            } ?? supportedDimensions.first!
            

            
        case "48MP":
            // Per 48MP, usa la dimensione massima
            targetDimensions = supportedDimensions.max { dim1, dim2 in
                let mp1 = Double(dim1.width * dim1.height) / 1_000_000
                let mp2 = Double(dim2.width * dim2.height) / 1_000_000
                return mp1 < mp2
            }!
            
        default:
            targetDimensions = supportedDimensions.first!
        }
        
        // Aggiorna il photoOutput in modo thread-safe
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            
            self.captureSession.beginConfiguration()
            
            // FIXED: Usa la dimensione scelta dall'utente
            self.photoOutput.maxPhotoDimensions = targetDimensions
            
            // Configura per la qualità massima
            self.photoOutput.maxPhotoQualityPrioritization = .quality
            
            self.captureSession.commitConfiguration()
            
            let actualMP = Double(targetDimensions.width * targetDimensions.height) / 1_000_000
            print("📷 ✅ PhotoOutput configurato per \(selectedMegapixel): \(targetDimensions.width)x\(targetDimensions.height) (\(String(format: "%.1f", actualMP))MP)")
            print("🎯 Impostazione richiesta: \(selectedMegapixel), Configurato: \(String(format: "%.1f", actualMP))MP")
        }
    }
    
    /// NUOVO: Rileva le capacità megapixel del dispositivo e aggiorna le opzioni disponibili
    private func detectAndConfigureDeviceCapabilities() {
        guard #available(iOS 16.0, *), 
              let currentDevice = (isFrontCamera ? availableCameras.first(where: { $0.position == .front }) : backCamera) else {
            // Fallback per dispositivi più vecchi
            availableMegapixels = ["12MP"]
            currentMegapixelIndex = 0
            print("📱 Dispositivo legacy: solo 12MP disponibili")
            return
        }
        
        let supportedDimensions = currentDevice.activeFormat.supportedMaxPhotoDimensions
        var detectedOptions: [String] = []
        
        // Analizza le dimensioni supportate per determinare i megapixel disponibili
        let maxMP = supportedDimensions.map { dim in
            Double(dim.width * dim.height) / 1_000_000
        }.max() ?? 0.0
        
        print("📱 Risoluzione massima rilevata: \(String(format: "%.1f", maxMP))MP")
        
        // Aggiungi 12MP (sempre disponibile)
        detectedOptions.append("12MP")
        
        // Verifica se supporta 48MP (per iPhone 14 Pro Max e successivi)
        if maxMP >= 48.0 {
            detectedOptions.append("48MP")
        }
        
        // Aggiorna le opzioni disponibili
        availableMegapixels = detectedOptions
        
        // Imposta il default su 12MP
        currentMegapixelIndex = 0
        
        print("📱 Opzioni megapixel rilevate: \(detectedOptions)")
        print("📱 Impostazione default: \(availableMegapixels[currentMegapixelIndex])")
    }

    /// Debug della configurazione foto corrente
    private func debugCurrentPhotoConfiguration() {
        guard #available(iOS 16.0, *) else { return }
        
        let maxDimensions = photoOutput.maxPhotoDimensions
        let maxMP = Double(maxDimensions.width * maxDimensions.height) / 1_000_000
        let currentDevice = isFrontCamera ? availableCameras.first(where: { $0.position == .front }) : backCamera
        let deviceName = currentDevice?.deviceType.rawValue ?? "Unknown"
        
        print("🔍 === DEBUG CONFIGURAZIONE FOTO ===")
        print("📱 Dispositivo: \(deviceName)")
        print("📐 PhotoOutput Max: \(maxDimensions.width)x\(maxDimensions.height)")
        print("🔢 Megapixel Max: \(String(format: "%.1f", maxMP))MP")
        print("🎯 Impostazione: \(availableMegapixels[currentMegapixelIndex])")
        print("🏆 Qualità: \(photoOutput.maxPhotoQualityPrioritization.rawValue)")
        print("📷 Session Preset: \(captureSession.sessionPreset.rawValue)")
        print("=====================================")
    }
}

// MARK: - Sessione: microfono, ciclo di vita, interruzioni (refactoring Fase 1)

extension CameraViewController {

    // MARK: Microfono

    /// Aggiunge il microfono alla sessione in modalità Video (se il permesso è già concesso)
    /// e lo toglie in modalità Foto, così l'indicatore del microfono non compare in Foto.
    /// `audioInput` viene letto e scritto solo su `cameraConfigurationQueue`.
    func updateAudioInputForCurrentMode(completion: (() -> Void)? = nil) {
        let wantsAudio = currentCameraMode == .video
            && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        guard let session = captureSession else {
            completion?()
            return
        }

        cameraConfigurationQueue.async { [weak self] in
            guard let self = self else { return }
            let hasAudio = self.audioInput.map { session.inputs.contains($0) } ?? false

            if wantsAudio && !hasAudio, let device = AVCaptureDevice.default(for: .audio) {
                session.beginConfiguration()
                if let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                    session.addInput(input)
                    self.audioInput = input
                }
                session.commitConfiguration()
            } else if !wantsAudio, hasAudio, let input = self.audioInput {
                session.beginConfiguration()
                session.removeInput(input)
                session.commitConfiguration()
                self.audioInput = nil
            }

            if let completion = completion {
                DispatchQueue.main.async(execute: completion)
            }
        }
    }

    // MARK: Ciclo di vita della sessione

    /// Ferma la fotocamera quando la schermata non è più visibile
    /// (chiusura, o un'altra schermata a tutto schermo sopra).
    func stopSessionForDisappearance() {
        if isRecordingVideo {
            stopVideoRecording()
        }
        guard let session = captureSession, session.isRunning else { return }
        sessionStoppedForDisappearance = true
        cameraConfigurationQueue.async {
            session.stopRunning()
        }
    }

    /// Riavvia la sessione fermata da `stopSessionForDisappearance()`.
    /// Al primo avvio non fa nulla: la sessione la avvia `setupCameraSession()`.
    func restartSessionAfterDisappearanceIfNeeded() {
        guard sessionStoppedForDisappearance, let session = captureSession else { return }
        sessionStoppedForDisappearance = false
        cameraConfigurationQueue.async {
            if !session.isRunning {
                session.startRunning()
            }
        }
    }

    // MARK: Interruzioni ed errori

    /// Si registra una sola volta (viewDidLoad). Gli observer basati su selector vengono
    /// rimossi automaticamente quando il controller viene deallocato.
    func registerCaptureSessionObservers() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(captureSessionWasInterrupted(_:)),
                           name: AVCaptureSession.wasInterruptedNotification, object: nil)
        center.addObserver(self, selector: #selector(captureSessionInterruptionEnded(_:)),
                           name: AVCaptureSession.interruptionEndedNotification, object: nil)
        center.addObserver(self, selector: #selector(captureSessionRuntimeError(_:)),
                           name: AVCaptureSession.runtimeErrorNotification, object: nil)
    }

    @objc private func captureSessionWasInterrupted(_ notification: Notification) {
        let reasonValue = notification.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int
        let reason = reasonValue.flatMap(AVCaptureSession.InterruptionReason.init(rawValue:))

        DispatchQueue.main.async { [weak self] in
            guard let self = self,
                  notification.object as? AVCaptureSession === self.captureSession else { return }

            // Una registrazione interrotta va chiusa, altrimenti il file resta incompleto
            if self.isRecordingVideo {
                self.stopVideoRecording()
            }

            let message: String
            switch reason {
            case .videoDeviceNotAvailableInBackground:
                return // l'app è in background: la sessione riprende da sola al ritorno
            case .videoDeviceInUseByAnotherClient, .audioDeviceInUseByAnotherClient:
                message = "Fotocamera in uso da un'altra app".loc
            case .videoDeviceNotAvailableWithMultipleForegroundApps:
                message = "Fotocamera non disponibile con più app aperte".loc
            case .videoDeviceNotAvailableDueToSystemPressure:
                message = "Fotocamera in pausa: il dispositivo è troppo caldo".loc
            default:
                message = "Fotocamera non disponibile".loc
            }
            self.showCameraInterruption(message: message)
        }
    }

    @objc private func captureSessionInterruptionEnded(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self,
                  notification.object as? AVCaptureSession === self.captureSession else { return }
            self.hideCameraInterruption()
        }
    }

    @objc private func captureSessionRuntimeError(_ notification: Notification) {
        let error = notification.userInfo?[AVCaptureSessionErrorKey] as? AVError
        print("❌ Errore sessione fotocamera: \(String(describing: error))")

        DispatchQueue.main.async { [weak self] in
            guard let self = self,
                  let session = self.captureSession,
                  notification.object as? AVCaptureSession === session else { return }

            if self.isRecordingVideo {
                self.stopVideoRecording()
            }
            // Non riavviare se la schermata non è visibile: ci pensa viewWillAppear
            guard !self.sessionStoppedForDisappearance else { return }

            // Prova a riavviare la sessione (es. dopo il reset dei media services)
            self.cameraConfigurationQueue.async { [weak self] in
                if !session.isRunning {
                    session.startRunning()
                }
                let isRunning = session.isRunning
                DispatchQueue.main.async {
                    if isRunning {
                        self?.hideCameraInterruption()
                    } else {
                        self?.showCameraInterruption(message: "Fotocamera non disponibile".loc)
                    }
                }
            }
        }
    }

    // MARK: Avviso sopra la preview

    private func showCameraInterruption(message: String) {
        hideCameraInterruption()
        let container = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
        container.frame = cameraView?.frame ?? view.bounds
        container.layer.cornerRadius = cameraView?.layer.cornerRadius ?? 0
        container.clipsToBounds = true
        container.isUserInteractionEnabled = false

        let label = UILabel()
        label.text = message
        label.textColor = .white
        label.font = UIFont.preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        container.contentView.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: container.contentView.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: container.contentView.leadingAnchor, constant: 24),
            label.trailingAnchor.constraint(equalTo: container.contentView.trailingAnchor, constant: -24)
        ])

        container.alpha = 0
        view.addSubview(container)
        cameraInterruptionView = container
        UIView.animate(withDuration: 0.25) { container.alpha = 1 }
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    private func hideCameraInterruption() {
        guard let interruptionView = cameraInterruptionView else { return }
        cameraInterruptionView = nil
        UIView.animate(withDuration: 0.25, animations: {
            interruptionView.alpha = 0
        }, completion: { _ in
            interruptionView.removeFromSuperview()
        })
    }
}
