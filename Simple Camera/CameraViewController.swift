import UIKit
import AVFoundation
import CoreImage
import SwiftUI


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

class CameraViewController: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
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
    
    var cameraView: UIImageView!
    
    var ciContext = CIContext()
    
    var isApplyingLUT = false  // 🔥 Stato: filtro attivo o no?
    
    var currentXMP: String = "KodakPortra800" // Default XMP filter name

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

    var savePhotoButton: UIButton? // Button to save the processed photo
    var processedImage: UIImage? // Store the processed image for saving

    var currentZoomFactor: CGFloat = 1.0

    // Barra filtri stile VSCO
    var filterCollectionView: UICollectionView?
    
    // NUOVO: Variabile per prevenire processing multipli simultanei
    private var isProcessingFrame = false
    private var isLandscapeDevice = false
    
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

    var isFrontCamera = false // Flag per tenere traccia della fotocamera attuale

    // Proprietà per decidere se avviare direttamente con i filtri film
    var startWithFilmFilter = false
    
    // Aggiungi un bottone per tornare alla home
    var backButton: UIButton?
    /// Pulsante per alternare tra camera frontale / posteriore
    var switchCameraButton: UIButton?
    /// Pulsante di scatto
    var captureButton: UIButton?

    // NUOVO: Proprietà per il controllo flash
    var flashButton: UIButton?
    var currentFlashMode: AVCaptureDevice.FlashMode = .auto

    // NUOVO: Overlay per mostrare la foto scattata
    var photoPreviewOverlay: UIView?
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
    private var cameraSelectedFilterIndex = 0
    
    // NUOVO: Filtri specifici per camera (clonati ma indipendenti)
    private let cameraFilters = [
        "Normale",
        "Kodak Ektar", 
        "KodakGold200",
        "KodakPortra400",
        "KodakPortra800",
        "CineStill800T",
        "Ilford HP5",
        "LomoChrome 92",
        "Fuji Velvia"
    ]
    
    // NUOVO: Abbreviazioni specifiche per camera
    private let cameraFilterAbbreviations: [String: String] = [
        "Normale": "Normale",
        "Kodak Ektar": "Ektar",
        "KodakGold200": "Gold 200",
        "KodakPortra400": "Portra 400",
        "KodakPortra800": "Portra 800",
        "CineStill800T": "CineStill",
        "Ilford HP5": "HP5",
        "LomoChrome 92": "Lomo 92",
        "Fuji Velvia": "Velvia"
    ]
    
    // NUOVO: Thumbnails specifici per camera
    private let cameraFilterThumbnailNames: [String: String] = [
        "Normale": "normal",
        "Kodak Ektar": "KodakEktar",
        "KodakGold200": "KodakGold200",
        "KodakPortra400": "KodakPortra400", 
        "KodakPortra800": "KodakPortra800",
        "CineStill800T": "CineStill800T",
        "Ilford HP5": "IlfordHP5",
        "LomoChrome 92": "LomoChrome92",
        "Fuji Velvia": "FujiVelvia100"
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        // Begin listening for device orientation changes so we can rotate only the buttons
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(deviceOrientationDidChange),
                                               name: UIDevice.orientationDidChangeNotification,
                                               object: nil)
        // Align buttons with the current orientation right away
        deviceOrientationDidChange()
        
        // Cambiamo lo sfondo per un colore più scuro
        view.backgroundColor = UIColor.black
        // Aggiungi il blur overlay come subview permanente (nascosto)
        blurOverlayView.frame = view.bounds
        view.addSubview(blurOverlayView)
        setupCamera()
        
        // --- AGGIUNGI: Bottone per tornare alla home con stile MOYA ---
        let backButton = UIButton(type: .system)
        backButton.translatesAutoresizingMaskIntoConstraints = false
        backButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        backButton.layer.cornerRadius = 25
        backButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        backButton.layer.borderWidth = 1
        let backIcon = UIImage(systemName: "xmark")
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

        // --- AGGIUNGI: Bottone flash con stile MOYA ---
        let flashButton = UIButton(type: .system)
        flashButton.translatesAutoresizingMaskIntoConstraints = false
        flashButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        flashButton.layer.cornerRadius = 25
        flashButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        flashButton.layer.borderWidth = 1
        let flashIcon = UIImage(systemName: "bolt.fill")
        flashButton.setImage(flashIcon, for: .normal)
        flashButton.tintColor = .white
        flashButton.addTarget(self, action: #selector(toggleFlashMode), for: .touchUpInside)
        // Aggiungi ombra per migliorare la visibilità
        flashButton.layer.shadowColor = UIColor.black.cgColor
        flashButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        flashButton.layer.shadowRadius = 4
        flashButton.layer.shadowOpacity = 0.25
        view.addSubview(flashButton)
        self.flashButton = flashButton

        // Constraints per allineamento perfetto dei bottoni superiori
        NSLayoutConstraint.activate([
            // Bottone back - sinistra
            backButton.widthAnchor.constraint(equalToConstant: 50),
            backButton.heightAnchor.constraint(equalToConstant: 50),
            backButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            backButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            
            // Bottone flash - destra, STESSO topAnchor del bottone back
            flashButton.widthAnchor.constraint(equalToConstant: 50),
            flashButton.heightAnchor.constraint(equalToConstant: 50),
            flashButton.topAnchor.constraint(equalTo: backButton.topAnchor), // ALLINEATO al bottone back
            flashButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20)
        ])

        // --- AGGIUNGI: Toggle per mostrare/nascondere la barra filtri con stile MOYA ---
        let showFiltersButton = UIButton(type: .custom)
        showFiltersButton.translatesAutoresizingMaskIntoConstraints = false

        // NUOVO: Design circolare fisso con icona rullino
        showFiltersButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        showFiltersButton.layer.cornerRadius = 35 // Bottone circolare di 70x70
        showFiltersButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        showFiltersButton.layer.borderWidth = 1

        // CORRETTO: Usa un'icona più compatibile per i filtri fotografici
        let filmIcon = UIImage(systemName: "film")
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

    // Bottone per scattare foto: tutto bianco, stile MOYA ma mantenendo il design circolare
    let buttonDiameter: CGFloat = 100   // enlarged from 80
    let buttonY = view.bounds.height - buttonDiameter - 40
    let buttonX = (view.bounds.width - buttonDiameter) / 2
    let captureButton = UIButton(type: .custom)
    captureButton.frame = CGRect(x: buttonX, y: buttonY, width: buttonDiameter, height: buttonDiameter)
    // ———  Inner yellow ring  ———
captureButton.backgroundColor = .clear   // trasparente
let innerRing = CAShapeLayer()
let innerRadius: CGFloat = buttonDiameter / 2 - 10         // margine interno
let center = CGPoint(x: buttonDiameter/2, y: buttonDiameter/2)
let innerPath = UIBezierPath(arcCenter: center,
                             radius: innerRadius,
                             startAngle: 0,
                             endAngle: .pi*2,
                             clockwise: true)
innerRing.path = innerPath.cgPath
innerRing.strokeColor = UIColor.systemYellow.cgColor
innerRing.fillColor = UIColor.clear.cgColor
innerRing.lineWidth = 6
captureButton.layer.addSublayer(innerRing)

// ———  Outer dashed ring  ———
let outerRing = CAShapeLayer()
let outerRadius: CGFloat = innerRadius + 8
let outerPath = UIBezierPath(arcCenter: center,
                             radius: outerRadius,
                             startAngle: 0,
                             endAngle: .pi*2,
                             clockwise: true)
outerRing.path = outerPath.cgPath
outerRing.strokeColor = UIColor(white: 1, alpha: 0.35).cgColor
outerRing.fillColor = UIColor.clear.cgColor
outerRing.lineWidth = 4
outerRing.lineDashPattern = [2, 4]   // 2 pt dash, 4 pt gap
captureButton.layer.addSublayer(outerRing)

