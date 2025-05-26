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

class CameraViewController: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate {
    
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
    var zoomButtons: [UIButton] = [] // Array di bottoni zoom (0.5x, 1x, 2x, 5x)
    var zoomSwitchButton: UIButton? // Questo verrà rimosso, mantenuto per compatibilità
    var mainZoomButton: UIButton? // Nuovo bottone principale per il cambio telecamere

    var isFrontCamera = false // Flag per tenere traccia della fotocamera attuale

    // Proprietà per decidere se avviare direttamente con i filtri film
    var startWithFilmFilter = false
    
    // Aggiungi un bottone per tornare alla home
    var backButton: UIButton?

    // Nuova proprietà per il FiltersBarView SwiftUI hosting controller
    private var filtersBarHostingController: UIHostingController<AnyView>?
    
    // Nuova proprietà per tenere traccia dell'indice del filtro selezionato
    private var selectedFilterIndex = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        
        // Cambiamo lo sfondo per utilizzare il colore MOYA
        view.backgroundColor = MOYAColors.background
        setupCamera()
        
        // --- AGGIUNGI: Bottone per tornare alla home con stile MOYA ---
        let backButton = UIButton(type: .system)
        backButton.frame = CGRect(x: 20, y: 44, width: 44, height: 44)
        backButton.backgroundColor = MOYAColors.uiElements
        backButton.layer.cornerRadius = 22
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

        // --- AGGIUNGI: Toggle per mostrare/nascondere la barra filtri con stile MOYA ---
        let showFiltersButton = UIButton(type: .system)
        showFiltersButton.frame = CGRect(x: view.bounds.width - 70, y: view.bounds.height - 100, width: 50, height: 50)
        showFiltersButton.backgroundColor = MOYAColors.uiElements
        let filtersIcon = UIImage(systemName: "slider.horizontal.3")
        showFiltersButton.setImage(filtersIcon, for: .normal)
        showFiltersButton.tintColor = .white
        showFiltersButton.layer.cornerRadius = 25 // Rendiamolo circolare
        showFiltersButton.addTarget(self, action: #selector(toggleFilterBar), for: .touchUpInside)
        // Aggiungi ombra per migliorare la visibilità
        showFiltersButton.layer.shadowColor = UIColor.black.cgColor
        showFiltersButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        showFiltersButton.layer.shadowRadius = 4
        showFiltersButton.layer.shadowOpacity = 0.25
        view.addSubview(showFiltersButton)
        self.showFiltersButton = showFiltersButton

        // Bottone per scattare foto: tutto bianco, stile MOYA ma mantenendo il design circolare
        let buttonDiameter: CGFloat = 80
        let buttonY = view.bounds.height - buttonDiameter - 40
        let buttonX = (view.bounds.width - buttonDiameter) / 2
        let captureButton = UIButton(type: .custom)
        captureButton.frame = CGRect(x: buttonX, y: buttonY, width: buttonDiameter, height: buttonDiameter)
        captureButton.backgroundColor = .white
        captureButton.layer.cornerRadius = buttonDiameter / 2
        captureButton.layer.borderColor = MOYAColors.texture.cgColor
        captureButton.layer.borderWidth = 6
        captureButton.layer.masksToBounds = true
        // Aggiungi ombra per effetto in rilievo
        captureButton.layer.shadowColor = UIColor.black.cgColor
        captureButton.layer.shadowOffset = CGSize(width: 0, height: 3)
        captureButton.layer.shadowRadius = 5
        captureButton.layer.shadowOpacity = 0.3
        
        captureButton.addTarget(self, action: #selector(capturePhoto), for: .touchUpInside)
        view.addSubview(captureButton)
        
        // Gesture per tap-to-focus/exposure sulla preview
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTapToFocus(_:)))
        cameraView.isUserInteractionEnabled = true
        cameraView.addGestureRecognizer(tapGesture)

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

