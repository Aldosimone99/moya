import UIKit
import AVFoundation
import Photos
import SwiftUI
import CoreImage

class CameraViewController: UIViewController, AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate {
    
    // MARK: - Properties
    
    // Camera setup
    private var captureSession: AVCaptureSession!
    private var stillImageOutput: AVCapturePhotoOutput!
    private var videoPreviewLayer: AVCaptureVideoPreviewLayer!
    private var videoDataOutput: AVCaptureVideoDataOutput!
    private var context = CIContext()
    
    // UI Elements
    private var cameraView: UIView!
    private var shutterButton: UIButton!
    private var flipCameraButton: UIButton!
    private var flashButton: UIButton!
    private var filterToggleButton: UIButton!
    private var closeButton: UIButton!
    
    // Filtri e gestione filtri utilizzando FiltersBarManager
    private var filtersBarHostingController: UIHostingController<AnyView>?
    private var selectedFilterIndex = 0
    private var isApplyingLUT = false
    private var currentXMP = "Normale"
    
    // Flash mode
    private var currentFlashMode: AVCaptureDevice.FlashMode = .off
    
    // Delegate per comunicare con HomeViewController
    weak var delegate: CameraViewControllerDelegate?
    
    // Current camera position
    private var currentCameraPosition: AVCaptureDevice.Position = .back
    
    // MARK: - Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupCamera()
        
        // Setup della barra filtri utilizzando FiltersBarManager
        setupFiltersBarWithManager()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        if captureSession?.isRunning == false {
            DispatchQueue.global(qos: .userInitiated).async {
                self.captureSession.startRunning()
            }
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        if captureSession?.isRunning == true {
            DispatchQueue.global(qos: .userInitiated).async {
                self.captureSession.stopRunning()
            }
        }
    }
    
    // MARK: - UI Setup
    
    private func setupUI() {
        view.backgroundColor = .black
        
        // Camera view
        cameraView = UIView()
        cameraView.backgroundColor = .black
        cameraView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cameraView)
        
        // Shutter button
        shutterButton = UIButton(type: .system)
        shutterButton.setImage(UIImage(systemName: "circle", withConfiguration: UIImage.SymbolConfiguration(pointSize: 70, weight: .thin)), for: .normal)
        shutterButton.tintColor = .white
        shutterButton.addTarget(self, action: #selector(shutterButtonTapped), for: .touchUpInside)
        shutterButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(shutterButton)
        
        // Close button
        closeButton = UIButton(type: .system)
        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.tintColor = .white
        closeButton.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        closeButton.layer.cornerRadius = 20
        closeButton.addTarget(self, action: #selector(closeButtonTapped), for: .touchUpInside)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(closeButton)
        
        // Flip camera button
        flipCameraButton = UIButton(type: .system)
        flipCameraButton.setImage(UIImage(systemName: "camera.rotate"), for: .normal)
        flipCameraButton.tintColor = .white
        flipCameraButton.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        flipCameraButton.layer.cornerRadius = 20
        flipCameraButton.addTarget(self, action: #selector(flipCameraButtonTapped), for: .touchUpInside)
        flipCameraButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(flipCameraButton)
        
        // Flash button
        flashButton = UIButton(type: .system)
        flashButton.setImage(UIImage(systemName: "bolt.slash"), for: .normal)
        flashButton.tintColor = .white
        flashButton.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        flashButton.layer.cornerRadius = 20
        flashButton.addTarget(self, action: #selector(flashButtonTapped), for: .touchUpInside)
        flashButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(flashButton)
        
        // Filter toggle button
        filterToggleButton = UIButton(type: .system)
        filterToggleButton.setImage(UIImage(systemName: "camera.filters"), for: .normal)
        filterToggleButton.tintColor = .white
        filterToggleButton.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        filterToggleButton.layer.cornerRadius = 20
        filterToggleButton.addTarget(self, action: #selector(filterToggleButtonTapped), for: .touchUpInside)
        filterToggleButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(filterToggleButton)
        
        // Constraints
        NSLayoutConstraint.activate([
            cameraView.topAnchor.constraint(equalTo: view.topAnchor),
            cameraView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            cameraView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            cameraView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            
            shutterButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            shutterButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -30),
            shutterButton.widthAnchor.constraint(equalToConstant: 80),
            shutterButton.heightAnchor.constraint(equalToConstant: 80),
            
            closeButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            closeButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            closeButton.widthAnchor.constraint(equalToConstant: 40),
            closeButton.heightAnchor.constraint(equalToConstant: 40),
            
            flipCameraButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            flipCameraButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            flipCameraButton.widthAnchor.constraint(equalToConstant: 40),
            flipCameraButton.heightAnchor.constraint(equalToConstant: 40),
            
            flashButton.topAnchor.constraint(equalTo: flipCameraButton.bottomAnchor, constant: 10),
            flashButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            flashButton.widthAnchor.constraint(equalToConstant: 40),
            flashButton.heightAnchor.constraint(equalToConstant: 40),
            
            filterToggleButton.topAnchor.constraint(equalTo: flashButton.bottomAnchor, constant: 10),
            filterToggleButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            filterToggleButton.widthAnchor.constraint(equalToConstant: 40),
            filterToggleButton.heightAnchor.constraint(equalToConstant: 40)
        ])
    }
    
    // MARK: - Camera Setup
    
    private func setupCamera() {
        captureSession = AVCaptureSession()
        captureSession.sessionPreset = .photo
        
        guard let backCamera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            print("Unable to access back camera!")
            return
        }
        
        do {
            let input = try AVCaptureDeviceInput(device: backCamera)
            
            stillImageOutput = AVCapturePhotoOutput()
            videoDataOutput = AVCaptureVideoDataOutput()
            videoDataOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "videoQueue"))
            
            if captureSession.canAddInput(input) && captureSession.canAddOutput(stillImageOutput) && captureSession.canAddOutput(videoDataOutput) {
                captureSession.addInput(input)
                captureSession.addOutput(stillImageOutput)
                captureSession.addOutput(videoDataOutput)
                
                setupLivePreview()
            }
        } catch let error {
            print("Error Unable to initialize back camera: \(error.localizedDescription)")
        }
    }
    
