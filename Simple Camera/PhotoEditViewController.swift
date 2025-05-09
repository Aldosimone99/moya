import UIKit
import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

class PhotoEditViewController: UIViewController {
    
    // MARK: - Properties
    
    private var originalImage: UIImage
    private var currentImage: UIImage
    private var imageView: UIImageView!
    private var filtersBarController: UIHostingController<FiltersBarView>?
    private var toolsBarController: UIHostingController<ToolsBarView>?
    private var applyButton: UIButton!
    private var cancelButton: UIButton!
    
    // Segmented control per la selezione della modalità di editing
    private var editModeSegmentedControl: UISegmentedControl!
    
    // Crop view controller per il ritaglio
    private var cropViewController: UIViewController?
    private var cropImageView: UIImageView?
    private var cropOverlayView: UIView?
    private var cropGridView: UIView?
    private var isCropping: Bool = false
    
    // Stato dell'editing
    enum EditMode: Int {
        case crop = 0
        case filters = 1
        case tools = 2
    }
    
    private var currentEditMode: EditMode = .filters
    
    // Context per l'elaborazione delle immagini
    private let context = CIContext()
    
    // Dizionario che mappa nomi completi dei filtri alle loro abbreviazioni per la UI
    private let filterAbbreviations: [String: String] = [
        "Nessun filtro": "Originale",
        "KodakPortra800": "KP800",
        "Kodak Ektar": "K.Ektar",
        "KodakGold200": "KG200",
        "KodakPortra400": "KP400",
        "Kodak Sunset": "K.Sunset",
        "CineStill400D": "CS400D",
        "CineStill800T": "CS800T",
        "CineStill800T2": "CS800T2",
        "Film Base Preset": "FilmBase",
        "Fuji Superia 400 Base": "FS400B",
        "Fuji Superia 400 Color": "FS400C",
        "Ilford HP5": "HP5",
        "Ilford OrthoPlus": "Ortho+",
        "Ilford SFX200": "SFX200",
        "LomoChrome 92": "LC92",
        "LomoChrome Metropolis": "LCMetro",
        "LomoChrome MetropolisCold": "LCMetroC"
    ]
    
    // Parametri di editing
    private var exposureValue: Float = 0.0
    private var contrastValue: Float = 0.0
    private var saturationValue: Float = 0.0
    private var sharpnessValue: Float = 0.0
    private var grainAmountValue: Float = 0.0
    
    // Filtri disponibili - usiamo la stessa logica di CameraViewController
    private let availableFilters: [String] = {
        // Lista non ordinata di tutti i filtri disponibili
        let allFilters = [
            "KodakPortra800",
            "Kodak Ektar",
            "KodakGold200",
            "KodakPortra400",
            "Kodak Sunset",
            "CineStill400D",
            "CineStill800T",
            "CineStill800T2",
            "Film Base Preset",
            "Fuji Superia 400 Base",
            "Fuji Superia 400 Color",
            "Ilford HP5",
            "Ilford OrthoPlus",
            "Ilford SFX200",
            "LomoChrome 92",
            "LomoChrome Metropolis",
            "LomoChrome MetropolisCold"
        ]
        
        // Ordina alfabeticamente tutti i filtri
        let sortedFilters = allFilters.sorted()
        
        // Aggiungi "Nessun filtro" come primo elemento
        var finalFilters = ["Nessun filtro"]
        finalFilters.append(contentsOf: sortedFilters)
        
        return finalFilters
    }()
    
    private var selectedFilterIndex = 0
    private var currentXMP: String = "Nessun filtro" // Default: nessun filtro
    
    // Callback per salvare l'immagine modificata
    var onImageEdited: ((UIImage) -> Void)?
    
    // Add property for tracking low-quality preview mode
    private var isLowQualityPreviewMode = false
    
    // Add property to cache the base image for faster adjustments
    private var baseImageForAdjustment: CIImage?
    
    // Add property to store original image orientation
    private var originalImageOrientation: UIImage.Orientation = .up
    
    // Add more properties for optimization
    private let thumbnailSize = CGSize(width: 800, height: 600) // Smaller size for processing
    private var processingQueue = DispatchQueue(label: "com.editPhoto.processingQueue", qos: .userInteractive)
    private var isCurrentlyProcessing = false
    
    // MARK: - Initialization
    
    init(image: UIImage) {
        // Normalize the image orientation at the very beginning
        if image.imageOrientation != .up {
            // Create a normalized version of the image with .up orientation
            UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
            image.draw(in: CGRect(origin: .zero, size: image.size))
            if let normalizedImage = UIGraphicsGetImageFromCurrentImageContext() {
                self.originalImage = normalizedImage
                self.currentImage = normalizedImage
            } else {
                self.originalImage = image
                self.currentImage = image
            }
            UIGraphicsEndImageContext()
        } else {
            self.originalImage = image
            self.currentImage = image
        }
        
        // Store the original orientation for reference
        self.originalImageOrientation = image.imageOrientation
        
        // Pre-cache a CIImage version for faster processing
        if let cgImage = self.originalImage.cgImage {
            self.baseImageForAdjustment = CIImage(cgImage: cgImage)
        }
        
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }
    
    // MARK: - UI Setup
    
    private func setupUI() {
        // Configura lo sfondo
        view.backgroundColor = MOYAColors.background
        
        // Configura l'ImageView
        setupImageView()
        
        // Configura il segmented control per le modalità di modifica
        setupSegmentedControl()
        
        // Configura i pulsanti principali
        setupButtons()
        
        // Configura la barra dei filtri (nascosta inizialmente se non è la modalità selezionata)
        setupFiltersBar()
        
        // Configura la barra degli strumenti (nascosta inizialmente se non è la modalità selezionata)
        setupToolsBar()
        
        // Mostra l'UI appropriata per la modalità corrente
        updateUIForCurrentMode()
    }
    
