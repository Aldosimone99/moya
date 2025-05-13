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
    // Rimuovo cropOptionsBarController
    private var applyButton: UIButton!
    private var cancelButton: UIButton!
    
    // Aggiungi il bottone ripristina
    private var resetButton: UIButton!
    
    private var modeButtons: [UIButton] = []
    
    // Segmented control per la selezione della modalità di editing
    private var editModeSegmentedControl: UISegmentedControl!
    
    // Rimuovo tutte le proprietà relative al ritaglio
    
    // Stato dell'editing - rimuovo il caso crop
    enum EditMode: Int {
        case filters = 0
        case tools = 1
    }
    
    private var currentEditMode: EditMode = .filters
    
    // Context per l'elaborazione delle immagini
    private let context = CIContext()
    
    // Usa FilterManager per abbreviazioni
    private let filtersManager = FiltersManager.shared
    
    // Parametri di editing
    private var exposureValue: Float = 0.0
    private var contrastValue: Float = 0.0
    private var saturationValue: Float = 0.0
    private var sharpnessValue: Float = 0.0
    private var grainAmountValue: Float = 0.0
    
    // Filtri disponibili - usiamo FiltersManager
    private let availableFilters = FiltersManager.shared.availableFilters
    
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
    
    // Aggiungi riferimento al constraint di bottom dell'imageView
    private var imageViewBottomConstraint: NSLayoutConstraint!
    
    // Debug view per mostrare i parametri del filtro
    private var filterDebugView: UITextView?
    private var isDebugViewVisible = true // Imposta su false per la produzione
    
    // Aggiungi proprietà per l'identificatore univoco della foto
    private var photoIdentifier: String?
    
    // Proprietà per il pulsante di ripristino
    var showRestoreButton = false
    var onRestoreRequested: (() -> Void)?
    private var restoreButton: UIButton?
    
    // MARK: - Initialization
    
    init(image: UIImage) {
        // Initialize properties before super.init
        self.originalImage = image
        self.currentImage = image
        
        // Call super.init 
        super.init(nibName: nil, bundle: nil)
        
        // Store the original orientation for reference
        self.originalImageOrientation = image.imageOrientation
        
        // Normalize the image orientation if needed
        if image.imageOrientation != .up {
            UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
            image.draw(in: CGRect(origin: .zero, size: image.size))
            if let normalizedImage = UIGraphicsGetImageFromCurrentImageContext() {
                self.originalImage = normalizedImage
                self.currentImage = normalizedImage
            }
            UIGraphicsEndImageContext()
        }
        
        // Pre-cache a CIImage version for faster processing
        if let cgImage = self.originalImage.cgImage {
            self.baseImageForAdjustment = CIImage(cgImage: cgImage)
        }
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // Nuovo metodo per l'inizializzazione con foto ed identificatore
    convenience init(image: UIImage, identifier: String?) {
        self.init(image: image)
        self.photoIdentifier = identifier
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
        
        // Configura i pulsanti principali
        setupButtons()
        
        // Configura i pulsanti delle modalità di editing
        setupEditModeButtons()
        
        // Aggiungi il bottone per ripristinare
        setupResetButton()
        
        // Configura la barra dei filtri (nascosta inizialmente)
        setupFiltersBar()
        
        // Configura la barra degli strumenti (nascosta inizialmente)
        setupToolsBar()
        
        // Mostra l'UI appropriata per la modalità corrente
        updateUIForCurrentMode()
        
        // Setup debug view
        if isDebugViewVisible {
            setupFilterDebugView()
        }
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
            cancelButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10), // Ridotto da -20 a -10
            cancelButton.widthAnchor.constraint(equalToConstant: 120),
            cancelButton.heightAnchor.constraint(equalToConstant: 44),
            
            applyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            applyButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10), // Ridotto da -20 a -10
            applyButton.widthAnchor.constraint(equalToConstant: 120),
            applyButton.heightAnchor.constraint(equalToConstant: 44)
        ])
        
        // Aggiungi il pulsante di ripristino se richiesto
        if showRestoreButton {
            restoreButton = UIButton(type: .system)
            restoreButton?.setTitle("Ripristina originale", for: .normal)
            restoreButton?.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
            restoreButton?.setTitleColor(.white, for: .normal)
            restoreButton?.backgroundColor = UIColor.systemRed
            restoreButton?.layer.cornerRadius = 10
            restoreButton?.addTarget(self, action: #selector(restoreButtonTapped), for: .touchUpInside)
            restoreButton?.translatesAutoresizingMaskIntoConstraints = false
            
            if let restoreButton = restoreButton {
                view.addSubview(restoreButton)
                
                NSLayoutConstraint.activate([
                    restoreButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                    restoreButton.bottomAnchor.constraint(equalTo: applyButton.topAnchor, constant: -10),
                    restoreButton.widthAnchor.constraint(equalToConstant: 200),
                    restoreButton.heightAnchor.constraint(equalToConstant: 40)
                ])
            }
        }
    }

    private func setupImageView() {
        // Crea il contenitore per l'immagine
        imageView = UIImageView(image: currentImage)
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(imageView)
        
        // Posiziona l'imageView
        let bottomSpacing = calculateBottomSpacing()
        
        // Creiamo separatamente il vincolo di bottom per poterlo modificare in seguito
        imageViewBottomConstraint = imageView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: bottomSpacing)
        
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 60), // Spazio per i bottoni
            imageView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            imageViewBottomConstraint
        ])
    }
    
    // Nuovo metodo per calcolare lo spazio inferiore in base all'orientamento dell'immagine
    private func calculateBottomSpacing() -> CGFloat {
        // Calcola l'aspect ratio dell'immagine (larghezza / altezza)
        let imageAspectRatio = currentImage.size.width / currentImage.size.height
        
        // Se l'immagine è più alta che larga (ritratto/verticale)
        if (imageAspectRatio < 1.0) {
            // Riduci lo spazio inferiore per foto verticali
            return -120
        } else {
            // Mantieni lo spazio standard per foto orizzontali
            return -150
        }
    }
    
    // Nuovo metodo per aggiornare il layout quando cambia l'immagine
    private func updateLayoutForCurrentImage() {
        // Aggiorna il constraint di bottom dell'imageView
        imageViewBottomConstraint.constant = calculateBottomSpacing()
        
        // Forza l'aggiornamento del layout
        view.layoutIfNeeded()
    }
    
    // Nuovo metodo per configurare i pulsanti delle modalità di editing
    private func setupEditModeButtons() {
        // Crea i pulsanti per le due modalità (rimuovo ritaglio)
        let filtersButton = createEditModeButton(title: "Filtri", image: "camera.filters", mode: .filters)
        let toolsButton = createEditModeButton(title: "Strumenti", image: "slider.horizontal.3", mode: .tools)
        
        // Store references to the buttons
        modeButtons = [filtersButton, toolsButton]
        
        // Aggiungi i pulsanti alla vista
        view.addSubview(filtersButton)
        view.addSubview(toolsButton)
        
        // Posiziona i pulsanti orizzontalmente
        NSLayoutConstraint.activate([
            // Centra i pulsanti delle modalità orizzontalmente
            filtersButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            filtersButton.centerXAnchor.constraint(equalTo: view.centerXAnchor, constant: -70), // Spostato più a sinistra per fare spazio
            filtersButton.widthAnchor.constraint(equalToConstant: 130), // Larghezza aumentata da 100 a 130
            filtersButton.heightAnchor.constraint(equalToConstant: 44),
            
            toolsButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            toolsButton.centerXAnchor.constraint(equalTo: view.centerXAnchor, constant: 70), // Spostato più a destra per fare spazio
            toolsButton.widthAnchor.constraint(equalToConstant: 130), // Larghezza aumentata da 100 a 130
            toolsButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
    
    // Nuovo metodo per configurare il pulsante di ripristino
    private func setupResetButton() {
        resetButton = UIButton(type: .system)
        resetButton.setImage(UIImage(systemName: "arrow.counterclockwise"), for: .normal)
        resetButton.tintColor = MOYAColors.uiElements
        resetButton.backgroundColor = MOYAColors.texture
        resetButton.layer.cornerRadius = 20
        resetButton.translatesAutoresizingMaskIntoConstraints = false
        resetButton.addTarget(self, action: #selector(resetButtonTapped), for: .touchUpInside)
        view.addSubview(resetButton)
        
        // Posiziona il pulsante reset nello stesso "livello" dei pulsanti modalità ma all'estrema destra
        NSLayoutConstraint.activate([
            resetButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12), // Allineato leggermente più in alto
            resetButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            resetButton.widthAnchor.constraint(equalToConstant: 40),
            resetButton.heightAnchor.constraint(equalToConstant: 40)
        ])
    }
    
    // Helper per creare i pulsanti delle modalità di editing
    private func createEditModeButton(title: String, image: String, mode: EditMode) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        button.setTitleColor(MOYAColors.uiElements, for: .normal)
        button.setImage(UIImage(systemName: image), for: .normal)
        button.tintColor = MOYAColors.uiElements
        button.backgroundColor = MOYAColors.texture
        button.layer.cornerRadius = 10
        
        // Ordina icona a sinistra e testo a destra (orizzontalmente)
        button.titleEdgeInsets = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: -8)
        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: -8, bottom: 0, right: 8)
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        
        // Aggiungi il tag per identificare la modalità
        button.tag = mode.rawValue
        
        // Aggiungi l'azione
        button.addTarget(self, action: #selector(editModeButtonTapped), for: .touchUpInside)
        
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }
    
    // Handler per i pulsanti delle modalità di editing
    @objc private func editModeButtonTapped(_ sender: UIButton) {
        guard let mode = EditMode(rawValue: sender.tag) else { return }
        
        // Aggiorna la modalità corrente
        currentEditMode = mode
        
        // Aggiorna l'UI per la nuova modalità
        updateUIForCurrentMode()
        
        // Fornisci feedback aptico
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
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
        
        // Update the appearance of mode buttons
        for (index, button) in modeButtons.enumerated() {
            if index == currentEditMode.rawValue {
                button.backgroundColor = MOYAColors.uiElements
                button.setTitleColor(.white, for: .normal)
                button.tintColor = .white
            } else {
                button.backgroundColor = MOYAColors.texture
                button.setTitleColor(MOYAColors.uiElements, for: .normal)
                button.tintColor = MOYAColors.uiElements
            }
        }
        
        // Mostra i controlli appropriati per la modalità corrente
        switch currentEditMode {
        case .filters:
            filtersBarController?.view.isHidden = false
        case .tools:
            toolsBarController?.view.isHidden = false
        }
    }
    
    // MARK: - Filters Mode
    
    private func setupFiltersBar() {
        // Usa solo filtri disponibili (no XMP)
        let availableFiltersNoXMP = ["Nessun filtro", "KodakGold200", "KodakPortra800", "Kodak Ektar", "Ilford HP5"]
        
        // DEBUG: Verifica disponibilità dei filtri CUBE
        print("🧪 DEBUG disponibilità filtri:")
        print("- KodakGold200: \(KodakGoldFilter.shared.isCUBEFileAvailable)")
        print("- KodakPortra800: \(KodakPortra800Filter.shared.isCUBEFileAvailable)")
        print("- Kodak Ektar: \(KodakEktarFilter.shared.isCUBEFileAvailable)")
        print("- Ilford HP5: \(IlfordHP5Filter.shared.isCUBEFileAvailable)")
        
        // Crea anteprime
        var filterPreviews: [UIImage] = [originalImage] // Prima immagine: originale
        
        // Aggiunge placeholder per gli altri filtri
        for _ in 1..<availableFiltersNoXMP.count {
            filterPreviews.append(originalImage)
        }
        
        // Crea la vista SwiftUI per la barra dei filtri
        let filtersBarView = FiltersBarView(
            filters: availableFiltersNoXMP,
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
        filtersBarController = hostingController
        
        // Configura l'hosting controller - assicurati che sia correttamente nascosto
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true // Nascosto esplicitamente
        
        // Aggiungi alla gerarchia delle view
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Posiziona la barra dei filtri
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: cancelButton.topAnchor, constant: -10), // Ridotto da -20 a -10
            hostingController.view.heightAnchor.constraint(equalToConstant: 90) // Ridotto da 100 a 90
        ])
    }
    
    // MARK: - Tools Mode
    
    private func setupToolsBar() {
        // Crea la vista SwiftUI per la barra degli strumenti
        let toolsBarView = ToolsBarView(
            exposureValue: Binding<Float>(
                get: { self.exposureValue },
                set: { self.exposureValue = $0; self.applyExposureAdjustment($0) }
            ),
            contrastValue: Binding<Float>(
                get: { self.contrastValue },
                set: { self.contrastValue = $0; self.applyContrastAdjustment($0) }
            ),
            saturationValue: Binding<Float>(
                get: { self.saturationValue },
                set: { self.saturationValue = $0; self.applySaturationAdjustment($0) }
            ),
            sharpnessValue: Binding<Float>(
                get: { self.sharpnessValue },
                set: { self.sharpnessValue = $0; self.applySharpnessAdjustment($0) }
            ),
            grainValue: Binding<Float>(
                get: { self.grainAmountValue },
                set: { self.grainAmountValue = $0; self.applyGrainAdjustment($0) }
            ),
            onExposureChanged: { self.applyExposureAdjustment($0) },
            onContrastChanged: { self.applyContrastAdjustment($0) },
            onSaturationChanged: { self.applySaturationAdjustment($0) },
            onSharpnessChanged: { self.applySharpnessAdjustment($0) },
            onGrainChanged: { self.applyGrainAdjustment($0) }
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
        
        // Posiziona la barra degli strumenti - altezza ridotta ulteriormente
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: cancelButton.topAnchor, constant: -10), // Ridotto da -20 a -10
            hostingController.view.heightAnchor.constraint(equalToConstant: 90) // Ridotto da 100 a 90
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
            
            // Apply fast adjustments for immediate feedback
            if let previewImage = self.applyFastManualAdjustments(to: self.originalImage, skipExpensiveEffects: true) {
                DispatchQueue.main.async {
                    self.currentImage = previewImage
                    self.imageView.image = previewImage
                    self.isCurrentlyProcessing = false
                }
            } else {
                DispatchQueue.main.async {
                    self.isCurrentlyProcessing = false
                }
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
            
            // Apply full quality adjustments
            if let highQualityImage = self.applyManualAdjustments(to: self.originalImage) {
                DispatchQueue.main.async {
                    self.currentImage = highQualityImage
                    self.imageView.image = highQualityImage
                    self.isCurrentlyProcessing = false
                }
            } else {
                DispatchQueue.main.async {
                    self.isCurrentlyProcessing = false
                }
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
            guard let self = self else { return }
            
            // Create a fast, low-quality preview
            if let previewImage = self.applyFastManualAdjustments(to: self.originalImage, skipExpensiveEffects: true) {
                DispatchQueue.main.async {
                    self.currentImage = previewImage
                    self.imageView.image = previewImage
                    self.isCurrentlyProcessing = false
                }
            } else {
                DispatchQueue.main.async {
                    self.isCurrentlyProcessing = false
                }
            }
        }
    }
    
    // Helper method to create a properly oriented thumbnail
    private func createThumbnail(from image: UIImage, size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
    
    // Fast manual adjustments with options to skip expensive operations
    private func applyFastManualAdjustments(to image: UIImage, skipExpensiveEffects: Bool) -> UIImage? {
        // Create a new CIImage ensuring we handle orientation correctly
        var ciImage: CIImage?
        if let cgImage = image.cgImage {
            ciImage = CIImage(cgImage: cgImage)
        } else {
            ciImage = CIImage(image: image)
        }
        
        guard let outputImage = ciImage else { return nil }
        
        var processedImage = outputImage
        
        // Simplified adjustments for speed
        let contextOptions: [CIContextOption: Any] = [.priorityRequestLow: true]
        let tempContext = CIContext(options: contextOptions)
        
        // Apply basic adjustments
        if exposureValue != 0 {
            let filter = CIFilter(name: "CIExposureAdjust")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(exposureValue, forKey: kCIInputEVKey)
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        if contrastValue != 0 || saturationValue != 0 {
            let filter = CIFilter(name: "CIColorControls")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(contrastValue + 1.0, forKey: kCIInputContrastKey)
            filter.setValue(saturationValue + 1.0, forKey: kCIInputSaturationKey)
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // Skip expensive effects during fast preview
        if !skipExpensiveEffects {
            if sharpnessValue > 0 {
                let filter = CIFilter(name: "CISharpenLuminance")!
                filter.setValue(processedImage, forKey: kCIInputImageKey)
                filter.setValue(sharpnessValue, forKey: kCIInputSharpnessKey)
                if let output = filter.outputImage {
                    processedImage = output
                }
            }
            
            if grainAmountValue > 0 {
                processedImage = applyGrain(to: processedImage, amount: Double(grainAmountValue), size: 25.0, frequency: 0.5)
            }
        }
        
        // Create the final image with proper size and orientation
        if let cgImage = tempContext.createCGImage(processedImage, from: processedImage.extent) {
            return UIImage(cgImage: cgImage, scale: 1.0, orientation: image.imageOrientation)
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
            guard let ciImage = CIImage(image: image) else { return nil }
            processedImage = ciImage
            baseImageForAdjustment = ciImage // Cache for later use
        }
        
        // Apply all adjustments
        // Exposure
        if exposureValue != 0 {
            let filter = CIFilter(name: "CIExposureAdjust")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(exposureValue, forKey: kCIInputEVKey)
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // Color controls
        if contrastValue != 0 || saturationValue != 0 {
            let filter = CIFilter(name: "CIColorControls")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(contrastValue + 1.0, forKey: kCIInputContrastKey)
            filter.setValue(saturationValue + 1.0, forKey: kCIInputSaturationKey)
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // Sharpness
        if sharpnessValue > 0 {
            let filter = CIFilter(name: "CISharpenLuminance")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(sharpnessValue, forKey: kCIInputSharpnessKey)
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // Grain
        if grainAmountValue > 0 {
            processedImage = applyGrain(to: processedImage, amount: Double(grainAmountValue), size: 25.0, frequency: 0.5)
        }
        
        // Create the final image with normalized orientation and preserving aspect ratio
        if let cgImage = context.createCGImage(processedImage, from: processedImage.extent) {
            return UIImage(cgImage: cgImage, scale: 1.0, orientation: image.imageOrientation)
        }
        
        return nil
    }
    
    // MARK: - Filter Generation and Application
    
    private func applyFilter(at index: Int) {
        selectedFilterIndex = index
        
        // Ottieni il filtro selezionato dall'array usato nella UI della barra filtri
        let availableFiltersNoXMP = ["Nessun filtro", "KodakGold200", "KodakPortra800", "Kodak Ektar", "Ilford HP5"]
        
        // Assicuriamoci che l'indice sia valido
        guard index < availableFiltersNoXMP.count else {
            print("❌ Indice filtro non valido: \(index)")
            return
        }
        
        let filterName = availableFiltersNoXMP[index]
        
        // Aggiungi log di debug
        print("🔍 Tentativo di applicare filtro: \(filterName) (indice \(index))")
        
        if filterName == "Nessun filtro" {
            // Ripristina l'immagine originale senza filtri
            currentImage = originalImage
            imageView.image = originalImage
            currentXMP = "Nessun filtro"
            
            // Fornisci feedback aptico
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            
            // Aggiorna la vista di debug
            updateFilterDebugInfo("Nessun filtro selezionato")
            
        } else if filterName == "KodakGold200" && KodakGoldFilter.shared.isCUBEFileAvailable {
            // Utilizzo del filtro KodakGold con file CUBE
            
            // Mostra un indicatore di caricamento
            let loadingView = showLoadingIndicator()
            
            // Applica il filtro in background
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else {
                    DispatchQueue.main.async { loadingView.removeFromSuperview() }
                    return
                }
                
                // Applica il filtro CUBE KodakGold200
                if let filteredImage = KodakGoldFilter.shared.applyKodakGold(to: self.originalImage) {
                    // Applica grana aggiuntiva se necessario
                    let finalImage = self.grainAmountValue > 0 
                        ? KodakGoldFilter.shared.enhanceWithGrain(image: filteredImage, amount: self.grainAmountValue) ?? filteredImage
                        : filteredImage
                    
                    // Torna al thread principale per aggiornare l'UI
                    DispatchQueue.main.async {
                        // Aggiorna l'immagine visualizzata
                        self.currentImage = finalImage
                        self.imageView.image = finalImage
                        self.currentXMP = filterName
                        
                        // Rimuovi l'indicatore di caricamento
                        loadingView.removeFromSuperview()
                        
                        // Fornisci feedback aptico
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        
                        // Aggiorna la vista di debug con i parametri del filtro
                        self.updateFilterDebugInfo("KodakGold200 (CUBE)\n\nUtilizzato il file LUT direttamente")
                        
                        print("✅ Filtro KodakGold200 da CUBE applicato con successo")
                    }
                } else {
                    DispatchQueue.main.async {
                        loadingView.removeFromSuperview()
                        self.showToast(message: "Impossibile applicare il filtro")
                        print("❌ Filtro CUBE KodakGold200 fallito")
                    }
                }
            }
        } else if filterName == "KodakPortra800" && KodakPortra800Filter.shared.isCUBEFileAvailable {
            // Utilizzo del filtro KodakPortra800 con file CUBE
            
            // Mostra un indicatore di caricamento
            let loadingView = showLoadingIndicator()
            
            // Applica il filtro in background
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else {
                    DispatchQueue.main.async { loadingView.removeFromSuperview() }
                    return
                }
                
                // Applica il filtro CUBE KodakPortra800
                if let filteredImage = KodakPortra800Filter.shared.applyKodakPortra800(to: self.originalImage) {
                    // Applica grana aggiuntiva se necessario
                    let finalImage = self.grainAmountValue > 0 
                        ? KodakPortra800Filter.shared.enhanceWithGrain(image: filteredImage, amount: self.grainAmountValue) ?? filteredImage
                        : filteredImage
                    
                    // Torna al thread principale per aggiornare l'UI
                    DispatchQueue.main.async {
                        // Aggiorna l'immagine visualizzata
                        self.currentImage = finalImage
                        self.imageView.image = finalImage
                        self.currentXMP = filterName
                        
                        // Rimuovi l'indicatore di caricamento
                        loadingView.removeFromSuperview()
                        
                        // Fornisci feedback aptico
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        
                        // Aggiorna la vista di debug con i parametri del filtro
                        self.updateFilterDebugInfo("KodakPortra800 (CUBE)\n\nUtilizzato il file LUT direttamente")
                        
                        print("✅ Filtro KodakPortra800 da CUBE applicato con successo")
                    }
                } else {
                    DispatchQueue.main.async {
                        loadingView.removeFromSuperview()
                        self.showToast(message: "Impossibile applicare il filtro")
                        print("❌ Filtro CUBE KodakPortra800 fallito")
                    }
                }
            }
        } else if filterName == "Kodak Ektar" && KodakEktarFilter.shared.isCUBEFileAvailable {
            // Utilizzo del filtro Kodak Ektar con file CUBE
            
            // Mostra un indicatore di caricamento
            let loadingView = showLoadingIndicator()
            
            // Log aggiuntivo per debug
            print("🎞️ Inizio applicazione filtro Kodak Ektar...")
            print("✅ File CUBE disponibile: \(KodakEktarFilter.shared.isCUBEFileAvailable)")
            
            // Applica il filtro in background
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else {
                    DispatchQueue.main.async { loadingView.removeFromSuperview() }
                    return
                }
                
                // Applica il filtro CUBE Kodak Ektar
                if let filteredImage = KodakEktarFilter.shared.applyKodakEktar(to: self.originalImage) {
                    // Applica grana aggiuntiva se necessario
                    let finalImage = self.grainAmountValue > 0 
                        ? KodakEktarFilter.shared.enhanceWithGrain(image: filteredImage, amount: self.grainAmountValue) ?? filteredImage
                        : filteredImage
                    
                    // Torna al thread principale per aggiornare l'UI
                    DispatchQueue.main.async {
                        // Aggiorna l'immagine visualizzata
                        self.currentImage = finalImage
                        self.imageView.image = finalImage
                        self.currentXMP = filterName
                        
                        // Rimuovi l'indicatore di caricamento
                        loadingView.removeFromSuperview()
                        
                        // Fornisci feedback aptico
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        
                        // Aggiorna la vista di debug con i parametri del filtro
                        self.updateFilterDebugInfo("Kodak Ektar (CUBE)\n\nUtilizzato il file LUT direttamente")
                        
                        print("✅ Filtro Kodak Ektar da CUBE applicato con successo")
                    }
                } else {
                    DispatchQueue.main.async {
                        loadingView.removeFromSuperview()
                        self.showToast(message: "Impossibile applicare il filtro Kodak Ektar")
                        print("❌ Filtro CUBE Kodak Ektar fallito")
                    }
                }
            }
        } else if filterName == "Ilford HP5" && IlfordHP5Filter.shared.isCUBEFileAvailable {
            // Utilizzo del filtro Ilford HP5 con file CUBE
            
            // Mostra un indicatore di caricamento
            let loadingView = showLoadingIndicator()
            
            // Log aggiuntivo per debug
            print("📸 Inizio applicazione filtro Ilford HP5...")
            print("✅ File CUBE disponibile: \(IlfordHP5Filter.shared.isCUBEFileAvailable)")
            
            // Applica il filtro in background
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else {
                    DispatchQueue.main.async { loadingView.removeFromSuperview() }
                    return
                }
                
                // Applica il filtro CUBE Ilford HP5
                if let filteredImage = IlfordHP5Filter.shared.applyIlfordHP5(to: self.originalImage) {
                    // Applica grana aggiuntiva se necessario
                    let finalImage = self.grainAmountValue > 0 
                        ? IlfordHP5Filter.shared.enhanceWithGrain(image: filteredImage, amount: self.grainAmountValue) ?? filteredImage
                        : filteredImage
                    
                    // Torna al thread principale per aggiornare l'UI
                    DispatchQueue.main.async {
                        // Aggiorna l'immagine visualizzata
                        self.currentImage = finalImage
                        self.imageView.image = finalImage
                        self.currentXMP = filterName
                        
                        // Rimuovi l'indicatore di caricamento
                        loadingView.removeFromSuperview()
                        
                        // Fornisci feedback aptico
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        
                        // Aggiorna la vista di debug con i parametri del filtro
                        self.updateFilterDebugInfo("Ilford HP5 (CUBE)\n\nUtilizzato il file LUT direttamente")
                        
                        print("✅ Filtro Ilford HP5 da CUBE applicato con successo")
                    }
                } else {
                    DispatchQueue.main.async {
                        loadingView.removeFromSuperview()
                        self.showToast(message: "Impossibile applicare il filtro Ilford HP5")
                        print("❌ Filtro CUBE Ilford HP5 fallito")
                    }
                }
            }
        } else {
            // Per tutti gli altri filtri, mostra un messaggio che informa che sono temporaneamente non disponibili
            showToast(message: "Filtro temporaneamente non disponibile")
            print("⚠️ Filtro XMP disabilitato: \(filterName)")
        }
    }
    
    // MARK: - Actions
    
    @objc private func cancelButtonTapped() {
        dismiss(animated: true, completion: nil)
    }
    
    @objc private func applyButtonTapped() {
        // Mostra indicatore di caricamento
        let loadingIndicator = showLoadingIndicator()
        
        // Crea una copia dell'immagine per evitare problemi di riferimento
        let finalImage = self.currentImage.copy() as! UIImage
        
        // Esegui il salvataggio in background per evitare blocchi UI
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            // Genera un identificatore univoco se non esiste
            let identifier = self.photoIdentifier ?? UUID().uuidString
            
            // Salva l'immagine originale in Documents directory se non è già salvata
            self.saveOriginalImage(self.originalImage, withIdentifier: identifier)
            
            // Salva i metadati per collegare la foto modificata all'originale
            self.saveEditMetadata(identifier: identifier)
            
            // Callback per notificare l'immagine modificata
            DispatchQueue.main.async {
                loadingIndicator.removeFromSuperview()
                self.showSaveSuccessToast {
                    self.onImageEdited?(finalImage)
                    self.dismiss(animated: true, completion: nil)
                }
            }
        }
    }
    
    // Salva l'immagine originale per poterla recuperare in futuro
    private func saveOriginalImage(_ image: UIImage, withIdentifier identifier: String) {
        let fileManager = FileManager.default
        guard let documentDirectory = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }
        
        let originalImagesDirectory = documentDirectory.appendingPathComponent("OriginalImages")
        
        // Crea la directory se non esiste
        if (!fileManager.fileExists(atPath: originalImagesDirectory.path)) {
            try? fileManager.createDirectory(at: originalImagesDirectory, withIntermediateDirectories: true)
        }
        
        // Percorso del file per l'immagine originale
        let filePath = originalImagesDirectory.appendingPathComponent("\(identifier).jpg")
        
        // Salva solo se il file non esiste già
        if (!fileManager.fileExists(atPath: filePath.path)) {
            if let imageData = image.jpegData(compressionQuality: 0.95) {
                try? imageData.write(to: filePath)
                print("✅ Immagine originale salvata: \(filePath.lastPathComponent)")
            }
        }
    }
    
    // Salva i metadati dell'editing per collegare la foto modificata all'originale
    private func saveEditMetadata(identifier: String) {
        let defaults = UserDefaults.standard
        var editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] ?? [:]
        
        // Aggiorna o crea i metadati della foto
        editedPhotos[identifier] = [
            "date": Date().timeIntervalSince1970,
            "filter": currentXMP,
            "exposure": exposureValue,
            "contrast": contrastValue,
            "saturation": saturationValue,
            "sharpness": sharpnessValue,
            "grain": grainAmountValue
        ]
        
        defaults.set(editedPhotos, forKey: "EditedPhotos")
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
            toastContainer.widthAnchor.constraint(equalToConstant: 220),
            toastContainer.heightAnchor.constraint(equalToConstant: 60),
            
            checkmarkImage.leadingAnchor.constraint(equalTo: toastContainer.leadingAnchor, constant: 20),
            checkmarkImage.centerYAnchor.constraint(equalTo: toastContainer.centerYAnchor),
            checkmarkImage.widthAnchor.constraint(equalToConstant: 26),
            checkmarkImage.heightAnchor.constraint(equalToConstant: 26),
            
            messageLabel.leadingAnchor.constraint(equalTo: checkmarkImage.trailingAnchor, constant: 12),
            messageLabel.centerYAnchor.constraint(equalTo: toastContainer.centerYAnchor)
        ])
        
        // Mostra il toast con animazione
        UIView.animate(withDuration: 0.3, animations: {
            toastContainer.alpha = 1
        }, completion: { _ in
            // Nascondi dopo 1.2 secondi
            UIView.animate(withDuration: 0.3, delay: 1.2, options: [], animations: {
                toastContainer.alpha = 0
            }, completion: { _ in
                toastContainer.removeFromSuperview()
                completion()
            })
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
        let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!
        
        // Scala la grana in base a size/frequency
        let scale = CGFloat(1.0 + (100.0 - size) / 50.0) // più size è alto, meno scala
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        let scaledNoise = noise.transformed(by: transform)
        
        // Riduci a bianco/nero per simulare la grana
        let monochrome = CIFilter(name: "CIColorControls", parameters: [
            kCIInputImageKey: scaledNoise,
            kCIInputSaturationKey: 0.0,
            kCIInputContrastKey: 1.9  // Aumentato da 1.5 a 1.7 per grana più definita
        ])!.outputImage!
        
        // Modula l'intensità della grana (ridotta per effetto più naturale)
        let grainAlpha = CGFloat(amount / 250.0)  // Ridotto da 300.0 a 250.0 per aumentare l'opacità max fino a ~40%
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
    
    private func showToast(message: String) {
        let toastLabel = UILabel()
        toastLabel.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        toastLabel.textColor = UIColor.white
        toastLabel.textAlignment = .center
        toastLabel.font = UIFont.systemFont(ofSize: 16)
        toastLabel.text = message
        toastLabel.alpha = 0.0
        toastLabel.layer.cornerRadius = 10
        toastLabel.clipsToBounds = true
        
        let toastWidth: CGFloat = 200
        let toastHeight: CGFloat = 40
        let toastX = (view.frame.size.width - toastWidth) / 2
        let toastY = view.frame.size.height - 150
        
        toastLabel.frame = CGRect(x: toastX, y: toastY, width: toastWidth, height: toastHeight)
        view.addSubview(toastLabel)
        
        UIView.animate(withDuration: 0.5, delay: 0.0, options: .curveEaseOut, animations: {
            toastLabel.alpha = 1.0
        }, completion: { _ in
            UIView.animate(withDuration: 0.5, delay: 1.0, options: .curveEaseIn, animations: {
                toastLabel.alpha = 0.0
            }, completion: { _ in
                toastLabel.removeFromSuperview()
            })
        })
    }
    
    // MARK: - Reset Button
    
    @objc private func resetButtonTapped() {
        // Ripristina l'immagine originale
        currentImage = originalImage
        imageView.image = originalImage
        
        // Ripristina i valori degli strumenti
        exposureValue = 0.0
        contrastValue = 0.0
        saturationValue = 0.0
        sharpnessValue = 0.0
        grainAmountValue = 0.0
        
        // Ripristina il filtro
        selectedFilterIndex = 0
        currentXMP = "Nessun filtro"
        
        // Fornisci feedback aptico
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // Mostra notifica di reset
        showToast(message: "Modifiche ripristinate")
        
        // Aggiorna la vista di debug
        if currentXMP == "Nessun filtro" {
            updateFilterDebugInfo("Nessun filtro selezionato")
        } else {
            updateFilterDebugInfo()
        }
    }
    
    // Setup della vista di debug per parametri filtri
    private func setupFilterDebugView() {
        let debugView = UITextView()
        debugView.isEditable = false
        debugView.isScrollEnabled = true
        debugView.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        debugView.textColor = UIColor.white
        debugView.font = UIFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        debugView.translatesAutoresizingMaskIntoConstraints = false
        debugView.layer.cornerRadius = 8
        debugView.textContainerInset = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        view.addSubview(debugView)
        
        NSLayoutConstraint.activate([
            debugView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 60),
            debugView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            debugView.widthAnchor.constraint(equalToConstant: 200),
            debugView.heightAnchor.constraint(equalToConstant: 300),
        ])
        
        filterDebugView = debugView
        updateFilterDebugInfo("Nessun filtro selezionato")
    }
    
    // Aggiorna la visualizzazione di debug con le informazioni del filtro
    private func updateFilterDebugInfo(_ message: String? = nil) {
        guard isDebugViewVisible, let debugView = filterDebugView else { return }
        
        if let message = message {
            debugView.text = message
            return
        }
        
        var debugText = "Filtro: \(currentXMP)\n\n"
        
        // Controllo se è un filtro CUBE
        if currentXMP == "KodakGold200" || currentXMP == "KodakPortra800" {
            debugText += "Filtro CUBE applicato direttamente\n\n"
            debugText += "Modificato:\n"
            debugText += formatDebugValue("Grain Utente", grainAmountValue, nonZeroOnly: true)
        } else {
            debugText += "Nessun parametro disponibile"
        }
        
        debugView.text = debugText
    }
    
    // Helper per formattare i valori di debug
    private func formatDebugValue<T>(_ name: String, _ value: T?, nonZeroOnly: Bool = false) -> String {
        guard let value = value else { return "" }
        
        // Per i valori numerici, controlla se sono zero quando nonZeroOnly è true
        if nonZeroOnly {
            if let numValue = value as? NSNumber, numValue.doubleValue == 0 {
                return ""
            }
        }
        
        return "\(name): \(value)\n"
    }
    
    @objc private func restoreButtonTapped() {
        // Mostra un alert di conferma
        let alert = UIAlertController(
            title: "Ripristina originale",
            message: "Sei sicuro di voler ripristinare la foto originale? Questa azione non può essere annullata.",
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Annulla", style: .cancel))
        alert.addAction(UIAlertAction(title: "Ripristina", style: .destructive) { [weak self] _ in
            self?.onRestoreRequested?()
            self?.dismiss(animated: true)
        })
        
        present(alert, animated: true)
    }
}

// MARK: - FiltersBarView

struct FiltersBarView: View {
    let filters: [String]
    let abbreviations: [String: String]
    let filterPreviews: [UIImage]
    @Binding var selectedIndex: Int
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
        .background(Color(MOYAColors.texture.withAlphaComponent(0.85)))
        .cornerRadius(15)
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
                .foregroundColor(isSelected ? Color(MOYAColors.uiElements) : Color(MOYAColors.mainText))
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
        
        var icon: String {
            switch self {
            case .exposure:
                return "sun.max.fill"
            case .contrast:
                return "circle.lefthalf.filled"
            case .saturation:
                return "drop.fill"
            case .sharpness:
                return "viewfinder.circle.fill"
            case .grain:
                return "seal.fill"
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
        VStack(spacing: 10) {
            // Grid di bottoni degli strumenti
            toolsGridView
            
            // Se uno strumento è selezionato, mostra il relativo slider
            if let tool = selectedTool {
                sliderView(for: tool)
            }
        }
        .padding(.vertical, 10)
        .background(Color(MOYAColors.texture.withAlphaComponent(0.85)))
        .cornerRadius(15)
    }
    
    // Vista della griglia degli strumenti
    private var toolsGridView: some View {
        HStack(spacing: 16) {
            Spacer()
            
            ForEach(Tool.allCases) { tool in
                toolButton(for: tool)
            }
            
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.top, 5)
    }
    
    // Visualizzazione dello slider per lo strumento selezionato
    @ViewBuilder
    private func sliderView(for tool: Tool) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(tool.rawValue)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(MOYAColors.uiElements))
                
                Spacer()
                
                Text(formattedValue(currentValue(for: tool)))
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundColor(Color(MOYAColors.uiElements))
            }
            .padding(.horizontal, 20)
            
            customSlider(for: tool)
                .frame(height: 30)
                .padding(.horizontal, 20)
        }
    }
    
    // Crea un bottone per uno strumento specifico
    private func toolButton(for tool: Tool) -> some View {
        Button(action: {
            withAnimation(.easeInOut(duration: 0.2)) {
                if selectedTool == tool {
                    selectedTool = nil // Toggle off if already selected
                } else {
                    selectedTool = tool // Select the tool
                }
            }
        }) {
            VStack(spacing: 4) {
                Image(systemName: tool.icon)
                    .font(.system(size: 18))
                    .foregroundColor(selectedTool == tool ? Color(MOYAColors.uiElements) : Color(MOYAColors.uiElements.withAlphaComponent(0.8)))
                
                Text(tool.rawValue)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(selectedTool == tool ? Color(MOYAColors.uiElements) : Color(MOYAColors.uiElements.withAlphaComponent(0.8)))
            }
            .frame(width: 60, height: 40)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(selectedTool == tool ? Color(MOYAColors.uiElements.withAlphaComponent(0.2)) : Color.clear)
            )
        }
    }
    
    // Restituisce lo slider appropriato per lo strumento selezionato
    @ViewBuilder
    private func customSlider(for tool: Tool) -> some View {
        let binding = self.binding(for: tool)
        
        Slider(
            value: binding,
            in: -1...1,
            step: 0.01
        )
        .onAppear {
            // Reset tracking state when slider appears
            isDraggingSlider = false
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    isDraggingSlider = true
                }
                .onEnded { _ in
                    isDraggingSlider = false
                    applyFinalAdjustment(for: tool)
                }
        )
        .accentColor(Color(MOYAColors.uiElements))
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
            return Binding<Float>(
                get: { self.exposureValue },
                set: { newValue in 
                    self.exposureValue = newValue
                    self.onExposureChanged(newValue)
                }
            )
        case .contrast:
            return Binding<Float>(
                get: { self.contrastValue },
                set: { newValue in 
                    self.contrastValue = newValue
                    self.onContrastChanged(newValue)
                }
            )
        case .saturation:
            return Binding<Float>(
                get: { self.saturationValue },
                set: { newValue in 
                    self.saturationValue = newValue
                    self.onSaturationChanged(newValue)
                }
            )
        case .sharpness:
            return Binding<Float>(
                get: { self.sharpnessValue },
                set: { newValue in 
                    self.sharpnessValue = newValue
                    self.onSharpnessChanged(newValue)
                }
            )
        case .grain:
            return Binding<Float>(
                get: { self.grainValue },
                set: { newValue in 
                    self.grainValue = newValue
                    self.onGrainChanged(newValue)
                }
            )
        }
    }
    
    // Ottiene il valore corrente per lo strumento
    private func currentValue(for tool: Tool) -> Float {
        switch tool {
        case .exposure:
            return exposureValue
        case .contrast:
            return contrastValue
        case .saturation:
            return saturationValue
        case .sharpness:
            return sharpnessValue
        case .grain:
            return grainValue
        }
    }
    
    // Formatta i valori per la visualizzazione
    private func formattedValue(_ value: Float) -> String {
        if value > 0 {
            return "+\(Int(value * 100))"
        } else {
            return "\(Int(value * 100))"
        }
    }
}
