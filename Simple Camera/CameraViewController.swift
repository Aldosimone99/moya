import UIKit
import AVFoundation
import CoreImage
import SwiftUI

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

    // Overlay ri‑utilizzabile per il blur durante le transizioni
    private var blurOverlayView: UIVisualEffectView = {
        let blur = UIVisualEffectView(effect: nil)
        blur.alpha = 0.0
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        return blur
    }()

    // Nuova proprietà per il FiltersBarView SwiftUI hosting controller
    private var filtersBarHostingController: UIHostingController<AnyView>?
    
    // Nuova proprietà per tenere traccia dell'indice del filtro selezionato
    private var selectedFilterIndex = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        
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
        backButton.layer.cornerRadius = 25 // Aumentato da 22 a 25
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

        // Posiziona con Auto‑Layout allineato al bottone switch camera
        NSLayoutConstraint.activate([
            backButton.widthAnchor.constraint(equalToConstant: 50), // Aumentato da 44 a 50
            backButton.heightAnchor.constraint(equalToConstant: 50), // Aumentato da 44 a 50
            backButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            backButton.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20)
        ])

        // --- AGGIUNGI: Toggle per mostrare/nascondere la barra filtri con stile MOYA ---
        let showFiltersButton = UIButton(type: .system)
        showFiltersButton.translatesAutoresizingMaskIntoConstraints = false
        showFiltersButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        showFiltersButton.layer.cornerRadius = 25
        showFiltersButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        showFiltersButton.layer.borderWidth = 1
        
        // Inizializza con l'anteprima "nessun" filtro
        updateFilterButtonPreview()
        
        showFiltersButton.addTarget(self, action: #selector(toggleFilterBar), for: .touchUpInside)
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

        // Aggiungi il pulsante alla gerarchia e mantieni il riferimento
        view.addSubview(captureButton)
        self.captureButton = captureButton
        view.bringSubviewToFront(captureButton)

        // SPOSTO QUI: Posiziona il bottone filtri DOPO aver creato il bottone di scatto
        NSLayoutConstraint.activate([
            showFiltersButton.widthAnchor.constraint(equalToConstant: 50),
            showFiltersButton.heightAnchor.constraint(equalToConstant: 50),
            showFiltersButton.centerYAnchor.constraint(equalTo: captureButton.centerYAnchor),
            showFiltersButton.trailingAnchor.constraint(equalTo: captureButton.leadingAnchor, constant: -30)
        ])

        // Crea il quadrato di focus (inizialmente nascosto) con stile MOYA
        let focusSize: CGFloat = 80
        let focusView = UIView(frame: CGRect(x: 0, y: 0, width: focusSize, height: focusSize))
        focusView.layer.borderColor = MOYAColors.uiElements.cgColor
        focusView.layer.borderWidth = 2
        focusView.backgroundColor = .clear
        focusView.isHidden = true
        focusView.layer.cornerRadius = 8
        self.focusView = focusView
        cameraView.addSubview(focusView)
        
        // Barra esposizione verticale con stile MOYA
        let sliderHeight: CGFloat = 120
        let sliderWidth: CGFloat = 28
        let sliderX = view.bounds.width - sliderWidth - 10
        let sliderY = cameraView.frame.midY - sliderHeight/2
        let slider = UISlider(frame: CGRect(x: sliderX, y: sliderY, width: sliderHeight, height: sliderWidth))
        slider.minimumValue = -2.0
        slider.maximumValue = 2.0
        slider.value = 0.0
        slider.isHidden = true
        slider.tintColor = MOYAColors.uiElements
        slider.transform = CGAffineTransform(rotationAngle: -.pi/2)
        slider.addTarget(self, action: #selector(exposureSliderChanged(_:)), for: .valueChanged)
        self.exposureSlider = slider
        view.addSubview(slider)

        // Piccola barra laterale con stile MOYA
        let barWidth: CGFloat = 3
        let barHeight: CGFloat = sliderHeight
        let barX = sliderX - 10
        let barY = sliderY
        let exposureBar = UIView(frame: CGRect(x: barX, y: barY, width: barWidth, height: barHeight))
        exposureBar.backgroundColor = MOYAColors.uiElements
        exposureBar.layer.cornerRadius = barWidth / 2
        exposureBar.isHidden = true
        self.exposureBar = exposureBar
        view.addSubview(exposureBar)

        // Icona sole con colore MOYA
        let iconSize: CGFloat = 20
        let iconX = barX - iconSize - 4
        let iconY = sliderY + sliderHeight/2 - iconSize/2
        let exposureIcon = UIImageView(frame: CGRect(x: iconX, y: iconY, width: iconSize, height: iconSize))
        let config = UIImage.SymbolConfiguration(pointSize: iconSize, weight: .regular)
        exposureIcon.image = UIImage(systemName: "sun.max.fill", withConfiguration: config)
        exposureIcon.tintColor = MOYAColors.uiElements
        exposureIcon.isHidden = true
        self.exposureIcon = exposureIcon
        view.addSubview(exposureIcon)

        // Label per il valore esposizione con stile MOYA
        let label = UILabel(frame: CGRect(x: iconX - 38, y: iconY, width: 36, height: iconSize))
        label.textColor = MOYAColors.uiElements
        label.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        label.textAlignment = .right
        label.isHidden = true
        label.text = "0.0"
        self.exposureValueLabel = label
        view.addSubview(label)

        // Pan gesture per esposizione
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleExposurePan(_:)))
        cameraView.addGestureRecognizer(pan)
        self.exposurePanGesture = pan

        // --- RIMUOVO IL PULSANTE CARICA FOTO ---
        // let loadPhotoButtonDiameter: CGFloat = 60
        // let loadPhotoButtonY = view.bounds.height - loadPhotoButtonDiameter - 40
        // let loadPhotoButtonX: CGFloat = 20
        // let loadPhotoButton = UIButton(type: .system)
        // ...codice rimosso...

        // Bottone per salvare la foto con stile MOYA
        let savePhotoButton = UIButton(type: .system)
        savePhotoButton.frame = CGRect(x: view.bounds.width - 170, y: view.bounds.height - 160, width: 150, height: 50)
        savePhotoButton.backgroundColor = MOYAColors.uiElements
        savePhotoButton.setTitle("Salva Foto", for: .normal)
        savePhotoButton.setTitleColor(.white, for: .normal)
        savePhotoButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        savePhotoButton.layer.cornerRadius = 15
        savePhotoButton.isHidden = true // Initially hidden
        // Aggiungi ombra per migliorare la visibilità
        savePhotoButton.layer.shadowColor = UIColor.black.cgColor
        savePhotoButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        savePhotoButton.layer.shadowRadius = 4
        savePhotoButton.layer.shadowOpacity = 0.25
        savePhotoButton.addTarget(self, action: #selector(savePhoto), for: .touchUpInside)
        view.addSubview(savePhotoButton)
        self.savePhotoButton = savePhotoButton

        // Pinch to zoom sulla cameraView
        let pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        cameraView.isUserInteractionEnabled = true
        cameraView.addGestureRecognizer(pinchGesture)

        // --- RICOLLOCA LA PREVIEW CREATA DA setupCamera() ---
        // Mantieni rapporto 4:3, con barre laterali (“letterbox”) se necessario
        let previewAspect: CGFloat = 3.0 / 4.0   // width / height
        // Imposta la larghezza al 90 % dello schermo per avere margini laterali
        let previewWidth  = view.bounds.width * 0.9
        let previewHeight = previewWidth / previewAspect
        let filterBarHeight: CGFloat = 120 // spazio riservato per la barra filtri
        let previewY = max(0, (view.bounds.height - previewHeight - filterBarHeight) / 2 + 20)
        cameraView.frame = CGRect(x: (view.bounds.width - previewWidth) / 2,
                                  y: previewY,
                                  width: previewWidth,
                                  height: previewHeight)
        previewLayer?.frame = cameraView.bounds

        // --- AGGIUNGI: Barra filtri SwiftUI subito dopo la preview ---
        setupFiltersBarWithManager()

        // Gesture swipe up per mostrare la barra filtri
        let swipeUp = UISwipeGestureRecognizer(target: self, action: #selector(showFilterBar))
        swipeUp.direction = .up
        cameraView.addGestureRecognizer(swipeUp)

        // Gesture swipe down per nascondere la barra filtri
        let swipeDown = UISwipeGestureRecognizer(target: self, action: #selector(hideFilterBar))
        swipeDown.direction = .down
        cameraView.addGestureRecognizer(swipeDown)

        // --- AGGIUNGI: Bottone switch camera con stile MOYA ---
        let switchButton = UIButton(type: .system)
        switchButton.translatesAutoresizingMaskIntoConstraints = false
        switchButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        switchButton.layer.cornerRadius = 25 // Aumentato da 22 a 25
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
        switchButton.addTarget(self, action: #selector(switchCamera), for: .touchUpInside)
        view.addSubview(switchButton)
        self.switchCameraButton = switchButton

        // Posiziona con Auto‑Layout dentro la safe area
        NSLayoutConstraint.activate([
            switchButton.widthAnchor.constraint(equalToConstant: 50), // Aumentato da 44 a 50
            switchButton.heightAnchor.constraint(equalToConstant: 50), // Aumentato da 44 a 50
            switchButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            switchButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20)
        ])

        // Porta in primo piano nel caso venga coperto da altre subview
        view.bringSubviewToFront(switchButton)
        view.bringSubviewToFront(backButton)
        
        // --- CREA: Container per i bottoni di zoom con stile MOYA ---
        let zoomButtonsHeight: CGFloat = 50
        let zoomButtonsSpacing: CGFloat = 20
        let captureButtonHeight: CGFloat = 100   // match new button size
        // Alza la barra di 10 pt extra
        let zoomButtonsY = view.bounds.height - captureButtonHeight - 45 - zoomButtonsHeight - 30
        
        // Creare il bottone di zoom singolo con stile MOYA
        createMainZoomButton(y: zoomButtonsY, height: zoomButtonsHeight)

        // Se l'app è avviata in modalità filtri film, mostra subito la barra dei filtri
        if startWithFilmFilter {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.showFilterBar()
                self.isApplyingLUT = true
            }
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
        captureSession.sessionPreset = .photo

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
            if captureSession.canAddOutput(photoOutput) { captureSession.addOutput(photoOutput) }
            
            // Calcola frame 4:3 con “letterbox” laterale (bordi neri)
            let previewAspect: CGFloat = 3.0 / 4.0   // width / height
            let previewWidth  = view.bounds.width * 0.9   // 90 % larghezza schermo
            let previewHeight = previewWidth / previewAspect
            let previewY = max(0, (view.bounds.height - previewHeight) / 2 + 20)
            let previewFrame = CGRect(x: (view.bounds.width - previewWidth) / 2,
                                      y: previewY,
                                      width: previewWidth,
                                      height: previewHeight)
            
            cameraView = UIImageView(frame: previewFrame)
            cameraView.contentMode = .scaleAspectFill
            cameraView.transform = .identity // Nessuna rotazione
            // Aggiungi bordi smussati per un aspetto moderno
            cameraView.layer.cornerRadius = 20
            cameraView.layer.masksToBounds = true
            // Aggiungi un sottile bordo per definire meglio i contorni
            cameraView.layer.borderWidth = 2
            cameraView.layer.borderColor = UIColor.white.withAlphaComponent(0.1).cgColor
            view.addSubview(cameraView)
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
            setZoomFactor(availableZoomFactors[currentZoomIndex])

            captureSession.startRunning()
        } catch {
            print("⚠️ Error setting up camera: \(error)")
        }

        // Aggiorna il layout del bottone di zoom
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
            // CORREZIONE: Applica il filtro anche alla preview live
            var filteredImage: UIImage?

            // Crea UIImage per l'applicazione del filtro
            if let cgImage = ciContext.createCGImage(processedImage, from: processedImage.extent) {
                let uiImage = UIImage(cgImage: cgImage)

                // Applica il filtro CUBE corretto - STESSA LOGICA della foto
                switch currentXMP {
                case "Kodak Ektar":
                    filteredImage = KodakEktarFilter.shared.applyKodakEktar(to: uiImage)
                case "KodakGold200":
                    filteredImage = KodakGoldFilter.shared.applyKodakGold(to: uiImage)
                case "KodakPortra400":
                    filteredImage = KodakPortra400Filter.shared.applyKodakPortra400(to: uiImage)
                case "KodakPortra800":
                    filteredImage = KodakPortra800Filter.shared.applyKodakPortra800(to: uiImage)
                case "CineStill800T":
                    filteredImage = CineStill800TFilter.shared.applyCineStill800T(to: uiImage)
                case "Ilford HP5":
                    filteredImage = IlfordHP5Filter.shared.applyIlfordHP5(to: uiImage)
                case "LomoChrome 92":
                    filteredImage = LomoChrome92Filter.shared.applyLomoChrome92(to: uiImage)
                case "Fuji Velvia":
                    filteredImage = FujiVelviaFilter.shared.applyFujiVelvia(to: uiImage)
                default:
                    print("⚠️ Filtro non riconosciuto: \(currentXMP)")
                    filteredImage = uiImage
                }
            }

            // Log solo occasionalmente per debug
            if !isProcessingFrame {
                isProcessingFrame = true
                print("🎞️ Applicando filtro alla preview: \(currentXMP)")
                DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                    self.isProcessingFrame = false
                }
            }

            // Nascondi il previewLayer di AVFoundation mentre mostri l'overlay filtrato
            DispatchQueue.main.async {
                self.previewLayer.isHidden = true
            }

            // Mostra il risultato filtrato NELLA PREVIEW
            DispatchQueue.main.async {
                if let filtered = filteredImage {
                    self.cameraView?.image = filtered
                    print("✅ Filtro applicato alla preview: \(self.currentXMP)")
                } else {
                    print("❌ Errore applicazione filtro alla preview: \(self.currentXMP)")
                    // Fallback: nascondi overlay per mostrare preview live normale
                    self.cameraView?.image = nil
                }
            }
        } else {
            // Nessun filtro attivo - nascondi l'overlay per mostrare la preview live del sistema
            DispatchQueue.main.async {
                self.cameraView?.image = nil
                self.previewLayer.isHidden = false  // ri‑mostra la preview live
                self.isProcessingFrame = false
                print("🔄 Preview live senza filtri attiva")
            }
        }
    }
    
    // Flag per evitare troppi log durante il processing del frame
    private var isProcessingFrame = false

    // Rimuovi la funzione toggleFilter (non serve più)
    // @objc func toggleFilter(_ sender: UIButton) { ... }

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
        photoOutput.capturePhoto(with: settings, delegate: self)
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

        if isApplyingLUT {
            print("🎞️ Applicazione filtro alla foto catturata: \(currentXMP)")
            
            // CORRETTO: Usa i filtri CUBE invece degli XMP
            switch currentXMP {
            case "Kodak Ektar":
                finalImage = KodakEktarFilter.shared.applyKodakEktar(to: uiImage) ?? uiImage
            case "KodakGold200":
                finalImage = KodakGoldFilter.shared.applyKodakGold(to: uiImage) ?? uiImage
            case "KodakPortra400":
                finalImage = KodakPortra400Filter.shared.applyKodakPortra400(to: uiImage) ?? uiImage
            case "KodakPortra800":
                finalImage = KodakPortra800Filter.shared.applyKodakPortra800(to: uiImage) ?? uiImage
            case "CineStill800T":
                finalImage = CineStill800TFilter.shared.applyCineStill800T(to: uiImage) ?? uiImage
            case "Ilford HP5":
                finalImage = IlfordHP5Filter.shared.applyIlfordHP5(to: uiImage) ?? uiImage
            case "LomoChrome 92":
                finalImage = LomoChrome92Filter.shared.applyLomoChrome92(to: uiImage) ?? uiImage
            case "Fuji Velvia":
                finalImage = FujiVelviaFilter.shared.applyFujiVelvia(to: uiImage) ?? uiImage
            default:
                print("⚠️ Filtro non riconosciuto o non disponibile: \(currentXMP)")
            }
        }

        // Salva la foto in portrait (verticale)
        guard let cg = finalImage.cgImage else { return }
        var finalUIImage = UIImage(cgImage: cg, scale: 1.0, orientation: .right)
        
        // Applica crop 3:2 per effetto 35mm
        if let cropped = finalUIImage.croppedToAspect(3.0/2.0) {
            finalUIImage = cropped
        }
        
        // Salva nella galleria del dispositivo
        UIImageWriteToSavedPhotosAlbum(finalUIImage, nil, nil, nil)
        
        // Invia l'immagine al delegato (HomeViewController) per mostrarla anche nella home
        delegate?.didCaptureImage(finalUIImage)
    }

    @objc func handleTapToFocus(_ gesture: UITapGestureRecognizer) {
        guard let cameraView = gesture.view else { return }
        let point = gesture.location(in: cameraView)
        let focusPoint = CGPoint(x: point.x / cameraView.bounds.width, y: point.y / cameraView.bounds.height)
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
            
            // Mostra slider esposizione verticale, label, icona e barra
            if let slider = self.exposureSlider,
               let label = self.exposureValueLabel,
               let icon = self.exposureIcon,
               let bar = self.exposureBar {
                slider.value = device.exposureTargetBias
                lastExposureTargetBias = device.exposureTargetBias
                slider.isHidden = false
                label.text = String(format: "%.1f", slider.value)
                label.isHidden = false
                icon.isHidden = false
                bar.isHidden = false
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
            focusView.center = point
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
            // Mostra slider, label, icona e barra se nascosti
            if let slider = self.exposureSlider,
               let label = self.exposureValueLabel,
               let icon = self.exposureIcon,
               let bar = self.exposureBar {
                slider.value = device.exposureTargetBias
                lastExposureTargetBias = device.exposureTargetBias
                slider.isHidden = false
                label.text = String(format: "%.1f", slider.value)
                label.isHidden = false
                icon.isHidden = false
                bar.isHidden = false
            }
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
            NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(hideExposureSlider), object: nil)
            self.perform(#selector(hideExposureSlider), with: nil, afterDelay: 3.0)
        } catch {
            print("❌ Impossibile regolare esposizione: \(error)")
        }
    }

    @objc func hideExposureSlider() {
        self.exposureSlider?.isHidden = true
        self.exposureValueLabel?.isHidden = true
        self.exposureIcon?.isHidden = true
        self.exposureBar?.isHidden = true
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

    // MARK: - Barra filtri VSCO
    @objc func showFilterBar() {
        // Feedback haptico per mostrare barra filtri con swipe
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        filtersBarHostingController?.view.isHidden = false
        view.bringSubviewToFront(filtersBarHostingController!.view)
        
        // Nascondi tutti i bottoni zoom quando la barra filtri è visibile
        for button in zoomButtons {
            button.isHidden = true
        }
    }

    @objc func hideFilterBar() {
        // Feedback haptico per nascondere barra filtri con swipe
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        filtersBarHostingController?.view.isHidden = true
        
        // Mostra di nuovo tutti i bottoni zoom quando la barra filtri è nascosta
        if !isFrontCamera || availableZoomFactors.count > 1 {
            for button in zoomButtons {
                button.isHidden = false
            }
        }
    }

    @objc func toggleFilterBar() {
        guard let hostingController = filtersBarHostingController else { return }
        
        // Feedback haptico per toggle filtri
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        UIView.animate(withDuration: 0.3, animations: {
            hostingController.view.isHidden.toggle()
        })
        // Aggiorna stile del bottone in base allo stato della barra
        if hostingController.view.isHidden {
            self.showFiltersButton?.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
            self.showFiltersButton?.tintColor = .white
        } else {
            self.showFiltersButton?.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.45)
            self.showFiltersButton?.tintColor = .systemYellow
        }
    }

    @objc func switchCamera() {
        // Feedback haptico per cambio camera
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // Cattura un'istantanea dell'anteprima corrente per il cross‑fade
        let snapshotImage = cameraView.image
        let overlayView = UIImageView(image: snapshotImage)
        overlayView.frame = cameraView.frame
        overlayView.contentMode = .scaleAspectFill
        overlayView.clipsToBounds = true
        if let snapshot = snapshotImage {
            view.addSubview(overlayView)
            view.bringSubviewToFront(overlayView)

            // —— Effetto blur leggero sull'overlay —— //
            let blurEffect = UIBlurEffect(style: .systemThinMaterial)
            let blurView = UIVisualEffectView(effect: blurEffect)
            blurView.frame = overlayView.bounds
            blurView.alpha = 0.0
            overlayView.addSubview(blurView)

            UIView.animate(withDuration: 0.15) {
                blurView.alpha = 1.0
            }
        }

        // Mostra blur condiviso
        showBlurOverlay()

        // Toggles front/back
        isFrontCamera.toggle()

        // Mostra overlay prima della riconfigurazione
        self.cameraView.alpha = 1   // assicura visibilità costante

        // Ri‑configura la sessione senza interromperla
        reconfigureSessionForCurrentCamera()
        // Aggiorna il fattore di zoom corrente per le prossime animazioni
        self.lastZoomFactor = self.availableZoomFactors[self.currentZoomIndex]

        // Animazione di feedback sul pulsante
        UIView.animate(withDuration: 0.1, animations: {
            self.switchCameraButton?.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                self.switchCameraButton?.transform = .identity
            }
        }

        // Esegui un cross‑fade fluido tra le due anteprime
        UIView.animate(withDuration: 0.6, delay: 0, options: [.curveEaseInOut], animations: {
            self.cameraView.alpha = 1.0
            overlayView.alpha = 0.0
        }) { _ in
            overlayView.removeFromSuperview()
            // Fade‑out e rimozione del blur overlay (durata aumentata)
            self.hideBlurOverlay()
        }

        // Ricostruisci i bottoni di zoom per il nuovo set di lenti
        let zoomButtonsHeight: CGFloat = 50
        let captureButtonHeight: CGFloat = 80
        let zoomButtonsY = self.view.bounds.height - captureButtonHeight - 40 - zoomButtonsHeight - 30
        self.createMainZoomButton(y: zoomButtonsY, height: zoomButtonsHeight)
    }

    // Nuovo metodo per cambiare alla wide camera
    private func switchToWideCamera(completion: @escaping () -> Void) {
        for (index, camera) in availableCameras.enumerated() {
            if camera.deviceType == .builtInWideAngleCamera {
                if index != currentCameraIndex {
                    currentCameraIndex = index
                    
                    // Transizione immediata senza blur
                    self.captureSession.stopRunning()
                    self.setupCamera()
                    
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        completion()
                    }
                } else {
                    completion()
                }
                break
            }
        }
    }

    // Rimuovi i metodi obsoleti
    @objc func mainZoomButtonTapped() {
        // Questo metodo non è più utilizzato
    }
    
    private func goToNextZoom() {
        // Questo metodo non è più utilizzato
    }
    
    private func updateZoomButtonText(for zoom: CGFloat) {
        // Questo metodo non è più utilizzato
    }
    
    func setZoomFactor(_ zoom: CGFloat) {
        guard let device = backCamera else { return }
        do {
            try device.lockForConfiguration()
            
            // CORREZIONE: Logica migliorata per gestire le diverse fotocamere
            switch device.deviceType {
            case .builtInUltraWideCamera:
                // Per ultra-wide, usa sempre 1.0x (che corrisponde al 0.5x equivalente)
                device.videoZoomFactor = 1.0
                print("📸 DEBUG: Ultra-wide camera - impostato zoom nativo 1.0x (equivalente 0.5x)")
                
            case .builtInTelephotoCamera:
                // Per telephoto, usa sempre 1.0x (che corrisponde al 5x equivalente)
                device.videoZoomFactor = 1.0
                print("📸 DEBUG: Telephoto camera - impostato zoom nativo 1.0x (equivalente 5x)")
                
            case .builtInWideAngleCamera:
                // Per wide camera, applica il fattore di zoom richiesto
                let validZoom = min(max(zoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
                device.videoZoomFactor = validZoom
                print("📸 DEBUG: Wide camera - impostato zoom \(validZoom)x")
                
            default:
                // Fallback per altre fotocamere
                let validZoom = min(max(zoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
                device.videoZoomFactor = validZoom
                print("📸 DEBUG: Camera sconosciuta - impostato zoom \(validZoom)x")
            }
            
            device.unlockForConfiguration()
        } catch {
            print("❌ Impossibile applicare zoom: \(error)")
        }
    }

    // Metodo per cambiare zoom
    private func switchToZoom(at index: Int) {
        guard index < availableZoomFactors.count else {
            print("📸 ERROR: Indice \(index) fuori range per \(availableZoomFactors.count) zoom disponibili")
            return
        }

        // Mostra il blur immediatamente prima di qualsiasi operazione
        showBlurOverlay(duration: 0.15)

        // Ricorda l'indice di zoom selezionato prima di rifare la sessione
        currentZoomIndex = index

        let targetZoom = availableZoomFactors[index]
        print("📸 DEBUG: Cambio a zoom \(targetZoom)x (indice \(index))")
        // Salva il nuovo fattore di zoom per la prossima transizione
        lastZoomFactor = targetZoom

        // Breve delay per assicurare che il blur sia visibile prima del cambio camera
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            // Usa il ramp hardware di AVCaptureDevice per uno zoom fluido
            guard let device = self.backCamera else { return }
            do {
                try device.lockForConfiguration()
                let requested = targetZoom
                let factor: CGFloat
                switch device.deviceType {
                case .builtInUltraWideCamera, .builtInTelephotoCamera:
                    factor = 1.0            // sempre 1× sulle lenti fisiche 0.5× e 5×
                default:
                    factor = requested      // zoom digitale solo sulla wide
                }
                let capped = min(max(factor, device.minAvailableVideoZoomFactor),
                                 device.maxAvailableVideoZoomFactor)
                device.ramp(toVideoZoomFactor: capped, withRate: 6.0) // velocità più lenta
                device.unlockForConfiguration()
            } catch {
                print("❌ Impossibile applicare ramp di zoom: \(error)")
            }

            // Se serve cambiare la lente fisica, fallo subito DOPO aver iniziato il ramp
            if !self.isFrontCamera {
                var targetCameraType: AVCaptureDevice.DeviceType?
                switch targetZoom {
                case 0.5:
                    targetCameraType = .builtInUltraWideCamera
                case 1.0, 1.5:
                    targetCameraType = .builtInWideAngleCamera
                case 5.0:
                    targetCameraType = .builtInTelephotoCamera
                default:
                    targetCameraType = .builtInWideAngleCamera
                }
                if let tType = targetCameraType,
                   let bestIndex = self.availableCameras.firstIndex(where: { $0.deviceType == tType }),
                   bestIndex != self.currentCameraIndex {

                    self.currentCameraIndex = bestIndex
                    let newDevice = self.availableCameras[bestIndex]
                    // Cambia input senza interrompere la sessione
                    self.reconfigureSession(to: newDevice)

                    // Esegui un secondo ramp sul nuovo device per continuità visiva
                    do {
                        try newDevice.lockForConfiguration()
                        let factor2: CGFloat
                        switch newDevice.deviceType {
                        case .builtInUltraWideCamera, .builtInTelephotoCamera:
                            factor2 = 1.0
                        default:
                            factor2 = targetZoom
                        }
                        let cappedTarget = min(max(factor2, newDevice.minAvailableVideoZoomFactor),
                                               newDevice.maxAvailableVideoZoomFactor)
                        newDevice.ramp(toVideoZoomFactor: cappedTarget, withRate: 6.0) // velocità più lenta
                        newDevice.unlockForConfiguration()
                    } catch {
                        print("❌ Impossibile rampare sul nuovo device: \(error)")
                    }
                }
            }

            // Dissolvi il blur dopo un delay maggiore
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                self.hideBlurOverlay()
            }
        }

        // --- Aggiorna bottoni e riallinea orizzontalmente ---
        let baseButtonSize: CGFloat = 50
        let selectedButtonSize: CGFloat = 58
        let spacing: CGFloat = 15
        let containerPadding: CGFloat = 10
        let container = zoomContainerView!

        // 1. Pre‑calcola le nuove larghezze
        var buttonWidths: [CGFloat] = []
        for bIndex in 0..<zoomButtons.count {
            buttonWidths.append(bIndex == index ? selectedButtonSize : baseButtonSize)
        }

        // 2. Calcola la larghezza totale
        var totalWidth: CGFloat = 0
        for (bIndex, w) in buttonWidths.enumerated() {
            totalWidth += w
            if bIndex < buttonWidths.count - 1 { totalWidth += spacing }
        }

        // 3. Aggiorna (facoltativamente) la larghezza del contenitore
        let newContainerWidth = totalWidth + containerPadding * 2
        container.frame.size.width = newContainerWidth
        container.frame.origin.x = (view.bounds.width - newContainerWidth) / 2

        // 4. Posiziona i bottoni uno dopo l’altro centrati nel contenitore
        var currentX: CGFloat = containerPadding
        for (bIndex, button) in zoomButtons.enumerated() {
            let newSize = buttonWidths[bIndex]
            let newY = containerPadding + (container.bounds.height - containerPadding * 2 - newSize) / 2

            // Aggiorna frame
            button.frame = CGRect(x: currentX, y: newY, width: newSize, height: newSize)
            button.layer.cornerRadius = newSize / 2

            // Aggiorna stile selezione
            if bIndex == index {
                button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.45)
                button.setTitleColor(UIColor.systemYellow, for: .normal)
                button.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
            } else {
                button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
                button.setTitleColor(.white, for: .normal)
                button.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .semibold)

                // Reset 1× se necessario - solo se non selezionato
                if availableZoomFactors[bIndex] == 1.0 {
                    // Ripristina il testo normale bianco per bottoni non selezionati
                    button.setAttributedTitle(nil, for: .normal)
                    button.setTitle("1×", for: .normal)
                    button.setTitleColor(.white, for: .normal)
                    button.titleLabel?.numberOfLines = 1
                    // Ripristina pallini bianchi
                    updateDotsForMode(button: button, leftDotActive: false, rightDotActive: false)
                }
            }

            currentX += newSize + spacing
        }

        // 5. Aggiorna riferimento al bottone selezionato
        mainZoomButton = zoomButtons[index]
    }

    // Nuovo metodo per creare 3 bottoni zoom separati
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
                availableZooms = [0.5, 1.0, 5.0]
            } else {
                let cameraTypes = availableCameras.map { $0.deviceType }
                if cameraTypes.contains(.builtInUltraWideCamera) { availableZooms.append(0.5) }
                availableZooms.append(1.0)
                if cameraTypes.contains(.builtInTelephotoCamera) { availableZooms.append(5.0) }
            }
        } else {
            availableZooms = [1.0]
        }

        // Se non ci sono almeno due livelli di zoom, non creare l'interfaccia
        if availableZooms.count <= 1 {
            return
        }
        // Assicura che currentZoomIndex sia valido
        if currentZoomIndex >= availableZoomFactors.count {
            currentZoomIndex = 0
        }

        // Aggiorna l'array delle zoom disponibili
        availableZoomFactors = availableZooms

        // All'avvio vogliamo che il bottone 1× risulti selezionato
        if let idx1x = availableZoomFactors.firstIndex(of: 1.0) {
            currentZoomIndex = idx1x
        } else {
            currentZoomIndex = 0
        }

        // --- Crea il contenitore pill ---
        let containerPadding: CGFloat = 10
        let baseButtonSize: CGFloat = height
        let selectedButtonSize: CGFloat = height + 8 // Bottone selezionato più grande
        let spacing: CGFloat = 15
        let containerHeight = selectedButtonSize + containerPadding * 2
        
        // Calcola larghezza considerando il bottone selezionato più grande
        var totalWidth: CGFloat = 0
        for (index, _) in availableZooms.enumerated() {
            totalWidth += index == currentZoomIndex ? selectedButtonSize : baseButtonSize
            if index < availableZooms.count - 1 {
                totalWidth += spacing
            }
        }
        let containerWidth = totalWidth + containerPadding * 2
        
        let containerFrame = CGRect(
            x: (view.bounds.width - containerWidth) / 2,
            y: y - containerPadding,
            width: containerWidth,
            height: containerHeight
        )
        
        let container = UIView(frame: containerFrame)
        container.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.3)
        container.layer.cornerRadius = containerHeight / 2
        container.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        container.layer.borderWidth = 1
        view.addSubview(container)
        zoomContainerView = container
        
        // Crea i bottoni per ogni zoom disponibile
        var currentX: CGFloat = containerPadding
        for (index, zoom) in availableZooms.enumerated() {
            let isSelected = index == currentZoomIndex
            let buttonSize = isSelected ? selectedButtonSize : baseButtonSize
            let buttonY = containerPadding + (containerHeight - containerPadding * 2 - buttonSize) / 2
            
            let button = UIButton(type: .system)
            button.frame = CGRect(x: currentX, y: buttonY, width: buttonSize, height: buttonSize)
            
            // Stile circolare
            button.backgroundColor = isSelected ? MOYAColors.uiElements.withAlphaComponent(0.45) : MOYAColors.uiElements.withAlphaComponent(0.25)
            button.layer.cornerRadius = buttonSize / 2
            button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
            button.layer.borderWidth = 1
            
            let title = "\(zoom.clean)×"
            button.setTitle(title, for: .normal)
            button.setTitleColor(isSelected ? UIColor.systemYellow : .white, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: isSelected ? 16 : 15, weight: .semibold)
            button.titleLabel?.textAlignment = .center
            
            // Aggiungi ombra per migliorare la visibilità
            button.layer.shadowColor = UIColor.black.cgColor
            button.layer.shadowOffset = CGSize(width: 0, height: 2)
            button.layer.shadowRadius = 4
            button.layer.shadowOpacity = 0.25
            
            // Aggiungi l'azione per il cambio telecamera
            button.tag = index
            button.addTarget(self, action: #selector(zoomButtonTapped(_:)), for: .touchUpInside)
            
            container.addSubview(button)
            zoomButtons.append(button)
            
            // Aggiungi i due puntini **dentro** il bottone 1×
            if zoom == 1.0 {
                let dot1 = UIView()
                let dot2 = UIView()
                [dot1, dot2].forEach {
                    $0.translatesAutoresizingMaskIntoConstraints = false
                    // Inizialmente bianchi, verranno aggiornati dalla logica di selezione
                    $0.backgroundColor = isSelected ?
                        (index == 0 ? UIColor.systemYellow : UIColor.white.withAlphaComponent(0.75)) :
                        UIColor.white.withAlphaComponent(0.75)
                    $0.layer.cornerRadius = 2
                    $0.widthAnchor.constraint(equalToConstant: 4).isActive = true
                    $0.heightAnchor.constraint(equalToConstant: 4).isActive = true
                }

                let dotsStack = UIStackView(arrangedSubviews: [dot1, dot2])
                dotsStack.axis = .horizontal
                dotsStack.alignment = .center
                dotsStack.spacing = 4
                dotsStack.translatesAutoresizingMaskIntoConstraints = false
                button.addSubview(dotsStack)

                // Centra orizzontalmente e posiziona 6 pt sopra il bordo inferiore del bottone
                NSLayoutConstraint.activate([
                    dotsStack.centerXAnchor.constraint(equalTo: button.centerXAnchor),
                    dotsStack.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -6)
                ])
                
                // Se questo è il bottone selezionato, applica lo stato corretto
                if isSelected {
                    updateZoomButtonForMode1x(button)
                }
            }
            
            currentX += buttonSize + spacing
        }
        
        // Mantieni il riferimento al bottone principale per compatibilità
        if !zoomButtons.isEmpty {
            mainZoomButton = zoomButtons[currentZoomIndex]
        }
        
        print("📸 DEBUG: Creati \(zoomButtons.count) bottoni zoom per: \(availableZooms)")
    }

    // Nuovo variabile per tracciare se siamo in modalità 35mm (1.5x)
    private var isIn35mmMode = false
    
    // Nuovo metodo per gestire il tap sui bottoni zoom
    @objc func zoomButtonTapped(_ sender: UIButton) {
        let tappedIndex = sender.tag
        let targetZoom = availableZoomFactors[tappedIndex]
        
        print("📸 DEBUG: Bottone tappato - indice: \(tappedIndex), zoom: \(targetZoom)x")
        
        // Feedback haptico per cambio zoom - stile diverso in base al tipo di cambio
        if targetZoom == 1.0 && tappedIndex == currentZoomIndex {
            // Feedback più delicato per toggle 1x/35mm
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
        } else {
            // Feedback più intenso per cambio telecamera
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
        }
        
        // Comportamento speciale per 1x: alterna tra 1x e 1.5x (35mm)
        if targetZoom == 1.0 && tappedIndex == currentZoomIndex {
            if !isIn35mmMode {
                // Passa a modalità 35mm (1.5x)
                isIn35mmMode = true
                updateZoomButtonForMode35mm(sender)
                
                // Assicurati che siamo sulla wide camera e applica zoom 1.5x
                if let currentDevice = backCamera, currentDevice.deviceType != .builtInWideAngleCamera {
                    // Cambia alla wide camera prima
                    switchToWideCamera {
                        self.setZoomFactor(1.5)
                    }
                } else {
                    setZoomFactor(1.5)
                }
            } else {
                // Torna a 1x normale
                isIn35mmMode = false
                updateZoomButtonForMode1x(sender)
                setZoomFactor(1.0)
            }
        } else {
            // Cambio di telecamera/zoom
            isIn35mmMode = false
            switchToZoom(at: tappedIndex)
        }
        
        // Animazione di feedback visivo
        UIView.animate(withDuration: 0.1, animations: {
            sender.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                sender.transform = .identity
            }
        }
    }

    // Metodo per aggiornare il bottone 1x in modalità 35mm
    private func updateZoomButtonForMode35mm(_ button: UIButton) {
        let attributedText = NSMutableAttributedString()
        
        // "35" più grande in giallo
        let largeText = NSAttributedString(string: "35\n", attributes: [
            .font: UIFont.systemFont(ofSize: 16, weight: .bold),
            .foregroundColor: UIColor.systemYellow
        ])
        attributedText.append(largeText)
        
        // "mm" più piccolo in giallo
        let smallText = NSAttributedString(string: "mm", attributes: [
            .font: UIFont.systemFont(ofSize: 10, weight: .medium),
            .foregroundColor: UIColor.systemYellow
        ])
        attributedText.append(smallText)
        
        button.setAttributedTitle(attributedText, for: .normal)
        button.titleLabel?.numberOfLines = 2
        button.titleLabel?.textAlignment = .center
        button.titleLabel?.lineBreakMode = .byWordWrapping
        
        // Aggiorna i pallini: destra giallo, sinistra bianco
        updateDotsForMode(button: button, leftDotActive: false, rightDotActive: true)
    }
    
    // Metodo per aggiornare il bottone 1x in modalità normale
    private func updateZoomButtonForMode1x(_ button: UIButton) {
        // Pulisci qualsiasi titolo attribuito precedente
        button.setAttributedTitle(nil, for: .normal)
        
        // Imposta il titolo standard 1× in giallo se selezionato
        button.setTitle("1×", for: .normal)
        button.setTitleColor(UIColor.systemYellow, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        
        // Assicura il layout su una singola riga
        button.titleLabel?.numberOfLines = 1
        button.titleLabel?.textAlignment = .center
        button.titleLabel?.lineBreakMode = .byClipping
        
        // Aggiorna i pallini: sinistra giallo, destra bianco
        updateDotsForMode(button: button, leftDotActive: true, rightDotActive: false)
    }

    // Nuovo metodo per aggiornare i colori dei pallini
    private func updateDotsForMode(button: UIButton, leftDotActive: Bool, rightDotActive: Bool) {
        // Trova lo stack dei pallini nel bottone
        for subview in button.subviews {
            if let stackView = subview as? UIStackView {
                if stackView.arrangedSubviews.count >= 2 {
                    let leftDot = stackView.arrangedSubviews[0]
                    let rightDot = stackView.arrangedSubviews[1]
                    
                    // Aggiorna colori
                    leftDot.backgroundColor = leftDotActive ? UIColor.systemYellow : UIColor.white.withAlphaComponent(0.75)
                    rightDot.backgroundColor = rightDotActive ? UIColor.systemYellow : UIColor.white.withAlphaComponent(0.75)
                }
                break
            }
        }
    }

    // MARK: - FiltersBarManager integration
    // Nuovo metodo per configurare la barra dei filtri SwiftUI
    private func setupFiltersBarWithManager() {
        // Rimuovi il controller esistente se presente
        if let existingController = filtersBarHostingController {
            existingController.willMove(toParent: nil)
            existingController.view.removeFromSuperview()
            existingController.removeFromParent()
        }
        
        // CORREZIONE: Specifica esplicitamente FiltersBarManager.shared per evitare ambiguità
        filtersBarHostingController = FiltersBarManager.shared.setupFiltersBarHostingController(
            in: self,
            selectedIndex: Binding(
                get: { self.selectedFilterIndex },
                set: { self.selectedFilterIndex = $0 }
            ),
            onFilterSelected: { [weak self] idx in
                print("🎯 Filtro selezionato all'indice: \(idx)")
                self?.applyFilterToCamera(at: idx)
            }
        )
        
        // Posiziona la barra dei filtri per CameraViewController
        if let hostingController = filtersBarHostingController {
            // Rimuovi i constraints di default di FiltersBarManager
            hostingController.view.removeFromSuperview()
            view.addSubview(hostingController.view)
            
            // Applica constraints specifici per CameraViewController
            NSLayoutConstraint.activate([
                hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 5),
                hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -5),
                hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -160),
                hostingController.view.heightAnchor.constraint(equalToConstant: 100)
            ])
            
            // Nascondi inizialmente
            hostingController.view.isHidden = true
            
            print("✅ Barra filtri configurata con FiltersBarManager per CameraViewController")
        }
    }

    // AGGIORNO: Metodo per aggiornare l'anteprima del bottone filtri
    private func updateFilterButtonPreview() {
        guard let button = showFiltersButton else { return }
        
        // Determina quale filtro è attualmente applicato
        let currentFilterName = isApplyingLUT ? currentXMP : "Normale"
        
        // Mappa i nomi dei filtri agli asset delle anteprime
        let filterAssetMap: [String: String] = [
            "Normale": "nessun",
            "KodakPortra400": "kodakportra400",
            "KodakPortra800": "kodakportra800", 
            "KodakGold200": "kodakgold200",
            "Kodak Ektar": "kodakektar",
            "CineStill800T": "cinestill800t",
            "Ilford HP5": "ilfordhp5",
            "LomoChrome 92": "lomochrome92",
            "Fuji Velvia": "fujivelvia"
        ]
        
        let assetName = filterAssetMap[currentFilterName] ?? "nessun"
        
        if let filterPreview = UIImage(named: assetName) {
            // Ridimensiona l'anteprima per adattarla al bottone circolare
            let targetSize = CGSize(width: 40, height: 40)
            UIGraphicsBeginImageContextWithOptions(targetSize, false, 0.0)
            
            // Disegna l'immagine in un cerchio
            let rect = CGRect(origin: .zero, size: targetSize)
            UIBezierPath(ovalIn: rect).addClip()
            filterPreview.draw(in: rect)
            
            let circularPreview = UIGraphicsGetImageFromCurrentImageContext()
            UIGraphicsEndImageContext()
            
            button.setImage(circularPreview, for: .normal)
            button.imageView?.contentMode = .scaleAspectFill
            button.imageView?.layer.cornerRadius = 20
            button.imageView?.layer.masksToBounds = true
            button.tintColor = nil // Rimuovi tint per mostrare l'immagine colorata
            
            print("✅ Aggiornata anteprima bottone filtri con: \(assetName)")
        } else {
            // Fallback all'icona di sistema se l'asset non è trovato
            let filtersIcon = UIImage(systemName: "slider.horizontal.3")
            button.setImage(filtersIcon, for: .normal)
            button.tintColor = .white
            print("⚠️ Asset '\(assetName)' non trovato, usando icona di sistema")
        }
    }

    // AGGIUNGO: Metodo per applicare filtri alla camera (aggiornato)
    private func applyFilterToCamera(at index: Int) {
        selectedFilterIndex = index
        
        let filters = FiltersBarManager.shared.cubeFilters
        
        guard index < filters.count else {
            print("❌ Indice filtro non valido: \(index)")
            return
        }
        
        let filterName = filters[index]
        print("🔍 Applicazione filtro alla camera: '\(filterName)' (indice \(index))")
        
        if filterName == "Normale" {
            print("🔄 Disattivazione filtro camera")
            isApplyingLUT = false
            currentXMP = ""
            isProcessingFrame = false

            // Ri‑mostra la previewLayer in tempo reale
            self.previewLayer.isHidden = false

            // Forza aggiornamento immediato per rimuovere filtro dalla preview
            DispatchQueue.main.async {
                self.cameraView?.image = nil
                print("✅ Filtro rimosso dalla preview")
            }
        } else {
            print("🔄 Attivazione filtro camera: '\(filterName)'")
            // Nascondi la preview non filtrata
            self.previewLayer.isHidden = true
            isApplyingLUT = true
            currentXMP = filterName
            isProcessingFrame = false

            // CORREZIONE: Forza immediatamente l'applicazione del filtro
            DispatchQueue.main.async {
                print("🎯 Forzando applicazione immediata filtro: \(filterName)")
                // Il filtro verrà applicato nel prossimo frame di captureOutput
            }

            // Verifica che il filtro sia disponibile
            let filterExists = isFilterAvailable(filterName: filterName)
            print("🔍 Filtro '\(filterName)' disponibile: \(filterExists)")
        }
        
        // Aggiorna l'anteprima del bottone filtri
        updateFilterButtonPreview()
        
        // Feedback tattile migliorato - diverso per rimozione e applicazione filtro
        if filterName == "Normale" {
            // Feedback più delicato per rimozione filtro
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
        } else {
            // Feedback più intenso per applicazione filtro
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
        }
    }

    // Helper method to check if a filter is available
    private func isFilterAvailable(filterName: String) -> Bool {
        switch filterName {
        case "Kodak Ektar", "KodakGold200", "KodakPortra400", "KodakPortra800", 
             "CineStill800T", "Ilford HP5", "LomoChrome 92", "Fuji Velvia":
            return true
        default:
            return false
        }
    }

    // MARK: - UIImagePickerControllerDelegate
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
        picker.dismiss(animated: true, completion: nil)
        
        guard let selectedImage = info[.originalImage] as? UIImage else {
            print("❌ Impossibile caricare l'immagine selezionata.")
            return
        }
        
        var img = selectedImage
        if isApplyingLUT {
            // CORRETTO: Usa i filtri CUBE invece degli XMP
            switch currentXMP {
            case "Kodak Ektar": 
                img = KodakEktarFilter.shared.applyKodakEktar(to: img) ?? img
            case "KodakGold200": 
                img = KodakGoldFilter.shared.applyKodakGold(to: img) ?? img
            case "KodakPortra400": 
                img = KodakPortra400Filter.shared.applyKodakPortra400(to: img) ?? img
            case "KodakPortra800": 
                img = KodakPortra800Filter.shared.applyKodakPortra800(to: img) ?? img
            case "CineStill800T": 
                img = CineStill800TFilter.shared.applyCineStill800T(to: img) ?? img
            case "Ilford HP5": 
                img = IlfordHP5Filter.shared.applyIlfordHP5(to: img) ?? img
            case "LomoChrome 92": 
                img = LomoChrome92Filter.shared.applyLomoChrome92(to: img) ?? img
            case "Fuji Velvia": 
                img = FujiVelviaFilter.shared.applyFujiVelvia(to: img) ?? img
            default:
                print("⚠️ Filtro non riconosciuto: \(currentXMP)")
            }
        }
        
        cameraView.image = img
        processedImage = img
        savePhotoButton?.isHidden = false
    }

    // MARK: - Blur helpers
    private func showBlurOverlay(duration: TimeInterval = 0.3) {
        blurOverlayView.alpha = 1.0
        let animator = UIViewPropertyAnimator(duration: duration, curve: .easeInOut) {
            self.blurOverlayView.effect = UIBlurEffect(style: .systemThickMaterial)
        }
        animator.startAnimation()
    }

    private func hideBlurOverlay(duration: TimeInterval = 0.4) {
        let animator = UIViewPropertyAnimator(duration: duration, curve: .easeOut) {
            self.blurOverlayView.effect = nil
        }
        animator.addCompletion { _ in
            self.blurOverlayView.alpha = 0.0
        }
        animator.startAnimation()
    }
}