    private func setupLivePreview() {
        videoPreviewLayer = AVCaptureVideoPreviewLayer(session: captureSession)
        videoPreviewLayer.videoGravity = .resizeAspectFill
        videoPreviewLayer.connection?.videoOrientation = .portrait
        cameraView.layer.addSublayer(videoPreviewLayer)
        
        DispatchQueue.global(qos: .userInitiated).async {
            self.captureSession.startRunning()
            
            DispatchQueue.main.async {
                self.videoPreviewLayer.frame = self.cameraView.bounds
            }
        }
    }
    
    // MARK: - Actions
    
    @objc private func shutterButtonTapped() {
        let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
        settings.flashMode = currentFlashMode
        stillImageOutput.capturePhoto(with: settings, delegate: self)
        
        // Feedback visivo
        let flashView = UIView(frame: view.bounds)
        flashView.backgroundColor = UIColor.white
        view.addSubview(flashView)
        
        UIView.animate(withDuration: 0.1, animations: {
            flashView.alpha = 0
        }) { _ in
            flashView.removeFromSuperview()
        }
        
        // Feedback tattile
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
    }
    
    @objc private func closeButtonTapped() {
        dismiss(animated: true)
    }
    
    @objc private func flipCameraButtonTapped() {
        captureSession.beginConfiguration()
        
        // Remove current input
        if let currentInput = captureSession.inputs.first as? AVCaptureDeviceInput {
            captureSession.removeInput(currentInput)
        }
        
        // Switch camera position
        currentCameraPosition = (currentCameraPosition == .back) ? .front : .back
        
        // Add new input
        guard let newCamera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: currentCameraPosition) else {
            captureSession.commitConfiguration()
            return
        }
        
        do {
            let newInput = try AVCaptureDeviceInput(device: newCamera)
            if captureSession.canAddInput(newInput) {
                captureSession.addInput(newInput)
            }
        } catch {
            print("Error switching camera: \(error)")
        }
        
