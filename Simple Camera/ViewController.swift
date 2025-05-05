import UIKit
import AVFoundation
import CoreImage

class ViewController: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate {
    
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
    // Inserisci "Nessun filtro" come primo elemento
    let availableXMPs = ["Nessun filtro", "KodakPortra800", "Kodak Ektar", "Ilford HP5", "Film Base Preset", "CineStill400D", "CineStill800T", "CineStill800T2"]

    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = .black
        setupCamera()
        
        // --- AGGIUNGI: Toggle per mostrare/nascondere la barra filtri VSCO ---
        let showFiltersButton = UIButton(type: .system)
        showFiltersButton.frame = CGRect(x: view.bounds.width - 80, y: view.bounds.height - 100, width: 60, height: 50)
        showFiltersButton.backgroundColor = .systemGray
        let filtersIcon = UIImage(systemName: "slider.horizontal.3")
        showFiltersButton.setImage(filtersIcon, for: .normal)
        showFiltersButton.tintColor = .white
        showFiltersButton.layer.cornerRadius = 10
        showFiltersButton.addTarget(self, action: #selector(toggleFilterBar), for: .touchUpInside)
        view.addSubview(showFiltersButton)
        self.showFiltersButton = showFiltersButton

        // Bottone per scattare foto: tutto bianco, stile iPhone Camera
        let buttonDiameter: CGFloat = 80
        let buttonY = view.bounds.height - buttonDiameter - 40
        let buttonX = (view.bounds.width - buttonDiameter) / 2
        let captureButton = UIButton(type: .custom)
        captureButton.frame = CGRect(x: buttonX, y: buttonY, width: buttonDiameter, height: buttonDiameter)
        captureButton.backgroundColor = .white
        captureButton.layer.cornerRadius = buttonDiameter / 2
        captureButton.layer.borderColor = UIColor.white.cgColor
        captureButton.layer.borderWidth = 6
        captureButton.layer.masksToBounds = true
        // RIMUOVI innerCircle: bottone tutto bianco

        captureButton.addTarget(self, action: #selector(capturePhoto), for: .touchUpInside)
        view.addSubview(captureButton)
        
        // Gesture per tap-to-focus/exposure sulla preview
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTapToFocus(_:)))
        cameraView.isUserInteractionEnabled = true
        cameraView.addGestureRecognizer(tapGesture)

        // Crea il quadrato di focus (inizialmente nascosto)
        let focusSize: CGFloat = 80
        let focusView = UIView(frame: CGRect(x: 0, y: 0, width: focusSize, height: focusSize))
        focusView.layer.borderColor = UIColor.yellow.cgColor
        focusView.layer.borderWidth = 2
        focusView.backgroundColor = .clear
        focusView.isHidden = true
        focusView.layer.cornerRadius = 8
        self.focusView = focusView
        cameraView.addSubview(focusView)
        