        // --- SPOSTA LA PREVIEW PIU' IN ALTO PER LASCIARE SPAZIO ALLA BARRA FILTRI ---
        let screenWidth = view.bounds.width
        let previewWidth = screenWidth
        let previewHeight = screenWidth * 2 / 3
        let filterBarHeight: CGFloat = 120 // Aumentiamo leggermente
        // Sposta la preview più in alto per lasciare spazio alla barra filtri sotto
        let previewY = max(0, (view.bounds.height - previewHeight - filterBarHeight) / 2 + 20)
        let previewFrame = CGRect(x: 0, y: previewY, width: previewWidth, height: previewHeight)
        cameraView = UIImageView(frame: previewFrame)
        cameraView.contentMode = .scaleAspectFill
        cameraView.transform = .identity
        view.addSubview(cameraView)
        view.sendSubviewToBack(cameraView)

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
        switchButton.frame = CGRect(x: view.bounds.width - 64, y: 44, width: 44, height: 44)
        switchButton.backgroundColor = MOYAColors.uiElements
        switchButton.layer.cornerRadius = 22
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
        
        // --- CREA: Container per i bottoni di zoom con stile MOYA ---
        let zoomButtonsHeight: CGFloat = 50 // Aumentato per il bottone singolo
        let zoomButtonsSpacing: CGFloat = 20
        let zoomButtonsY = view.bounds.height - buttonDiameter - 40 - zoomButtonsHeight - 30
        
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
        // Ferma la sessione della fotocamera prima di uscire
        captureSession?.stopRunning()
        dismiss(animated: true)
    }

    func setupCamera() {
        captureSession = AVCaptureSession()
        captureSession.sessionPreset = .photo

        // Determina la posizione desiderata della fotocamera (frontale o posteriore)
        let position: AVCaptureDevice.Position = isFrontCamera ? .front : .back
        
        // Trova tutte le fotocamere della posizione specificata
        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera],
            mediaType: .video,
            position: position
        )
        
        // Ottieni le fotocamere disponibili
        availableCameras = discoverySession.devices
        
        guard !availableCameras.isEmpty else {
            print("⚠️ No camera available at position: \(position)")
            return
        }
        
        // Usa la camera corrente (default: prima disponibile)
        currentCameraIndex = min(currentCameraIndex, availableCameras.count - 1) // Assicura che l'indice sia valido
        let backCamera = availableCameras[currentCameraIndex]
        self.backCamera = backCamera

        // --- Determina i fattori di zoom disponibili basati sulle lenti fisiche ---
        availableZoomFactors = []
        
        if isFrontCamera {
            // La fotocamera frontale ha generalmente solo 1x
            availableZoomFactors = [1.0]
            currentZoomIndex = 0
        } else {
            // Per la fotocamera posteriore, organizza le fotocamere per zoom logico
            // Categorizza le fotocamere disponibili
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
            
            // Costruisci l'array di zoom in ordine crescente
            availableZoomFactors = []
            
            if hasUltraWide {
                availableZoomFactors.append(0.5)
            }
            
            if hasWide {
                availableZoomFactors.append(1.0)
            }
            
            // Aggiungiamo sempre l'opzione 5x se c'è una telephoto, 
            // indipendentemente dal modello di iPhone
            if hasTelephoto {
                availableZoomFactors.append(5.0)
            }
            
            // Debug info
            print("📱 Fotocamere disponibili: UltraWide: \(hasUltraWide), Wide: \(hasWide), Telephoto: \(hasTelephoto)")
            print("📱 Fattori zoom disponibili: \(availableZoomFactors)")
            
            // Assicurati che ci sia almeno un valore
            if availableZoomFactors.isEmpty {
                availableZoomFactors = [1.0]
            }
            
            // Mantieni l'indice di zoom corrente se possibile
            currentZoomIndex = min(currentZoomIndex, availableZoomFactors.count - 1)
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
            
            // Calcola frame 3:2 centrato verticalmente
            let screenWidth = view.bounds.width
            let previewWidth = screenWidth
            let previewHeight = screenWidth * 2 / 3
            let previewY = max(0, (view.bounds.height - previewHeight) / 2 + 20)
            let previewFrame = CGRect(x: 0, y: previewY, width: previewWidth, height: previewHeight)
            
            cameraView = UIImageView(frame: previewFrame)
            cameraView.contentMode = .scaleAspectFill
            cameraView.transform = .identity // Nessuna rotazione
            view.addSubview(cameraView)
            view.sendSubviewToBack(cameraView)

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
            let captureButtonHeight: CGFloat = 80 // La dimensione del bottone scatta
            let zoomButtonsY = self.view.bounds.height - captureButtonHeight - 40 - zoomButtonsHeight - 30
            self.createMainZoomButton(y: zoomButtonsY, height: zoomButtonsHeight)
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
        
        let finalCIImage: CIImage
        if isApplyingLUT {
            // Log debug per filtro applicato
            if !isProcessingFrame {
                isProcessingFrame = true
                print("🎞️ Applicazione filtro dal vivo: \(currentXMP)")
            }
            
            var filteredCI = processedImage
            if let cg = ciContext.createCGImage(processedImage, from: processedImage.extent) {
                let ui = UIImage(cgImage: cg)
                
                // AGGIORNO: Usa lo stesso mapping di PhotoEditViewController
                switch currentXMP {
                case "Kodak Ektar" where KodakEktarFilter.shared.isCUBEFileAvailable:
                    if let filtered = KodakEktarFilter.shared.applyKodakEktar(to: ui),
                       let newCI = CIImage(image: filtered) {
                        filteredCI = newCI
                    }
                case "KodakGold200" where KodakGoldFilter.shared.isCUBEFileAvailable:
                    if let filtered = KodakGoldFilter.shared.applyKodakGold(to: ui),
                       let newCI = CIImage(image: filtered) {
                        filteredCI = newCI
                    }
                case "KodakPortra400" where KodakPortra400Filter.shared.isCUBEFileAvailable:
                    if let filtered = KodakPortra400Filter.shared.applyKodakPortra400(to: ui),
                       let newCI = CIImage(image: filtered) {
                        filteredCI = newCI
                    }
                case "KodakPortra800" where KodakPortra800Filter.shared.isCUBEFileAvailable:
                    if let filtered = KodakPortra800Filter.shared.applyKodakPortra800(to: ui),
                       let newCI = CIImage(image: filtered) {
                        filteredCI = newCI
                    }
                case "CineStill800T" where CineStill800TFilter.shared.isCUBEFileAvailable:
                    if let filtered = CineStill800TFilter.shared.applyCineStill800T(to: ui),
                       let newCI = CIImage(image: filtered) {
                        filteredCI = newCI
                    }
                case "Ilford HP5" where IlfordHP5Filter.shared.isCUBEFileAvailable:
                    if let filtered = IlfordHP5Filter.shared.applyIlfordHP5(to: ui),
                       let newCI = CIImage(image: filtered) {
                        filteredCI = newCI
                    }
                case "LomoChrome 92":
                    if let filtered = LomoChrome92Filter.shared.applyLomoChrome92(to: ui),
                       let newCI = CIImage(image: filtered) {
                        filteredCI = newCI
                    }
                case "Fuji Velvia" where FujiVelviaFilter.shared.isCUBEFileAvailable:
                    if let filtered = FujiVelviaFilter.shared.applyFujiVelvia(to: ui),
                       let newCI = CIImage(image: filtered) {
                        filteredCI = newCI
                    }
                default:
                    break
                }
            }
            finalCIImage = filteredCI
        } else {
            finalCIImage = processedImage
        }
        
        if let cgImage = ciContext.createCGImage(finalCIImage, from: finalCIImage.extent) {
            DispatchQueue.main.async {
                self.cameraView?.image = UIImage(cgImage: cgImage)
            }
        }
    }
    
    // Flag per evitare troppi log durante il processing del frame
    private var isProcessingFrame = false

    // Rimuovi la funzione toggleFilter (non serve più)
    // @objc func toggleFilter(_ sender: UIButton) { ... }

    // MARK: - Flash animation
    func showFlashAnimation() {
        let flashView = UIView(frame: view.bounds)
        flashView.backgroundColor = UIColor.white
        flashView.alpha = 0
        flashView.isUserInteractionEnabled = false
        view.addSubview(flashView)
        view.bringSubviewToFront(flashView)
        UIView.animate(withDuration: 0.08, animations: {
            flashView.alpha = 1
        }) { _ in
            UIView.animate(withDuration: 0.25, animations: {
                flashView.alpha = 0
            }, completion: { _ in
                flashView.removeFromSuperview()
            })
        }
    }
    
    @objc func capturePhoto() {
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
            
            // AGGIORNO: Usa lo stesso mapping di PhotoEditViewController
            switch currentXMP {
            case "Kodak Ektar" where KodakEktarFilter.shared.isCUBEFileAvailable:
                finalImage = KodakEktarFilter.shared.applyKodakEktar(to: uiImage) ?? uiImage
            case "KodakGold200" where KodakGoldFilter.shared.isCUBEFileAvailable:
                finalImage = KodakGoldFilter.shared.applyKodakGold(to: uiImage) ?? uiImage
            case "KodakPortra400" where KodakPortra400Filter.shared.isCUBEFileAvailable:
                finalImage = KodakPortra400Filter.shared.applyKodakPortra400(to: uiImage) ?? uiImage
            case "KodakPortra800" where KodakPortra800Filter.shared.isCUBEFileAvailable:
                finalImage = KodakPortra800Filter.shared.applyKodakPortra800(to: uiImage) ?? uiImage
            case "CineStill800T" where CineStill800TFilter.shared.isCUBEFileAvailable:
                finalImage = CineStill800TFilter.shared.applyCineStill800T(to: uiImage) ?? uiImage
            case "Ilford HP5" where IlfordHP5Filter.shared.isCUBEFileAvailable:
                finalImage = IlfordHP5Filter.shared.applyIlfordHP5(to: uiImage) ?? uiImage
            case "LomoChrome 92":
                finalImage = LomoChrome92Filter.shared.applyLomoChrome92(to: uiImage) ?? uiImage
            case "Fuji Velvia" where FujiVelviaFilter.shared.isCUBEFileAvailable:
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
        filtersBarHostingController?.view.isHidden = false
        view.bringSubviewToFront(filtersBarHostingController!.view)
        
        // Nascondi il bottone zoom quando la barra filtri è visibile
        mainZoomButton?.isHidden = true
    }

    @objc func hideFilterBar() {
        filtersBarHostingController?.view.isHidden = true
        
        // Mostra di nuovo il bottone zoom quando la barra filtri è nascosta
        if !isFrontCamera || availableZoomFactors.count > 1 {
            mainZoomButton?.isHidden = false
        }
    }

    @objc func toggleFilterBar() {
        guard let hostingController = filtersBarHostingController else { return }
        
        UIView.animate(withDuration: 0.3, animations: {
            hostingController.view.isHidden.toggle()
        })
    }

    @objc func switchCamera() {
        // Semplicemente alterna tra fotocamera frontale e posteriore
        isFrontCamera.toggle()
        
        // Applica effetto blur durante il cambio di fotocamera
        applyBlurTransition {
            self.captureSession.stopRunning()
            self.setupCamera()
            
            // Aggiorna i bottoni di zoom
            let zoomButtonsHeight: CGFloat = 50
            let captureButtonHeight: CGFloat = 80
            let zoomButtonsY = self.view.bounds.height - captureButtonHeight - 40 - zoomButtonsHeight - 30
            self.createMainZoomButton(y: zoomButtonsY, height: zoomButtonsHeight)
        }
    }

    func setZoomFactor(_ zoom: CGFloat) {
        guard let device = backCamera else { return }
        do {
            try device.lockForConfiguration()
            
            // Per zoom ultra-wide (0.5x) su una fotocamera che non lo supporta nativamente,
            // settiamo lo zoom minimo possibile
            if zoom < 1.0 && device.minAvailableVideoZoomFactor >= 1.0 {
                device.videoZoomFactor = device.minAvailableVideoZoomFactor
            }
            // Per 5x sulla telephoto
            else if zoom == 5.0 && device.deviceType == .builtInTelephotoCamera {
                // Se siamo su una telephoto 5x nativa, usiamo 1.0x (che darà 5x ottico)
                device.videoZoomFactor = 1.0
            }
            // Per altri zoom, applichiamo il fattore di zoom digitale
            else {
                // Assicurati che lo zoom richiesto sia entro i limiti
                let validZoom = min(max(zoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
                device.videoZoomFactor = validZoom
            }
            
            device.unlockForConfiguration()
        } catch {
            print("❌ Impossibile applicare zoom: \(error)")
        }
    }

    // Nuovo metodo per creare un singolo bottone zoom circolare
    private func createMainZoomButton(y: CGFloat, height: CGFloat) {
        // Rimuovi eventuali bottoni esistenti
        for button in zoomButtons {
            button.removeFromSuperview()
        }
        zoomButtons.removeAll()
        
        // Rimuovi il bottone principale esistente se presente
        mainZoomButton?.removeFromSuperview()
        
        // Zoom supportati - iniziamo sempre con 1x come prima opzione
        var availableZooms: [CGFloat] = []
        if !isFrontCamera {
            let cameraTypes = availableCameras.map { $0.deviceType }
            
            // Ordine: 1x (wide) sempre per primo
            availableZooms.append(1.0)
            
            if cameraTypes.contains(.builtInUltraWideCamera) {
                availableZooms.append(0.5)    // ultra-wide
            }
            
            // 1.5× per simulare 35 mm se supportato
            if let device = backCamera, device.activeFormat.videoMaxZoomFactor >= 1.5 {
                availableZooms.append(1.5)
            }
            
            if cameraTypes.contains(.builtInTelephotoCamera) {
                availableZooms.append(5.0)    // telephoto
            }
        } else {
            availableZooms = [1.0] // Solo 1x per camera frontale
        }
        
        // Aggiorna l'array delle zoom disponibili
        availableZoomFactors = availableZooms
        
        // Assicurati che currentZoomIndex sia valido e inizi da 0 (1x)
        if currentZoomIndex >= availableZoomFactors.count {
            currentZoomIndex = 0
        }
        
        // Crea il bottone principale centrato
        let buttonSize: CGFloat = height
        let button = UIButton(type: .system)
        let x = (view.bounds.width - buttonSize) / 2
        button.frame = CGRect(x: x, y: y, width: buttonSize, height: buttonSize)
        
        // Stile del bottone MOYA - circolare
        button.backgroundColor = MOYAColors.uiElements
        button.layer.cornerRadius = buttonSize / 2
        
        // Configurazione del testo basato sul zoom corrente
        let currentZoom = availableZoomFactors[currentZoomIndex]
        if currentZoom == 1.5 {
            // Testo formattato per 35mm: "35" grande sopra e "mm" piccolo sotto
            let attributedText = NSMutableAttributedString()
            
            // "35" più grande
            let largeText = NSAttributedString(string: "35\n", attributes: [
                .font: UIFont.systemFont(ofSize: 20, weight: .bold),
                .foregroundColor: UIColor.white
            ])
            attributedText.append(largeText)
            
            // "mm" più piccolo
            let smallText = NSAttributedString(string: "mm", attributes: [
                .font: UIFont.systemFont(ofSize: 12, weight: .medium),
                .foregroundColor: UIColor.white
            ])
            attributedText.append(smallText)
            
            button.setAttributedTitle(attributedText, for: .normal)
            button.titleLabel?.numberOfLines = 2
            button.titleLabel?.textAlignment = .center
            button.titleLabel?.lineBreakMode = .byWordWrapping
        } else {
            // Testo normale per altri zoom
            let title = "\(currentZoom.clean)×"
            button.setTitle(title, for: .normal)
            button.setTitleColor(.white, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .bold)
            button.titleLabel?.numberOfLines = 1
            button.titleLabel?.textAlignment = .center
        }
        
        // Aggiungi ombra per migliorare la visibilità
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.layer.shadowRadius = 4
        button.layer.shadowOpacity = 0.25
        
        // Aggiungi l'azione per il cambio telecamera
        button.addTarget(self, action: #selector(mainZoomButtonTapped), for: .touchUpInside)
        
        // Nascondi se siamo in camera frontale e c'è solo 1x
        if isFrontCamera && availableZoomFactors.count <= 1 {
            button.isHidden = true
        }
        
        view.addSubview(button)
        mainZoomButton = button
    }
    
    @objc func mainZoomButtonTapped() {
        // Cicla tra le telecamere disponibili
        let nextIndex = (currentZoomIndex + 1) % availableZoomFactors.count
        
        if nextIndex != currentZoomIndex && nextIndex < availableZoomFactors.count {
            currentZoomIndex = nextIndex
            let targetZoom = availableZoomFactors[nextIndex]
            
            // Aggiorna il titolo del bottone con formattazione appropriata
            if targetZoom == 1.5 {
                // Testo formattato per 35mm: "35" grande sopra e "mm" piccolo sotto
                let attributedText = NSMutableAttributedString()
                
                // "35" più grande
                let largeText = NSAttributedString(string: "35\n", attributes: [
                    .font: UIFont.systemFont(ofSize: 20, weight: .bold),
                    .foregroundColor: UIColor.white
                ])
                attributedText.append(largeText)
                
                // "mm" più piccolo
                let smallText = NSAttributedString(string: "mm", attributes: [
                    .font: UIFont.systemFont(ofSize: 12, weight: .medium),
                    .foregroundColor: UIColor.white
                ])
                attributedText.append(smallText)
                
                mainZoomButton?.setAttributedTitle(attributedText, for: .normal)
                mainZoomButton?.titleLabel?.numberOfLines = 2
                mainZoomButton?.titleLabel?.textAlignment = .center
                mainZoomButton?.titleLabel?.lineBreakMode = .byWordWrapping
            } else {
                // Testo normale per altri zoom
                let title = "\(targetZoom.clean)×"
                mainZoomButton?.setTitle(title, for: .normal)
                mainZoomButton?.setTitleColor(.white, for: .normal)
                mainZoomButton?.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .bold)
                mainZoomButton?.titleLabel?.numberOfLines = 1
                mainZoomButton?.titleLabel?.textAlignment = .center
            }
            
            // Per i dispositivi con più fotocamere fisiche, trova la fotocamera appropriata
            if !isFrontCamera {
                var targetCameraType: AVCaptureDevice.DeviceType?
                
                switch targetZoom {
                case 0.5:
                    targetCameraType = .builtInUltraWideCamera
                case 1.0:
                    targetCameraType = .builtInWideAngleCamera
                case 5.0:
                    targetCameraType = .builtInTelephotoCamera
                default:
                    targetCameraType = .builtInWideAngleCamera
                }
                
                // Trova la fotocamera appropriata
                var bestCameraIndex = -1
                
                // Caso speciale per la 5x - cerchiamo la telephoto più appropriata
                if targetZoom == 5.0 && targetCameraType == .builtInTelephotoCamera {
                    var highestZoomFactor = CGFloat.zero
                    var bestTelephotoCameraIndex = -1
                    
                    // Cerca la telephoto con lo zoom nativo più alto (dovrebbe essere la 5x)
                    for (index, camera) in availableCameras.enumerated() {
                        if camera.deviceType == .builtInTelephotoCamera {
                            // Ottieni i formati della fotocamera per determinarne lo zoom nativo
                            let maxZoomFactor = camera.activeFormat.videoMaxZoomFactor
                            print("📸 Telephoto camera at index \(index): max zoom \(maxZoomFactor)")
                            
                            // La fotocamera 5x avrà probabilmente lo zoom massimo più alto
                            if maxZoomFactor > highestZoomFactor {
                                highestZoomFactor = maxZoomFactor
                                bestTelephotoCameraIndex = index
                            }
                        }
                    }
                    
                    if bestTelephotoCameraIndex >= 0 {
                        bestCameraIndex = bestTelephotoCameraIndex
                        print("📸 Selected telephoto camera at index \(bestCameraIndex) with max zoom factor \(highestZoomFactor)")
                    }
                } else {
                    // Per le altre fotocamere (wide, ultra-wide)
                    for (index, camera) in availableCameras.enumerated() {
                        if camera.deviceType == targetCameraType {
                            bestCameraIndex = index
                            break
                        }
                    }
                }
                
                // Debug log per verificare la selezione della fotocamera
                print("Zoom target: \(targetZoom)x, Camera selezionata: \(bestCameraIndex)")
                
                // Se abbiamo trovato una fotocamera appropriata
                if bestCameraIndex >= 0 && bestCameraIndex != currentCameraIndex {
                    currentCameraIndex = bestCameraIndex
                    
                    // Aggiungi effetto blur durante la transizione tra fotocamere
                    applyBlurTransition {
                        self.captureSession.stopRunning()
                        self.setupCamera()
                    }
                    return
                }
            }
            
            // Se non abbiamo cambiato fotocamera, applica zoom digitale
            setZoomFactor(targetZoom)
        }
    }

    // Aggiungi una funzione per applicare l'effetto blur durante le transizioni
    private func applyBlurTransition(completion: @escaping () -> Void) {
        // crea blur nella stessa area di cameraView con coordinate nella superview
        let blurView = UIVisualEffectView(effect: nil)
        // converte i bounds di cameraView in coordinate di self.view
        blurView.frame = view.convert(cameraView.bounds, from: cameraView)
        view.insertSubview(blurView, aboveSubview: cameraView)
        // animazione blur in entrata
        UIView.animate(withDuration: 0.25, animations: {
            blurView.effect = UIBlurEffect(style: .light)
        }) { _ in
            completion()
            // animazione blur in uscita
            UIView.animate(withDuration: 0.25, delay: 0.1, options: [], animations: {
                blurView.effect = nil
            }) { _ in
                blurView.removeFromSuperview()
            }
        }
    }
    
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

    // AGGIUNGO: Metodo per applicare filtri alla camera
    private func applyFilterToCamera(at index: Int) {
        selectedFilterIndex = index
        
        // CORREZIONE: Specifica esplicitamente FiltersManager.shared per evitare ambiguità
        let filters = FiltersBarManager.shared.cubeFilters
        
        guard index < filters.count else {
            print("❌ Indice filtro non valido: \(index)")
            return
        }
        
        let filterName = filters[index]
        print("🔍 Applicazione filtro alla camera: \(filterName) (indice \(index))")
        
        if filterName == "Normale" {
            print("🔄 Disattivazione filtro camera")
            isApplyingLUT = false
            currentXMP = "KodakPortra800" // Default
        } else {
            print("🔄 Attivazione filtro camera: \(filterName)")
            isApplyingLUT = true
            currentXMP = filterName
        }
        
        // Feedback tattile
        let generator = UIImpactFeedbackGenerator(style: filterName == "Normale" ? .light : .medium)
        generator.impactOccurred()
    }
}

// MARK: - UIImagePickerControllerDelegate
extension CameraViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
        picker.dismiss(animated: true, completion: nil)
        
        guard let selectedImage = info[.originalImage] as? UIImage else {
            print("❌ Impossibile caricare l'immagine selezionata.")
            return
        }
        
        var img = selectedImage
        if isApplyingLUT {
            switch currentXMP {
            case "Kodak Ektar": img = KodakEktarFilter.shared.applyKodakEktar(to: img) ?? img
            case "KodakGold200": img = KodakGoldFilter.shared.applyKodakGold(to: img) ?? img
            case "KodakPortra400": img = KodakPortra400Filter.shared.applyKodakPortra400(to: img) ?? img
            case "KodakPortra800": img = KodakPortra800Filter.shared.applyKodakPortra800(to: img) ?? img
            case "CineStill800T": img = CineStill800TFilter.shared.applyCineStill800T(to: img) ?? img
            case "Ilford HP5": img = IlfordHP5Filter.shared.applyIlfordHP5(to: img) ?? img
            case "LomoChrome 92": img = LomoChrome92Filter.shared.applyLomoChrome92(to: img) ?? img
            case "Fuji Velvia": img = FujiVelviaFilter.shared.applyFujiVelvia(to: img) ?? img
            default: break
            }
        }
        cameraView.image = img
        processedImage = img
        savePhotoButton?.isHidden = false
    }
}