        captureSession.commitConfiguration()
    }
    
    @objc private func flashButtonTapped() {
        switch currentFlashMode {
        case .off:
            currentFlashMode = .on
            flashButton.setImage(UIImage(systemName: "bolt"), for: .normal)
        case .on:
            currentFlashMode = .auto
            flashButton.setImage(UIImage(systemName: "bolt.badge.a"), for: .normal)
        case .auto:
            currentFlashMode = .off
            flashButton.setImage(UIImage(systemName: "bolt.slash"), for: .normal)
        @unknown default:
            currentFlashMode = .off
            flashButton.setImage(UIImage(systemName: "bolt.slash"), for: .normal)
        }
    }
    
    @objc private func filterToggleButtonTapped() {
        guard let filterBar = filtersBarHostingController?.view else { return }
        filterBar.isHidden.toggle()
    }
    
    // MARK: - Filter Setup using FiltersBarManager
    
    private func setupFiltersBarWithManager() {
        filtersBarHostingController = FiltersBarManager.shared.setupFiltersBarHostingController(
            in: self,
            selectedIndex: Binding(
                get: { self.selectedFilterIndex },
                set: { self.selectedFilterIndex = $0 }
            ),
            onFilterSelected: { [weak self] idx in self?.applyFilter(at: idx) }
        )
        
        // Posiziona la barra dei filtri
        if let hostingController = filtersBarHostingController {
            FiltersBarManager.shared.addConstraints(to: hostingController, in: self)
        }
    }
    
    private func applyFilter(at index: Int) {
        let filters = FiltersBarManager.shared.cubeFilters
        guard index < filters.count else { return }
        
        let filterName = filters[index]
        selectedFilterIndex = index
        
        switch filterName {
        case "Normale":
            isApplyingLUT = false
        case "Kodak Ektar":
            isApplyingLUT = KodakEktarFilter.shared.isCUBEFileAvailable
        case "KodakGold200":
            isApplyingLUT = KodakGoldFilter.shared.isCUBEFileAvailable
        case "KodakPortra400":
            isApplyingLUT = KodakPortra400Filter.shared.isCUBEFileAvailable
        case "KodakPortra800":
            isApplyingLUT = KodakPortra800Filter.shared.isCUBEFileAvailable
        case "CineStill800T":
            isApplyingLUT = CineStill800TFilter.shared.isCUBEFileAvailable
        case "Ilford HP5":
            isApplyingLUT = IlfordHP5Filter.shared.isCUBEFileAvailable
        case "LomoChrome 92":
            isApplyingLUT = LomoChrome92Filter.shared.isCUBEFileAvailable
        case "Fuji Velvia":
            isApplyingLUT = FujiVelviaFilter.shared.isCUBEFileAvailable
        default:
            isApplyingLUT = false
        }
        currentXMP = filterName
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    
    // MARK: - AVCaptureVideoDataOutputSampleBufferDelegate
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard isApplyingLUT else { return }
        
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        
        var filteredImage = ciImage
        
        // Converto CIImage in UIImage prima di passarlo ai filtri
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return }
        let uiImage = UIImage(cgImage: cgImage)
        
        // Apply selected filter
        var filteredUIImage: UIImage? = nil
        switch currentXMP {
        case "Kodak Ektar":
            filteredUIImage = KodakEktarFilter.shared.applyKodakEktar(to: uiImage)
        case "KodakGold200":
            filteredUIImage = KodakGoldFilter.shared.applyKodakGold(to: uiImage)
        case "KodakPortra400":
            filteredUIImage = KodakPortra400Filter.shared.applyKodakPortra400(to: uiImage)
        case "KodakPortra800":
            filteredUIImage = KodakPortra800Filter.shared.applyKodakPortra800(to: uiImage)
        case "CineStill800T":
            filteredUIImage = CineStill800TFilter.shared.applyCineStill800T(to: uiImage)
        case "Ilford HP5":
            filteredUIImage = IlfordHP5Filter.shared.applyIlfordHP5(to: uiImage)
        case "LomoChrome 92":
            filteredUIImage = LomoChrome92Filter.shared.applyLomoChrome92(to: uiImage)
        case "Fuji Velvia":
            filteredUIImage = FujiVelviaFilter.shared.applyFujiVelvia(to: uiImage)
        default:
            break
        }
        
        // Se abbiamo un'immagine filtrata, convertila di nuovo in CIImage per il preview
        if let filtered = filteredUIImage, let cgFiltered = filtered.cgImage {
            filteredImage = CIImage(cgImage: cgFiltered)
        }
        
        // Update preview layer
        DispatchQueue.main.async {
            self.videoPreviewLayer.contents = self.context.createCGImage(filteredImage, from: filteredImage.extent)
        }
    }
    
    // MARK: - AVCapturePhotoCaptureDelegate
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let imageData = photo.fileDataRepresentation() else { return }
        
        var finalImage = UIImage(data: imageData)!
        
        // Apply filter to captured image if needed
        if isApplyingLUT && currentXMP != "Normale" {
            var filteredUIImage: UIImage? = nil
            
            switch currentXMP {
            case "Kodak Ektar":
                filteredUIImage = KodakEktarFilter.shared.applyKodakEktar(to: finalImage)
            case "KodakGold200":
                filteredUIImage = KodakGoldFilter.shared.applyKodakGold(to: finalImage)
            case "KodakPortra400":
                filteredUIImage = KodakPortra400Filter.shared.applyKodakPortra400(to: finalImage)
            case "KodakPortra800":
                filteredUIImage = KodakPortra800Filter.shared.applyKodakPortra800(to: finalImage)
            case "CineStill800T":
                filteredUIImage = CineStill800TFilter.shared.applyCineStill800T(to: finalImage)
            case "Ilford HP5":
                filteredUIImage = IlfordHP5Filter.shared.applyIlfordHP5(to: finalImage)
            case "LomoChrome 92":
                filteredUIImage = LomoChrome92Filter.shared.applyLomoChrome92(to: finalImage)
            case "Fuji Velvia":
                filteredUIImage = FujiVelviaFilter.shared.applyFujiVelvia(to: finalImage)
            default:
                break
            }
            
            if let filtered = filteredUIImage {
                finalImage = filtered
            }
        }
        
        // Notify delegate
        delegate?.didCaptureImage(finalImage)
        
        // Dismiss camera
        dismiss(animated: true)
    }
}

// MARK: - Delegate Protocol

protocol CameraViewControllerDelegate: AnyObject {
    func didCaptureImage(_ image: UIImage)
}
