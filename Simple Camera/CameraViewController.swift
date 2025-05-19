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

// MARK: - FiltersBarView for CameraViewController - Renamed to avoid conflict
fileprivate struct CameraFiltersBarView: View {
    let filters: [String]
    let abbreviations: [String: String]
    let filterPreviews: [UIImage]
    @Binding var selectedIndex: Int
    let onFilterSelected: (Int) -> Void
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 15) {
                ForEach(0..<filters.count, id: \.self) { index in
                    CameraFilterItemView(
                        name: abbreviations[filters[index]] ?? filters[index],
                        preview: filterPreviews[index],
                        isSelected: selectedIndex == index
                    )
                    .onTapGesture {
                        selectedIndex = index
                        onFilterSelected(index)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .frame(height: 100)
        .background(Color(MOYAColors.texture.withAlphaComponent(0.85)))
        .cornerRadius(15)
    }
}

// Renamed to avoid conflict
fileprivate struct CameraFilterItemView: View {
    let name: String
    let preview: UIImage
    let isSelected: Bool
    
    var body: some View {
        VStack {
            // Miniatura del filtro con la preview effettiva
            Image(uiImage: preview)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? Color(MOYAColors.uiElements) : Color.clear, lineWidth: 3)
                )
            
            // Nome del filtro
            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isSelected ? Color(MOYAColors.uiElements) : Color(MOYAColors.mainText))
                .fixedSize(horizontal: true, vertical: false)
        }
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

    var isFrontCamera = false // Flag per tenere traccia della fotocamera attuale

    // Proprietà per decidere se avviare direttamente con i filtri film
    var startWithFilmFilter = false
    
    // Aggiungi un bottone per tornare alla home
    var backButton: UIButton?

    // Nuova proprietà per il FiltersBarView SwiftUI hosting controller
    private var filtersBarHostingController: UIHostingController<CameraFiltersBarView>?
    
    // Nuova proprietà per tenere traccia dell'indice del filtro selezionato
    private var selectedFilterIndex = 0
    
    // Riferimento al FiltersManager
    private let filtersManager = FiltersManager.shared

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
        let previewY = max(0, (view.bounds.height - previewHeight - filterBarHeight) / 2 - 10)
        let previewFrame = CGRect(x: 0, y: previewY, width: previewWidth, height: previewHeight)
        cameraView = UIImageView(frame: previewFrame)
        cameraView.contentMode = .scaleAspectFill
        cameraView.transform = .identity
        view.addSubview(cameraView)
        view.sendSubviewToBack(cameraView)

        // --- MODIFICA: Sostituisci la barra filtri UICollectionView con FiltersBarView SwiftUI ---
        setupFiltersBarSwiftUI()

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
        let zoomButtonsHeight: CGFloat = 30
        let zoomButtonsSpacing: CGFloat = 20
        let zoomButtonsY = view.bounds.height - buttonDiameter - 40 - zoomButtonsHeight - 30
        
        // Creare i bottoni di zoom con stile MOYA
        createZoomButtons(y: zoomButtonsY, spacing: zoomButtonsSpacing, height: zoomButtonsHeight)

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
            let previewY = (view.bounds.height - previewHeight) / 2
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

        // Aggiorna il layout dei bottoni di zoom 
        DispatchQueue.main.async {
            // Aggiorna i bottoni di zoom in base alle camere disponibili
            let zoomButtonsHeight: CGFloat = 30
            let zoomButtonsSpacing: CGFloat = 20
            let captureButtonHeight: CGFloat = 80 // La dimensione del bottone scatta
            let zoomButtonsY = self.view.bounds.height - captureButtonHeight - 40 - zoomButtonsHeight - 30
            self.createZoomButtons(y: zoomButtonsY, spacing: zoomButtonsSpacing, height: zoomButtonsHeight)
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
        guard let xmpURL = Bundle.main.url(forResource: currentXMP, withExtension: "xmp"),
              let edits = filtersManager.parseXMP(from: xmpURL) else {
            print("⚠️ File XMP non trovato o non valido.")
            return nil
        }
        return filtersManager.applyXMPEdits(edits, to: image)
    }

    // --- AGGIUNTA: Funzione applyEdits
    func applyEdits(_ edits: LightroomEdit, to image: UIImage) -> UIImage? {
        let ciImage = CIImage(image: image)
        let context = CIContext()

        var outputImage = ciImage

        if let exposure = edits.exposure {
            let exposureFilter = CIFilter(name: "CIExposureAdjust")!
            exposureFilter.setValue(outputImage, forKey: kCIInputImageKey) // Use setValue
            exposureFilter.setValue(Float(exposure), forKey: kCIInputEVKey) // Set EV value
            outputImage = exposureFilter.outputImage
        }

        if edits.contrast != nil || edits.saturation != nil {
            let colorControls = CIFilter(name: "CIColorControls")!
            colorControls.setValue(outputImage, forKey: kCIInputImageKey) // Use setValue
            if let contrast = edits.contrast {
                colorControls.setValue(Float(contrast / 25 + 1), forKey: kCIInputContrastKey) // Set contrast
            }
            if let saturation = edits.saturation {
                colorControls.setValue(Float(saturation / 50 + 1), forKey: kCIInputSaturationKey) // Set saturation
            }
            outputImage = colorControls.outputImage
        }

        if let temperature = edits.temperature, let tint = edits.tint {
            let tempAndTint = CIFilter(name: "CITemperatureAndTint")!
            tempAndTint.setValue(outputImage, forKey: kCIInputImageKey) // Use setValue
            tempAndTint.setValue(CIVector(x: CGFloat(temperature), y: CGFloat(tint)), forKey: "inputNeutral") // Set temperature and tint
            outputImage = tempAndTint.outputImage
        }

        if let vibrance = edits.vibrance {
            let vibranceFilter = CIFilter(name: "CIVibrance")!
            vibranceFilter.setValue(outputImage, forKey: kCIInputImageKey) // Use setValue
            vibranceFilter.setValue(Float(vibrance / 100), forKey: "inputAmount") // Set vibrance
            outputImage = vibranceFilter.outputImage
        }

        // Grain (grana) dal preset
        if let grainAmount = edits.grainAmount, grainAmount > 0, let outputImage = outputImage {
            let grainSize = edits.grainSize ?? 50
            let grainFrequency = edits.grainFrequency ?? 50
            let grainCIImage = applyGrain(to: outputImage, amount: grainAmount, size: grainSize, frequency: grainFrequency)
            if let cgImage = context.createCGImage(grainCIImage, from: grainCIImage.extent) {
                return UIImage(cgImage: cgImage)
            }
            return nil
        }

        if let finalImage = outputImage,
           let cgImage = context.createCGImage(finalImage, from: finalImage.extent) {
            return UIImage(cgImage: cgImage)
        }

        return nil
    }

    // Apply XMP edits directly to a CIImage
    func applyEditsToCIImage(_ edits: LightroomEdit, ciImage: CIImage) -> CIImage? {
        var outputImage: CIImage? = ciImage

        if let exposure = edits.exposure {
            let exposureFilter = CIFilter(name: "CIExposureAdjust")!
            exposureFilter.setValue(outputImage, forKey: kCIInputImageKey)
            exposureFilter.setValue(Float(exposure), forKey: kCIInputEVKey)
            outputImage = exposureFilter.outputImage
        }

        if edits.contrast != nil || edits.saturation != nil {
            let colorControls = CIFilter(name: "CIColorControls")!
            colorControls.setValue(outputImage, forKey: kCIInputImageKey)
            if let contrast = edits.contrast {
                colorControls.setValue(Float(contrast / 25 + 1), forKey: kCIInputContrastKey)
            }
            if let saturation = edits.saturation {
                colorControls.setValue(Float(saturation / 50 + 1), forKey: kCIInputSaturationKey)
            }
            outputImage = colorControls.outputImage
        }

        if let temperature = edits.temperature, let tint = edits.tint {
            let tempAndTint = CIFilter(name: "CITemperatureAndTint")!
            tempAndTint.setValue(outputImage, forKey: kCIInputImageKey)
            tempAndTint.setValue(CIVector(x: CGFloat(temperature), y: CGFloat(tint)), forKey: "inputNeutral")
            outputImage = tempAndTint.outputImage
        }

        if let vibrance = edits.vibrance {
            let vibranceFilter = CIFilter(name: "CIVibrance")!
            vibranceFilter.setValue(outputImage, forKey: kCIInputImageKey)
            vibranceFilter.setValue(Float(vibrance / 100), forKey: "inputAmount")
            outputImage = vibranceFilter.outputImage
        }

        // --- AGGIUNTA: Clarity (approssimato con UnsharpMask) ---
        if let clarity = edits.clarity, clarity != 0 {
            let clarityFilter = CIFilter(name: "CIUnsharpMask")!
            clarityFilter.setValue(outputImage, forKey: kCIInputImageKey)
            clarityFilter.setValue(abs(clarity) / 60.0, forKey: kCIInputIntensityKey) // meno intenso
            clarityFilter.setValue(2.5, forKey: kCIInputRadiusKey)
            outputImage = clarityFilter.outputImage
        }

        // --- AGGIUNTA: Dehaze (approssimato con CIHazeRemoval se disponibile) ---
        if let dehaze = edits.dehaze, dehaze != 0, let hazeFilter = CIFilter(name: "CIHazeRemoval") {
            hazeFilter.setValue(outputImage, forKey: kCIInputImageKey)
            hazeFilter.setValue(dehaze / 200.0, forKey: "inputAmount") // meno intenso
            outputImage = hazeFilter.outputImage
        }

        // --- AGGIUNTA: Texture (approssimato con Sharpen o Blur) ---
        if let texture = edits.texture, texture != 0 {
            if texture > 0 {
                let sharpen = CIFilter(name: "CISharpenLuminance")!
                sharpen.setValue(outputImage, forKey: kCIInputImageKey)
                sharpen.setValue(texture / 300.0, forKey: kCIInputSharpnessKey) // meno intenso
                outputImage = sharpen.outputImage
            } else {
                let blur = CIFilter(name: "CIGaussianBlur")!
                blur.setValue(outputImage, forKey: kCIInputImageKey)
                blur.setValue(abs(texture) / 200.0, forKey: kCIInputRadiusKey) // meno intenso
                outputImage = blur.outputImage
            }
        }

        // --- AGGIUNTA: Sharpening ---
        if let sharpness = edits.sharpness, sharpness > 0 {
            let sharpen = CIFilter(name: "CISharpenLuminance")!
            sharpen.setValue(outputImage, forKey: kCIInputImageKey)
            sharpen.setValue(sharpness / 400.0, forKey: kCIInputSharpnessKey) // meno intenso
            outputImage = sharpen.outputImage
        }

        // --- AGGIUNTA: Noise Reduction (solo luminanza) ---
        if let luminanceSmoothing = edits.luminanceSmoothing, luminanceSmoothing > 0 {
            let noise = CIFilter(name: "CINoiseReduction")!
            noise.setValue(outputImage, forKey: kCIInputImageKey)
            noise.setValue(luminanceSmoothing / 200.0, forKey: "inputNoiseLevel") // meno intenso
            noise.setValue(0.40, forKey: "inputSharpness")
            outputImage = noise.outputImage
        }

        // --- AGGIUNTA: Tone Curve (solo canale RGB, approssimato) ---
        // Nota: questa è una versione semplificata, per curve più complesse serve una LUT custom
        if let highlights = edits.highlights, let shadows = edits.shadows {
            let curve = CIFilter(name: "CIToneCurve")!
            curve.setValue(outputImage, forKey: kCIInputImageKey)
            // Mappa highlights/shadows [-100,100] in [0,1]
            let shadowVal = CGFloat(0.0 + max(min(shadows, 100), -100) / 200.0)
            let highlightVal = CGFloat(1.0 + max(min(highlights, 100), -100) / 200.0)
            curve.setValue(CIVector(x: 0, y: shadowVal), forKey: "inputPoint0")
            curve.setValue(CIVector(x: 0.25, y: 0.25), forKey: "inputPoint1")
            curve.setValue(CIVector(x: 0.5, y: 0.5), forKey: "inputPoint2")
            curve.setValue(CIVector(x: 0.75, y: 0.75), forKey: "inputPoint3")
            curve.setValue(CIVector(x: 1, y: highlightVal), forKey: "inputPoint4")
            outputImage = curve.outputImage
        }

        // Apply grayscale adjustments only for black-and-white filters
        if ["Ilford HP5", "Ilford OrthoPlus", "Ilford SFX200"].contains(currentXMP), let bwMix = edits.bwMix {
            // Forza la conversione in bianco e nero puro con CIColorControls (saturation 0)
            let bwFilter = CIFilter(name: "CIColorControls")!
            bwFilter.setValue(outputImage, forKey: kCIInputImageKey)
            bwFilter.setValue(0.0, forKey: kCIInputSaturationKey)
            outputImage = bwFilter.outputImage

            // Applica il mixer SOLO se NON è OrthoPlus e NON è SFX200
            if currentXMP != "Ilford OrthoPlus" && currentXMP != "Ilford SFX200" {
                let hasMixer = [bwMix.red, bwMix.green, bwMix.blue].contains { ($0 ?? 0) != 0 }
                if hasMixer {
                    // Usa 1.0 se il valore è nil o zero
                    func safeBW(_ v: Double?) -> CGFloat {
                        if let v = v, v != 0 { return CGFloat(v) }
                        return 1.0
                    }

                    let r = safeBW(bwMix.red)
                    let g = safeBW(bwMix.green)
                    let b = safeBW(bwMix.blue)

                    let grayMixerFilter = CIFilter(name: "CIColorMatrix")!
                    grayMixerFilter.setValue(outputImage, forKey: kCIInputImageKey)
                    grayMixerFilter.setValue(CIVector(x: r, y: 0, z: 0, w: 0), forKey: "inputRVector")
                    grayMixerFilter.setValue(CIVector(x: 0, y: g, z: 0, w: 0), forKey: "inputGVector")
                    grayMixerFilter.setValue(CIVector(x: 0, y: 0, z: b, w: 0), forKey: "inputBVector")
                    grayMixerFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
                    outputImage = grayMixerFilter.outputImage
                }
            }
        }

        // Grain (grana) dal preset
        if let grainAmount = edits.grainAmount, grainAmount > 0 {
            let grainSize = edits.grainSize ?? 50
            let grainFrequency = edits.grainFrequency ?? 50
            outputImage = outputImage.map { applyGrain(to: $0, amount: grainAmount, size: grainSize, frequency: grainFrequency) }
        }

        return outputImage
    }

    // Funzione per aggiungere grain (grana) a una CIImage
    func applyGrain(to image: CIImage, amount: Double, size: Double, frequency: Double) -> CIImage {
        // Crea rumore casuale
        let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!
        // Scala la grana in base a size/frequency
        let scale = CGFloat(1.0 + (100.0 - size) / 50.0) // più size è alto, meno scala
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        let scaledNoise = noise.transformed(by: transform)
        // Riduci a bianco/nero per simulare la grana
        let monochrome = CIFilter(name: "CIColorControls", parameters: [
            kCIInputImageKey: scaledNoise,
            kCIInputSaturationKey: 0.0,
            kCIInputContrastKey: 1.5
        ])!.outputImage!
        // Modula l'intensità della grana (ridotta per effetto più naturale)
        let grainAlpha = CGFloat(amount / 300.0) // meno opacità (max 33%)
        let grainImage = CIFilter(name: "CIColorMatrix", parameters: [
            kCIInputImageKey: monochrome,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: grainAlpha)
        ])!.outputImage!
        // Crop alla dimensione dell'immagine originale
        let croppedGrain = grainImage.cropped(to: image.extent)
        // Blend grana sopra l'immagine originale
        let blended = CIFilter(name: "CISoftLightBlendMode", parameters: [
            kCIInputImageKey: croppedGrain,
            kCIInputBackgroundImageKey: image
        ])!.outputImage!
        return blended
    }

    // MARK: - Parse XMP
    func parseXMP(from url: URL) -> LightroomEdit? {
        do {
            let data = try Data(contentsOf: url)
            guard let xmpString = String(data: data, encoding: .utf8) else {
                print("❌ Impossibile leggere il contenuto del file XMP.")
                return nil
            }

            // Debug: Log the XMP content
            print("📄 Contenuto XMP:\n\(xmpString)")

            // Extract values from the XMP string
            let exposure = extractValue(from: xmpString, key: "Exposure2012")
            let contrast = extractValue(from: xmpString, key: "Contrast2012")
            let saturation = extractValue(from: xmpString, key: "Saturation")
            let temperature = extractValue(from: xmpString, key: "Temperature")
            let tint = extractValue(from: xmpString, key: "Tint")
            let vibrance = extractValue(from: xmpString, key: "Vibrance")
            let grainAmount = extractValue(from: xmpString, key: "GrainAmount")
            let grainSize = extractValue(from: xmpString, key: "GrainSize")
            let grainFrequency = extractValue(from: xmpString, key: "GrainFrequency")
            let highlights = extractValue(from: xmpString, key: "Highlights2012")
            let shadows = extractValue(from: xmpString, key: "Shadows2012")
            let whites = extractValue(from: xmpString, key: "Whites2012")
            let blacks = extractValue(from: xmpString, key: "Blacks2012")
            let texture = extractValue(from: xmpString, key: "Texture")
            let clarity = extractValue(from: xmpString, key: "Clarity2012")
            let dehaze = extractValue(from: xmpString, key: "Dehaze")
            let vignette = extractValue(from: xmpString, key: "PostCropVignetteAmount")
            // New: parametric curve
            let parametricShadows = extractValue(from: xmpString, key: "ParametricShadows")
            let parametricDarks = extractValue(from: xmpString, key: "ParametricDarks")
            let parametricLights = extractValue(from: xmpString, key: "ParametricLights")
            let parametricHighlights = extractValue(from: xmpString, key: "ParametricHighlights")
            let parametricShadowSplit = extractValue(from: xmpString, key: "ParametricShadowSplit")
            let parametricMidtoneSplit = extractValue(from: xmpString, key: "ParametricMidtoneSplit")
            let parametricHighlightSplit = extractValue(from: xmpString, key: "ParametricHighlightSplit")
            // New: sharpening
            let sharpness = extractValue(from: xmpString, key: "Sharpness")
            let sharpenRadius = extractValue(from: xmpString, key: "SharpenRadius")
            let sharpenDetail = extractValue(from: xmpString, key: "SharpenDetail")
            let sharpenEdgeMasking = extractValue(from: xmpString, key: "SharpenEdgeMasking")
            // New: noise reduction
            let luminanceSmoothing = extractValue(from: xmpString, key: "LuminanceSmoothing")
            let colorNoiseReduction = extractValue(from: xmpString, key: "ColorNoiseReduction")
            let colorNoiseReductionDetail = extractValue(from: xmpString, key: "ColorNoiseReductionDetail")
            let colorNoiseReductionSmoothness = extractValue(from: xmpString, key: "ColorNoiseReductionSmoothness")
            // New: split toning
            let splitToningShadowHue = extractValue(from: xmpString, key: "SplitToningShadowHue")
            let splitToningShadowSaturation = extractValue(from: xmpString, key: "SplitToningShadowSaturation")
            let splitToningHighlightHue = extractValue(from: xmpString, key: "SplitToningHighlightHue")
            let splitToningHighlightSaturation = extractValue(from: xmpString, key: "SplitToningHighlightSaturation")
            let splitToningBalance = extractValue(from: xmpString, key: "SplitToningBalance")
            // New: color grading
            let colorGradeMidtoneHue = extractValue(from: xmpString, key: "ColorGradeMidtoneHue")
            let colorGradeMidtoneSat = extractValue(from: xmpString, key: "ColorGradeMidtoneSat")
            let colorGradeShadowLum = extractValue(from: xmpString, key: "ColorGradeShadowLum")
            let colorGradeMidtoneLum = extractValue(from: xmpString, key: "ColorGradeMidtoneLum")
            let colorGradeHighlightLum = extractValue(from: xmpString, key: "ColorGradeHighlightLum")
            let colorGradeBlending = extractValue(from: xmpString, key: "ColorGradeBlending")
            let colorGradeGlobalHue = extractValue(from: xmpString, key: "ColorGradeGlobalHue")
            let colorGradeGlobalSat = extractValue(from: xmpString, key: "ColorGradeGlobalSat")
            let colorGradeGlobalLum = extractValue(from: xmpString, key: "ColorGradeGlobalLum")
            // New: shadow tint
            let shadowTint = extractValue(from: xmpString, key: "ShadowTint")
            // New: HSL
            let redHue = extractValue(from: xmpString, key: "RedHue")
            let redSaturation = extractValue(from: xmpString, key: "RedSaturation")
            let greenHue = extractValue(from: xmpString, key: "GreenHue")
            let greenSaturation = extractValue(from: xmpString, key: "GreenSaturation")
            let blueHue = extractValue(from: xmpString, key: "BlueHue")
            let blueSaturation = extractValue(from: xmpString, key: "BlueSaturation")
            // Black-and-white mix details (using GrayMixer keys)
            let bwRed = extractValue(from: xmpString, key: "GrayMixerRed")
            let bwOrange = extractValue(from: xmpString, key: "GrayMixerOrange")
            let bwYellow = extractValue(from: xmpString, key: "GrayMixerYellow")
            let bwGreen = extractValue(from: xmpString, key: "GrayMixerGreen")
            let bwAqua = extractValue(from: xmpString, key: "GrayMixerAqua")
            let bwBlue = extractValue(from: xmpString, key: "GrayMixerBlue")
            let bwPurple = extractValue(from: xmpString, key: "GrayMixerPurple")
            let bwMagenta = extractValue(from: xmpString, key: "GrayMixerMagenta")

            // Debug: Log the extracted values
            print("""
            🔍 Valori estratti:
            Exposure: \(exposure ?? 0)
            Contrast: \(contrast ?? 0)
            Saturation: \(saturation ?? 0)
            Temperature: \(temperature ?? 0)
            Tint: \(tint ?? 0)
            Vibrance: \(vibrance ?? 0)
            Grain Amount: \(grainAmount ?? 0)
            Grain Size: \(grainSize ?? 0)
            Grain Frequency: \(grainFrequency ?? 0)
            Highlights: \(highlights ?? 0)
            Shadows: \(shadows ?? 0)
            Whites: \(whites ?? 0)
            Blacks: \(blacks ?? 0)
            Texture: \(texture ?? 0)
            Clarity: \(clarity ?? 0)
            Dehaze: \(dehaze ?? 0)
            Vignette: \(vignette ?? 0)
            ParametricShadows: \(parametricShadows ?? 0)
            ParametricDarks: \(parametricDarks ?? 0)
            ParametricLights: \(parametricLights ?? 0)
            ParametricHighlights: \(parametricHighlights ?? 0)
            ParametricShadowSplit: \(parametricShadowSplit ?? 0)
            ParametricMidtoneSplit: \(parametricMidtoneSplit ?? 0)
            ParametricHighlightSplit: \(parametricHighlightSplit ?? 0)
            Sharpness: \(sharpness ?? 0)
            SharpenRadius: \(sharpenRadius ?? 0)
            SharpenDetail: \(sharpenDetail ?? 0)
            SharpenEdgeMasking: \(sharpenEdgeMasking ?? 0)
            LuminanceSmoothing: \(luminanceSmoothing ?? 0)
            ColorNoiseReduction: \(colorNoiseReduction ?? 0)
            ColorNoiseReductionDetail: \(colorNoiseReductionDetail ?? 0)
            ColorNoiseReductionSmoothness: \(colorNoiseReductionSmoothness ?? 0)
            SplitToningShadowHue: \(splitToningShadowHue ?? 0)
            SplitToningShadowSaturation: \(splitToningShadowSaturation ?? 0)
            SplitToningHighlightHue: \(splitToningHighlightHue ?? 0)
            SplitToningHighlightSaturation: \(splitToningHighlightSaturation ?? 0)
            SplitToningBalance: \(splitToningBalance ?? 0)
            ColorGradeMidtoneHue: \(colorGradeMidtoneHue ?? 0)
            ColorGradeMidtoneSat: \(colorGradeMidtoneSat ?? 0)
            ColorGradeShadowLum: \(colorGradeShadowLum ?? 0)
            ColorGradeMidtoneLum: \(colorGradeMidtoneLum ?? 0)
            ColorGradeHighlightLum: \(colorGradeHighlightLum ?? 0)
            ColorGradeBlending: \(colorGradeBlending ?? 0)
            ColorGradeGlobalHue: \(colorGradeGlobalHue ?? 0)
            ColorGradeGlobalSat: \(colorGradeGlobalSat ?? 0)
            ColorGradeGlobalLum: \(colorGradeGlobalLum ?? 0)
            ShadowTint: \(shadowTint ?? 0)
            RedHue: \(redHue ?? 0)
            RedSaturation: \(redSaturation ?? 0)
            GreenHue: \(greenHue ?? 0)
            GreenSaturation: \(greenSaturation ?? 0)
            BlueHue: \(blueHue ?? 0)
            BlueSaturation: \(blueSaturation ?? 0)
            BW Red: \(bwRed ?? 0)
            BW Orange: \(bwOrange ?? 0)
            BW Yellow: \(bwYellow ?? 0)
            BW Green: \(bwGreen ?? 0)
            BW Aqua: \(bwAqua ?? 0)
            BW Blue: \(bwBlue ?? 0)
            BW Purple: \(bwPurple ?? 0)
            BW Magenta: \(bwMagenta ?? 0)
            """)

            return LightroomEdit(
                exposure: exposure,
                contrast: contrast,
                saturation: saturation,
                temperature: temperature,
                tint: tint,
                vibrance: vibrance,
                grainAmount: grainAmount,
                grainSize: grainSize,
                grainFrequency: grainFrequency,
                highlights: highlights,
                shadows: shadows,
                whites: whites,
                blacks: blacks,
                texture: texture,
                clarity: clarity,
                dehaze: dehaze,
                vignette: vignette,
                parametricShadows: parametricShadows,
                parametricDarks: parametricDarks,
                parametricLights: parametricLights,
                parametricHighlights: parametricHighlights,
                parametricShadowSplit: parametricShadowSplit,
                parametricMidtoneSplit: parametricMidtoneSplit,
                parametricHighlightSplit: parametricHighlightSplit,
                sharpness: sharpness,
                sharpenRadius: sharpenRadius,
                sharpenDetail: sharpenDetail,
                sharpenEdgeMasking: sharpenEdgeMasking,
                luminanceSmoothing: luminanceSmoothing,
                colorNoiseReduction: colorNoiseReduction,
                colorNoiseReductionDetail: colorNoiseReductionDetail,
                colorNoiseReductionSmoothness: colorNoiseReductionSmoothness,
                splitToningShadowHue: splitToningShadowHue,
                splitToningShadowSaturation: splitToningShadowSaturation,
                splitToningHighlightHue: splitToningHighlightHue,
                splitToningHighlightSaturation: splitToningHighlightSaturation,
                splitToningBalance: splitToningBalance,
                colorGradeMidtoneHue: colorGradeMidtoneHue,
                colorGradeMidtoneSat: colorGradeMidtoneSat,
                colorGradeShadowLum: colorGradeShadowLum,
                colorGradeMidtoneLum: colorGradeMidtoneLum,
                colorGradeHighlightLum: colorGradeHighlightLum,
                colorGradeBlending: colorGradeBlending,
                colorGradeGlobalHue: colorGradeGlobalHue,
                colorGradeGlobalSat: colorGradeGlobalSat,
                colorGradeGlobalLum: colorGradeGlobalLum,
                shadowTint: shadowTint,
                redHue: redHue,
                redSaturation: redSaturation,
                greenHue: greenHue,
                greenSaturation: greenSaturation,
                blueHue: blueHue,
                blueSaturation: blueSaturation,
                bwMix: BlackAndWhiteMix(
                    red: bwRed,
                    orange: bwOrange,
                    yellow: bwYellow,
                    green: bwGreen,
                    aqua: bwAqua,
                    blue: bwBlue,
                    purple: bwPurple,
                    magenta: bwMagenta
                )
            )
        } catch {
            print("❌ Errore leggendo il file XMP: \(error)")
            return nil
        }
    }

    // Helper function to extract values from the XMP string
    func extractValue(from xmpString: String, key: String) -> Double? {
        let pattern = "\(key)=\"([^\"]+)\""
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(xmpString.startIndex..<xmpString.endIndex, in: xmpString)
        if let match = regex.firstMatch(in: xmpString, options: [], range: range),
           let valueRange = Range(match.range(at: 1), in: xmpString) {
            return Double(xmpString[valueRange])
        }
        return nil
    }

    // MARK: - LightroomEdit Struct
    struct LightroomEdit {
        var exposure: Double?
        var contrast: Double?
        var saturation: Double?
        var temperature: Double?
        var tint: Double?
        var vibrance: Double?
        var grainAmount: Double?
        var grainSize: Double? // New field for grain size
        var grainFrequency: Double? // New field for grain frequency
        var highlights: Double? // New field for highlights
        var shadows: Double? // New field for shadows
        var whites: Double? // New field for whites
        var blacks: Double? // New field for blacks
        var texture: Double? // New field for texture
        var clarity: Double? // New field for clarity
        var dehaze: Double? // New field for dehaze
        var vignette: Double? // New field for vignette
        var parametricShadows: Double? // New field for parametric shadows
        var parametricDarks: Double? // New field for parametric darks
        var parametricLights: Double? // New field for parametric lights
        var parametricHighlights: Double? // New field for parametric highlights
        var parametricShadowSplit: Double? // New field for parametric shadow split
        var parametricMidtoneSplit: Double? // New field for parametric midtone split
        var parametricHighlightSplit: Double? // New field for parametric highlight split
        var sharpness: Double? // New field for sharpness
        var sharpenRadius: Double? // New field for sharpen radius
        var sharpenDetail: Double? // New field for sharpen detail
        var sharpenEdgeMasking: Double? // New field for sharpen edge masking
        var luminanceSmoothing: Double? // New field for luminance smoothing
        var colorNoiseReduction: Double? // New field for color noise reduction
        var colorNoiseReductionDetail: Double? // New field for color noise reduction detail
        var colorNoiseReductionSmoothness: Double? // New field for color noise reduction smoothness
        var splitToningShadowHue: Double? // New field for split toning shadow hue
        var splitToningShadowSaturation: Double? // New field for split toning shadow saturation
        var splitToningHighlightHue: Double? // New field for split toning highlight hue
        var splitToningHighlightSaturation: Double? // New field for split toning highlight saturation
        var splitToningBalance: Double? // New field for split toning balance
        var colorGradeMidtoneHue: Double? // New field for color grade midtone hue
        var colorGradeMidtoneSat: Double? // New field for color grade midtone saturation
        var colorGradeShadowLum: Double? // New field for color grade shadow luminance
        var colorGradeMidtoneLum: Double? // New field for color grade midtone luminance
        var colorGradeHighlightLum: Double? // New field for color grade highlight luminance
        var colorGradeBlending: Double? // New field for color grade blending
        var colorGradeGlobalHue: Double? // New field for color grade global hue
        var colorGradeGlobalSat: Double? // New field for color grade global saturation
        var colorGradeGlobalLum: Double? // New field for color grade global luminance
        var shadowTint: Double? // New field for shadow tint
        var redHue: Double? // New field for red hue
        var redSaturation: Double? // New field for red saturation
        var greenHue: Double? // New field for green hue
        var greenSaturation: Double? // New field for green saturation
        var blueHue: Double? // New field for blue hue
        var blueSaturation: Double? // New field for blue saturation
        var bwMix: BlackAndWhiteMix? // New field for black-and-white mix
    }

    struct BlackAndWhiteMix {
        var red: Double?
        var orange: Double?
        var yellow: Double?
        var green: Double?
        var aqua: Double?
        var blue: Double?
        var purple: Double?
        var magenta: Double?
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
            
            // Verifica se si tratta del filtro KodakPortra800 per usare il CUBE
            if currentXMP == "KodakPortra800" && KodakPortra800Filter.shared.isCUBEFileAvailable {
                // Crea UIImage temporanea da processare con il filtro CUBE
                if let cgImage = ciContext.createCGImage(processedImage, from: processedImage.extent),
                   let filteredImage = KodakPortra800Filter.shared.applyKodakPortra800(to: UIImage(cgImage: cgImage)),
                   let filteredCIImage = CIImage(image: filteredImage) {
                    finalCIImage = filteredCIImage
                } else {
                    finalCIImage = processedImage
                    print("❌ Impossibile applicare filtro CUBE KodakPortra800 all'immagine")
                }
            }
            // Aggiungi caso per Kodak Ektar
            else if currentXMP == "Kodak Ektar" && KodakEktarFilter.shared.isCUBEFileAvailable {
                // Crea UIImage temporanea da processare con il filtro CUBE
                if let cgImage = ciContext.createCGImage(processedImage, from: processedImage.extent),
                   let filteredImage = KodakEktarFilter.shared.applyKodakEktar(to: UIImage(cgImage: cgImage)),
                   let filteredCIImage = CIImage(image: filteredImage) {
                    finalCIImage = filteredCIImage
                } else {
                    finalCIImage = processedImage
                    print("❌ Impossibile applicare filtro CUBE Kodak Ektar all'immagine")
                }
            }
            else if let xmpURL = Bundle.main.url(forResource: currentXMP, withExtension: "xmp"),
                  let edits = filtersManager.parseXMP(from: xmpURL),
                  let filtered = filtersManager.applyEditsToCIImage(edits, ciImage: processedImage, currentXMP: currentXMP) {
                finalCIImage = filtered
            } else {
                // Log di errore se il filtro non può essere applicato
                print("❌ Impossibile applicare filtro \(currentXMP) all'immagine")
                finalCIImage = processedImage
            }
        } else {
            finalCIImage = processedImage
        }
        
        if let cgImage = ciContext.createCGImage(finalCIImage, from: finalCIImage.extent) {
            DispatchQueue.main.async {
                // Ruota la preview in portrait (verticale)
                let image = UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
                self.cameraView.image = image
                self.isProcessingFrame = false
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
            print("❌ Errore convertendo la foto")
            return
        }
        
        var finalImage = uiImage

        if isApplyingLUT {
            // Verifica se si tratta del filtro KodakPortra800 per usare il CUBE
            if currentXMP == "KodakPortra800" && KodakPortra800Filter.shared.isCUBEFileAvailable {
                if let filtered = KodakPortra800Filter.shared.applyKodakPortra800(to: uiImage) {
                    finalImage = filtered
                }
            }
            // Aggiungi caso per Kodak Ektar
            else if currentXMP == "Kodak Ektar" && KodakEktarFilter.shared.isCUBEFileAvailable {
                if let filtered = KodakEktarFilter.shared.applyKodakEktar(to: uiImage) {
                    finalImage = filtered
                }
            }
            else if let xmpURL = Bundle.main.url(forResource: currentXMP, withExtension: "xmp"),
                    let edits = parseXMP(from: xmpURL),
                    let filtered = applyEditsToCIImage(edits, ciImage: CIImage(image: uiImage)!),
                   let cgImage = ciContext.createCGImage(filtered, from: filtered.extent) {
                finalImage = UIImage(cgImage: cgImage)
            }
        }

        // Salva la foto in portrait (verticale)
        var finalUIImage = UIImage(cgImage: finalImage.cgImage!, scale: 1.0, orientation: .right)
        
        // Applica crop 3:2 per effetto 35mm
        if let cropped = finalUIImage.croppedToAspect(3.0/2.0) {
            finalUIImage = cropped
        }
        
        // Salva nella galleria del dispositivo
        UIImageWriteToSavedPhotosAlbum(finalUIImage, nil, nil, nil)
        
        // Invia l'immagine al delegato (HomeViewController) per mostrarla anche nella home
        DispatchQueue.main.async {
            self.delegate?.didCaptureImage(finalUIImage)
        }
        
        print("✅ Foto salvata!")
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
        
        // Nascondi i bottoni zoom quando la barra filtri è visibile
        for button in zoomButtons {
            button.isHidden = true
        }
    }

    @objc func hideFilterBar() {
        filtersBarHostingController?.view.isHidden = true
        
        // Mostra di nuovo i bottoni zoom quando la barra filtri è nascosta
        for button in zoomButtons {
            button.isHidden = false
        }
    }

    @objc func toggleFilterBar() {
        guard let filterBar = filtersBarHostingController?.view else { return }
        if (filterBar.isHidden) {
            showFilterBar()
        } else {
            hideFilterBar()
        }
    }

    @objc func switchCamera() {
        // Semplicemente alterna tra fotocamera frontale e posteriore
        isFrontCamera.toggle()
        
        // Applica effetto blur durante il cambio di fotocamera
        applyBlurTransition {
            self.captureSession.stopRunning()
            self.setupCamera()
            
            // Aggiorna i bottoni di zoom
            let zoomButtonsHeight: CGFloat = 30
            let zoomButtonsSpacing: CGFloat = 20
            let captureButtonHeight: CGFloat = 80
            let zoomButtonsY = self.view.bounds.height - captureButtonHeight - 40 - zoomButtonsHeight - 30
            self.createZoomButtons(y: zoomButtonsY, spacing: zoomButtonsSpacing, height: zoomButtonsHeight)
        }
    }

    // Nuovo metodo per creare i bottoni zoom in stile MOYA
    private func createZoomButtons(y: CGFloat, spacing: CGFloat, height: CGFloat) {
        // Rimuovi eventuali bottoni esistenti
        for button in zoomButtons {
            button.removeFromSuperview()
        }
        zoomButtons.removeAll()
        
        // Zoom supportati con aggiunta di 1.5× (35 mm)
        var availableZooms: [CGFloat] = [1.0] // 1× sempre
        if !isFrontCamera {
            let cameraTypes = availableCameras.map { $0.deviceType }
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
            availableZooms = Array(Set(availableZooms)).sorted()
        }
        
        // Aggiorna l'array delle zoom disponibili
        availableZoomFactors = availableZooms
        
        // Se siamo in camera frontale, mostriamo solo 1x
        if isFrontCamera {
            availableZoomFactors = [1.0]
            currentZoomIndex = 0
        }
        
        // Calcola la larghezza totale dei bottoni
        let totalButtons = availableZoomFactors.count
        let buttonWidth: CGFloat = 52
        let totalWidth = CGFloat(totalButtons) * buttonWidth + CGFloat(totalButtons - 1) * spacing
        let startX = (view.bounds.width - totalWidth) / 2
        
        // Crea un bottone per ogni zoom disponibile con stile MOYA
        for (index, zoom) in availableZoomFactors.enumerated() {
            let button = UIButton(type: .system)
            let x = startX + CGFloat(index) * (buttonWidth + spacing)
            button.frame = CGRect(x: x, y: y, width: buttonWidth, height: height)
            
            // Stile del bottone MOYA
            button.backgroundColor = (index == currentZoomIndex) ? MOYAColors.uiElements : UIColor.black.withAlphaComponent(0.6)
            button.layer.cornerRadius = height / 2
            let title = (zoom == 1.5) ? "35mm" : "\(zoom.clean)×"
            button.setTitle(title, for: .normal)
            button.setTitleColor((index == currentZoomIndex) ? .white : .white, for: .normal)
            button.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
            
            // Aggiungi ombra per migliorare la visibilità
            button.layer.shadowColor = UIColor.black.cgColor
            button.layer.shadowOffset = CGSize(width: 0, height: 1)
            button.layer.shadowRadius = 2
            button.layer.shadowOpacity = 0.25
            
            // Aggiungi l'azione
            button.tag = index
            button.addTarget(self, action: #selector(zoomButtonTapped(_:)), for: .touchUpInside)
            
            view.addSubview(button)
            zoomButtons.append(button)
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
    
    @objc func zoomButtonTapped(_ sender: UIButton) {
        // Imposta il nuovo indice di zoom
        let newIndex = sender.tag
        if newIndex != currentZoomIndex && newIndex < availableZoomFactors.count {
            // Aggiorna lo stile dei bottoni con colori MOYA
            for (index, button) in zoomButtons.enumerated() {
                if index == newIndex {
                    button.backgroundColor = MOYAColors.uiElements
                    button.setTitleColor(.white, for: .normal)
                } else {
                    button.backgroundColor = UIColor.black.withAlphaComponent(0.6)
                    button.setTitleColor(.white, for: .normal)
                }
            }
            
            // ...resto del codice esistente...
            currentZoomIndex = newIndex
            let targetZoom = availableZoomFactors[newIndex]
            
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
        // Crea uno screenshot della vista corrente
        UIGraphicsBeginImageContextWithOptions(cameraView.bounds.size, false, UIScreen.main.scale)
        cameraView.drawHierarchy(in: cameraView.bounds, afterScreenUpdates: false)
        let snapshot = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        // Crea una vista per lo snapshot
        let snapshotView = UIImageView(image: snapshot)
        snapshotView.frame = cameraView.frame
        view.insertSubview(snapshotView, aboveSubview: cameraView)
        
        // Crea l'effetto blur
        let blurEffect = UIBlurEffect(style: .dark)
        let blurView = UIVisualEffectView(effect: nil)
        blurView.frame = snapshotView.bounds
        snapshotView.addSubview(blurView)
        
        // Anima l'effetto blur
        UIView.animate(withDuration: 0.2, animations: {
            blurView.effect = blurEffect
        }, completion: { _ in
            // Esegui l'azione richiesta (cambio fotocamera)
            completion()
            
            // Rimuovi l'effetto blur con animazione
            UIView.animate(withDuration: 0.3, delay: 0.1, options: [], animations: {
                blurView.effect = nil
                snapshotView.alpha = 0
            }, completion: { _ in
                snapshotView.removeFromSuperview()
            })
        })
    }
    
    // Nuovo metodo per configurare la barra dei filtri SwiftUI
    private func setupFiltersBarSwiftUI() {
        // Genera le anteprime dei filtri
        let sampleImage = UIImage(named: "sampleImage") ?? UIImage()
        let filterPreviews = filtersManager.generateFilterPreviews(for: sampleImage)
        
        // Crea la vista SwiftUI per la barra dei filtri - Fixed binding creation
        let filtersBarView = CameraFiltersBarView(
            filters: filtersManager.availableFilters,
            abbreviations: filtersManager.filterAbbreviations,
            filterPreviews: filterPreviews,
            selectedIndex: Binding<Int>(
                get: { self.selectedFilterIndex },
                set: { self.selectedFilterIndex = $0 }
            ),
            onFilterSelected: { [weak self] index in
                self?.applyFilter(at: index)
            }
        )
        
        // Crea l'hosting controller per la vista SwiftUI
        let hostingController = UIHostingController(rootView: filtersBarView)
        filtersBarHostingController = hostingController
        
        // Configura l'hosting controller
        hostingController.view.backgroundColor = .clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true // Nascosto inizialmente
        
        // Aggiungi alla gerarchia delle view
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Posiziona la barra dei filtri
        let filterBarY = cameraView.frame.maxY + 8
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 5),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -5),
            hostingController.view.topAnchor.constraint(equalTo: view.topAnchor, constant: filterBarY),
            hostingController.view.heightAnchor.constraint(equalToConstant: 120)
        ])
    }
    
    // Nuovo metodo per applicare il filtro selezionato
    private func applyFilter(at index: Int) {
        selectedFilterIndex = index
        let selectedFilter = filtersManager.availableFilters[index]
        
        print("🔍 Tentativo di applicare filtro: \(selectedFilter) (indice \(index))")
        
        if (selectedFilter == "Nessun filtro") {
            isApplyingLUT = false
            print("❌ Filtro disattivato")
        } else {
            currentXMP = selectedFilter
            isApplyingLUT = true
            
            // Verifica se è KodakPortra800 e se il file CUBE è disponibile
            if selectedFilter == "KodakPortra800" && KodakPortra800Filter.shared.isCUBEFileAvailable {
                print("✅ File CUBE KodakPortra800 trovato e verrà utilizzato")
            }
            // Verifica se è KodakGold200 e se il file CUBE è disponibile
            else if selectedFilter == "KodakGold200" && KodakGoldFilter.shared.isCUBEFileAvailable {
                print("✅ File CUBE KodakGold200 trovato e caricato")
            }
            // Aggiungi verifica per Kodak Ektar
            else if selectedFilter == "Kodak Ektar" && KodakEktarFilter.shared.isCUBEFileAvailable {
                print("✅ File CUBE Kodak Ektar trovato e caricato")
            }
            // In caso contrario, verifica l'esistenza del file XMP
            else if let xmpURL = Bundle.main.url(forResource: currentXMP, withExtension: "xmp") {
                print("✅ File XMP trovato: \(xmpURL.lastPathComponent)")
            } else {
                print("❌ File XMP non trovato: \(currentXMP).xmp")
            }
        }
        
        print("🔄 Filtro selezionato: \(isApplyingLUT ? currentXMP : "nessuno")")
        
        // Forza refresh della preview
        if let connection = videoOutput?.connection(with: .video) {
            // Aggiorna subito l'interfaccia utente
            DispatchQueue.main.async {
                // Fornisci feedback tattile
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
            }
        }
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
        
        if let xmpURL = Bundle.main.url(forResource: currentXMP, withExtension: "xmp"),
           let edits = filtersManager.parseXMP(from: xmpURL),
           let editedImage = filtersManager.applyXMPEdits(edits, to: selectedImage) {
            cameraView.image = editedImage
            processedImage = editedImage // Store the processed image
            savePhotoButton?.isHidden = false // Show the save button
            print("✅ Filtro XMP applicato con successo.")
        } else {
            print("❌ Impossibile applicare il filtro XMP.")
        }
    }
    
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true, completion: nil)
    }
}