    private func setupImageView() {
        // Crea il contenitore per l'immagine
        imageView = UIImageView(image: currentImage)
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(imageView)
        
        // Posiziona l'imageView
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 60), // Spazio per il segmented control
            imageView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            imageView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            // Lascia spazio in basso per i controlli
            imageView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -150)
        ])
    }
    
    private func setupSegmentedControl() {
        // Crea il segmented control
        editModeSegmentedControl = UISegmentedControl(items: ["Ritaglia", "Filtri", "Strumenti"])
        editModeSegmentedControl.selectedSegmentIndex = currentEditMode.rawValue
        editModeSegmentedControl.backgroundColor = MOYAColors.texture
        editModeSegmentedControl.selectedSegmentTintColor = MOYAColors.uiElements
        editModeSegmentedControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        editModeSegmentedControl.setTitleTextAttributes([.foregroundColor: MOYAColors.uiElements], for: .normal)
        editModeSegmentedControl.addTarget(self, action: #selector(editModeChanged(_:)), for: .valueChanged)
        editModeSegmentedControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(editModeSegmentedControl)
        
        // Posiziona il segmented control
        NSLayoutConstraint.activate([
            editModeSegmentedControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            editModeSegmentedControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            editModeSegmentedControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40),
            editModeSegmentedControl.heightAnchor.constraint(equalToConstant: 40)
        ])
    }
    
    private func setupButtons() {
        // Configura il pulsante Annulla
        cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla", for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        cancelButton.setTitleColor(MOYAColors.uiElements, for: .normal)
        cancelButton.backgroundColor = MOYAColors.texture
        cancelButton.layer.cornerRadius = 10
        cancelButton.addTarget(self, action: #selector(cancelButtonTapped), for: .touchUpInside)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cancelButton)
        
        // Configura il pulsante Applica
        applyButton = UIButton(type: .system)
        applyButton.setTitle("Applica", for: .normal)
        applyButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        applyButton.setTitleColor(.white, for: .normal)
        applyButton.backgroundColor = MOYAColors.uiElements
        applyButton.layer.cornerRadius = 10
        applyButton.addTarget(self, action: #selector(applyButtonTapped), for: .touchUpInside)
        applyButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(applyButton)
        
        // Posiziona i pulsanti
        NSLayoutConstraint.activate([
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            cancelButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            cancelButton.widthAnchor.constraint(equalToConstant: 100),
            cancelButton.heightAnchor.constraint(equalToConstant: 44),
            
            applyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            applyButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            applyButton.widthAnchor.constraint(equalToConstant: 100),
            applyButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
    
    // MARK: - Edit Mode Management
    
    @objc private func editModeChanged(_ sender: UISegmentedControl) {
        guard let newMode = EditMode(rawValue: sender.selectedSegmentIndex) else { return }
        currentEditMode = newMode
        updateUIForCurrentMode()
    }
    
    private func updateUIForCurrentMode() {
        // Nascondi tutti i controlli specifici
        filtersBarController?.view.isHidden = true
        toolsBarController?.view.isHidden = true
        hideCropControls()
        
        // Mostra i controlli appropriati per la modalità corrente
        switch currentEditMode {
        case .crop:
            showCropControls()
        case .filters:
            filtersBarController?.view.isHidden = false
        case .tools:
            toolsBarController?.view.isHidden = false
        }
    }
    
    // MARK: - Crop Mode
    
    private func setupCropControls() {
        // Crea un overlay per il ritaglio
        cropOverlayView = UIView(frame: imageView.bounds)
        cropOverlayView?.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        cropOverlayView?.isUserInteractionEnabled = true
        cropOverlayView?.isHidden = true
        
        // Aggiungi gesti pan e pinch per il ritaglio
        let panGesture = UIPanGestureRecognizer(target: self, action: #selector(handleCropPan(_:)))
        cropOverlayView?.addGestureRecognizer(panGesture)
        
        // Aggiungi la vista di ritaglio sopra l'immagine
        if let cropOverlay = cropOverlayView {
            imageView.addSubview(cropOverlay)
        }
        
        // Vista per la griglia di ritaglio
        cropGridView = UIView(frame: CGRect(x: 50, y: 50, width: 200, height: 200))
        cropGridView?.layer.borderColor = UIColor.white.cgColor
        cropGridView?.layer.borderWidth = 1.0
        cropGridView?.backgroundColor = .clear
        cropGridView?.isHidden = true
        
        // Aggiungi la griglia all'overlay
        if let gridView = cropGridView, let overlayView = cropOverlayView {
            overlayView.addSubview(gridView)
        }
    }
    
    private func showCropControls() {
        if cropOverlayView == nil {
            setupCropControls()
        }
        
        cropOverlayView?.isHidden = false
        cropGridView?.isHidden = false
        isCropping = true
    }
    
    private func hideCropControls() {
        cropOverlayView?.isHidden = true
        cropGridView?.isHidden = true
        isCropping = false
    }
    
    @objc private func handleCropPan(_ gesture: UIPanGestureRecognizer) {
        guard let gridView = cropGridView else { return }
        
        switch gesture.state {
        case .began:
            // Salva la posizione iniziale
            break
        case .changed:
            // Sposta la griglia di ritaglio
            let translation = gesture.translation(in: imageView)
            gridView.center = CGPoint(
                x: gridView.center.x + translation.x,
                y: gridView.center.y + translation.y
            )
            gesture.setTranslation(.zero, in: imageView)
        case .ended:
            // Applica il ritaglio
            break
        default:
            break
        }
    }
    
    private func applyCrop() {
        guard let gridView = cropGridView, isCropping else { return }
        
        // Converti le coordinate della griglia nel sistema di coordinate dell'immagine
        let cropRect = gridView.frame
        
        // Da qui, dovresti convertire cropRect nelle coordinate dell'immagine
        // e ritagliare l'immagine
        
        // Per ora, diamo solo feedback che il ritaglio è stato applicato
        let feedbackGenerator = UIImpactFeedbackGenerator(style: .medium)
        feedbackGenerator.impactOccurred()
    }
    
    // MARK: - Filters Mode
    
    private func setupFiltersBar() {
        // Genera le anteprime dei filtri
        let filterPreviews = generateFilterPreviews()
        
        // Crea la vista SwiftUI per la barra dei filtri
        let filtersBarView = FiltersBarView(
            filters: availableFilters,
            abbreviations: filterAbbreviations,
            filterPreviews: filterPreviews,
            selectedIndex: selectedFilterIndex,
            onFilterSelected: { [weak self] index in
                self?.applyFilter(at: index)
            }
        )
        
        // Crea l'hosting controller per la vista SwiftUI
        let hostingController = UIHostingController(rootView: filtersBarView)
        filtersBarController = hostingController
        
        // Configura l'hosting controller
        hostingController.view.backgroundColor = .clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true // Nascosto inizialmente
        
        // Aggiungi alla gerarchia delle view
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Posiziona la barra dei filtri
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: cancelButton.topAnchor, constant: -20),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
    }
    
    // MARK: - Tools Mode
    
    private func setupToolsBar() {
        // Crea la vista SwiftUI per la barra degli strumenti
        let toolsBarView = ToolsBarView(
            exposureValue: Binding<Float>(
                get: { self.exposureValue },
                set: { self.applyExposureAdjustment($0) }
            ),
            contrastValue: Binding<Float>(
                get: { self.contrastValue },
                set: { self.applyContrastAdjustment($0) }
            ),
            saturationValue: Binding<Float>(
                get: { self.saturationValue },
                set: { self.applySaturationAdjustment($0) }
            ),
            sharpnessValue: Binding<Float>(
                get: { self.sharpnessValue },
                set: { self.applySharpnessAdjustment($0) }
            ),
            grainValue: Binding<Float>(
                get: { self.grainAmountValue },
                set: { self.applyGrainAdjustment($0) }
            ),
            // Passaggio aggiuntivo per fine-drag, quando l'utente rilascia lo slider
            onExposureChanged: { [weak self] value in
                self?.applyAllAdjustments()
            },
            onContrastChanged: { [weak self] value in
                self?.applyAllAdjustments()
            },
            onSaturationChanged: { [weak self] value in
                self?.applyAllAdjustments()
            },
            onSharpnessChanged: { [weak self] value in
                self?.applyAllAdjustments()
            },
            onGrainChanged: { [weak self] value in
                self?.applyAllAdjustments()
            }
        )
        
        // Crea l'hosting controller per la vista SwiftUI
        let hostingController = UIHostingController(rootView: toolsBarView)
        toolsBarController = hostingController
        
        // Configura l'hosting controller
        hostingController.view.backgroundColor = .clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true // Nascosto inizialmente
        
        // Aggiungi alla gerarchia delle view
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Posiziona la barra degli strumenti - altezza ridotta da 180 a 100
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: cancelButton.topAnchor, constant: -20),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100) // Modificato a 100 come la barra dei filtri
        ])
    }
    
    // Aggiorna questi metodi per applicare le modifiche in tempo reale sull'immagine
    // Aggiunto debouncing per evitare che l'immagine "impazzisca"
    private func applyExposureAdjustment(_ value: Float) {
        // Solo se il valore è diverso, per evitare operazioni inutili
        if exposureValue != value {
            exposureValue = value
            debouncedApplyAdjustments()
        }
    }
    
    private func applyContrastAdjustment(_ value: Float) {
        if contrastValue != value {
            contrastValue = value
            debouncedApplyAdjustments()
        }
    }
    
    private func applySaturationAdjustment(_ value: Float) {
        if saturationValue != value {
            saturationValue = value
            debouncedApplyAdjustments()
        }
    }
    
    private func applySharpnessAdjustment(_ value: Float) {
        if sharpnessValue != value {
            sharpnessValue = value
            debouncedApplyAdjustments()
        }
    }
    
    private func applyGrainAdjustment(_ value: Float) {
        if grainAmountValue != value {
            grainAmountValue = value
            debouncedApplyAdjustments()
        }
    }
    
    // Timer per implementare il debouncing delle modifiche
    private var adjustmentTimer: Timer?
    
    // Metodo per applicare le modifiche con debounce
    private func debouncedApplyAdjustments() {
        // Mostra una versione a bassa qualità immediatamente per feedback
        showLowQualityPreview()
        
        // Annulla il timer precedente se esiste
        adjustmentTimer?.invalidate()
        
        // Crea un nuovo timer che applicherà le modifiche dopo un breve ritardo
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in
            self?.applyAllAdjustments()
        }
    }
    
    // Mostra una versione a bassa qualità dell'immagine durante l'editing
    private func showLowQualityPreview() {
        // Skip if we're already processing to avoid overloading
        if isCurrentlyProcessing {
            return
        }
        
        isCurrentlyProcessing = true
        isLowQualityPreviewMode = true
        
        // Process in background with low quality for immediate feedback
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let self = self else { return }
            
            // Use the pre-cached base image
            let inputImage = self.baseImageForAdjustment ?? CIImage(image: self.originalImage)
            
            if let inputImage = inputImage {
                // Apply quick adjustments
                var processedImage = inputImage
                
                // Apply basic adjustments only (minimized for speed)
                if self.exposureValue != 0 {
                    let filter = CIFilter(name: "CIExposureAdjust")
                    filter?.setValue(processedImage, forKey: kCIInputImageKey)
                    filter?.setValue(self.exposureValue, forKey: kCIInputEVKey)
                    if let output = filter?.outputImage {
                        processedImage = output
                    }
                }
                
                if self.contrastValue != 0 || self.saturationValue != 0 {
                    let filter = CIFilter(name: "CIColorControls")
                    filter?.setValue(processedImage, forKey: kCIInputImageKey)
                    if self.contrastValue != 0 {
                        filter?.setValue(1.0 + self.contrastValue, forKey: kCIInputContrastKey)
                    }
                    if self.saturationValue != 0 {
                        filter?.setValue(1.0 + self.saturationValue, forKey: kCIInputSaturationKey)
                    }
                    if let output = filter?.outputImage {
                        processedImage = output
                    }
                }
                
                // Convert to UIImage with consistent orientation
                let tempContext = CIContext(options: [.priorityRequestLow: true])
                if let cgImage = tempContext.createCGImage(processedImage, from: processedImage.extent) {
                    let previewImage = UIImage(cgImage: cgImage, scale: self.originalImage.scale, orientation: .up)
                    
                    // Update UI on main thread
                    DispatchQueue.main.async {
                        self.imageView.image = previewImage
                        self.isCurrentlyProcessing = false
                    }
                } else {
                    self.isCurrentlyProcessing = false
                }
            } else {
                self.isCurrentlyProcessing = false
            }
        }
    }
    
    // Add the missing applyAllAdjustments method with improved stability
    private func applyAllAdjustments() {
        // Flag that we want high quality now
        isLowQualityPreviewMode = false
        
        // Cancel any in-progress fast adjustments
        isCurrentlyProcessing = true
        
        // Process high-quality adjustment in background
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            // Start with the original image - always using the same base
            let baseImage = self.originalImage
            
            // Debug output
            self.checkImageOrientation(baseImage, message: "Original image before adjustments")
            
            // Apply adjustments with original orientation preserved
            if let adjustedImage = self.applyManualAdjustments(to: baseImage) {
                // Debug output
                self.checkImageOrientation(adjustedImage, message: "After applying adjustments")
                
                // Update UI on main thread
                DispatchQueue.main.async {
                    self.currentImage = adjustedImage
                    
                    // Use a transition to smooth the update
                    UIView.transition(with: self.imageView,
                                     duration: 0.2,
                                     options: .transitionCrossDissolve,
                                     animations: { self.imageView.image = adjustedImage },
                                     completion: nil)
                    
                    self.isCurrentlyProcessing = false
                    
                    // Debug output
                    self.checkImageOrientation(self.imageView.image!, message: "Image in UIImageView")
                }
            } else {
                self.isCurrentlyProcessing = false
            }
        }
    }
    
    // New faster adjustment method for slider movement
    private func applyFastAdjustment() {
        // Skip if we're already processing to avoid overloading
        if isCurrentlyProcessing {
            return
        }
        
        isCurrentlyProcessing = true
        
        // Process adjustments in background with maximum priority
        processingQueue.async { [weak self] in
            guard let self = self else {
                self?.isCurrentlyProcessing = false
                return
            }
            
            // Use extremely downsized image for slider movement
            let thumbnail = self.createThumbnail(from: self.originalImage, size: self.thumbnailSize)
            
            // Apply adjustments to thumbnail
            if let adjustedImage = self.applyFastManualAdjustments(to: thumbnail, skipExpensiveEffects: true) {
                // Update UI immediately
                DispatchQueue.main.async {
                    self.imageView.image = adjustedImage
                    self.isCurrentlyProcessing = false
                }
            } else {
                self.isCurrentlyProcessing = false
            }
        }
    }
    
    // Helper method to create a properly oriented thumbnail
    private func createThumbnail(from image: UIImage, size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            // Draw the image respecting its orientation
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
    
    // Fast manual adjustments with options to skip expensive operations
    private func applyFastManualAdjustments(to image: UIImage, skipExpensiveEffects: Bool) -> UIImage? {
        // Create a new CIImage ensuring we handle orientation correctly
        var ciImage: CIImage?
        if let cgImage = image.cgImage {
            ciImage = CIImage(cgImage: cgImage)
            
            // Explicitly set the image extent to match the original image dimensions
            // This prevents aspect ratio distortion
            if let currentCIImage = ciImage {
                let originalSize = image.size
                let newExtent = CGRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height)
                ciImage = currentCIImage.cropped(to: newExtent)
            }
        } else {
            // Fallback - try creating directly, but be aware it might not handle orientation
            ciImage = CIImage(image: image)
        }
        
        guard let outputImage = ciImage else { return nil }
        
        var processedImage = outputImage
        
        // Simplified adjustments for speed
        let contextOptions: [CIContextOption: Any] = [.priorityRequestLow: true]
        let tempContext = CIContext(options: contextOptions)
        
        // Apply basic adjustments
        if exposureValue != 0 {
            let filter = CIFilter(name: "CIExposureAdjust")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            filter?.setValue(exposureValue, forKey: kCIInputEVKey)
            if let output = filter?.outputImage {
                processedImage = output
            }
        }
        
        if contrastValue != 0 || saturationValue != 0 {
            let filter = CIFilter(name: "CIColorControls")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            if contrastValue != 0 {
                filter?.setValue(1.0 + contrastValue, forKey: kCIInputContrastKey)
            }
            if saturationValue != 0 {
                filter?.setValue(1.0 + saturationValue, forKey: kCIInputSaturationKey)
            }
            if let output = filter?.outputImage {
                processedImage = output
            }
        }
        
        // Skip expensive effects during fast preview
        if !skipExpensiveEffects {
            if sharpnessValue > 0 {
                let filter = CIFilter(name: "CISharpenLuminance")
                filter?.setValue(processedImage, forKey: kCIInputImageKey)
                filter?.setValue(sharpnessValue * 0.5, forKey: kCIInputSharpnessKey)
                if let output = filter?.outputImage {
                    processedImage = output
                }
            }
            
            if grainAmountValue > 0 {
                processedImage = applyGrain(to: processedImage, amount: Double(grainAmountValue * 10), size: 40, frequency: 50)
            }
        }
        
        // Create the final image with proper size and orientation
        if let cgImage = tempContext.createCGImage(processedImage, from: processedImage.extent) {
            // Use the original image's size and scale when creating the new UIImage
            // This ensures the aspect ratio is preserved
            let finalImage = UIImage(cgImage: cgImage, scale: image.scale, orientation: .up)
            return finalImage
        }
        
        return nil
    }
    
    // Optimize manual adjustments for better performance
    private func applyManualAdjustments(to image: UIImage) -> UIImage? {
        // Usa sempre la stessa immagine base pre-elaborata se disponibile
        var processedImage: CIImage
        if let baseImage = baseImageForAdjustment {
            processedImage = baseImage
        } else {
            // Create a new CIImage ensuring we handle orientation correctly
            guard let cgImage = image.cgImage else { return nil }
            let ciImage = CIImage(cgImage: cgImage)
            
            // Explicitly set the image extent to match the original image dimensions
            let originalSize = image.size
            let newExtent = CGRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height)
            processedImage = ciImage.cropped(to: newExtent)
        }
        
        // Apply all adjustments
        // Exposure
        if exposureValue != 0 {
            let filter = CIFilter(name: "CIExposureAdjust")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            filter?.setValue(exposureValue, forKey: kCIInputEVKey)
            if let output = filter?.outputImage {
                processedImage = output
            }
        }
        
        // Color controls
        if contrastValue != 0 || saturationValue != 0 {
            let filter = CIFilter(name: "CIColorControls")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            if contrastValue != 0 {
                filter?.setValue(1.0 + contrastValue, forKey: kCIInputContrastKey)
            }
            if saturationValue != 0 {
                filter?.setValue(1.0 + saturationValue, forKey: kCIInputSaturationKey)
            }
            if let output = filter?.outputImage {
                processedImage = output
            }
        }
        
        // Sharpness
        if sharpnessValue > 0 {
            let filter = CIFilter(name: "CISharpenLuminance")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            filter?.setValue(sharpnessValue * 0.5, forKey: kCIInputSharpnessKey)
            if let output = filter?.outputImage {
                processedImage = output
            }
        }
        
        // Grain
        if grainAmountValue > 0 {
            processedImage = applyGrain(to: processedImage, amount: Double(grainAmountValue * 10), size: 40, frequency: 50)
        }
        
        // Create the final image with normalized orientation and preserving aspect ratio
        if let cgImage = context.createCGImage(processedImage, from: processedImage.extent) {
            // Use the original image size and scale to preserve aspect ratio
            let originalSize = image.size
            let finalImage = UIImage(cgImage: cgImage, scale: image.scale, orientation: .up)
            
            // Check if the aspect ratio has been accidentally changed
            let finalAspectRatio = finalImage.size.width / finalImage.size.height
            let originalAspectRatio = originalSize.width / originalSize.height
            
            // If aspect ratio is significantly different, fix it using UIGraphics
            if abs(finalAspectRatio - originalAspectRatio) > 0.01 {
                UIGraphicsBeginImageContextWithOptions(originalSize, false, image.scale)
                finalImage.draw(in: CGRect(origin: .zero, size: originalSize))
                let correctedImage = UIGraphicsGetImageFromCurrentImageContext()
                UIGraphicsEndImageContext()
                return correctedImage
            }
            
            return finalImage
        }
        
        return nil
    }
    
    // MARK: - Filter Generation and Application
    
    // Genera le miniature per i filtri
    private func generateFilterPreviews() -> [UIImage] {
        var previews: [UIImage] = []
        
        // Crea una miniatura più piccola dell'immagine originale
        let thumbSize = CGSize(width: 60, height: 60)
        let renderer = UIGraphicsImageRenderer(size: thumbSize)
        let thumbnail = renderer.image { ctx in
            originalImage.draw(in: CGRect(origin: .zero, size: thumbSize))
        }
        
        // Genera un'anteprima per ogni filtro
        for filterName in availableFilters {
            if filterName == "Nessun filtro" {
                previews.append(thumbnail) // Immagine originale per "Nessun filtro"
            } else if let xmpURL = Bundle.main.url(forResource: filterName, withExtension: "xmp"),
                      let edits = parseXMP(from: xmpURL),
                      let filtered = applyXMPEdits(edits, to: thumbnail) {
                previews.append(filtered)
            } else {
                // Se non riesce ad applicare il filtro, usa l'immagine originale
                previews.append(thumbnail)
                print("⚠️ Warning: Failed to generate preview for filter: \(filterName)")
            }
        }
        
        return previews
    }
    
    // Add these new model structures to match CameraViewController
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

    struct LightroomEdit {
        var exposure: Double?
        var contrast: Double?
        var saturation: Double?
        var temperature: Double?
        var tint: Double?
        var vibrance: Double?
        var grainAmount: Double?
        var grainSize: Double?
        var grainFrequency: Double?
        var highlights: Double?
        var shadows: Double?
        var whites: Double?
        var blacks: Double?
        var texture: Double?
        var clarity: Double?
        var dehaze: Double?
        var vignette: Double?
        var parametricShadows: Double?
        var parametricDarks: Double?
        var parametricLights: Double?
        var parametricHighlights: Double?
        var parametricShadowSplit: Double?
        var parametricMidtoneSplit: Double?
        var parametricHighlightSplit: Double?
        var sharpness: Double?
        var sharpenRadius: Double?
        var sharpenDetail: Double?
        var sharpenEdgeMasking: Double?
        var luminanceSmoothing: Double?
        var colorNoiseReduction: Double?
        var colorNoiseReductionDetail: Double?
        var colorNoiseReductionSmoothness: Double?
        var splitToningShadowHue: Double?
        var splitToningShadowSaturation: Double?
        var splitToningHighlightHue: Double?
        var splitToningHighlightSaturation: Double?
        var splitToningBalance: Double?
        var colorGradeMidtoneHue: Double?
        var colorGradeMidtoneSat: Double?
        var colorGradeShadowLum: Double?
        var colorGradeMidtoneLum: Double?
        var colorGradeHighlightLum: Double?
        var colorGradeBlending: Double?
        var colorGradeGlobalHue: Double?
        var colorGradeGlobalSat: Double?
        var colorGradeGlobalLum: Double?
        var shadowTint: Double?
        var redHue: Double?
        var redSaturation: Double?
        var greenHue: Double?
        var greenSaturation: Double?
        var blueHue: Double?
        var blueSaturation: Double?
        var bwMix: BlackAndWhiteMix?
    }

    private func applyFilter(at index: Int) {
        selectedFilterIndex = index
        currentXMP = availableFilters[index]
        
        // Add haptic feedback
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // Show loading indicator
        let activityIndicator = UIActivityIndicatorView(style: .medium)
        activityIndicator.color = MOYAColors.uiElements
        activityIndicator.center = imageView.center
        activityIndicator.startAnimating()
        imageView.addSubview(activityIndicator)
        
        // Background processing
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let self = self else { return }
            
            // Start with original image
            var newImage: UIImage = self.originalImage
            
            if self.currentXMP == "Nessun filtro" {
                // Use original image if no filter is selected
                newImage = self.originalImage
                
                // Reset processing flag for "No filter"
                self.isLowQualityPreviewMode = false
                self.baseImageForAdjustment = nil
            } else {
                // Try to find and apply XMP filter
                if let xmpURL = Bundle.main.url(forResource: self.currentXMP, withExtension: "xmp") {
                    print("✅ Found XMP file: \(self.currentXMP).xmp")
                    
                    if let edits = self.parseXMP(from: xmpURL) {
                        if let filteredImage = self.applyXMPEdits(edits, to: self.originalImage) {
                            newImage = filteredImage
                            print("✅ Successfully applied filter: \(self.currentXMP)")
                        } else {
                            print("❌ Failed to apply filter: \(self.currentXMP)")
                        }
                    } else {
                        print("❌ Failed to parse XMP file: \(self.currentXMP).xmp")
                    }
                } else {
                    print("❌ XMP file not found: \(self.currentXMP).xmp")
                }
            }
            
            // Apply any manual adjustments
            if let adjustedImage = self.applyManualAdjustments(to: newImage) {
                DispatchQueue.main.async {
                    self.currentImage = adjustedImage
                    self.imageView.image = adjustedImage
                    activityIndicator.stopAnimating()
                    activityIndicator.removeFromSuperview()
                }
            } else {
                DispatchQueue.main.async {
                    self.currentImage = newImage
                    self.imageView.image = newImage
                    activityIndicator.stopAnimating()
                    activityIndicator.removeFromSuperview()
                }
            }
        }
    }

    // Replace the existing parseXMP method with this updated version that matches CameraViewController
    func parseXMP(from url: URL) -> LightroomEdit? {
        do {
            let data = try Data(contentsOf: url)
            guard let xmpString = String(data: data, encoding: .utf8) else {
                print("❌ Impossibile leggere il contenuto del file XMP.")
                return nil
            }

            // Debug log to check XMP content
            print("🔍 Parsing XMP file: \(url.lastPathComponent)")
            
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
            
            // Black-and-white mix details
            let bwRed = extractValue(from: xmpString, key: "GrayMixerRed")
            let bwOrange = extractValue(from: xmpString, key: "GrayMixerOrange")
            let bwYellow = extractValue(from: xmpString, key: "GrayMixerYellow")
            let bwGreen = extractValue(from: xmpString, key: "GrayMixerGreen")
            let bwAqua = extractValue(from: xmpString, key: "GrayMixerAqua")
            let bwBlue = extractValue(from: xmpString, key: "GrayMixerBlue")
            let bwPurple = extractValue(from: xmpString, key: "GrayMixerPurple")
            let bwMagenta = extractValue(from: xmpString, key: "GrayMixerMagenta")

            print("✅ Parsed XMP values - Exposure: \(exposure ?? 0), Contrast: \(contrast ?? 0), GrainAmount: \(grainAmount ?? 0)")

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

    // Replace the existing applyXMPEdits with this updated version
    func applyXMPEdits(_ edits: LightroomEdit, to image: UIImage) -> UIImage? {
        // Create a new CIImage ensuring we handle orientation correctly
        var ciImage: CIImage?
        if let cgImage = image.cgImage {
            ciImage = CIImage(cgImage: cgImage)
            
            // Explicitly set the image extent to match the original dimensions
            if let currentCIImage = ciImage {
                let originalSize = image.size
                let newExtent = CGRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height)
                ciImage = currentCIImage.cropped(to: newExtent)
            }
        } else {
            ciImage = CIImage(image: image)
        }
        
        guard let outputImage = ciImage else {
            print("❌ Failed to create CIImage from UIImage")
            return nil
        }
        
        var processedImage = outputImage
        
        // Apply exposure
        if let exposure = edits.exposure {
            let filter = CIFilter(name: "CIExposureAdjust")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            filter?.setValue(Float(exposure), forKey: kCIInputEVKey)
            if let output = filter?.outputImage {
                processedImage = output
            } else {
                print("⚠️ Failed to apply exposure adjustment")
            }
        }
        
        // Apply contrast and saturation together if needed
        if let contrast = edits.contrast, let saturation = edits.saturation {
            let colorControls = CIFilter(name: "CIColorControls")
            colorControls?.setValue(processedImage, forKey: kCIInputImageKey)
            colorControls?.setValue(Float(contrast / 25 + 1), forKey: kCIInputContrastKey)
            colorControls?.setValue(Float(saturation / 50 + 1), forKey: kCIInputSaturationKey)
            if let output = colorControls?.outputImage {
                processedImage = output
            }
        } else {
            // Apply just contrast if available
            if let contrast = edits.contrast {
                let contrastFilter = CIFilter(name: "CIColorControls")
                contrastFilter?.setValue(processedImage, forKey: kCIInputImageKey)
                contrastFilter?.setValue(Float(contrast / 25 + 1), forKey: kCIInputContrastKey)
                if let output = contrastFilter?.outputImage {
                    processedImage = output
                }
            }
            
            // Apply just saturation if available
            if let saturation = edits.saturation {
                let saturationFilter = CIFilter(name: "CIColorControls")
                saturationFilter?.setValue(processedImage, forKey: kCIInputImageKey)
                saturationFilter?.setValue(Float(saturation / 50 + 1), forKey: kCIInputSaturationKey)
                if let output = saturationFilter?.outputImage {
                    processedImage = output
                }
            }
        }
        
        // Special handling for black and white filters
        if ["Ilford HP5", "Ilford OrthoPlus", "Ilford SFX200"].contains(currentXMP) {
            print("🖤 Applying black and white filter: \(currentXMP)")
            // Force desaturation for black and white effect
            let bwFilter = CIFilter(name: "CIColorControls")
            bwFilter?.setValue(processedImage, forKey: kCIInputImageKey)
            bwFilter?.setValue(0.0, forKey: kCIInputSaturationKey)  // Fully desaturate
            
            if let output = bwFilter?.outputImage {
                processedImage = output
                
                // Apply BW mixer if available and not for special filters
                if currentXMP != "Ilford OrthoPlus" && currentXMP != "Ilford SFX200", 
                   let bwMix = edits.bwMix {
                    
                    let hasMixer = [bwMix.red, bwMix.green, bwMix.blue].contains { ($0 ?? 0) != 0 }
                    if hasMixer {
                        // Use safe values for the B&W mixer
                        func safeBW(_ v: Double?) -> CGFloat {
                            if let v = v, v != 0 { return CGFloat(v) }
                            return 1.0
                        }
                        
                        let r = safeBW(bwMix.red)
                        let g = safeBW(bwMix.green)
                        let b = safeBW(bwMix.blue)
                        
                        let grayMixerFilter = CIFilter(name: "CIColorMatrix")
                        grayMixerFilter?.setValue(outputImage, forKey: kCIInputImageKey)
                        grayMixerFilter?.setValue(CIVector(x: r, y: 0, z: 0, w: 0), forKey: "inputRVector")
                        grayMixerFilter?.setValue(CIVector(x: 0, y: g, z: 0, w: 0), forKey: "inputGVector")
                        grayMixerFilter?.setValue(CIVector(x: 0, y: 0, z: b, w: 0), forKey: "inputBVector")
                        grayMixerFilter?.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
                        
                        if let output = grayMixerFilter?.outputImage {
                            processedImage = output
                        }
                    }
                }
            }
        }
        
        // Apply grain if specified
        if let grainAmount = edits.grainAmount, grainAmount > 0 {
            print("🌟 Applying grain effect: \(grainAmount)")
            let grainSize = edits.grainSize ?? 40
            let grainFrequency = edits.grainFrequency ?? 50
            processedImage = applyGrain(to: processedImage, amount: grainAmount, size: grainSize, frequency: grainFrequency)
        }
        
        // Apply clarity (approximated with UnsharpMask)
        if let clarity = edits.clarity, clarity != 0 {
            let clarityFilter = CIFilter(name: "CIUnsharpMask")
            clarityFilter?.setValue(processedImage, forKey: kCIInputImageKey)
            clarityFilter?.setValue(abs(clarity) / 60.0, forKey: kCIInputIntensityKey)
            clarityFilter?.setValue(2.5, forKey: kCIInputRadiusKey)
            if let output = clarityFilter?.outputImage {
                processedImage = output
            }
        }
        
        // Create the final image preserving original orientation
        if let cgImage = context.createCGImage(processedImage, from: processedImage.extent) {
            // Always use .up orientation since we normalized at the beginning
            let finalImage = UIImage(cgImage: cgImage, scale: image.scale, orientation: .up)
            
            // Check if the aspect ratio is preserved
            let finalAspectRatio = finalImage.size.width / finalImage.size.height
            let originalAspectRatio = image.size.width / image.size.height
            
            // Correct aspect ratio if needed
            if abs(finalAspectRatio - originalAspectRatio) > 0.01 {
                UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
                finalImage.draw(in: CGRect(origin: .zero, size: image.size))
                let correctedImage = UIGraphicsGetImageFromCurrentImageContext()
                UIGraphicsEndImageContext()
                return correctedImage
            }
            
            return finalImage
        } else {
            print("❌ Failed to create CGImage from CIImage")
            return nil
        }
    }
    
    // MARK: - Actions
    
    @objc private func cancelButtonTapped() {
        // Chiedi conferma se sono state apportate modifiche all'immagine
        if currentImage != originalImage && (currentXMP != "Nessun filtro" || exposureValue != 0 || contrastValue != 0 || saturationValue != 0 || sharpnessValue != 0 || grainAmountValue != 0) {
            let alert = UIAlertController(
                title: "Annullare le modifiche?",
                message: "Le modifiche apportate all'immagine andranno perse.",
                preferredStyle: .alert
            )
            
            alert.addAction(UIAlertAction(title: "Continua a modificare", style: .cancel))
            alert.addAction(UIAlertAction(title: "Annulla modifiche", style: .destructive) { [weak self] _ in
                self?.dismiss(animated: true)
            })
            
            present(alert, animated: true)
        } else {
            dismiss(animated: true)
        }
    }
    
    @objc private func applyButtonTapped() {
        // Mostra indicatore di caricamento
        let loadingIndicator = showLoadingIndicator()
        
        // Crea una copia dell'immagine per evitare problemi di riferimento
        // L'immagine verrà salvata anche se il controller verrà chiuso
        let finalImage = self.currentImage.copy() as! UIImage
        
        // Esegui il salvataggio in background per evitare blocchi UI
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else {
                DispatchQueue.main.async {
                    loadingIndicator.removeFromSuperview()
                }
                return
            }
            
            // Assicurati che l'immagine sia pronta per il salvataggio
            DispatchQueue.main.async {
                // Rimuovi l'indicatore di caricamento
                loadingIndicator.removeFromSuperview()
                
                // Verifica che il callback esista e chiama esplicitamente il callback di salvataggio
                if let saveCallback = self.onImageEdited {
                    // IMPORTANTE: Qui avviene effettivamente il salvataggio tramite il callback
                    saveCallback(finalImage)
                    
                    // Mostra feedback di successo
                    self.showSaveSuccessToast {
                        // Chiudi la vista solo dopo che il toast è scomparso
                        self.dismiss(animated: true)
                    }
                } else {
                    // Se il callback non esiste, mostra un messaggio di errore
                    self.showErrorAlert(message: "Impossibile salvare le modifiche: callback non impostato.")
                }
            }
        }
    }
    
    // MARK: - UI Feedback Helpers
    
    private func showLoadingIndicator() -> UIView {
        // Crea uno sfondo semitrasparente
        let containerView = UIView(frame: self.view.bounds)
        containerView.backgroundColor = UIColor.black.withAlphaComponent(0.3)
        
        // Crea e configura l'indicatore di caricamento
        let activityIndicator = UIActivityIndicatorView(style: .large)
        activityIndicator.color = .white
        activityIndicator.center = containerView.center
        activityIndicator.startAnimating()
        
        // Aggiungi una label sotto l'indicatore
        let loadingLabel = UILabel()
        loadingLabel.text = "Applicazione filtro..."
        loadingLabel.textColor = .white
        loadingLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        loadingLabel.textAlignment = .center
        loadingLabel.translatesAutoresizingMaskIntoConstraints = false
        
        // Aggiungi gli elementi alla vista container
        containerView.addSubview(activityIndicator)
        containerView.addSubview(loadingLabel)
        
        // Configura i vincoli per la label
        loadingLabel.centerXAnchor.constraint(equalTo: containerView.centerXAnchor).isActive = true
        loadingLabel.topAnchor.constraint(equalTo: activityIndicator.bottomAnchor, constant: 12).isActive = true
        
        // Aggiungi il container alla view principale
        self.view.addSubview(containerView)
        return containerView
    }
    
    private func showSaveSuccessToast(completion: @escaping () -> Void) {
        // Crea il toast container
        let toastContainer = UIView()
        toastContainer.backgroundColor = MOYAColors.uiElements
        toastContainer.alpha = 0
        toastContainer.layer.cornerRadius = 20
        toastContainer.clipsToBounds = true
        toastContainer.translatesAutoresizingMaskIntoConstraints = false
        
        // Aggiungi icona di spunta
        let checkmarkImage = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
        checkmarkImage.tintColor = .white
        checkmarkImage.contentMode = .scaleAspectFit
        checkmarkImage.translatesAutoresizingMaskIntoConstraints = false
        
        // Correzione del messaggio per maggiore chiarezza
        let messageLabel = UILabel()
        messageLabel.text = "Modifiche salvate" // Messagggio più chiaro
        messageLabel.textColor = .white
        messageLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        
        // Aggiungi gli elementi al container
        toastContainer.addSubview(checkmarkImage)
        toastContainer.addSubview(messageLabel)
        
        // Aggiungi il container alla view
        view.addSubview(toastContainer)
        
        // Configura i vincoli
        NSLayoutConstraint.activate([
            toastContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toastContainer.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            toastContainer.widthAnchor.constraint(greaterThanOrEqualToConstant: 220),
            toastContainer.heightAnchor.constraint(equalToConstant: 56),
            
            checkmarkImage.leadingAnchor.constraint(equalTo: toastContainer.leadingAnchor, constant: 16),
            checkmarkImage.centerYAnchor.constraint(equalTo: toastContainer.centerYAnchor),
            checkmarkImage.widthAnchor.constraint(equalToConstant: 24),
            checkmarkImage.heightAnchor.constraint(equalToConstant: 24),
            
            messageLabel.leadingAnchor.constraint(equalTo: checkmarkImage.trailingAnchor, constant: 12),
            messageLabel.trailingAnchor.constraint(equalTo: toastContainer.trailingAnchor, constant: -16),
            messageLabel.centerYAnchor.constraint(equalTo: toastContainer.centerYAnchor)
        ])
        
        // Mostra il toast con animazione
        UIView.animate(withDuration: 0.3, animations: {
            toastContainer.alpha = 1
        }, completion: { _ in
            // Mantieni visibile per un breve momento
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                // Nascondi con animazione e poi rimuovi
                UIView.animate(withDuration: 0.3, animations: {
                    toastContainer.alpha = 0
                }, completion: { _ in
                    toastContainer.removeFromSuperview()
                    completion()
                })
            }
        })
    }
    
    // Aggiungi questa nuova funzione per mostrare errori
    private func showErrorAlert(message: String) {
        let alert = UIAlertController(
            title: "Errore",
            message: message,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    // Funzione per aggiungere grana a un'immagine
    func applyGrain(to image: CIImage, amount: Double, size: Double, frequency: Double) -> CIImage {
        // Crea rumore casuale
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage else { return image }
        
        // Scala la grana in base a size/frequency
        let scale = CGFloat(1.0 + (100.0 - size) / 50.0)
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        let scaledNoise = noise.transformed(by: transform)
        
        // Riduci la saturazione per un effetto grana più naturale
        let monochrome = CIFilter(name: "CIColorControls")!
        monochrome.setValue(scaledNoise, forKey: kCIInputImageKey)
        monochrome.setValue(0.0, forKey: kCIInputSaturationKey)
        monochrome.setValue(1.5, forKey: kCIInputContrastKey)
        guard let monoNoise = monochrome.outputImage else { return image }
        
        // Modula l'intensità della grana
        let grainAlpha = CGFloat(amount / 300.0) // Riduce per un effetto più naturale
        
        let grainImage = CIFilter(name: "CIColorMatrix")!
        grainImage.setValue(monoNoise, forKey: kCIInputImageKey)
        grainImage.setValue(CIVector(x: 0, y: 0, z: 0, w: grainAlpha), forKey: "inputAVector")
        
        guard let alphaAdjustedNoise = grainImage.outputImage else { return image }
        
        // Ritaglia alla dimensione dell'immagine originale
        let croppedNoise = alphaAdjustedNoise.cropped(to: image.extent)
        
        // Blend la grana sopra l'immagine originale
        let blend = CIFilter(name: "CISoftLightBlendMode")!
        blend.setValue(croppedNoise, forKey: kCIInputImageKey)
        blend.setValue(image, forKey: kCIInputBackgroundImageKey)
        
        return blend.outputImage ?? image
    }

    // Extract a value from an XMP string using a key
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
    
    // Helper function to debug orientation issues
    private func checkImageOrientation(_ image: UIImage, message: String) {
        print("📷 \(message) - Orientation: \(image.imageOrientation.rawValue), Size: \(image.size)")
    }
}

// MARK: - FiltersBarView

struct FiltersBarView: View {
    let filters: [String]
    let abbreviations: [String: String]
    let filterPreviews: [UIImage]
    @State var selectedIndex: Int
    let onFilterSelected: (Int) -> Void
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 15) {
                ForEach(0..<filters.count, id: \.self) { index in
                    FilterItemView(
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
        .background(Color(MOYAColors.buttons.withAlphaComponent(0.2)))
    }
}

struct FilterItemView: View {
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
                .foregroundColor(isSelected ? Color(MOYAColors.uiElements) : Color.gray)
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}

// MARK: - ToolsBarView

struct ToolsBarView: View {
    // Enum per gestire i diversi strumenti disponibili
    enum Tool: String, CaseIterable, Identifiable {
        case exposure = "Esposizione"
        case contrast = "Contrasto"
        case saturation = "Saturazione"
        case sharpness = "Nitidezza"
        case grain = "Grana"
        
        var id: String { self.rawValue }
        
        var iconName: String {
            switch self {
            case .exposure: return "sun.max.fill"
            case .contrast: return "circle.lefthalf.filled"
            case .saturation: return "drop.fill"
            case .sharpness: return "triangle.fill"
            case .grain: return "aqi.medium"
            }
        }
        
        var range: ClosedRange<Float> {
            switch self {
            case .exposure: return -2.0...2.0
            case .contrast: return -1.0...1.0
            case .saturation: return -1.0...1.0
            case .sharpness: return 0.0...1.0
            case .grain: return 0.0...1.0
            }
        }
    }
    
    // Stato interno per il tool attualmente selezionato
    @State private var selectedTool: Tool?
    
    // Add a tracking state to differentiate between dragging and finished adjustment
    @State private var isDraggingSlider = false
    
    // Add debouncing to make slider more responsive
    @State private var lastUpdateTime = Date()
    private let updateThreshold: TimeInterval = 0.05 // 50ms threshold for updates
    
    // Valori di input
    @Binding var exposureValue: Float
    @Binding var contrastValue: Float
    @Binding var saturationValue: Float
    @Binding var sharpnessValue: Float
    @Binding var grainValue: Float
    
    // Callback per le modifiche
    let onExposureChanged: (Float) -> Void
    let onContrastChanged: (Float) -> Void
    let onSaturationChanged: (Float) -> Void
    let onSharpnessChanged: (Float) -> Void
    let onGrainChanged: (Float) -> Void
    
    var body: some View {
        ZStack {
            if let tool = selectedTool {
                // Mostra solo lo slider quando è selezionato uno strumento
                sliderView(for: tool)
                    .transition(.opacity)
            } else {
                // Mostra griglia di strumenti quando nessuno strumento è selezionato
                toolsGridView
                    .transition(.opacity)
            }
        }
        .frame(height: 100) // Modificato a 100 come la barra dei filtri
        .background(Color(MOYAColors.buttons.withAlphaComponent(0.2)))
        .animation(.none, value: selectedTool != nil) // Rimuovi animazione per rendere la transizione istantanea
    }
    
    // Vista della griglia degli strumenti
    private var toolsGridView: some View {
        HStack(spacing: 20) {
            ForEach(Tool.allCases) { tool in
                toolButton(for: tool)
            }
        }
        .padding(.horizontal, 20)
    }
    
    // Visualizzazione dello slider per lo strumento selezionato
    @ViewBuilder
    private func sliderView(for tool: Tool) -> some View {
        VStack(spacing: 10) {
            // Header con il nome dello strumento e pulsante per chiudere
            HStack {
                Text(tool.rawValue)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color(MOYAColors.uiElements))
                
                Spacer()
                
                Button(action: {
                    selectedTool = nil
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(Color(MOYAColors.uiElements))
                }
            }
            .padding(.horizontal, 20)
            
            // Slider corrispondente allo strumento
            customSlider(for: tool)
                .padding(.horizontal, 20)
        }
        .padding(.vertical, 10)
    }
    
    // Crea un bottone per uno strumento specifico
    private func toolButton(for tool: Tool) -> some View {
        Button(action: {
            selectedTool = tool
            // Fornisci feedback tattile
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
        }) {
            VStack(spacing: 5) {
                Image(systemName: tool.iconName)
                    .font(.system(size: 24))
                    .foregroundColor(Color(MOYAColors.uiElements))
                
                Text(tool.rawValue)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color(MOYAColors.mainText))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
    }
    
    // Restituisce lo slider appropriato per lo strumento selezionato
    @ViewBuilder
    private func customSlider(for tool: Tool) -> some View {
        VStack(spacing: 6) {
            // Valori minimo, corrente e massimo
            HStack {
                Text(formattedValue(tool.range.lowerBound))
                    .font(.system(size: 12))
                    .foregroundColor(Color(MOYAColors.mainText))
                
                Spacer()
                
                Text(formattedValue(currentValue(for: tool)))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(MOYAColors.uiElements))
                    .frame(width: 40)
                
                Spacer()
                
                Text(formattedValue(tool.range.upperBound))
                    .font(.system(size: 12))
                    .foregroundColor(Color(MOYAColors.mainText))
            }
            
            // Optimize slider for even faster performance
            Slider(
                value: binding(for: tool),
                in: tool.range,
                step: 0.05, // Larger step for better performance
                onEditingChanged: { editing in
                    isDraggingSlider = editing
                    if !editing {
                        // Apply final high-quality adjustment when slider is released
                        applyFinalAdjustment(for: tool)
                    }
                }
            )
            .accentColor(Color(MOYAColors.uiElements))
        }
    }
    
    // Apply final high-quality adjustment when slider is released
    private func applyFinalAdjustment(for tool: Tool) {
        switch tool {
        case .exposure:
            onExposureChanged(exposureValue)
        case .contrast:
            onContrastChanged(contrastValue)
        case .saturation:
            onSaturationChanged(saturationValue)
        case .sharpness:
            onSharpnessChanged(sharpnessValue)
        case .grain:
            onGrainChanged(grainValue)
        }
    }
    
    // Return the appropriate binding based on selected tool with optimized behavior
    private func binding(for tool: Tool) -> Binding<Float> {
        switch tool {
        case .exposure:
            return Binding(
                get: { self.exposureValue },
                set: { 
                    self.exposureValue = $0
                    // Only send updates if enough time has passed since last update
                    let now = Date()
                    if now.timeIntervalSince(self.lastUpdateTime) > self.updateThreshold {
                        self.lastUpdateTime = now
                        self.onExposureChanged($0)
                    }
                }
            )
        // Similar optimizations for other tools
        case .contrast:
            return Binding(
                get: { self.contrastValue },
                set: { 
                    self.contrastValue = $0
                    let now = Date()
                    if now.timeIntervalSince(self.lastUpdateTime) > self.updateThreshold {
                        self.lastUpdateTime = now
                        self.onContrastChanged($0)
                    }
                }
            )
        case .saturation:
            return Binding(
                get: { self.saturationValue },
                set: { 
                    self.saturationValue = $0
                    let now = Date()
                    if now.timeIntervalSince(self.lastUpdateTime) > self.updateThreshold {
                        self.lastUpdateTime = now
                        self.onSaturationChanged($0)
                    }
                }
            )
        case .sharpness:
            return Binding(
                get: { self.sharpnessValue },
                set: { 
                    self.sharpnessValue = $0
                    let now = Date()
                    if now.timeIntervalSince(self.lastUpdateTime) > self.updateThreshold {
                        self.lastUpdateTime = now
                        self.onSharpnessChanged($0)
                    }
                }
            )
        case .grain:
            return Binding(
                get: { self.grainValue },
                set: { 
                    self.grainValue = $0
                    let now = Date()
                    if now.timeIntervalSince(self.lastUpdateTime) > self.updateThreshold {
                        self.lastUpdateTime = now
                        self.onGrainChanged($0)
                    }
                }
            )
        }
    }
    
    // Ottiene il valore corrente per lo strumento
    private func currentValue(for tool: Tool) -> Float {
        switch tool {
        case .exposure: return exposureValue
        case .contrast: return contrastValue
        case .saturation: return saturationValue
        case .sharpness: return sharpnessValue
        case .grain: return grainValue
        }
    }
    
    // Formatta i valori per la visualizzazione
    private func formattedValue(_ value: Float) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "0"
    }
}
