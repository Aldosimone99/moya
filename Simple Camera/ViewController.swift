import UIKit
import AVFoundation
import Photos
import CoreImage
import CoreImage.CIFilterBuiltins

class ViewController: UIViewController, AVCapturePhotoCaptureDelegate {
    
    var captureSession: AVCaptureSession!
    var photoOutput: AVCapturePhotoOutput!
    var previewLayer: AVCaptureVideoPreviewLayer!
    var currentCameraPosition: AVCaptureDevice.Position = .back // Posizione iniziale della fotocamera
    var currentZoomFactor: CGFloat = 1.0
    var minZoomFactor: CGFloat = 1.0
    var maxZoomFactor: CGFloat = 5.0
    var lastExposureTargetBias: Float = 0.0
    var minExposureBias: Float = 0.0
    var maxExposureBias: Float = 0.0
    var zoomIndicator: UILabel!
    var exposureIndicator: UIStackView!
    var exposureValueLabel: UILabel!
    var exposureHideTimer: Timer?
    var zoomHideTimer: Timer?
    var focusIndicator: UIView!
    var cameraButtons: [UIButton] = []
    var availableDevices: [AVCaptureDevice] = []
    var availableDeviceLabels: [String] = []
    var selectedDeviceIndex: Int = 0
    var ciContext: CIContext! = CIContext()
    var currentLUTFilter: CIFilter?
    var lutNames: [String] = ["None", "Portra800", "TestRedBoost"] // Aggiunto "TestRedBoost"
    var lutFilters: [String: CIFilter] = [:]
    var selectedLUTName: String = "None"
    var lastPreviewCIImage: CIImage?

    // Dichiarazione della proprietà previewImageView
    var previewImageView: UIImageView!

    override func viewDidLoad() {
        super.viewDidLoad()
        setupAvailableDevices()
        setupCamera()
        setupLayout()
        setupGestures()
        setupZoomIndicator()
        setupExposureIndicator()
        setupFocusIndicator()
        setupCameraSelectionButtons()
        loadLUTFilters()
        debugLUTLoading(named: "Portra800") // Test the Portra800 LUT
        
        if let lutPath = Bundle.main.url(forResource: "TestRedBoost", withExtension: "cube") {
            print("✅ LUT trovato: \(lutPath)")
        } else {
            print("❌ LUT NON trovato nel bundle!")
        }
    }
    
    func loadLUTFilters() {
        lutFilters["None"] = nil
        for name in lutNames where name != "None" {
            if let filter = createLUTFilter(named: name) {
                lutFilters[name] = filter
            }
        }
    }
    
    func createLUTFilter(named name: String) -> CIFilter? {
        guard let filter = lutFilterFromCubeFile(named: name) else {
            print("Errore: impossibile creare il filtro LUT per \(name)")
            return nil
        }
        return filter
    }

