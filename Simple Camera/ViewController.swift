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
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = .black
        setupCamera()
        loadLUT()
        
        // Bottone per attivare/disattivare il filtro
        let toggleFilterButton = UIButton(type: .system)
        toggleFilterButton.frame = CGRect(x: 20, y: view.bounds.height - 100, width: 150, height: 50)
        toggleFilterButton.backgroundColor = .systemBlue
        toggleFilterButton.setTitle("Applica filtro", for: .normal)
        toggleFilterButton.setTitleColor(.white, for: .normal)
        toggleFilterButton.layer.cornerRadius = 10
        toggleFilterButton.addTarget(self, action: #selector(toggleFilter), for: .touchUpInside)
        view.addSubview(toggleFilterButton)
        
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
    }
    
    func setupCamera() {
        captureSession = AVCaptureSession()
        captureSession.sessionPreset = .photo
        
        guard let backCamera = AVCaptureDevice.default(for: .video) else {
            print("⚠️ No camera available")
            return
        }
        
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
    
func loadLUT() {
    guard let lutURL = Bundle.main.url(forResource: "try1", withExtension: "cube") else {
        print("⚠️ LUT file non trovato")
        return
    }

    do {
        let lutData = try Data(contentsOf: lutURL)
        guard let stringContent = String(data: lutData, encoding: .utf8) else {
            print("❌ Impossibile leggere il file LUT")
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
                rows.append(line)
            }
        }

        guard size > 0 else {
            print("❌ Dimensione LUT non trovata o non valida")
            return
        }

        var floatValues = [SIMD3<Float>]()
        for row in rows {
            let comps = row.split(separator: " ").compactMap { Float($0) }
            if comps.count == 3 {
                floatValues.append(SIMD3(comps[0], comps[1], comps[2]))
            }
        }

        guard floatValues.count == size * size * size else {
            print("❌ Numero di valori LUT errato")
            return
        }

        // Core Image expects Blue (fastest), then Green, then Red (slowest)
        var cubeData = [Float]()
        for r in 0..<size {
            for g in 0..<size {
                for b in 0..<size {
                    let index = b + g * size + r * size * size
                    let color = floatValues[index]
                    cubeData.append(contentsOf: [color.x, color.y, color.z, 1.0]) // RGBA, A=1.0
                }
            }
        }

        guard cubeData.count == size * size * size * 4 else {
            print("❌ Dati LUT incompleti o errati")
            return
        }

        // Debug: print first few LUT entries
        print("LUT sample:", cubeData.prefix(16))

        let data = Data(buffer: UnsafeBufferPointer(start: cubeData, count: cubeData.count))

        lutFilter = CIFilter(name: "CIColorCube")
        lutFilter?.setValue(size, forKey: "inputCubeDimension")
        lutFilter?.setValue(data, forKey: "inputCubeData")

        print("✅ LUT caricata correttamente con dimensione: \(size)")
    } catch {
        print("❌ Errore caricando LUT: \(error)")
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
    
    @objc func capturePhoto() {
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
}