        // Barra esposizione verticale a destra (più piccola e più a destra)
        let sliderHeight: CGFloat = 120
        let sliderWidth: CGFloat = 28
        let sliderX = view.bounds.width - sliderWidth - 10
        let sliderY = cameraView.frame.midY - sliderHeight/2
        let slider = UISlider(frame: CGRect(x: sliderX, y: sliderY, width: sliderHeight, height: sliderWidth))
        slider.minimumValue = -2.0
        slider.maximumValue = 2.0
        slider.value = 0.0
        slider.isHidden = true
        slider.tintColor = .yellow
        slider.transform = CGAffineTransform(rotationAngle: -.pi/2)
        slider.addTarget(self, action: #selector(exposureSliderChanged(_:)), for: .valueChanged)
        self.exposureSlider = slider
        view.addSubview(slider)

        // Piccola barra laterale gialla (più piccola e più a destra)
        let barWidth: CGFloat = 3
        let barHeight: CGFloat = sliderHeight
        let barX = sliderX - 10
        let barY = sliderY
        let exposureBar = UIView(frame: CGRect(x: barX, y: barY, width: barWidth, height: barHeight))
        exposureBar.backgroundColor = .yellow
        exposureBar.layer.cornerRadius = barWidth / 2
        exposureBar.isHidden = true
        self.exposureBar = exposureBar
        view.addSubview(exposureBar)

        // Icona sole giallo (spostata accanto alla barra)
        let iconSize: CGFloat = 20
        let iconX = barX - iconSize - 4
        let iconY = sliderY + sliderHeight/2 - iconSize/2
        let exposureIcon = UIImageView(frame: CGRect(x: iconX, y: iconY, width: iconSize, height: iconSize))
        let config = UIImage.SymbolConfiguration(pointSize: iconSize, weight: .regular)
        exposureIcon.image = UIImage(systemName: "sun.max.fill", withConfiguration: config)
        exposureIcon.tintColor = .yellow
        exposureIcon.isHidden = true
        self.exposureIcon = exposureIcon
        view.addSubview(exposureIcon)

        // Label per il valore esposizione (accanto al sole)
        let label = UILabel(frame: CGRect(x: iconX - 38, y: iconY, width: 36, height: iconSize))
        label.textColor = .yellow
        label.font = UIFont.monospacedDigitSystemFont(ofSize: 16, weight: .medium)
        label.textAlignment = .right
        label.isHidden = true
        label.text = "0.0"
        self.exposureValueLabel = label
        view.addSubview(label)

        // Pan gesture per esposizione come su iPhone Camera
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleExposurePan(_:)))
        cameraView.addGestureRecognizer(pan)
        self.exposurePanGesture = pan

        // --- AGGIUNTA: Carica immagine e applica XMP se disponibile
        if let image = UIImage(named: "sampleImage") {
            if let xmpURL = Bundle.main.url(forResource: "KodakPortra800", withExtension: "xmp"),
               let edits = parseXMP(from: xmpURL) { // Unwrap optional here
                if let editedImage = applyEdits(edits, to: image) {
                    cameraView.image = editedImage
                }
            }
        }

        // --- SPOSTA E RENDI ROTONDO IL BOTTONE "Carica Foto" ---
        let loadPhotoButtonDiameter: CGFloat = 60
        let loadPhotoButtonY = view.bounds.height - loadPhotoButtonDiameter - 40
        let loadPhotoButtonX: CGFloat = 20
        let loadPhotoButton = UIButton(type: .system)
        loadPhotoButton.frame = CGRect(x: loadPhotoButtonX, y: loadPhotoButtonY, width: loadPhotoButtonDiameter, height: loadPhotoButtonDiameter)
        loadPhotoButton.backgroundColor = .systemGreen
        loadPhotoButton.setTitle("", for: .normal)
        let photoIcon = UIImage(systemName: "photo.on.rectangle.angled", withConfiguration: UIImage.SymbolConfiguration(pointSize: 28, weight: .medium))
        loadPhotoButton.setImage(photoIcon, for: .normal)
        loadPhotoButton.tintColor = .white
        loadPhotoButton.layer.cornerRadius = loadPhotoButtonDiameter / 2
        loadPhotoButton.addTarget(self, action: #selector(loadPhoto), for: .touchUpInside)
        view.addSubview(loadPhotoButton)

        // Bottone per salvare la foto
        let savePhotoButton = UIButton(type: .system)
        savePhotoButton.frame = CGRect(x: view.bounds.width - 170, y: view.bounds.height - 160, width: 150, height: 50)
        savePhotoButton.backgroundColor = .systemOrange
        savePhotoButton.setTitle("Salva Foto", for: .normal)
        savePhotoButton.setTitleColor(.white, for: .normal)
        savePhotoButton.layer.cornerRadius = 10
        savePhotoButton.isHidden = true // Initially hidden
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
        let previewHeight = screenWidth * 4 / 3
        let filterBarHeight: CGFloat = 110
        // Sposta la preview più in alto per lasciare spazio alla barra filtri sotto
        let previewY = max(0, (view.bounds.height - previewHeight - filterBarHeight) / 2 - 10)
        let previewFrame = CGRect(x: 0, y: previewY, width: previewWidth, height: previewHeight)
        cameraView = UIImageView(frame: previewFrame)
        cameraView.contentMode = .scaleAspectFill
        cameraView.transform = .identity
        view.addSubview(cameraView)
        view.sendSubviewToBack(cameraView)

        // --- AGGIUNTA: Barra filtri stile VSCO ---
        let filterBarY = cameraView.frame.maxY + 8
        let filterBarFrame = CGRect(x: 0, y: filterBarY, width: view.bounds.width, height: filterBarHeight)
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 70, height: 90)
        layout.minimumLineSpacing = 12
        layout.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        let collectionView = UICollectionView(frame: filterBarFrame, collectionViewLayout: layout)
        collectionView.backgroundColor = UIColor(white: 0.1, alpha: 0.92)
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.isHidden = false // La barra filtri ora è sempre visibile
        collectionView.register(FilterCell.self, forCellWithReuseIdentifier: "FilterCell")
        self.filterCollectionView = collectionView
        view.addSubview(collectionView)

        // Gesture swipe up per mostrare la barra filtri
        let swipeUp = UISwipeGestureRecognizer(target: self, action: #selector(showFilterBar))
        swipeUp.direction = .up
        cameraView.addGestureRecognizer(swipeUp)

        // Gesture swipe down per nascondere la barra filtri
        let swipeDown = UISwipeGestureRecognizer(target: self, action: #selector(hideFilterBar))
        swipeDown.direction = .down
        cameraView.addGestureRecognizer(swipeDown)
    }

    func setupCamera() {
        captureSession = AVCaptureSession()
        captureSession.sessionPreset = .photo
        
        // Rimuovi riferimento a currentCameraType
        // let deviceType = currentCameraType
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera],
            mediaType: .video,
            position: .back
        )
        guard let backCamera = discovery.devices.first else {
            print("⚠️ No camera available")
            return
        }
        self.backCamera = backCamera // Salva riferimento
        
        do {
            let input = try AVCaptureDeviceInput(device: backCamera)
            if captureSession.canAddInput(input) { captureSession.addInput(input) }
            
            videoOutput = AVCaptureVideoDataOutput()
            videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "videoQueue"))
            if captureSession.canAddOutput(videoOutput) { captureSession.addOutput(videoOutput) }
            
            photoOutput = AVCapturePhotoOutput()
            if captureSession.canAddOutput(photoOutput) { captureSession.addOutput(photoOutput) }
            
            // Calcola frame 4:3 centrato verticalmente
            let screenWidth = view.bounds.width
            let previewWidth = screenWidth
            let previewHeight = screenWidth * 4 / 3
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
            
            captureSession.startRunning()
        } catch {
            print("⚠️ Error setting up camera: \(error)")
        }
    }
    
    // Sostituisci con riferimento al nuovo bottone toggle (se serve in futuro)
    var showFiltersButton: UIButton?

    // Cambia filtro XMP ciclicamente (ora non serve più, ma lasciamo per fallback)
    @objc func changeXMPFilter() {
        let availableXMPs = ["KodakPortra800", "Kodak Ektar", "Ilford HP5", "Film Base Preset", "CineStill400D", "CineStill800T", "CineStill800T2"]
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
              let edits = parseXMP(from: xmpURL) else {
            print("⚠️ File XMP non trovato o non valido.")
            return nil
        }
        return applyEdits(edits, to: image)
    }

    // --- AGGIUNTA: Funzione applyEdits
    func applyEdits(_ edits: LightroomEdit, to image: UIImage) -> UIImage? {
        let ciImage = CIImage(image: image)
        let context = CIContext()

        var outputImage = ciImage

        if let exposure = edits.exposure {
            let exposureFilter = CIFilter.exposureAdjust()
            exposureFilter.setValue(outputImage, forKey: kCIInputImageKey) // Use setValue
            exposureFilter.setValue(Float(exposure), forKey: kCIInputEVKey) // Set EV value
            outputImage = exposureFilter.outputImage
        }

        if edits.contrast != nil || edits.saturation != nil {
            let colorControls = CIFilter.colorControls()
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
            let tempAndTint = CIFilter.temperatureAndTint()
            tempAndTint.setValue(outputImage, forKey: kCIInputImageKey) // Use setValue
            tempAndTint.setValue(CIVector(x: CGFloat(temperature), y: CGFloat(tint)), forKey: "inputNeutral") // Set temperature and tint
            outputImage = tempAndTint.outputImage
        }

        if let vibrance = edits.vibrance {
            let vibranceFilter = CIFilter.vibrance()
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
            let exposureFilter = CIFilter.exposureAdjust()
            exposureFilter.setValue(outputImage, forKey: kCIInputImageKey)
            exposureFilter.setValue(Float(exposure), forKey: kCIInputEVKey)
            outputImage = exposureFilter.outputImage
        }

        if edits.contrast != nil || edits.saturation != nil {
            let colorControls = CIFilter.colorControls()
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
            let tempAndTint = CIFilter.temperatureAndTint()
            tempAndTint.setValue(outputImage, forKey: kCIInputImageKey)
            tempAndTint.setValue(CIVector(x: CGFloat(temperature), y: CGFloat(tint)), forKey: "inputNeutral")
            outputImage = tempAndTint.outputImage
        }

        if let vibrance = edits.vibrance {
            let vibranceFilter = CIFilter.vibrance()
            vibranceFilter.setValue(outputImage, forKey: kCIInputImageKey)
            vibranceFilter.setValue(Float(vibrance / 100), forKey: "inputAmount")
            outputImage = vibranceFilter.outputImage
        }

        // Apply grayscale adjustments only for black-and-white filters
        if currentXMP == "Ilford HP5", let bwMix = edits.bwMix {
            let monochromeFilter = CIFilter(name: "CIColorMonochrome")!
            monochromeFilter.setValue(outputImage, forKey: kCIInputImageKey)
            monochromeFilter.setValue(CIColor(red: 0.7, green: 0.7, blue: 0.7), forKey: "inputColor")
            monochromeFilter.setValue(1.0, forKey: "inputIntensity")
            outputImage = monochromeFilter.outputImage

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
        let grainAlpha = CGFloat(amount / 100.0 * 0.4) // <--- riduci qui (0.4 = max 40% opacità)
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
        
        let finalCIImage: CIImage
        if isApplyingLUT, let xmpURL = Bundle.main.url(forResource: currentXMP, withExtension: "xmp"),
           let edits = parseXMP(from: xmpURL) {
            finalCIImage = applyEditsToCIImage(edits, ciImage: ciImage) ?? ciImage
        } else {
            finalCIImage = ciImage
        }
        
        if let cgImage = ciContext.createCGImage(finalCIImage, from: finalCIImage.extent) {
            DispatchQueue.main.async {
                // Ruota la preview in portrait (verticale) e FLIPPA orizzontalmente per simulare la fotocamera iOS
                let image = UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
                // Flip orizzontale per preview (se serve, togli se non vuoi flip)
                self.cameraView.image = image
            }
        }
    }
    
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
              let uiImage = UIImage(data: photoData),
              let ciImage = CIImage(image: uiImage) else {
            print("❌ Errore convertendo la foto")
            return
        }
        
        var finalCIImage: CIImage = ciImage

        if isApplyingLUT,
           let xmpURL = Bundle.main.url(forResource: currentXMP, withExtension: "xmp"),
           let edits = parseXMP(from: xmpURL),
           let filtered = applyEditsToCIImage(edits, ciImage: ciImage) {
            finalCIImage = filtered
        }

        if let cgImage = ciContext.createCGImage(finalCIImage, from: finalCIImage.extent) {
            // Salva la foto in portrait (verticale)
            let finalUIImage = UIImage(cgImage: cgImage, scale: 1.0, orientation: .right)
            UIImageWriteToSavedPhotosAlbum(finalUIImage, nil, nil, nil)
            print("✅ Foto salvata!")
        } else {
            print("❌ Impossibile creare immagine finale")
        }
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
        filterCollectionView?.isHidden = false
        view.bringSubviewToFront(filterCollectionView!)
    }

    @objc func hideFilterBar() {
        filterCollectionView?.isHidden = true
    }

    @objc func toggleFilterBar() {
        guard let filterBar = filterCollectionView else { return }
        filterBar.isHidden.toggle()
        if !filterBar.isHidden {
            view.bringSubviewToFront(filterBar)
        }
    }
}

