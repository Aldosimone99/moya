import UIKit
import AVFoundation
import Photos

class ViewController: UIViewController, AVCapturePhotoCaptureDelegate {
    
    var captureSession: AVCaptureSession!
    var photoOutput: AVCapturePhotoOutput!
    var previewLayer: AVCaptureVideoPreviewLayer!
    var currentCameraPosition: AVCaptureDevice.Position = .back // Posizione iniziale della fotocamera
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupCamera()
        setupLayout()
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
            previewLayer.frame = view.layer.bounds
            previewLayer.videoGravity = .resizeAspectFill
            view.layer.insertSublayer(previewLayer, at: 0)
            
            captureSession.commitConfiguration()
            captureSession.startRunning()
            
        } catch {
            print("Errore durante la configurazione della fotocamera: \(error)")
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
    }
    
    @objc func switchCamera() {
        // Cambia la posizione della fotocamera
        currentCameraPosition = (currentCameraPosition == .back) ? .front : .back
        
        // Ferma la sessione
        captureSession.stopRunning()
        captureSession.beginConfiguration()
        
        // Rimuovi tutti gli input
        if let currentInput = captureSession.inputs.first as? AVCaptureDeviceInput {
            captureSession.removeInput(currentInput)
        }
        
        // Aggiungi il nuovo input
        guard let newCamera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: currentCameraPosition) else {
            print("Impossibile trovare la fotocamera")
            return
        }
        
        do {
            let newInput = try AVCaptureDeviceInput(device: newCamera)
            if captureSession.canAddInput(newInput) {
                captureSession.addInput(newInput)
            }
        } catch {
            print("Errore durante il cambio della fotocamera: \(error)")
        }
        
        // Riavvia la sessione
        captureSession.commitConfiguration()
        captureSession.startRunning()
    }
    
@objc func capturePhoto() {
    let settings = AVCapturePhotoSettings()
    
    // Configura la priorità della qualità in base al massimo supportato
    if #available(iOS 13.0, *) {
        let maxQuality = photoOutput.maxPhotoQualityPrioritization
        settings.photoQualityPrioritization = maxQuality
        print("Priorità qualità impostata su: \(maxQuality.rawValue)")
    }
    
    settings.isAutoStillImageStabilizationEnabled = true // Abilita la stabilizzazione
    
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
        
        if let photoData = photo.fileDataRepresentation() {
            print("Foto catturata con successo")
            // Salva la foto nella libreria
            PHPhotoLibrary.requestAuthorization { status in
                if status == .authorized {
                    PHPhotoLibrary.shared().performChanges({
                        let options = PHAssetResourceCreationOptions()
                        let creationRequest = PHAssetCreationRequest.forAsset()
                        creationRequest.addResource(with: .photo, data: photoData, options: options)
                    }, completionHandler: { success, error in
                        if success {
                            print("Foto salvata con successo!")
                        } else {
                            print("Errore durante il salvataggio: \(String(describing: error))")
                        }
                    })
                }
            }
        }
    }
}