// Tocco visivo: ombra leggera
captureButton.layer.shadowColor = UIColor.black.cgColor
captureButton.layer.shadowOffset = CGSize(width: 0, height: 3)
captureButton.layer.shadowRadius = 6
captureButton.layer.shadowOpacity = 0.4

        captureButton.addTarget(self, action: #selector(pressDown(_:)), for: .touchDown)
        captureButton.addTarget(self, action: #selector(pressUp(_:)), for: [.touchUpInside, .touchDragExit, .touchCancel])
        captureButton.addTarget(self, action: #selector(capturePhoto), for: .touchUpInside) // AGGIUNTO: azione per scattare la foto

        // Aggiungi il pulsante alla gerarchia e mantieni il riferimento
        view.addSubview(captureButton)
        self.captureButton = captureButton
        view.bringSubviewToFront(captureButton)

        // SPOSTO QUI: Posiziona il bottone filtri DOPO aver creato il bottone di scatto
        // MODIFICATO: Posiziona a sinistra del bottone di scatto con Auto Layout
        NSLayoutConstraint.activate([
            showFiltersButton.widthAnchor.constraint(equalToConstant: 70),
            showFiltersButton.heightAnchor.constraint(equalToConstant: 70),
            showFiltersButton.centerYAnchor.constraint(equalTo: captureButton.centerYAnchor),
            showFiltersButton.trailingAnchor.constraint(equalTo: captureButton.leadingAnchor, constant: -30)
        ])

        // --- AGGIUNGI: Bottone switch camera con stile MOYA ---
        let switchButton = UIButton(type: .system)
        switchButton.translatesAutoresizingMaskIntoConstraints = false
        switchButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        switchButton.layer.cornerRadius = 35 // AGGIORNATO: Usa stesso corner radius del bottone filtri
        switchButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        switchButton.layer.borderWidth = 1
        let switchIcon = UIImage(systemName: "arrow.triangle.2.circlepath.camera")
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

        // MODIFICATO: Posiziona a destra del bottone di scatto con Auto Layout, stesso allineamento del bottone filtri
        NSLayoutConstraint.activate([
            switchButton.widthAnchor.constraint(equalToConstant: 70), // AGGIORNATO: Stesse dimensioni del bottone filtri
            switchButton.heightAnchor.constraint(equalToConstant: 70), // AGGIORNATO: Stesse dimensioni del bottone filtri
            switchButton.centerYAnchor.constraint(equalTo: captureButton.centerYAnchor), // AGGIORNATO: Allineato al bottone di scatto
            switchButton.leadingAnchor.constraint(equalTo: captureButton.trailingAnchor, constant: 30) // AGGIORNATO: A destra del bottone di scatto
        ])

        // Porta in primo piano nel caso venga coperto da altre subview
        view.bringSubviewToFront(switchButton)
        view.bringSubviewToFront(backButton)
        
        // --- RICOLLOCA LA PREVIEW CREATA DA setupCamera() ---
        // MODIFICATO: Mantieni rapporto 4:3, posizionato nella parte superiore dello schermo
        let previewAspect: CGFloat = 3.0 / 4.0   // width / height
        let previewWidth  = view.bounds.width * 0.9   // 90 % larghezza schermo
        let previewHeight = previewWidth / previewAspect
        // AGGIORNATO: Posiziona più in basso, ridotto il margine dal bottone flash
        let previewY = view.safeAreaLayoutGuide.layoutFrame.minY + 150 // Aumentato da 70 a 120 per abbassare la preview
        let previewFrame = CGRect(x: (view.bounds.width - previewWidth) / 2,
                                  y: previewY,
                                  width: previewWidth,
                                  height: previewHeight)
        cameraView.frame = previewFrame
        previewLayer?.frame = cameraView.bounds

        // --- CREA: Container per i bottoni di zoom con stile MOYA ---
        let zoomButtonsHeight: CGFloat = 50
        let zoomButtonsSpacing: CGFloat = 20
        // AGGIORNATO: Posiziona la pillola zoom sotto la preview invece che sopra il bottone di scatto
        let zoomButtonsY = cameraView.frame.maxY + 20 // 20pt sotto la preview
        
        // Creare il bottone di zoom singolo con stile MOYA
        createMainZoomButton(y: zoomButtonsY, height: zoomButtonsHeight)

        // Configura la barra filtri per la camera
        setupFiltersBarWithManager()
        // Configura UI per focus quadrato e barra esposizione
        setupFocusAndExposureUI()
        // Se l'app è avviata in modalità filtri film, mostra subito la barra dei filtri
        if startWithFilmFilter {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.showCameraFilterBar()
                self.isApplyingLUT = true
            }
        }
    }

    // Forza il device in portrait quando la camera appare
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        UIDevice.current.setValue(UIInterfaceOrientation.portrait.rawValue, forKey: "orientation")
        UIViewController.attemptRotationToDeviceOrientation()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        NotificationCenter.default.removeObserver(self,
                                                  name: UIDevice.orientationDidChangeNotification,
                                                  object: nil)
        UIDevice.current.endGeneratingDeviceOrientationNotifications()
    }

    // NUOVO: Metodi per gestire la barra filtri della camera
    @objc func showCameraFilterBar() {
        guard let hostingController = cameraFiltersBarHostingController else { return }
        
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        UIView.animate(withDuration: 0.3, animations: {
            hostingController.view.isHidden = false
        })
        
        // Aggiorna aspetto del bottone filtri
        if let button = showFiltersButton {
            button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.45)
            button.layer.borderColor = UIColor.systemYellow.withAlphaComponent(0.5).cgColor
            button.tintColor = .systemYellow
        }
        
        // Nascondi la pillola zoom quando la barra filtri è visibile
        for zoomButton in zoomButtons {
            zoomButton.isHidden = true
        }
        zoomContainerView?.isHidden = true
    }
    
    @objc func hideCameraFilterBar() {
        guard let hostingController = cameraFiltersBarHostingController else { return }
        
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        UIView.animate(withDuration: 0.3, animations: {
            hostingController.view.isHidden = true
        })
        
        // Ripristina aspetto del bottone filtri
        if let button = showFiltersButton {
            button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
            button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
            button.tintColor = .white
        }
        
        // Mostra la pillola zoom quando la barra filtri è nascosta
        if !isFrontCamera && availableZoomFactors.count > 1 {
            for zoomButton in zoomButtons {
                zoomButton.isHidden = false
            }
            zoomContainerView?.isHidden = false
        }
    }

    @objc func dismissCamera() {
        // Feedback haptico per dismissal
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // Ferma la sessione della fotocamera prima di uscire
        captureSession?.stopRunning()
        dismiss(animated: true)
    }

    func setupCamera() {
        captureSession = AVCaptureSession()
        
        // CORRETTO: Usa .photo per la massima risoluzione invece di preset predefiniti
        if captureSession.canSetSessionPreset(.photo) {
            captureSession.sessionPreset = .photo
            print("✅ Preset foto impostato per massima risoluzione")
        } else {
            // Fallback ai preset di alta qualità
            if captureSession.canSetSessionPreset(.hd4K3840x2160) {
                captureSession.sessionPreset = .hd4K3840x2160
            } else if captureSession.canSetSessionPreset(.high) {
                captureSession.sessionPreset = .high
            }
            print("⚠️ Preset foto non disponibile, usando fallback")
        }

        // Determina la posizione desiderata della fotocamera (frontale o posteriore)
        let position: AVCaptureDevice.Position = isFrontCamera ? .front : .back

        // Prima cerca se il dispositivo ha una camera "virtuale" (triple / dual)
        var deviceTypes: [AVCaptureDevice.DeviceType] = []
        if #available(iOS 13.0, *) {
            deviceTypes.append(contentsOf: [.builtInTripleCamera, .builtInDualWideCamera])
        }
        deviceTypes.append(contentsOf: [.builtInDualCamera,           // vecchi iPhone dual
                                        .builtInWideAngleCamera,
                                        .builtInUltraWideCamera,
                                        .builtInTelephotoCamera])

        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: deviceTypes,
            mediaType: .video,
            position: position
        )

        // Ottieni le fotocamere disponibili
        availableCameras = discoverySession.devices

        // Se è la prima volta, forza la wide camera (1×) come default
        if !isFrontCamera {
            if let wideIndex = availableCameras.firstIndex(where: { $0.deviceType == .builtInWideAngleCamera }) {
                currentCameraIndex = wideIndex
            }
        }

        guard !availableCameras.isEmpty else {
            print("⚠️ No camera available at position: \(position)")
            return
        }
        
        let backCamera = availableCameras[currentCameraIndex]
        self.backCamera = backCamera

        // --- Determina i fattori di zoom disponibili basati sulle lenti fisiche ---
        availableZoomFactors = []
        
        if isFrontCamera {
            // La fotocamera frontale ha generalmente solo 1x
            availableZoomFactors = [1.0]
            currentZoomIndex = 0
        } else {
            // Per la fotocamera posteriore
            availableZoomFactors = []
            
            if isVirtualBackCamera {
                // Virtual‑camera (triple/dual‑wide) – simuliamo le tre ottiche classiche
                availableZoomFactors = [0.5, 1.0, 5.0]
                print("📱 Virtual back camera rilevata → zoom logici 0.5×, 1×, 5×")
            } else {
                // Categorizza le fotocamere fisiche disponibili
                var hasUltraWide = false
                var hasWide = false
                var hasTelephoto = false
                
                for camera in availableCameras {
                    switch camera.deviceType {
                    case .builtInUltraWideCamera:
                        hasUltraWide = true
                    case .builtInWideAngleCamera:
                        hasWide = true
                    case .builtInTelephotoCamera:
                        hasTelephoto = true
                    default:
                        break
                    }
                }
                
                // Costruisci l'array di zoom in ordine con 1.0 come primo
                availableZoomFactors = [1.0]
                if hasUltraWide { availableZoomFactors.insert(0.5, at: 0) }
                if hasTelephoto { availableZoomFactors.append(5.0) }
                // 1.5× simulazione 35 mm se supportato
                if hasWide && backCamera.activeFormat.videoMaxZoomFactor >= 1.5 {
                    availableZoomFactors.insert(1.5, at: hasUltraWide ? 2 : 1)
                }
            }
            
            // DEBUG
            print("📱 Fattori zoom disponibili: \(availableZoomFactors)")
            currentZoomIndex = availableZoomFactors.firstIndex(of: 1.0) ?? 0
        }
        
        // Aggiorna il testo del bottone zoom
        if let zoomButton = zoomSwitchButton {
            zoomButton.setTitle("\(availableZoomFactors[currentZoomIndex].clean)x", for: .normal)
            zoomButton.isEnabled = !isFrontCamera && availableZoomFactors.count > 1
        }

        // --- Rimuovi la preview precedente se presente ---
        cameraView?.removeFromSuperview()

        do {
            // Rimuovi input/output precedenti se presenti
            for input in captureSession.inputs { captureSession.removeInput(input) }
            for output in captureSession.outputs { captureSession.removeOutput(output) }
            let input = try AVCaptureDeviceInput(device: backCamera)
            if captureSession.canAddInput(input) { captureSession.addInput(input) }
            
            videoOutput = AVCaptureVideoDataOutput()
            videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "videoQueue"))
            if captureSession.canAddOutput(videoOutput) { captureSession.addOutput(videoOutput) }
            
            photoOutput = AVCapturePhotoOutput()
            
            // NUOVO: Configurazione avanzata per massima qualità
            if #available(iOS 13.0, *) {
                photoOutput.maxPhotoQualityPrioritization = .quality
                print("✅ Priorità qualità massima impostata")
            }
            
            // NUOVO: Abilita la cattura ad alta risoluzione se supportata
            if photoOutput.isHighResolutionCaptureEnabled {
                photoOutput.isHighResolutionCaptureEnabled = true
                print("✅ Cattura ad alta risoluzione abilitata")
            }
            
            if captureSession.canAddOutput(photoOutput) { 
                captureSession.addOutput(photoOutput) 
            }
            
            // Calcola frame 4:3 con "letterbox" laterale (bordi neri)
            let previewAspect: CGFloat = 3.0 / 4.0   // width / height
            let previewWidth  = view.bounds.width * 0.9   // 90 % larghezza schermo
            let previewHeight = previewWidth / previewAspect
            // AGGIORNATO: Posiziona più in basso, ridotto il margine dal bottone flash
            let previewY = view.safeAreaLayoutGuide.layoutFrame.minY + 120 // Aumentato da 70 a 120 per abbassare la preview
            let previewFrame = CGRect(x: (view.bounds.width - previewWidth) / 2,
                                      y: previewY,
                                      width: previewWidth,
                                      height: previewHeight)
            
            cameraView = UIImageView(frame: previewFrame)
            cameraView.contentMode = .scaleAspectFill
            cameraView.isUserInteractionEnabled = true   // necessario per ricevere tap/pan per focus & esposizione
            cameraView.transform = .identity // Nessuna rotazione
            // Aggiungi bordi smussati per un aspetto moderno
            cameraView.layer.cornerRadius = 20
            cameraView.layer.masksToBounds = true
            // Aggiungi un sottile bordo per definire meglio i contorni
            cameraView.layer.borderWidth = 2
            cameraView.layer.borderColor = UIColor.white.withAlphaComponent(0.1).cgColor
            view.addSubview(cameraView)
            // (Ri)aggiungi gesture recognizer su ogni nuova cameraView creata
            let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTapToFocus(_:)))
            cameraView.addGestureRecognizer(tapGesture)

            let panGesture = UIPanGestureRecognizer(target: self, action: #selector(handleExposurePan(_:)))
            cameraView.addGestureRecognizer(panGesture)

            let pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
            cameraView.addGestureRecognizer(pinchGesture)
            view.sendSubviewToBack(cameraView)

            // Usa un AVCaptureVideoPreviewLayer per una preview fluida
            previewLayer?.removeFromSuperlayer()
            previewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
            previewLayer.videoGravity = .resizeAspect
            previewLayer.frame = cameraView.bounds
            // Applica lo stesso corner radius al preview layer
            previewLayer.cornerRadius = 20
            previewLayer.masksToBounds = true
            cameraView.layer.insertSublayer(previewLayer, at: 0)

            // Imposta l'orientamento della connessione video in portrait
            if let connection = videoOutput.connection(with: .video) {
                if connection.isVideoOrientationSupported {
                    connection.videoOrientation = .portrait
                }
            }

            // Applica lo zoom appropriato
            applyZoomFactor(availableZoomFactors[currentZoomIndex])

            captureSession.startRunning()
        } catch {
            print("⚠️ Error setting up camera: \(error)")
        }

        // Aggiorna l'layout del bottone di zoom
        DispatchQueue.main.async {
            // Aggiorna il bottone di zoom in base alle camere disponibili
            let zoomButtonsHeight: CGFloat = 50
            let captureButtonHeight: CGFloat = 100
            let zoomButtonsY = self.view.bounds.height - captureButtonHeight - 45 - zoomButtonsHeight - 30

            if self.availableZoomFactors.count > 1 {
                self.createMainZoomButton(y: zoomButtonsY, height: zoomButtonsHeight)
            } else {
                // Rimuovi eventuali bottoni se non più necessari
                for btn in self.zoomButtons { btn.removeFromSuperview() }
                self.zoomButtons.removeAll()
            }
        }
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
    
    // Sostituisci con riferimento al nuovo bottone toggle (se serve in futuro)
    var showFiltersButton: UIButton?

    // Cambia filtro XMP ciclicamente (ora non serve più, ma lasciamo per fallback)
    @objc func changeXMPFilter() {
        let availableXMPs = ["KodakPortra800", "Kodak Ektar", "KodakGold200", "Ilford HP5", "Ilford OrthoPlus", "IlfordSFX200", "Film Base Preset", "CineStill400D", "CineStill800T", "CineStill800T2"]
        if let currentIndex = availableXMPs.firstIndex(of: currentXMP) {
            let nextIndex = (currentIndex + 1) % availableXMPs.count
            currentXMP = availableXMPs[nextIndex]
        } else {
            currentXMP = availableXMPs.first ?? "KodakPortra800"
        }
        print("🔄 Filtro XMP selezionato: \(currentXMP)")
    }

    // Applica il filtro XMP al caricamento della foto
    func applyXMPFilter(to image: UIImage) -> UIImage? {
        // CORREZIONE: Usa esplicitamente FiltersManager.shared
        guard let xmpURL = Bundle.main.url(forResource: currentXMP, withExtension: "xmp"),
              let edits = FiltersManager.shared.parseXMP(from: xmpURL) else {
            print("⚠️ File XMP non trovato o non valido.")
            return nil
        }
        return FiltersManager.shared.applyXMPEdits(edits, to: image)
    }

    // MARK: - Delegate frame live
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        
        var processedImage: CIImage = ciImage
        
        // Se è la fotocamera frontale, applica la riflessione orizzontale
        if isFrontCamera {
            processedImage = processedImage.transformed(by: CGAffineTransform(scaleX: -1, y: 1))
        }
        
        if isApplyingLUT && !currentXMP.isEmpty {
            // CORREZIONE: Applica il filtro anche alla preview live SENZA preserveOriginalImageProperties
            var filteredImage: UIImage?

            // Crea UIImage per l'applicazione del filtro
            if let cgImage = ciContext.createCGImage(processedImage, from: processedImage.extent) {
                let inputImage = UIImage(cgImage: cgImage)
                
                // CORREZIONE: Applica i filtri DIRETTAMENTE senza preserveOriginalImageProperties
                switch currentXMP {
                case "Kodak Ektar":
                    // Usa il metodo interno che bypassa preserveOriginalImageProperties
                    filteredImage = applyKodakEktarForPreview(to: inputImage)
                case "KodakGold200":
                    filteredImage = KodakGoldFilter.shared.applyKodakGold(to: inputImage)
                case "KodakPortra400":
                    filteredImage = KodakPortra400Filter.shared.applyKodakPortra400(to: inputImage)
                case "KodakPortra800":
                    // CORREZIONE: Applica direttamente senza preserveOriginalImageProperties
                    filteredImage = applyKodakPortra800ForPreview(to: inputImage)
                case "CineStill800T":
                    // CORREZIONE: Applica direttamente senza preserveOriginalImageProperties
                    filteredImage = applyCineStill800TForPreview(to: inputImage)
                case "Ilford HP5":
                    filteredImage = IlfordHP5Filter.shared.applyIlfordHP5(to: inputImage)
                case "LomoChrome 92":
                    filteredImage = LomoChrome92Filter.shared.applyLomoChrome92(to: inputImage)
                case "Fuji Velvia":
                    // CORREZIONE: Applica direttamente senza preserveOriginalImageProperties
                    filteredImage = applyFujiVelviaForPreview(to: inputImage)
                default:
                    break
                }
            }

            // Nascondi il previewLayer di AVFoundation mentre mostri l'overlay filtrato
            DispatchQueue.main.async {
                self.previewLayer.isHidden = true
            }

            // Mostra il risultato filtrato NELLA PREVIEW
            DispatchQueue.main.async {
                if let filteredImg = filteredImage {
                    self.cameraView.image = filteredImg
                    self.processedImage = filteredImg
                } else {
                    // Fallback se il filtro fallisce
                    if let cgImage = self.ciContext.createCGImage(processedImage, from: processedImage.extent) {
                        let fallbackImage = UIImage(cgImage: cgImage)
                        self.cameraView.image = fallbackImage
                        self.processedImage = fallbackImage
                    }
                }
            }
        } else {
            // Nessun filtro attivo - nascondi l'overlay per mostrare la preview live del sistema
            DispatchQueue.main.async {
                self.previewLayer.isHidden = false
                self.cameraView.image = nil
                self.processedImage = nil
            }
        }
    }
    
    // NUOVO: Metodi helper per applicare filtri solo per preview (senza preserveOriginalImageProperties)
    private func applyKodakPortra800ForPreview(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        if !KodakPortra800Filter.shared.isCUBEFileAvailable {
            // Usa fallback se CUBE non disponibile
            return applyPortraFallbackForPreview(to: ciImage, originalImage: image)
        }
        
        // Applica il filtro CUBE direttamente senza preserveOriginalImageProperties
        let dimension = 16
        guard let cubeData = KodakPortra800Filter.shared.colorCube?.value(forKey: "inputCubeData") as? Data,
              let filter = CIFilter(name: "CIColorCube") else {
            return applyPortraFallbackForPreview(to: ciImage, originalImage: image)
        }
        
        filter.setValue(dimension, forKey: "inputCubeDimension")
        filter.setValue(cubeData, forKey: "inputCubeData")
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        
        guard let outputCIImage = filter.outputImage else {
            return applyPortraFallbackForPreview(to: ciImage, originalImage: image)
        }
        
        // Renderizza direttamente senza preserveOriginalImageProperties
        if let cgImage = ciContext.createCGImage(outputCIImage, from: outputCIImage.extent) {
            return UIImage(cgImage: cgImage)
        }
        
        return nil
    }
    
    private func applyCineStill800TForPreview(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image),
              CineStill800TFilter.shared.isCUBEFileAvailable,
              let filter = CineStill800TFilter.shared.cubeFilter else {
            return nil
        }
        
        // Applica il filtro CUBE direttamente
        let linear = ciImage.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 2.2])
        filter.setValue(linear, forKey: kCIInputImageKey)
        
        guard let cubed = filter.outputImage else { return nil }
        
        let gammaEncoded = cubed.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 1/2.2])
        let faded = gammaEncoded.applyingFilter("CIColorControls", parameters: [
            kCIInputContrastKey: 0.9,
            kCIInputBrightnessKey: 0.01
        ])
        
        // Renderizza direttamente senza preserveOriginalImageProperties
        if let cgImage = ciContext.createCGImage(faded, from: faded.extent) {
            return UIImage(cgImage: cgImage)
        }
        
        return nil
    }
    
    private func applyFujiVelviaForPreview(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        if !FujiVelviaFilter.shared.isCUBEFileAvailable {
            return applyVelviaFallbackForPreview(to: ciImage)
        }
        
        // Applica il filtro CUBE direttamente
        let dimension = 16
        guard let cubeData = FujiVelviaFilter.shared.colorCube?.value(forKey: "inputCubeData") as? Data,
              let filter = CIFilter(name: "CIColorCube") else {
            return applyVelviaFallbackForPreview(to: ciImage)
        }
        
        filter.setValue(dimension, forKey: "inputCubeDimension")
        filter.setValue(cubeData, forKey: "inputCubeData")
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        
        guard let outputCIImage = filter.outputImage else {
            return applyVelviaFallbackForPreview(to: ciImage)
        }
        
        // Renderizza direttamente senza preserveOriginalImageProperties
        if let cgImage = ciContext.createCGImage(outputCIImage, from: outputCIImage.extent) {
            return UIImage(cgImage: cgImage)
        }
        
        return nil
    }
    
    private func applyKodakEktarForPreview(to image: UIImage) -> UIImage? {
        // Per ora usa il metodo esistente che già funziona
        return KodakEktarFilter.shared.applyKodakEktar(to: image)
    }
    
    private func applyPortraFallbackForPreview(to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        var processedImage = ciImage
        
        // Applicazione fallback semplificata per preview
        if let colorControls = CIFilter(name: "CIColorControls") {
            colorControls.setValue(processedImage, forKey: kCIInputImageKey)
            colorControls.setValue(1.1, forKey: kCIInputSaturationKey)
            colorControls.setValue(0.92, forKey: kCIInputContrastKey)
            colorControls.setValue(0.04, forKey: kCIInputBrightnessKey)
            if let output = colorControls.outputImage {
                processedImage = output
            }
        }
        
        if let cgImage = ciContext.createCGImage(processedImage, from: processedImage.extent) {
            return UIImage(cgImage: cgImage)
        }
        
        return nil
    }
    
    private func applyVelviaFallbackForPreview(to ciImage: CIImage) -> UIImage? {
        var processedImage = ciImage
        
        // Applicazione fallback semplificata per preview
        if let colorControls = CIFilter(name: "CIColorControls") {
            colorControls.setValue(processedImage, forKey: kCIInputImageKey)
            colorControls.setValue(1.25, forKey: kCIInputSaturationKey)
            colorControls.setValue(1.08, forKey: kCIInputContrastKey)
            colorControls.setValue(0.02, forKey: kCIInputBrightnessKey)
            if let output = colorControls.outputImage {
                processedImage = output
            }
        }
        
        if let cgImage = ciContext.createCGImage(processedImage, from: processedImage.extent) {
            return UIImage(cgImage: cgImage)
        }
        
        return nil
    }
    
    // MARK: - Capture button press animation
    @objc private func pressDown(_ sender: UIButton) {
        sender.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
    }

    @objc private func pressUp(_ sender: UIButton) {
        UIView.animate(withDuration: 0.15) {
            sender.transform = .identity
        }
    }

    // MARK: - Flash animation
    func showFlashAnimation() {
        let flashView = UIView(frame: view.bounds)
        flashView.backgroundColor = UIColor.white
        flashView.alpha = 0
        flashView.isUserInteractionEnabled = false
        view.addSubview(flashView)
        view.bringSubviewToFront(flashView)
        UIView.animate(withDuration: 0.04, animations: {
            flashView.alpha = 1
        }) { _ in
            UIView.animate(withDuration: 0.15, animations: {
                flashView.alpha = 0
            }, completion: { _ in
                flashView.removeFromSuperview()
            })
        }
    }
    
    @objc func capturePhoto() {
        // Feedback haptico per scatto foto - più intenso
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.impactOccurred()
        
        // Animazione flash
        showFlashAnimation()
        
        let settings = AVCapturePhotoSettings()
        
        // NUOVO: Configura il flash secondo la modalità selezionata
        if let device = backCamera, device.hasFlash {
            settings.flashMode = currentFlashMode
            print("🔦 Scatto con flash: \(flashModeDescription)")
        } else {
            print("⚠️ Flash non disponibile, scatto senza flash")
        }
        
        // NUOVO: Forza la massima risoluzione per ogni scatto
        if #available(iOS 13.0, *) {
            settings.photoQualityPrioritization = .quality
        }
        
        // NUOVO: Abilita cattura ad alta risoluzione se disponibile
        if photoOutput.isHighResolutionCaptureEnabled {
            settings.isHighResolutionPhotoEnabled = true
            print("📸 Scatto ad alta risoluzione abilitato")
        }
        
        photoOutput.capturePhoto(with: settings, delegate: self)
        print("Foto scattata con le impostazioni corrette")
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error = error {
            print("❌ Errore catturando la foto: \(error)")
            return
        }
        
        guard let photoData = photo.fileDataRepresentation(),
              let uiImage = UIImage(data: photoData) else {
            print("❌ Impossibile convertire i dati della foto")
            return
        }
        
        var finalImage = uiImage
        

        // RIMOSSO: Non applicare crop della preview - lascia che la fotocamera gestisca naturalmente

        if isApplyingLUT {
            print("🎞️ Applicazione filtro alla foto catturata: \(currentXMP)")
            
            // CORRETTI: Usa i filtri CUBE invece degli XMP
            switch currentXMP {
            case "Kodak Ektar":
                finalImage = KodakEktarFilter.shared.applyKodakEktar(to: finalImage) ?? finalImage
            case "KodakGold200":
                finalImage = KodakGoldFilter.shared.applyKodakGold(to: finalImage) ?? finalImage
            case "KodakPortra400":
                finalImage = KodakPortra400Filter.shared.applyKodakPortra400(to: finalImage) ?? finalImage
            case "KodakPortra800":
                finalImage = KodakPortra800Filter.shared.applyKodakPortra800(to: finalImage) ?? finalImage
            case "CineStill800T":
                finalImage = CineStill800TFilter.shared.applyCineStill800T(to: finalImage) ?? finalImage
            case "Ilford HP5":
                finalImage = IlfordHP5Filter.shared.applyIlfordHP5(to: finalImage) ?? finalImage
            case "LomoChrome 92":
                finalImage = LomoChrome92Filter.shared.applyLomoChrome92(to: finalImage) ?? finalImage
            case "Fuji Velvia":
                finalImage = FujiVelviaFilter.shared.applyFujiVelvia(to: finalImage) ?? finalImage
            default:
                print("⚠️ Filtro non riconosciuto o non disponibile: \(currentXMP)")
            }
        }

        guard let cg = finalImage.cgImage else { return }