// MARK: - UICollectionViewDataSource & Delegate
extension ViewController: UICollectionViewDataSource, UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return availableXMPs.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "FilterCell", for: indexPath) as! FilterCell
        let filterName = availableXMPs[indexPath.item]
        cell.titleLabel.text = filterName

        if indexPath.item == 0 {
            // "Nessun filtro": mostra solo sampleImage senza filtro
            cell.imageView.image = UIImage(named: "sampleImage")
        } else if let sample = UIImage(named: "sampleImage"),
                  let xmpURL = Bundle.main.url(forResource: filterName, withExtension: "xmp"),
                  let edits = parseXMP(from: xmpURL),
                  let preview = applyEdits(edits, to: sample) {
            cell.imageView.image = preview
        } else {
            cell.imageView.image = UIImage(named: "sampleImage")
        }
        // Evidenzia il filtro attivo
        let isActive = (currentXMP == filterName) || (indexPath.item == 0 && !isApplyingLUT)
        cell.layer.borderWidth = isActive ? 2 : 0
        cell.layer.borderColor = UIColor.systemYellow.cgColor
        cell.layer.cornerRadius = 12
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        if indexPath.item == 0 {
            // Nessun filtro
            isApplyingLUT = false
        } else {
            currentXMP = availableXMPs[indexPath.item]
            isApplyingLUT = true
        }
        filterCollectionView?.reloadData()
        print("🔄 Filtro XMP selezionato: \(isApplyingLUT ? currentXMP : "nessuno")")
        // Aggiorna preview subito
        if let sampleBuffer = videoOutput?.connection(with: .video) {
            // Forza refresh preview: basta chiamare setNeedsDisplay o lasciare che arrivi il prossimo frame
        }
    }
}