    func lutFilterFromCubeFile(named name: String) -> CIFilter? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "cube"),
              let data = try? Data(contentsOf: url) else {
            print("Errore: file LUT '\(name)' non trovato o non leggibile.")
            return nil
        }
        return lutFilterFromCubeData(data)
    }

    func lutFilterFromCubeData(_ data: Data) -> CIFilter? {
        guard let content = String(data: data, encoding: .utf8) else {
            print("Errore: impossibile leggere i dati del file LUT.")
            return nil
        }
        
        let lines = content.components(separatedBy: .newlines)
        
        var floatData = [Float]()
        var dimension = 0
        
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#") || trimmed.isEmpty {
                continue
            }
            if trimmed.uppercased().hasPrefix("LUT_3D_SIZE") {
                // Leggi LUT_3D_SIZE
                let parts = trimmed.split(separator: " ")
                if parts.count >= 2, let size = Int(parts[1]) {
                    dimension = size
                }
            } else if trimmed.uppercased().contains("DOMAIN") {
                // Ignora DOMAIN_MIN/DOMAIN_MAX
                continue
            } else {
                // Leggi valori RGB
                let comps = trimmed.split(separator: " ").compactMap { Float($0) }
                if comps.count == 3 {
                    floatData.append(contentsOf: comps)
                }
            }
        }
        
        guard dimension > 0 else {
            print("Errore: LUT_3D_SIZE non trovato.")
            return nil
        }
        
        guard floatData.count == dimension * dimension * dimension * 3 else {
            print("Errore: dati LUT non corretti. Previsti \(dimension*dimension*dimension*3), trovati \(floatData.count).")
            return nil
        }
        
        let cubeData = floatData.withUnsafeBufferPointer { Data(buffer: $0) }
        
        let filter = CIFilter(name: "CIColorCube")
        filter?.setValue(dimension, forKey: "inputCubeDimension")
        filter?.setValue(cubeData, forKey: "inputCubeData")
        return filter
    }
    
    func applyCurrentLUT(to image: CIImage) -> CIImage {
        guard let filter = currentLUTFilter else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        return filter.outputImage ?? image
    }
    
    func selectLUT(named name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "cube") else {
            print("❌ Errore: file LUT '\(name).cube' non trovato nel bundle.")
            return
        }
        
        do {
            let data = try Data(contentsOf: url)
            if let filter = lutFilterFromCubeData(data) {
                currentLUTFilter = filter
                print("✅ LUT '\(name)' caricato correttamente.")
            } else {
                print("❌ Errore: impossibile creare filtro da LUT '\(name)'.")
            }
        } catch {
            print("❌ Errore caricamento file LUT: \(error)")
        }
    }
    
    func setupCamera() {
        captureSession = AVCaptureSession()
        captureSession.beginConfiguration()
        captureSession.sessionPreset = .photo
        
        guard let videoDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: currentCameraPosition) else {
            print("Impossibile trovare la fotocamera")
            return
        }
        
        do {
            let videoInput = try AVCaptureDeviceInput(device: videoDevice)
            if captureSession.canAddInput(videoInput) {
                captureSession.addInput(videoInput)
            }
            
            photoOutput = AVCapturePhotoOutput()
            if captureSession.canAddOutput(photoOutput) {
                captureSession.addOutput(photoOutput)
            }
            
            previewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
            // Calcola il frame 4:3 spostato più in alto
            let screenWidth = view.bounds.width
            let previewHeight = screenWidth * 4.0 / 3.0
            // Sposta la preview più in alto di 80pt rispetto al centro
            let yOffset = max((view.bounds.height - previewHeight) / 2.0 - 80, 0)
            previewLayer.frame = CGRect(x: 0, y: yOffset, width: screenWidth, height: previewHeight)
            previewLayer.videoGravity = .resizeAspectFill
            view.layer.insertSublayer(previewLayer, at: 0)

            // Aggiungi bande nere sopra e sotto se necessario
            if yOffset > 0 {
                let topBar = UIView(frame: CGRect(x: 0, y: 0, width: screenWidth, height: yOffset))
                topBar.backgroundColor = .black
                topBar.isUserInteractionEnabled = false
                view.addSubview(topBar)
                let bottomBar = UIView(frame: CGRect(x: 0, y: yOffset + previewHeight, width: screenWidth, height: yOffset))
                bottomBar.backgroundColor = .black
                bottomBar.isUserInteractionEnabled = false
                view.addSubview(bottomBar)
            }
            
            // Imposta i limiti di zoom e esposizione
            minZoomFactor = videoDevice.minAvailableVideoZoomFactor
            maxZoomFactor = min(videoDevice.maxAvailableVideoZoomFactor, 5.0)
            currentZoomFactor = 1.0
            minExposureBias = videoDevice.minExposureTargetBias
            maxExposureBias = videoDevice.maxExposureTargetBias
            lastExposureTargetBias = videoDevice.exposureTargetBias
            
            captureSession.commitConfiguration()
            captureSession.startRunning()
            
        } catch {
            print("Errore durante la configurazione della fotocamera: \(error)")
            return
        }
        
        // --- AGGIUNGI: Preview con filtro LUT ---
        // Sostituisci la previewLayer con una CIImageView per mostrare la preview filtrata
        // oppure usa un AVCaptureVideoDataOutput per processare i frame in tempo reale.
        // Qui un esempio base con AVCaptureVideoDataOutput:

        // Dopo aver configurato previewLayer:
        // Rimuovi previewLayer, aggiungi previewImageView sopra
        if previewImageView == nil {
            previewImageView = UIImageView(frame: previewLayer.frame)
            previewImageView.contentMode = .scaleAspectFill
            view.addSubview(previewImageView)
            view.bringSubviewToFront(previewImageView)
        } else {
            previewImageView.frame = previewLayer.frame
        }
        // Output video per filtrare i frame
        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "videoQueue"))
        if captureSession.canAddOutput(videoOutput) {
            captureSession.addOutput(videoOutput)
        }
    }
    
    func setupLayout() {
        // Pulsante per scattare foto
        let captureButton = UIButton(type: .custom)
        captureButton.backgroundColor = .white
        captureButton.layer.cornerRadius = 35
        captureButton.layer.borderWidth = 5
        captureButton.layer.borderColor = UIColor.lightGray.cgColor
        captureButton.translatesAutoresizingMaskIntoConstraints = false
        captureButton.addTarget(self, action: #selector(capturePhoto), for: .touchUpInside)
        view.addSubview(captureButton)
        
        NSLayoutConstraint.activate([
            captureButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            captureButton.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -50),
            captureButton.widthAnchor.constraint(equalToConstant: 70),
            captureButton.heightAnchor.constraint(equalToConstant: 70)
        ])
        
        // Pulsante per cambiare fotocamera
        let switchCameraButton = UIButton(type: .system)
        switchCameraButton.setImage(UIImage(systemName: "camera.rotate"), for: .normal)
        switchCameraButton.tintColor = .white
        switchCameraButton.translatesAutoresizingMaskIntoConstraints = false
        switchCameraButton.addTarget(self, action: #selector(switchCamera), for: .touchUpInside)
        view.addSubview(switchCameraButton)
        
        NSLayoutConstraint.activate([
            switchCameraButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            switchCameraButton.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -50),
            switchCameraButton.widthAnchor.constraint(equalToConstant: 50),
            switchCameraButton.heightAnchor.constraint(equalToConstant: 50)
        ])
        
        // Pulsante galleria in basso a sinistra
        let galleryButton = UIButton(type: .system)
        galleryButton.setImage(UIImage(systemName: "photo.on.rectangle"), for: .normal)
        galleryButton.tintColor = .white
        galleryButton.translatesAutoresizingMaskIntoConstraints = false
        galleryButton.addTarget(self, action: #selector(openAppGallery), for: .touchUpInside)
        view.addSubview(galleryButton)

        NSLayoutConstraint.activate([
            galleryButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            galleryButton.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -50),
            galleryButton.widthAnchor.constraint(equalToConstant: 50),
            galleryButton.heightAnchor.constraint(equalToConstant: 50)
        ])

        // Bottone per selezionare il filtro LUT
        let lutButton = UIButton(type: .system)
        lutButton.setTitle("Filtro", for: .normal)
        lutButton.setTitleColor(.white, for: .normal)
        lutButton.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        lutButton.layer.cornerRadius = 16
        lutButton.translatesAutoresizingMaskIntoConstraints = false
        lutButton.addTarget(self, action: #selector(showLUTSelection), for: .touchUpInside)
        view.addSubview(lutButton)

        NSLayoutConstraint.activate([
            lutButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            lutButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            lutButton.widthAnchor.constraint(equalToConstant: 70),
            lutButton.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    func setupGestures() {
        // Pinch per zoom
        let pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        view.addGestureRecognizer(pinchGesture)
        // Pan verticale per esposizione
        let panGesture = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        panGesture.maximumNumberOfTouches = 1
        view.addGestureRecognizer(panGesture)
        // Tap per focus ed esposizione (touch to focus)
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTapToFocus(_:)))
        view.addGestureRecognizer(tapGesture)
        // Salva il tapGesture per uso successivo
        self.previewTapGesture = tapGesture
    }

    // Salva il riferimento al tapGesture
    private var previewTapGesture: UITapGestureRecognizer? {
        get { objc_getAssociatedObject(self, &AssociatedKeys.previewTapGesture) as? UITapGestureRecognizer }
        set { objc_setAssociatedObject(self, &AssociatedKeys.previewTapGesture, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
    }

    // Calcola il frame della preview (usato anche per il controllo dei tocchi)
    private func previewFrame() -> CGRect {
        let screenWidth = view.bounds.width
        let previewHeight = screenWidth * 4.0 / 3.0
        let yOffset = max((view.bounds.height - previewHeight) / 2.0 - 80, 0)
        return CGRect(x: 0, y: yOffset, width: screenWidth, height: previewHeight)
    }

    func setupZoomIndicator() {
        zoomIndicator = UILabel()
        zoomIndicator.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        zoomIndicator.textColor = .white
        zoomIndicator.font = UIFont.boldSystemFont(ofSize: 22)
        zoomIndicator.textAlignment = .center
        zoomIndicator.layer.cornerRadius = 30
        zoomIndicator.layer.masksToBounds = true
        zoomIndicator.alpha = 0
        zoomIndicator.frame = CGRect(x: (view.bounds.width-60)/2, y: view.bounds.height/2-100, width: 60, height: 60)
        view.addSubview(zoomIndicator)
    }

    func setupExposureIndicator() {
        let bar = UIView()
        bar.backgroundColor = UIColor.yellow.withAlphaComponent(0.7)
        bar.layer.cornerRadius = 3
        bar.translatesAutoresizingMaskIntoConstraints = false
        bar.widthAnchor.constraint(equalToConstant: 6).isActive = true
        bar.heightAnchor.constraint(equalToConstant: 80).isActive = true

        // Icona sole gialla
        let sunIcon = UIImageView(image: UIImage(systemName: "sun.max.fill"))
        sunIcon.tintColor = .yellow
        sunIcon.contentMode = .scaleAspectFit
        sunIcon.translatesAutoresizingMaskIntoConstraints = false
        sunIcon.widthAnchor.constraint(equalToConstant: 18).isActive = true
        sunIcon.heightAnchor.constraint(equalToConstant: 18).isActive = true

        exposureValueLabel = UILabel()
        exposureValueLabel.textColor = .yellow
        exposureValueLabel.font = UIFont.boldSystemFont(ofSize: 16)
        exposureValueLabel.textAlignment = .center
        exposureValueLabel.backgroundColor = .clear
        exposureValueLabel.translatesAutoresizingMaskIntoConstraints = false

        let valueStack = UIStackView(arrangedSubviews: [sunIcon, exposureValueLabel])
        valueStack.axis = .horizontal
        valueStack.alignment = .center
        valueStack.spacing = 4
        valueStack.translatesAutoresizingMaskIntoConstraints = false

        exposureIndicator = UIStackView(arrangedSubviews: [bar, valueStack])
        exposureIndicator.axis = .vertical
        exposureIndicator.alignment = .center
        exposureIndicator.spacing = 8
        exposureIndicator.translatesAutoresizingMaskIntoConstraints = false
        exposureIndicator.alpha = 0
        view.addSubview(exposureIndicator)

        NSLayoutConstraint.activate([
            exposureIndicator.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            exposureIndicator.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -30)
        ])
    }

    func setupFocusIndicator() {
        focusIndicator = UIView(frame: CGRect(x: 0, y: 0, width: 80, height: 80))
        focusIndicator.layer.borderColor = UIColor.yellow.cgColor
        focusIndicator.layer.borderWidth = 2
        focusIndicator.backgroundColor = UIColor.clear
        focusIndicator.layer.cornerRadius = 8
        focusIndicator.alpha = 0
        view.addSubview(focusIndicator)
    }

    func setupAvailableDevices() {
        // Trova solo ultra-wide e wide angle per la posizione corrente
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera],
            mediaType: .video,
            position: currentCameraPosition
        )
        availableDevices = discovery.devices
        availableDeviceLabels = availableDevices.map { device in
            switch device.deviceType {
            case .builtInUltraWideCamera: return "0.5x"
            case .builtInWideAngleCamera: return "1x"
            default: return device.localizedName
            }
        }
        // Imposta la camera principale come selezionata di default
        selectedDeviceIndex = availableDevices.firstIndex(where: { $0.deviceType == .builtInWideAngleCamera }) ?? 0
    }

    func setupCameraSelectionButtons() {
        // Rimuovi eventuali pulsanti precedenti
        for btn in cameraButtons { btn.removeFromSuperview() }
        cameraButtons.removeAll()

        guard availableDevices.count > 1 else { return }

        // Ordina: prima 1x poi 0.5x (wide, poi ultra-wide)
        var indices: [Int] = []
        if let wideIdx = availableDevices.firstIndex(where: { $0.deviceType == .builtInWideAngleCamera }) {
            indices.append(wideIdx)
        }
        if let ultraIdx = availableDevices.firstIndex(where: { $0.deviceType == .builtInUltraWideCamera }) {
            indices.append(ultraIdx)
        }

        // Crea una pillola (UISegmentedControl style)
        let pillView = UIView()
        pillView.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        pillView.layer.cornerRadius = 22
        pillView.translatesAutoresizingMaskIntoConstraints = false
        pillView.clipsToBounds = true

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 0
        stack.alignment = .fill
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false

        for (segIdx, devIdx) in indices.enumerated() {
            let label = availableDeviceLabels[devIdx]
            let btn = UIButton(type: .system)
            btn.setTitle(label, for: .normal)
            btn.setTitleColor(devIdx == selectedDeviceIndex ? .black : .white, for: .normal)
            btn.titleLabel?.font = UIFont.boldSystemFont(ofSize: 18)
            btn.backgroundColor = devIdx == selectedDeviceIndex ? UIColor.yellow : UIColor.clear
            btn.tag = devIdx
            btn.addTarget(self, action: #selector(selectCameraDevice(_:)), for: .touchUpInside)
            stack.addArrangedSubview(btn)
            cameraButtons.append(btn)
        }

        pillView.addSubview(stack)
        view.addSubview(pillView)

        NSLayoutConstraint.activate([
            pillView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            pillView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -140),
            pillView.heightAnchor.constraint(equalToConstant: 44),
            pillView.widthAnchor.constraint(equalToConstant: 120),

            stack.leadingAnchor.constraint(equalTo: pillView.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: pillView.trailingAnchor),
            stack.topAnchor.constraint(equalTo: pillView.topAnchor),
            stack.bottomAnchor.constraint(equalTo: pillView.bottomAnchor)
        ])
    }

    func showZoomIndicator(_ value: CGFloat) {
        zoomIndicator.text = String(format: "%.1fx", value)
        zoomIndicator.alpha = 1
        zoomHideTimer?.invalidate()
        zoomHideTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: false) { [weak self] _ in
            UIView.animate(withDuration: 0.3) {
                self?.zoomIndicator.alpha = 0
            }
        }
    }

    func showExposureIndicator(_ value: Float) {
        exposureValueLabel.text = String(format: "%+.1f", value)
        exposureIndicator.alpha = 1
        exposureHideTimer?.invalidate()
        exposureHideTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: false) { [weak self] _ in
            UIView.animate(withDuration: 0.3) {
                self?.exposureIndicator.alpha = 0
            }
        }
    }

    func showFocusIndicator(at point: CGPoint) {
        focusIndicator.center = point
        focusIndicator.transform = CGAffineTransform(scaleX: 1.5, y: 1.5)
        focusIndicator.alpha = 1
        UIView.animate(withDuration: 0.3, animations: {
            self.focusIndicator.transform = CGAffineTransform.identity
        }) { _ in
            UIView.animate(withDuration: 0.3, delay: 0.7, options: [], animations: {
                self.focusIndicator.alpha = 0
            }, completion: nil)
        }
    }

    @objc func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else { return }
        if gesture.state == .began || gesture.state == .changed {
            let newZoomFactor = min(max(currentZoomFactor * gesture.scale, minZoomFactor), maxZoomFactor)
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = newZoomFactor
                device.unlockForConfiguration()
                currentZoomFactor = newZoomFactor
                showZoomIndicator(currentZoomFactor)
            } catch {
                print("Errore durante lo zoom: \(error)")
            }
        }
        if gesture.state == .ended {
            gesture.scale = 1.0
        }
    }
    
    @objc func handlePan(_ gesture: UIPanGestureRecognizer) {
        let point = gesture.location(in: view)
        // Consenti la regolazione esposizione solo se il pan parte dalla preview
        if gesture.state == .began && !previewFrame().contains(point) {
            gesture.isEnabled = false
            gesture.isEnabled = true
            return
        }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else { return }
        let translation = gesture.translation(in: view)
        let delta = Float(-translation.y / 200) // Più swipe, più cambia
        let newBias = min(max(lastExposureTargetBias + delta, minExposureBias), maxExposureBias)
        if gesture.state == .began || gesture.state == .changed {
            do {
                try device.lockForConfiguration()
                device.setExposureTargetBias(newBias) { _ in }
                device.unlockForConfiguration()
                showExposureIndicator(newBias)
            } catch {
                print("Errore durante la regolazione dell'esposizione: \(error)")
            }
        }
        if gesture.state == .ended {
            lastExposureTargetBias = newBias
        }
    }

    @objc func handleTapToFocus(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: view)
        // Consenti il focus/esposizione solo se il tap è dentro la preview
        if !previewFrame().contains(point) {
            return
        }
        guard availableDevices.indices.contains(selectedDeviceIndex) else { return }
        let device = availableDevices[selectedDeviceIndex]
        guard let previewLayer = self.previewLayer else { return }
        let focusPoint = previewLayer.captureDevicePointConverted(fromLayerPoint: point)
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
            device.unlockForConfiguration()
        } catch {
            print("Errore durante il focus: \(error)")
        }
        showFocusIndicator(at: point)
    }
    
    @objc func switchCamera() {
        // Cambia la posizione della fotocamera
        currentCameraPosition = (currentCameraPosition == .back) ? .front : .back

        // Aggiorna i device disponibili e i pulsanti
        setupAvailableDevices()
        setupCameraSelectionButtons()

        // Ferma la sessione
        captureSession.stopRunning()
        captureSession.beginConfiguration()

        // Rimuovi tutti gli input
        for input in captureSession.inputs {
            captureSession.removeInput(input)
        }

        // Aggiungi il nuovo input (default: primo device della nuova posizione)
        guard let newCamera = availableDevices.first else {
            print("Impossibile trovare la fotocamera")
            return
        }

        do {
            let newInput = try AVCaptureDeviceInput(device: newCamera)
            if captureSession.canAddInput(newInput) {
                captureSession.addInput(newInput)
            }
            selectedDeviceIndex = 0
        } catch {
            print("Errore durante il cambio della fotocamera: \(error)")
        }

        // Riavvia la sessione
        captureSession.commitConfiguration()
        captureSession.startRunning()
    }

    @objc func selectCameraDevice(_ sender: UIButton) {
        let index = sender.tag
        guard index < availableDevices.count else { return }
        selectedDeviceIndex = index
        // Aggiorna i colori dei pulsanti stile switch
        for (i, btn) in cameraButtons.enumerated() {
            let isSelected = btn.tag == selectedDeviceIndex
            btn.setTitleColor(isSelected ? .black : .white, for: .normal)
            btn.backgroundColor = isSelected ? UIColor.yellow : UIColor.clear
        }
        animateCameraSwitchTransition {
            self.switchToDevice(at: index)
        }
    }

    func animateCameraSwitchTransition(completion: @escaping () -> Void) {
        // Applica un blur temporaneo sull'intera previewLayer, con animazione più lenta
        guard let previewLayer = self.previewLayer else { completion(); return }
        let blurView = UIVisualEffectView(effect: nil)
        blurView.frame = previewLayer.frame
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(blurView)
        view.bringSubviewToFront(blurView)
        // Fase 1: blur in (più lento)
        UIView.animate(withDuration: 0.35, delay: 0, options: [.curveEaseIn], animations: {
            blurView.effect = UIBlurEffect(style: .light)
        }, completion: { _ in
            // Cambia camera durante il blur pieno
            completion()
            // Fase 2: blur out (più lento)
            UIView.animate(withDuration: 0.45, delay: 0.10, options: [.curveEaseOut], animations: {
                blurView.effect = nil
            }, completion: { _ in
                blurView.removeFromSuperview()
            })
        })
    }

    func switchToDevice(at index: Int) {
        guard index < availableDevices.count else { return }
        let device = availableDevices[index]
        captureSession.beginConfiguration()
        // Rimuovi tutti gli input
        for input in captureSession.inputs {
            captureSession.removeInput(input)
        }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            if captureSession.canAddInput(input) {
                captureSession.addInput(input)
            }
            currentCameraPosition = device.position
        } catch {
            print("Errore durante il cambio della telecamera: \(error)")
        }
        captureSession.commitConfiguration()
    }
    
    @objc func capturePhoto() {
        let settings = AVCapturePhotoSettings()
        
        // Configura la priorità della qualità in base al massimo supportato
        if #available(iOS 13.0, *) {
            let maxQuality = photoOutput.maxPhotoQualityPrioritization
            settings.photoQualityPrioritization = maxQuality
            print("Priorità qualità impostata su: \(maxQuality.rawValue)")
        }
        
        settings.isAutoStillImageStabilizationEnabled = false // Disabilita la stabilizzazione (evita post-processing)
        settings.isHighResolutionPhotoEnabled = false // Disabilita l'elaborazione HR
        if #available(iOS 11.0, *) {
            settings.embeddedThumbnailPhotoFormat = nil // Nessun thumbnail embedded
        }
        if #available(iOS 13.0, *) {
            settings.isAutoVirtualDeviceFusionEnabled = false // Disabilita fusion multi-camera
        }
        if #available(iOS 14.0, *) {
            settings.isAutoRedEyeReductionEnabled = false // Disabilita riduzione occhi rossi
        }
        
        // Aggiungi animazione di flash
        animateFlash()
        
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    func animateFlash() {
        let flashView = UIView(frame: view.frame)
        flashView.backgroundColor = UIColor.white
        flashView.alpha = 0.0
        view.addSubview(flashView)
        
        UIView.animate(withDuration: 0.1, animations: {
            flashView.alpha = 1.0
        }) { _ in
            UIView.animate(withDuration: 0.1, animations: {
                flashView.alpha = 0.0
            }) { _ in
                flashView.removeFromSuperview()
            }
        }
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error = error {
            print("Errore durante l'elaborazione della foto: \(error)")
            return
        }

        if let photoData = photo.fileDataRepresentation(),
           let uiImage = UIImage(data: photoData) {
            // Convert UIImage to CIImage
            if let ciImage = CIImage(image: uiImage) {
                let filteredImage = applyCurrentLUT(to: ciImage)
                // Convert filtered CIImage back to UIImage
                let context = CIContext()
                if let cgImage = context.createCGImage(filteredImage, from: filteredImage.extent) {
                    let finalImage = UIImage(cgImage: cgImage)
                    UIImageWriteToSavedPhotosAlbum(finalImage, nil, nil, nil)
                    print("✅ Foto filtrata salvata con successo!")
                } else {
                    print("❌ Errore durante la conversione dell'immagine filtrata.")
                }
            } else {
                print("❌ Errore creando CIImage dalla foto")
            }
        }
    }

    @objc func openAppGallery() {
        let galleryVC = AppGalleryViewController()
        galleryVC.modalPresentationStyle = .fullScreen
        present(galleryVC, animated: true, completion: nil)
    }

    @objc func showLUTSelection() {
        let alert = UIAlertController(title: "Seleziona filtro", message: nil, preferredStyle: .actionSheet)
        for name in lutNames {
            alert.addAction(UIAlertAction(title: name, style: .default, handler: { [weak self] _ in
                self?.selectLUT(named: name)
            }))
        }
        alert.addAction(UIAlertAction(title: "Annulla", style: .cancel, handler: nil))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = self.view
            popover.sourceRect = CGRect(x: self.view.bounds.width - 40, y: 60, width: 1, height: 1)
        }
        present(alert, animated: true, completion: nil)
    }

    private func debugLUTLoading(named name: String) {
        if let filter = lutFilterFromCubeFile(named: name) {
            print("LUT '\(name)' caricato correttamente.")
        } else {
            print("Errore nel caricamento del LUT '\(name)'.")
        }
    }
}

private struct AssociatedKeys {
    static var previewTapGesture = "previewTapGesture"
    // ...other keys...
}

extension ViewController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        var ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        
        // Apply LUT filter to the live preview
        if let filter = currentLUTFilter {
            filter.setValue(ciImage, forKey: kCIInputImageKey)
            if let outputImage = filter.outputImage {
                ciImage = outputImage
            }
        }
        
        // Display the filtered image in the preview
        DispatchQueue.global(qos: .userInitiated).async {
            if let cgImage = self.ciContext.createCGImage(ciImage, from: ciImage.extent) {
                DispatchQueue.main.async {
                    self.previewImageView.image = UIImage(cgImage: cgImage)
                }
            }
        }
    }
}