// Se il device era in landscape, usa .up per avere la foto “orizzontale”;
// altrimenti resta .right (portrait).
        let oriented = UIImage(cgImage: cg,
                   scale: 1.0,
                   orientation: isLandscapeDevice ? .up : .right)
        capturedPhotoImage = oriented

        // NUOVO: Mostra l'overlay di anteprima invece di salvare automaticamente
        DispatchQueue.main.async {
            self.showPhotoPreviewOverlay()
        }
    }

    // NUOVO: Metodo per mostrare l'overlay di anteprima della foto
    private func showPhotoPreviewOverlay() {
        guard let capturedImage = capturedPhotoImage else { return }
        
        // Crea l'overlay di sfondo
        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.95)
        overlay.alpha = 0
        view.addSubview(overlay)
        photoPreviewOverlay = overlay
        
        // Calcola le dimensioni per l'anteprima mantenendo il rapporto d'aspetto
        let maxWidth = view.bounds.width * 0.9
        let maxHeight = view.bounds.height * 0.6
        let imageAspect = capturedImage.size.width / capturedImage.size.height
        
        var previewWidth: CGFloat
        var previewHeight: CGFloat
        
        if imageAspect > maxWidth / maxHeight {
            // L'immagine è più larga - limita la larghezza
            previewWidth = maxWidth
            previewHeight = previewWidth / imageAspect
        } else {
            // L'immagine è più alta - limita l'altezza
            previewHeight = maxHeight
            previewWidth = previewHeight * imageAspect
        }
        
        // Crea l'ImageView per l'anteprima
        let imageView = UIImageView(frame: CGRect(
            x: (view.bounds.width - previewWidth) / 2,
            y: (view.bounds.height - previewHeight) / 2 - 60,
            width: previewWidth,
            height: previewHeight
        ))
        imageView.image = capturedImage
        imageView.contentMode = .scaleAspectFit
        imageView.layer.cornerRadius = 20
        imageView.clipsToBounds = true
        imageView.layer.borderWidth = 2
        imageView.layer.borderColor = UIColor.white.withAlphaComponent(0.3).cgColor
        imageView.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        overlay.addSubview(imageView)
        photoPreviewImageView = imageView
        
        // NUOVO: Bottoni circolari con icone
        let buttonSize: CGFloat = 80 // Aumentato da 70 a 80
        let buttonsY = view.bounds.height - 150
        let spacing = view.bounds.width * 0.25 // Ridotto da 0.4 a 0.25 per avvicinarli
        
        // Bottone Scarta (cerchio bianco con X)
        let discardButton = UIButton(type: .system)
        discardButton.frame = CGRect(
            x: (view.bounds.width / 2) - spacing - (buttonSize / 2),
            y: buttonsY,
            width: buttonSize,
            height: buttonSize
        )
        discardButton.backgroundColor = UIColor.white
        discardButton.layer.cornerRadius = buttonSize / 2
        discardButton.layer.shadowColor = UIColor.black.cgColor
        discardButton.layer.shadowOffset = CGSize(width: 0, height: 3)
        discardButton.layer.shadowRadius = 8
        discardButton.layer.shadowOpacity = 0.3
        
        let xIcon = UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)) // Ridotto da 28 a 22
        discardButton.setImage(xIcon, for: .normal)
        discardButton.tintColor = .black
        discardButton.addTarget(self, action: #selector(discardPhotoFromPreview), for: .touchUpInside)
        discardButton.transform = CGAffineTransform(translationX: 0, y: 100)
        overlay.addSubview(discardButton)
        self.discardPhotoButton = discardButton
        
        // Bottone Salva (cerchio bianco con checkmark)
        let saveButton = UIButton(type: .system)
        saveButton.frame = CGRect(
            x: (view.bounds.width / 2) + spacing - (buttonSize / 2),
            y: buttonsY,
            width: buttonSize,
            height: buttonSize
        )
        saveButton.backgroundColor = UIColor.white
        saveButton.layer.cornerRadius = buttonSize / 2
        saveButton.layer.shadowColor = UIColor.black.cgColor
        saveButton.layer.shadowOffset = CGSize(width: 0, height: 3)
        saveButton.layer.shadowRadius = 8
        saveButton.layer.shadowOpacity = 0.3
        
        let checkIcon = UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .semibold)) // Ridotto da 28 a 22
        saveButton.setImage(checkIcon, for: .normal)
        saveButton.tintColor = .black
        saveButton.addTarget(self, action: #selector(savePhotoFromPreview), for: .touchUpInside)
        saveButton.transform = CGAffineTransform(translationX: 0, y: 100)
        overlay.addSubview(saveButton)
        savePhotoActionButton = saveButton

        // Animazione di entrata
        UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseOut], animations: {
            overlay.alpha = 1
            imageView.transform = .identity
            saveButton.transform = .identity
            discardButton.transform = .identity
        })
        
        // Nascondi tutti i controlli della camera
        hideAllCameraControls(animated: true)
    }
    
    // NUOVO: Nascondi l'overlay di anteprima
    private func hidePhotoPreviewOverlay() {
        guard let overlay = photoPreviewOverlay,
              let imageView = photoPreviewImageView,
              let saveButton = savePhotoActionButton,
              let discardButton = discardPhotoButton else { return }
        
        // Animazione di uscita
        UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseIn], animations: {
            overlay.alpha = 0
            imageView.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
            saveButton.transform = CGAffineTransform(translationX: 0, y: 100)
            discardButton.transform = CGAffineTransform(translationX: 0, y: 100)
        }) { _ in
            // Rimuovi l'overlay
            overlay.removeFromSuperview()
            self.photoPreviewOverlay = nil
            self.photoPreviewImageView = nil
            self.savePhotoActionButton = nil
            self.discardPhotoButton = nil
            self.capturedPhotoImage = nil
            
            // Mostra di nuovo i controlli della camera
            self.showAllCameraControls(animated: true)
        }
    }

    // NUOVO: Metodo per croppare la foto in modo che corrisponda alla preview
    private func cropPhotoToMatchPreview(_ image: UIImage) -> UIImage {
        // Calcola le dimensioni della preview
        let previewAspect: CGFloat = 3.0 / 4.0 // width / height della preview
        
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
        print("✅ Foto croppata per corrispondere alla preview (solo aspetto 4:3)")
        return croppedImage
    }

    @objc func handleTapToFocus(_ gesture: UITapGestureRecognizer) {
        guard let cameraView = gesture.view else { return }
        // Punto toccato nello spazio della cameraView
        let localPoint = gesture.location(in: cameraView)
        // Converti alle coordinate della view principale per posizionare correttamente l'indicatore
        let convertedPoint = cameraView.convert(localPoint, to: self.view)
        let focusPoint = CGPoint(x: localPoint.x / cameraView.bounds.width,
                                 y: localPoint.y / cameraView.bounds.height)
        guard let device = backCamera else { return }
        do {
            try device.lockForConfiguration()
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = focusPoint
                device.focusMode = .autoFocus
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = focusPoint
                device.exposureMode = .continuousAutoExposure
            }
            
            // Feedback haptico leggero per tap-to-focus
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            
            // Mostra slider esposizione verticale, label, barra e icona del sole
            if let slider = self.exposureSlider,
               let label = self.exposureValueLabel,
               let bar = self.exposureBar,
               let icon = self.exposureIcon {
                slider.value = device.exposureTargetBias
                lastExposureTargetBias = device.exposureTargetBias
                slider.isHidden = false
                label.text = String(format: "%.1f", slider.value)
                label.isHidden = false
                bar.isHidden = false
                icon.isHidden = false
                // Porta gli elementi esposizione in primo piano
                view.bringSubviewToFront(slider)
                view.bringSubviewToFront(label)
                view.bringSubviewToFront(bar)
                view.bringSubviewToFront(icon)
                // Nascondi slider e label dopo 3 secondi senza interazione
                NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hideExposureSlider), object: nil)
                self.perform(#selector(hideExposureSlider), with: nil, afterDelay: 3.0)
            }
            device.unlockForConfiguration()
            print("🔎 Focus/Exposure impostati su: \(focusPoint)")
        } catch {
            print("❌ Impossibile impostare focus/exposure: \(error)")
        }

        // Mostra il quadrato giallo dove si tocca
        if let focusView = self.focusView {
            let size = focusView.bounds.size
            focusView.center = convertedPoint
            focusView.alpha = 1.0
            focusView.isHidden = false

            // Animazione: appare, poi scompare dopo 1 secondo
            UIView.animate(withDuration: 0.2, animations: {
                focusView.transform = CGAffineTransform(scaleX: 1.2, y: 1.2)
            }) { _ in
                UIView.animate(withDuration: 0.2, animations: {
                    focusView.transform = .identity
                }) { _ in
                    UIView.animate(withDuration: 0.5, delay: 0.7, options: [], animations: {
                        focusView.alpha = 0
                    }, completion: { _ in
                        focusView.isHidden = true
                    })
                }
            }
        }
    }

    @objc func handleExposurePan(_ gesture: UIPanGestureRecognizer) {
        guard let device = backCamera else { return }
        let translation = gesture.translation(in: cameraView)
        switch gesture.state {
        case .began:
            exposurePanStartValue = exposureSlider?.value ?? device.exposureTargetBias
            // Mostra slider, label, barra e icona del sole se nascosti
            if let slider = self.exposureSlider,
               let label = self.exposureValueLabel,
               let bar = self.exposureBar,
               let icon = self.exposureIcon {
                slider.value = device.exposureTargetBias
                lastExposureTargetBias = device.exposureTargetBias
                slider.isHidden = false
                label.text = String(format: "%.1f", slider.value)
                label.isHidden = false
                bar.isHidden = false
                icon.isHidden = false
                // Porta gli elementi esposizione in primo piano
                view.bringSubviewToFront(slider)
                view.bringSubviewToFront(label)
                view.bringSubviewToFront(bar)
                view.bringSubviewToFront(icon)
            }
            updateExposureUI()
        case .changed:
            let delta = Float(-translation.y / 100)
            var newValue = exposurePanStartValue + delta
            newValue = min(max(newValue, -2.0), 2.0)
            exposureSlider?.value = newValue
            exposureValueLabel?.text = String(format: "%.1f", newValue)
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(newValue, completionHandler: nil)
                lastExposureTargetBias = newValue
                device.unlockForConfiguration()
            } catch {
                print("❌ Impossibile regolare esposizione: \(error)")
            }
            updateExposureUI()
            // Porta gli elementi esposizione in primo piano mentre aggiorni
            if let slider = self.exposureSlider, let label = self.exposureValueLabel, let bar = self.exposureBar, let icon = self.exposureIcon {
                view.bringSubviewToFront(slider)
                view.bringSubviewToFront(label)
                view.bringSubviewToFront(bar)
                view.bringSubviewToFront(icon)
            }
            NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hideExposureSlider), object: nil)
            self.perform(#selector(hideExposureSlider), with: nil, afterDelay: 3.0)
        case .ended, .cancelled, .failed:
            NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hideExposureSlider), object: nil)
            self.perform(#selector(hideExposureSlider), with: nil, afterDelay: 3.0)
        default:
            break
        }
    }

    @objc func exposureSliderChanged(_ sender: UISlider) {
        guard let device = backCamera else { return }
        do {
            try device.lockForConfiguration()
            device.setExposureTargetBias(sender.value, completionHandler: nil)
            lastExposureTargetBias = sender.value
            device.unlockForConfiguration()
            
            // Feedback haptico molto leggero per regolazione esposizione
            let generator = UISelectionFeedbackGenerator()
            generator.selectionChanged()
            
            // Aggiorna label esposizione
            exposureValueLabel?.text = String(format: "%.1f", sender.value)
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
        case .changed:
            var newZoom = currentZoomFactor * gesture.scale
            newZoom = max(1.0, min(newZoom, device.activeFormat.videoMaxZoomFactor))
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = newZoom
                device.unlockForConfiguration()
            } catch {
                print("❌ Impossibile applicare zoom: \(error)")
            }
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
            
            // NUOVO: Nascondi/mostra la pillola zoom in base alla camera
            DispatchQueue.main.async {
                if self.isFrontCamera {
                    // Nascondi la pillola zoom per la camera frontale
                    self.zoomContainerView?.isHidden = true
                    for button in self.zoomButtons {
                        button.isHidden = true
                    }
                } else {
                    // Mostra la pillola zoom per la camera posteriore (solo se ci sono più zoom disponibili)
                    if self.availableZoomFactors.count > 1 {
                        self.zoomContainerView?.isHidden = false
                        for button in self.zoomButtons {
                            button.isHidden = false
                        }
                    }
                }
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
            
            // Logica semplificata - applica sempre il zoom richiesto
            let validZoom = min(max(zoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
            device.videoZoomFactor = validZoom
            print("📸 DEBUG: \(device.deviceType.rawValue) - impostato zoom \(validZoom)x")
            
            device.unlockForConfiguration()
        } catch {
            print("❌ Impossibile applicare zoom: \(error)")
        }
    }

    // RINOMINATO: Metodo per toggle della barra filtri
    @objc func toggleCameraFilterBar() {
        guard let hostingController = cameraFiltersBarHostingController else { return }
        
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        UIView.animate(withDuration: 0.3, animations: {
            hostingController.view.isHidden.toggle()
        })
        
        // AGGIORNATO: Gestisci solo il colore del bottone, non più l'anteprima
        let isFilterBarHidden = hostingController.view.isHidden
        
        if let button = showFiltersButton {
            if isFilterBarHidden {
                button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
                button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
                button.tintColor = .white
                
                // Mostra la pillola zoom quando la barra filtri è nascosta
                if !isFrontCamera && availableZoomFactors.count > 1 {
                    for zoomButton in zoomButtons {
                        zoomButton.isHidden = false
                    }
                    zoomContainerView?.isHidden = false
                }
            } else {
                button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.45)
                button.layer.borderColor = UIColor.systemYellow.withAlphaComponent(0.5).cgColor
                button.tintColor = .systemYellow
                
                // Nascondi la pillola zoom quando la barra filtri è visibile
                for zoomButton in zoomButtons {
                    zoomButton.isHidden = true
                }
                zoomContainerView?.isHidden = true
            }
        }
    }

    // --- CREA: Container per i bottoni di zoom con stile MOYA ---
    private func createMainZoomButton(y: CGFloat, height: CGFloat) {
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
        
        // Nuova logica per i fattori di zoom disponibili
        var availableZooms: [CGFloat] = []
        if !isFrontCamera {
            if isVirtualBackCamera {
                availableZooms = [0.5, 1.0, 1.5, 5.0] // Aggiungi 1.5x per 35mm
            } else {
                let cameraTypes = availableCameras.map { $0.deviceType }
                if cameraTypes.contains(.builtInUltraWideCamera) { availableZooms.append(0.5) }
                availableZooms.append(1.0)
                // Aggiungi 1.5x se la camera wide supporta questo zoom
                if let device = backCamera, device.activeFormat.videoMaxZoomFactor >= 1.5 {
                    availableZooms.append(1.5)
                }
                if cameraTypes.contains(.builtInTelephotoCamera) { availableZooms.append(5.0) }
            }
        } else {
            availableZooms = [1.0]
        }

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

        // Crea i bottoni solo per i zoom principali (escludendo 1.5x dal display principale)
        let displayZooms = availableZooms.filter { $0 != 1.5 }
        
        // --- Crea il contenitore pill con spaziatura uniforme ---
        let containerPadding: CGFloat = 10
        let baseButtonSize: CGFloat = height
        let selectedButtonSize: CGFloat = height + 8
        let spacing: CGFloat = 15
        let containerHeight = selectedButtonSize + containerPadding * 2
        
        // CORRETTO: Calcola larghezza totale in modo uniforme
        let maxButtonSize = selectedButtonSize // Usa sempre la dimensione massima per il calcolo
        let totalButtonsWidth = CGFloat(displayZooms.count) * maxButtonSize
        let totalSpacingWidth = CGFloat(displayZooms.count - 1) * spacing
        let containerWidth = totalButtonsWidth + totalSpacingWidth + containerPadding * 2
        
        let containerFrame = CGRect(
            x: (view.bounds.width - containerWidth) / 2,
            y: y - containerPadding,
            width: containerWidth,
            height: containerHeight
        )
        
        let container = UIView(frame: containerFrame)
        container.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.3)
        container.layer.cornerRadius = containerHeight /  2
        container.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        container.layer.borderWidth = 1
        view.addSubview(container)
        zoomContainerView = container
        
        // CORRETTO: Crea i bottoni con spaziatura uniforme
        var currentX: CGFloat = containerPadding
        for (index, zoom) in displayZooms.enumerated() {
            let isSelected = (zoom == availableZoomFactors[currentZoomIndex]) || 
                           (zoom == 1.0 && availableZoomFactors[currentZoomIndex] == 1.5)
            let buttonSize = isSelected ? selectedButtonSize : baseButtonSize
            
            // Calcola Y per centrare il bottone nel contenitore
            let buttonY = containerPadding + (containerHeight - containerPadding * 2 - buttonSize) / 2
            
            let button = UIButton(type: .system)
            button.frame = CGRect(x: currentX + (maxButtonSize - buttonSize) / 2, y: buttonY, width: buttonSize, height: buttonSize)
            
            // Stile circolare
            button.backgroundColor = isSelected ? MOYAColors.uiElements.withAlphaComponent(0.45) : MOYAColors.uiElements.withAlphaComponent(0.25)
            button.layer.cornerRadius = buttonSize / 2
            button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
           
            button.layer.borderWidth = 1
            
            // Gestione del titolo - se è 1x e abbiamo anche 1.5x, mostra il valore corrente
            var title: String
            if zoom == 1.0 && availableZoomFactors.contains(1.5) {
                if availableZoomFactors[currentZoomIndex] == 1.5 {
                    title = "35mm"
                } else {
                    title = "1×"
                }
            } else {
                title = "\(zoom.clean)×"
            }
            
            button.setTitle(title, for: .normal)
            button.setTitleColor(isSelected ? UIColor.systemYellow : .white, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: isSelected ? 16 : 15, weight: .semibold)
            button.titleLabel?.textAlignment = .center
            
            // Aggiungi ombra per migliorare la visibilità
            button.layer.shadowColor = UIColor.black.cgColor
            button.layer.shadowOffset = CGSize(width: 0, height: 2)
            button.layer.shadowRadius = 4
            button.layer.shadowOpacity = 0.25
            
            // NUOVO: Aggiungi due pallini al bottone 1x se supporta il toggle 35mm
            if zoom == 1.0 && availableZoomFactors.contains(1.5) {
                addToggleDotsToButton(button: button, buttonSize: buttonSize)
            }
            
            // Salva l'indice originale nel tag per riferimento
            button.tag = availableZoomFactors.firstIndex(of: zoom) ?? index
            
            // Gestione speciale per il bottone 1x - toggle tra 1x e 35mm
            if zoom == 1.0 && availableZoomFactors.contains(1.5) {
                button.addTarget(self, action: #selector(handleToggleOneXTo35mm(_:)), for: .touchUpInside)
            } else {
                button.addTarget(self, action: #selector(handleZoomButtonTap(_:)), for: .touchUpInside)
            }
            
            container.addSubview(button)
            zoomButtons.append(button)
            
            // CORRETTO: Avanza di maxButtonSize + spacing per mantenere spaziatura uniforme
            currentX += maxButtonSize + spacing
        }
        
        // Mantieni il riferimento al bottone principale per compatibilità
        if !zoomButtons.isEmpty {
            mainZoomButton = zoomButtons.first { button in
                let zoom = displayZooms[zoomButtons.firstIndex(of: button) ?? 0]
                return zoom == availableZoomFactors[currentZoomIndex] || 
                       (zoom == 1.0 && availableZoomFactors[currentZoomIndex] == 1.5)
            }
        }
        
        print("📸 DEBUG: Creati \(zoomButtons.count) bottoni zoom per: \(displayZooms)")
    }

    // NUOVO: Metodo per aggiungere due pallini al bottone 1x
    private func addToggleDotsToButton(button: UIButton, buttonSize: CGFloat) {
        // CORRETTO: Rimuovi TUTTI i pallini esistenti (con qualsiasi tag >= 998)
        button.subviews.forEach { subview in
            if subview.tag >= 998 { // Rimuovi tutti i pallini con tag 998 e 999
                subview.removeFromSuperview()
            }
        }
        
        let dotSize: CGFloat = 3
        let dotSpacing: CGFloat = 2
        let totalDotsWidth = (dotSize * 2) + dotSpacing
        let startX = ((buttonSize - totalDotsWidth) / 2) // Fixed missing parenthesis
        let dotY = buttonSize - dotSize - 6 // 6pt dal bordo inferiore
        
        // Determina quale zoom è attualmente attivo
        let currentZoom = availableZoomFactors[currentZoomIndex]
        let baseColor = button.titleColor(for: .normal) ?? .white
        
        // Primo pallino (rappresenta 1x) - tag 999
        let dot1 = UIView(frame: CGRect(x: startX, y: dotY, width: dotSize, height: dotSize))
        dot1.backgroundColor = currentZoom == 1.0 ? UIColor.systemYellow : baseColor.withAlphaComponent(0.4)
        dot1.layer.cornerRadius = dotSize / 2
        dot1.tag = 999
        dot1.isUserInteractionEnabled = false
        button.addSubview(dot1)
        
        // Secondo pallino (rappresenta 35mm/1.5x) - tag 998
        let dot2 = UIView(frame: CGRect(x: startX + dotSize + dotSpacing, y: dotY, width: dotSize, height: dotSize))
        dot2.backgroundColor = currentZoom == 1.5 ? UIColor.systemYellow : baseColor.withAlphaComponent(0.4)
        dot2.layer.cornerRadius = dotSize / 2
        dot2.tag = 998
        dot2.isUserInteractionEnabled = false
        button.addSubview(dot2)
        
        print("📸 DEBUG: Pallini aggiornati - 1x: \(currentZoom == 1.0 ? "attivo" : "inattivo"), 35mm: \(currentZoom == 1.5 ? "attivo" : "inattivo")")
    }

    // Nuovo metodo per aggiornare l'aspetto visivo di tutti i bottoni zoom
    private func updateAllZoomButtonsAppearance() {
        let displayZooms = availableZoomFactors.filter { $0 != 1.5 }
        let currentZoom = availableZoomFactors[currentZoomIndex]
        
        // CORRETTO: Usa le stesse dimensioni del metodo createMainZoomButton
        let baseButtonSize: CGFloat = 50
        let selectedButtonSize: CGFloat = 58
        let containerPadding: CGFloat = 10
        let maxButtonSize: CGFloat = selectedButtonSize
        let spacing: CGFloat = 15
        
        for (index, button) in zoomButtons.enumerated() {
            guard index < displayZooms.count else { continue }
            
            let zoom = displayZooms[index]
            let isSelected = (zoom == currentZoom) || (zoom == 1.0 && currentZoom == 1.5)
            let buttonSize = isSelected ? selectedButtonSize : baseButtonSize
            
            // CORRETTO: Prima rimuovi TUTTI i pallini da TUTTI i bottoni
            button.subviews.forEach { subview in
                if subview.tag >= 998 { // Rimuovi tutti i pallini
                    subview.removeFromSuperview()
                }
            }
            
            // CORRETTO: Calcola X mantenendo la spaziatura uniforme
            let cellStartX = containerPadding + CGFloat(index) * (maxButtonSize + spacing)
            let buttonX = cellStartX + (maxButtonSize - buttonSize) / 2
            
            // CORRETTO: Calcola Y rispetto al contenitore padre, non alla view principale
            let containerHeight = zoomContainerView?.bounds.height ?? (selectedButtonSize + containerPadding * 2)
            let buttonY = (containerHeight - buttonSize) / 2
            
            button.frame = CGRect(x: buttonX, y: buttonY, width: buttonSize, height: buttonSize)
            
            // Aggiorna stile
            button.backgroundColor = isSelected ? MOYAColors.uiElements.withAlphaComponent(0.45) : MOYAColors.uiElements.withAlphaComponent(0.25)
            button.layer.cornerRadius = buttonSize / 2
            button.setTitleColor(isSelected ? UIColor.systemYellow : .white, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: isSelected ? 16 : 15, weight: .semibold)
            
            // Aggiorna il titolo per il bottone 1x/35mm E aggiungi pallini solo a questo bottone
            if zoom == 1.0 && availableZoomFactors.contains(1.5) {
                let title = currentZoom == 1.5 ? "35mm" : "1×"
                button.setTitle(title, for: .normal)
                
                // CORRETTO: Aggiungi pallini SOLO al bottone 1x
                addToggleDotsToButton(button: button, buttonSize: buttonSize)
            }
            
            print("📸 DEBUG: Aggiornato bottone \(zoom)x - selezionato: \(isSelected), frame: \(button.frame)")
        }
    }

    // MARK: - Aggiorna UI esposizione
    private func updateExposureUI() {
        guard let slider = exposureSlider,
              let label = exposureValueLabel,
              let bar = exposureBar else { return }

        // Calcola progresso (0‒1) del valore esposizione
        let minVal = slider.minimumValue               // -2
        let maxVal = slider.maximumValue               //  2
        let progress = CGFloat((slider.value - minVal) / (maxVal - minVal))

        // Assicurati che la barra abbia altezza corretta (slider ruotato → width)
        let barWidth: CGFloat = 4  // Aggiornato per consistenza
        let barHeight = slider.bounds.width
        bar.frame = CGRect(x: slider.center.x - barWidth / 2,
                           y: slider.center.y - barHeight / 2,
                           width: barWidth,
                           height: barHeight)

        // Aggiorna testo label
        label.text = String(format: "%.1f", slider.value)
    }

    // RINOMINATO: metodo per configurare la barra dei filtri specifico per camera
    private func setupFiltersBarWithManager() {
        // Rimuovi il controller esistente se presente
        if let existingController = cameraFiltersBarHostingController {
            existingController.willMove(toParent: nil)
            existingController.view.removeFromSuperview()
            existingController.removeFromParent()
        }
        
        // Usa FiltersBarView unificata per creare la vista specifica per camera con overlay parziale
        let cameraFiltersBarView = FiltersBarView(
            filters: cameraFilters,
            abbreviations: cameraFilterAbbreviations,
            filterThumbnailNames: cameraFilterThumbnailNames,
            selectedIndex: Binding(
                get: { self.cameraSelectedFilterIndex },
                set: { self.cameraSelectedFilterIndex = $0 }
           
            ),
            onFilterSelected: { [weak self] idx in
                print("🎯 Filtro camera selezionato all'indice: \(idx)")
                self?.applyCameraFilter(at: idx)
            },
            useDarkBackground: true, // Abilita overlay ma solo parziale
            useWhiteText: true,      // Testo bianco per camera
            onDismiss: { [weak self] in // Callback per chiudere
                self?.hideCameraFilterBar()
            }
        )
        
        cameraFiltersBarHostingController = UIHostingController(rootView: AnyView(cameraFiltersBarView))
        cameraFiltersBarHostingController?.view.backgroundColor = UIColor.clear
        cameraFiltersBarHostingController?.view.translatesAutoresizingMaskIntoConstraints = false
        cameraFiltersBarHostingController?.view.isHidden = true
        
        if let hostingController = cameraFiltersBarHostingController {
            addChild(hostingController)
            view.addSubview(hostingController.view)
            hostingController.view.layer.zPosition = 1500 // Sopra i controlli
            hostingController.didMove(toParent: self)
            
            // NUOVO: Constraints per posizionare la barra subito sotto la preview
            NSLayoutConstraint.activate([
                hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                hostingController.view.topAnchor.constraint(equalTo: cameraView.bottomAnchor, constant: 10), // DIMINUITO: da 60 a 10
                hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor) // Fino al bordo inferiore
            ])
            
            print("✅ Barra filtri camera posizionata subito sotto la preview")
        }
    }

    // SOSTITUITO: Metodo per applicare filtri alla camera
    private func applyCameraFilter(at index: Int) {
        cameraSelectedFilterIndex = index
        
        guard index < cameraFilters.count else {
            print("❌ Indice filtro camera non valido: \(index)")
            return
        }
        
        let filterName = cameraFilters[index]
        print("🔍 Applicazione filtro camera: '\(filterName)' (indice \(index))")
        
        if filterName == "Normale" {
            print("🔄 Disattivazione filtro camera")
            isApplyingLUT = false
            currentXMP = ""
            isProcessingFrame = false
            self.previewLayer.isHidden = false
            
            DispatchQueue.main.async {
                self.cameraView?.image = nil
                print("✅ Filtro rimosso dalla preview camera")
            }
        } else {
            print("🔄 Attivazione filtro camera: '\(filterName)'")
            self.previewLayer.isHidden = true
            isApplyingLUT = true
            currentXMP = filterName
            isProcessingFrame = false
            
            DispatchQueue.main.async {
                print("🎯 Forzando applicazione immediata filtro camera: \(filterName)")
            }
            
            let filterExists = isCameraFilterAvailable(filterName: filterName)
            print("🔍 Filtro camera '\(filterName)' disponibile: \(filterExists)")
        }
        
        // Aggiorna l'anteprima del bottone filtri specifico per camera
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            // RIMOSSO: Non aggiorniamo più l'anteprima dato che ora è un'icona fissa
            // self.updateCameraFilterButtonPreview()
        }
        
        // Feedback tattile
        if filterName == "Normale" {
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
        } else {
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
        }
    }

    // NUOVO: Helper per verificare disponibilità filtri camera
    private func isCameraFilterAvailable(filterName: String) -> Bool {
        switch filterName {
        case "Kodak Ektar", "KodakGold200", "KodakPortra400", "KodakPortra800", 
             "CineStill800T", "Ilford HP5", "LomoChrome 92", "Fuji Velvia":
            return true
        default:
            return false
        }
    }

    // Metodo per cambiare zoom
    private func switchToZoom(at index: Int) {
        guard index < availableZoomFactors.count else {
            print("📸 ERROR: Indice \(index) fuori range per \(availableZoomFactors.count) zoom disponibili")
            return
        }
        
        let targetZoom = availableZoomFactors[index]
        currentZoomIndex = index
        
        if let zoomButton = zoomSwitchButton {
            zoomButton.setTitle("\(targetZoom.clean)x", for: .normal)
        }
        
        let performSwitch = {
            switch targetZoom {
            case 1.0, 1.5:
                if let wideCamera = self.availableCameras.first(where: { $0.deviceType == .builtInWideAngleCamera }) {
                    print("📸 DEBUG: Passaggio a wide camera per \(targetZoom)x")
                    self.reconfigureSession(to: wideCamera)
                    self.applyZoomFactor(targetZoom)
                } else {
                    print("⚠️ Wide camera non disponibile")
                    self.applyZoomFactor(targetZoom)
                }
            case 0.5:
                if let ultraCamera = self.availableCameras.first(where: { $0.deviceType == .builtInUltraWideCamera }) {
                    print("📸 DEBUG: Passaggio a ultra‑wide camera fisica per 0.5×")
                    self.reconfigureSession(to: ultraCamera)
                    self.applyZoomFactor(1.0)
                } else {
                    print("⚠️ Ultra‑wide camera non disponibile, uso zoom digitale")
                    self.applyZoomFactor(0.5)
                }
            default:
                if let wideCamera = self.availableCameras.first(where: { $0.deviceType == .builtInWideAngleCamera }) {
                    print("📸 DEBUG: Passaggio a wide camera per zoom \(targetZoom)x")
                    self.reconfigureSession(to: wideCamera)
                }
                self.applyZoomFactor(targetZoom)
            }
        }
        
        // Rimuovi il controllo (shouldAnimateBlur) e esegui sempre l'animazione blur
        animateBlurAndSwitch(to: targetZoom, switchAction: performSwitch)
        
        updateAllZoomButtonsAppearance()
    }

    // RINOMINATO: da animateBlurAndSwitch a animateBlurAndSwitch
    private func animateBlurAndSwitch(to targetZoom: CGFloat, switchAction: @escaping () -> Void) {
        // Il blurOverlayView è già aggiunto in viewDidLoad, assicuriamoci che sia visibile e dimensionato correttamente
        blurOverlayView.frame = view.bounds
        view.bringSubviewToFront(blurOverlayView)
        
        UIView.animate(withDuration: 0.3, animations: {
            self.blurOverlayView.alpha = 0.7
        }) { _ in
            switchAction()  // Esegue il cambio dispositivo
            UIView.animate(withDuration: 0.3, animations: {
                self.blurOverlayView.alpha = 0.0
            })
        }
    }

    // Nuovo metodo per gestire il tap sui bottoni zoom
    @objc func handleZoomButtonTap(_ sender: UIButton) {
        let tappedIndex = sender.tag
        
        guard tappedIndex < availableZoomFactors.count else {
            print("📸 ERROR: Indice \(tappedIndex) fuori range per \(availableZoomFactors.count) zoom disponibili")
            return
        }
        
        let targetZoom = availableZoomFactors[tappedIndex]
        print("📸 DEBUG: Bottone tappato - indice: \(tappedIndex), zoom: \(targetZoom)x")
        
        // Feedback haptico per cambio zoom
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // Cambia zoom
        switchToZoom(at: tappedIndex)
        
        // Animazione di feedback visivo
        UIView.animate(withDuration: 0.1, animations: {
            sender.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                sender.transform = .identity
            }
        }
    }

    // Nuovo metodo per alternare tra 1x e 35mm (1.5x)
    @objc func handleToggleOneXTo35mm(_ sender: UIButton) {
        // Feedback haptico
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        let currentZoom = availableZoomFactors[currentZoomIndex]
        let targetZoom: CGFloat
        
        if currentZoom == 1.0 {
            // Se siamo a 1x, passa a 35mm (1.5x)
            targetZoom = 1.5
        } else {
            // Se siamo a 35mm, torna a 1x
            targetZoom = 1.0
        }
        
        // Trova l'indice del nuovo zoom
        if let newIndex = availableZoomFactors.firstIndex(of: targetZoom) {
            switchToZoom(at: newIndex)
        }
        
        // Animazione di feedback visivo
        UIView.animate(withDuration: 0.1, animations: {
            sender.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                sender.transform = .identity
            }
        }
        
        print("📸 DEBUG: Toggle da \(currentZoom)x a \(targetZoom)x")
    }
    
    // NUOVO: Nascondi tutti i controlli della camera
    private func hideAllCameraControls(animated: Bool) {
        let controls: [UIView?] = [
            backButton, flashButton, switchCameraButton, showFiltersButton,
            captureButton, zoomContainerView
        ]
        
        if animated {
            UIView.animate(withDuration: 0.2) {
                controls.forEach { $0?.alpha = 0 }
            }
        } else {
            controls.forEach { $0?.alpha = 0 }
        }
    }
    
    // NUOVO: Mostra tutti i controlli della camera
    private func showAllCameraControls(animated: Bool) {
        let controls: [UIView?] = [
            backButton, flashButton, switchCameraButton, showFiltersButton,
            captureButton, zoomContainerView
        ]
        
        if animated {
            UIView.animate(withDuration: 0.2) {
                controls.forEach { $0?.alpha = 1 }
            }
        } else {
            controls.forEach { $0?.alpha = 1 }
        }
    }
    
    // NUOVO: Salva la foto dall'anteprima
    @objc private func savePhotoFromPreview() {
        guard let imageToSave = capturedPhotoImage else { return }
        
        // Feedback haptico per salvataggio
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        // Salva nella galleria del dispositivo
        UIImageWriteToSavedPhotosAlbum(imageToSave, nil, nil, nil)
        
        // Invia l'immagine al delegato (HomeViewController)
        delegate?.didCaptureImage(imageToSave)
        
        print("✅ Foto salvata con successo!")
        
        // Nascondi l'overlay con animazione
        hidePhotoPreviewOverlay()
    }
    
    // NUOVO: Scarta la foto dall'anteprima
    @objc private func discardPhotoFromPreview() {
        // Feedback haptico per scarto
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        print("🗑️ Foto scartata")
        
        // Nascondi l'overlay con animazione
        hidePhotoPreviewOverlay()
    }
    
    // NUOVO: Toggle modalità flash
    @objc func toggleFlashMode() {
        // Feedback haptico per cambio modalità flash
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // Cicla tra le modalità flash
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
        
        // Aggiorna l'icona del bottone
        updateFlashButtonAppearance()
        
        print("🔦 Modalità flash cambiata a: \(flashModeDescription)")
    }
    
    // NUOVO: Descrizione modalità flash
    private var flashModeDescription: String {
        switch currentFlashMode {
        case .auto:
            return "Auto"
        case .on:
            return "On"
        case .off:
            return "Off"
        @unknown default:
            return "Unknown"
        }
    }
    
    // NUOVO: Aggiorna aspetto bottone flash
    private func updateFlashButtonAppearance() {
        guard let button = flashButton else { return }
        
        var iconName: String
        var tintColor: UIColor
        var backgroundColor: UIColor
        
        switch currentFlashMode {
        case .off:
            iconName = "bolt.slash.fill"
            tintColor = .white
            backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        case .auto:
            iconName = "bolt.badge.a.fill"
            tintColor = .systemYellow
            backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.45)
        case .on:
            iconName = "bolt.fill"
            tintColor = .systemYellow
            backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.45)
        @unknown default:
            iconName = "bolt.fill"
            tintColor = .white
            backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        }
        
        let flashIcon = UIImage(systemName: iconName)
        button.setImage(flashIcon, for: .normal)
        button.tintColor = tintColor
        button.backgroundColor = backgroundColor
    }
    // MARK: - Focus & Exposure UI
    private func setupFocusAndExposureUI() {
        // -------- Focus square --------
        if focusView == nil {
            let size: CGFloat = 80
            let fView = UIView(frame: CGRect(x: 0, y: 0, width: size, height: size))
            fView.layer.borderColor = UIColor.systemYellow.cgColor
            fView.layer.borderWidth = 2
            fView.layer.cornerRadius = 6
            fView.isHidden = true
            fView.alpha = 0         // parte invisibile
            view.addSubview(fView)
            focusView = fView
        }

        // -------- Exposure slider --------
        if exposureSlider == nil {
            let sliderLength: CGFloat = 200
            let sliderThickness: CGFloat = 30
            // Crea lo slider orizzontale e poi ruotalo per ottenere orientamento verticale
            let slider = UISlider(frame: CGRect(x: 0, y: 0,
                                                width: sliderLength,
                                                height: sliderThickness))
            slider.transform = CGAffineTransform(rotationAngle: -.pi / 2)
            // Posiziona il centro del slider a 20pt dal bordo destro, centrato verticalmente
            slider.center = CGPoint(x: view.bounds.width - 20 - sliderThickness / 2,
                                    y: view.bounds.height / 2)
            slider.minimumValue = -2.0
            slider.maximumValue = 2.0
            slider.value = 0
            slider.isHidden = true
            
            // NUOVO: Personalizza il thumb dello slider per renderlo giallo
            slider.thumbTintColor = UIColor.systemYellow
            slider.minimumTrackTintColor = UIColor.systemYellow.withAlphaComponent(0.3)
            slider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.2)
            
            slider.addTarget(self, action: #selector(exposureSliderChanged(_:)), for: .valueChanged)
            view.addSubview(slider)
            exposureSlider = slider
        }

        // -------- Exposure value label --------
        if exposureValueLabel == nil, let slider = exposureSlider {
            let label = UILabel(frame: CGRect(x: slider.frame.midX - 25,
                                              y: slider.frame.minY - 30,
                                              width: 50,
                                              height: 20))
            label.font = UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .medium)
            label.textColor = .white
            label.textAlignment = .center
            label.text = String(format: "%.1f", slider.value)
            label.isHidden = true
            view.addSubview(label)
            exposureValueLabel = label
        }

        // -------- Icona del sole per l'esposizione --------
        if exposureIcon == nil, let slider = exposureSlider {
            let iconSize: CGFloat = 24
            let icon = UIImageView(frame: CGRect(x: slider.center.x - iconSize / 2,
                                                 y: slider.frame.maxY + 15,
                                                 width: iconSize,
                                                 height: iconSize))
            icon.image = UIImage(systemName: "sun.max.fill")
            icon.tintColor = UIColor.systemYellow
            icon.contentMode = .scaleAspectFit
            icon.isHidden = true
            view.addSubview(icon)
            exposureIcon = icon
        }

        // -------- Exposure bar (background) --------
        if exposureBar == nil, let slider = exposureSlider {
            let barWidth: CGFloat = 4
            let barHeight = slider.frame.width   // altezza reale (200 pt)
            let bar = UIView(frame: CGRect(x: slider.center.x - barWidth / 2,
                                           y: slider.center.y - barHeight / 2,
                                           width: barWidth,
                                           height: barHeight))
            bar.backgroundColor = UIColor.systemYellow
            bar.layer.cornerRadius = barWidth / 2
            bar.isHidden = true
            view.addSubview(bar)
            exposureBar = bar
        }
        // Aggiorna posizione label all'avvio
        updateExposureUI()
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

        // Aggiorna flag landscape
        switch orientation {
        case .landscapeLeft, .landscapeRight:
        isLandscapeDevice = true
        default:
        isLandscapeDevice = false
        }
        
        var buttonsToRotate: [UIButton] = []
        if let b  = backButton         { buttonsToRotate.append(b) }
        if let f  = flashButton        { buttonsToRotate.append(f) }
        if let c  = captureButton      { buttonsToRotate.append(c) }
        if let s  = showFiltersButton  { buttonsToRotate.append(s) }
        if let sc = switchCameraButton { buttonsToRotate.append(sc) }
        buttonsToRotate.append(contentsOf: zoomButtons)
        
        UIView.animate(withDuration: 0.25) {
            for btn in buttonsToRotate {
                btn.transform = CGAffineTransform(rotationAngle: angle)
            }
        }
    }
}