// MARK: - FilterCell (custom cell per barra filtri)
class FilterCell: UICollectionViewCell {
    let imageView = UIImageView()
    let titleLabel = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 8
        imageView.frame = CGRect(x: 5, y: 5, width: frame.width-10, height: frame.width-10)
        addSubview(imageView)
        titleLabel.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        titleLabel.frame = CGRect(x: 0, y: frame.width, width: frame.width, height: 22)
        addSubview(titleLabel)
        backgroundColor = UIColor(white: 0.2, alpha: 1)
    }
    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - UIImagePickerControllerDelegate
extension ViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
        picker.dismiss(animated: true, completion: nil)
        
        guard let selectedImage = info[.originalImage] as? UIImage else {
            print("❌ Impossibile caricare l'immagine selezionata.")
            return
        }
        
        if let editedImage = applyXMPFilter(to: selectedImage) {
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

// MARK: - Custom CIFilter Adjustments
extension CIFilter {
    static func exposureAdjust() -> CIFilter {
        return CIFilter(name: "CIExposureAdjust")!
    }

    static func colorControls() -> CIFilter {
        return CIFilter(name: "CIColorControls")!
    }

    static func temperatureAndTint() -> CIFilter {
        return CIFilter(name: "CITemperatureAndTint")!
    }

    static func vibrance() -> CIFilter {
        return CIFilter(name: "CIVibrance")!
    }
}
