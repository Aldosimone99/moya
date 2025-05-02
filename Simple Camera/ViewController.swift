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
    var lutFilter: CIFilter?
    
    var isApplyingLUT = false  // 🔥 Stato: filtro attivo o no?
    
    // Nuovo menu per i filtri LUT disponibili
    enum LUTType: String, CaseIterable {
        case nessuno = "Nessuno"
        case invert = "Inverti"
        case Kodak400 = "Kodak400"
        case warm = "Warm"
        case Ektar = "Ektar"
    }

    var currentLUT: LUTType = .nessuno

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

    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = .black
        setupCamera()
        loadLUT(type: currentLUT)
        
        // Bottone per attivare/disattivare il filtro
        let toggleFilterButton = UIButton(type: .system)
        toggleFilterButton.frame = CGRect(x: 20, y: view.bounds.height - 100, width: 150, height: 50)
        toggleFilterButton.backgroundColor = .systemBlue
        toggleFilterButton.setTitle("Applica filtro", for: .normal)
        toggleFilterButton.setTitleColor(.white, for: .normal)
        toggleFilterButton.layer.cornerRadius = 10
        toggleFilterButton.addTarget(self, action: #selector(toggleFilter), for: .touchUpInside)
        view.addSubview(toggleFilterButton)
        
        // Bottone per cambiare filtro LUT
        let filterButton = UIButton(type: .system)
        filterButton.frame = CGRect(x: view.bounds.width - 170, y: view.bounds.height - 100, width: 150, height: 50)
        filterButton.backgroundColor = .systemGray
        filterButton.setTitle("Filtro: \(currentLUT.rawValue)", for: .normal)
        filterButton.setTitleColor(.white, for: .normal)
        filterButton.layer.cornerRadius = 10
        filterButton.addTarget(self, action: #selector(changeFilter), for: .touchUpInside)
        view.addSubview(filterButton)
        self.filterButton = filterButton // salva riferimento per aggiornare titolo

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
    
    // Riferimento al bottone filtro per aggiornare il titolo
    var filterButton: UIButton?

    // Cambia filtro LUT ciclicamente
    @objc func changeFilter() {
        let all = LUTType.allCases
        if let idx = all.firstIndex(of: currentLUT) {
            let nextIdx = (idx + 1) % all.count
            currentLUT = all[nextIdx]
        } else {
            currentLUT = .nessuno
        }
        filterButton?.setTitle("Filtro: \(currentLUT.rawValue)", for: .normal)
        loadLUT(type: currentLUT)
        print("🔄 Filtro selezionato: \(currentLUT.rawValue)")
    }

    // Carica LUT in base al tipo selezionato
    func loadLUT(type: LUTType) {
        if type == .nessuno {
            lutFilter = nil
            print("🚫 Nessun filtro LUT selezionato")
            return
        }
        let lutFileName: String
        switch type {
        case .invert:
            lutFileName = "InvertTest"
        case .warm:
            lutFileName = "warm"
        case .Kodak400:
            lutFileName = "kodak400"
        case .Ektar:
            lutFileName = "Try2"
        default:
            lutFileName = "try1"
        }
        guard let lutURL = Bundle.main.url(forResource: lutFileName, withExtension: "cube") else {
            print("⚠️ LUT file non trovato")
            lutFilter = nil
            return
        }

        do {
            let lutData = try Data(contentsOf: lutURL)
            guard let stringContent = String(data: lutData, encoding: .utf8) else {
                print("❌ Impossibile leggere il file LUT")
                lutFilter = nil
                return
            }

            var size = 0
            var rows = [String]()
            
            for line in stringContent.components(separatedBy: .newlines) {
                if line.starts(with: "LUT_3D_SIZE") {
                    if let s = Int(line.components(separatedBy: " ").last ?? "") {
                        size = s
                    }
                } else if !line.starts(with: "#") && !line.starts(with: "TITLE") && !line.isEmpty {
                    rows.append(line.trimmingCharacters(in: .whitespaces))
                }
            }

            guard size > 0 else {
                print("❌ Dimensione LUT non trovata o non valida")
                lutFilter = nil
                return
            }

            var floatValues = [SIMD3<Float>]()
            for row in rows {
                let comps = row
                    .split(whereSeparator: { $0.isWhitespace })
                    .compactMap { Float($0) }
                if comps.count == 3 {
                    floatValues.append(SIMD3(comps[0], comps[1], comps[2]))
                }
            }

            guard floatValues.count >= size * size * size else {
                print("❌ Numero di valori LUT errato")
                lutFilter = nil
                return
            }

            // Core Image expects Blue (fastest), then Green, then Red (slowest)
            var cubeData = [Float]()
            for r in 0..<size {
                for g in 0..<size {
                    for b in 0..<size {
                        let index = b + g * size + r * size * size
                        if index < floatValues.count {
                            let color = floatValues[index]
                            cubeData.append(contentsOf: [color.x, color.y, color.z, 1.0]) // RGBA, A=1.0
                        }
                    }
                }
            }

            guard cubeData.count == size * size * size * 4 else {
                print("❌ Dati LUT incompleti o errati")
                lutFilter = nil
                return
            }

            let data = Data(buffer: UnsafeBufferPointer(start: cubeData, count: cubeData.count))

            lutFilter = CIFilter(name: "CIColorCube")
            lutFilter?.setValue(size, forKey: "inputCubeDimension")
            lutFilter?.setValue(data, forKey: "inputCubeData")

            print("✅ LUT caricata correttamente con dimensione: \(size)")
        } catch {
            print("❌ Errore caricando LUT: \(error)")
            lutFilter = nil
        }
    }
    
func applyLUT(to image: CIImage) -> CIImage {
    guard let filter = lutFilter else {
        print("⚠️ Nessun filtro LUT caricato")
        return image
    }
    
    filter.setValue(image, forKey: kCIInputImageKey)
    let result = filter.outputImage
    
    if result == nil {
        print("❌ Il filtro LUT non ha prodotto alcun output!")
    } else {
        print("✅ Il filtro LUT ha prodotto un'immagine")
    }

    return result ?? image
}
    
    // MARK: - Delegate frame live
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        
        let finalCIImage: CIImage
        if isApplyingLUT {
            finalCIImage = applyLUT(to: ciImage)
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
    
    @objc func toggleFilter(_ sender: UIButton) {
        isApplyingLUT.toggle()
        let newTitle = isApplyingLUT ? "Filtro Attivo" : "Senza Filtro"
        sender.setTitle(newTitle, for: .normal)
        print(isApplyingLUT ? "🎨 Filtro applicato!" : "🚫 Filtro rimosso.")
    }
    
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
        
        let finalCIImage: CIImage
        
        if isApplyingLUT {
            finalCIImage = applyLUT(to: ciImage)
        } else {
            finalCIImage = ciImage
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
}
