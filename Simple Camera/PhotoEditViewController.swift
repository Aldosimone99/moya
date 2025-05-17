import UIKit
import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import MobileCoreServices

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
    
    // Aggiungi questa variabile mancante per il timer di debouncing
    private var adjustmentTimer: Timer?
    
    // Aggiungi questa proprietà per memorizzare l'immagine con filtro applicato
    private var filteredImage: UIImage?
    
    // Flag per tracciare se è stato applicato un filtro
    private var hasFilterApplied = false
    
    // Nome del filtro applicato per uso interno
    private var appliedFilterName: String = "Nessun filtro"
    
    // Aggiungi proprietà per lo zoom
    private var scrollView: UIScrollView!
    private var currentZoomScale: CGFloat = 1.0
    private var minimumZoomScale: CGFloat = 1.0
    private var maximumZoomScale: CGFloat = 5.0 // L'utente può ingrandire fino a 5 volte
    
    // MARK: - Initialization
    
    init(image: UIImage) {
        // Initialize properties before super.init
        self.originalImage = image
        self.currentImage = image
        self.showRestoreButton = false  // Inizializza esplicitamente a false
        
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
        
        // Controlla se ci sono modifiche salvate per questa immagine
        checkForSavedEdits()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // Nuovo metodo per l'inizializzazione con foto ed identificatore
    convenience init(image: UIImage, identifier: String?) {
        self.init(image: image)
        if let id = identifier {
            self.photoIdentifier = id
            print("📱 PhotoEditViewController inizializzato con ID: \(id)")
        } else {
            print("⚠️ PhotoEditViewController inizializzato senza ID")
        }
    }
    
    // Nuovo metodo per controllare se ci sono modifiche salvate
    private func checkForSavedEdits() {
        if let identifier = self.photoIdentifier {
            loadSavedEdits(identifier: identifier)
        }
    }
    
    // Modifico il metodo loadSavedEdits per aggiornare anche l'UI quando carica le modifiche
    private func loadSavedEdits(identifier: String) {
        print("🔍 Cercando modifiche salvate per identificatore: \(identifier)")
        
        let defaults = UserDefaults.standard
        if let editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] {
            print("📋 Elenco foto modificate trovate in UserDefaults: \(editedPhotos.keys)")
            
            if let photoData = editedPhotos[identifier] {
                print("✅ Trovati dati salvati per l'identificatore: \(identifier)")
                
                // Attiva il pulsante di ripristino poiché questa foto ha modifiche salvate
                self.showRestoreButton = true
                print("✅ Pulsante ripristino attivato: showRestoreButton = \(self.showRestoreButton)")
                
                // Carica i valori delle modifiche
                if let exposureValue = photoData["exposure"] as? Float {
                    self.exposureValue = exposureValue
                    print("   ↪ Esposizione caricata: \(exposureValue)")
                }
                
                if let contrastValue = photoData["contrast"] as? Float {
                    self.contrastValue = contrastValue
                    print("   ↪ Contrasto caricato: \(contrastValue)")
                }
                
                if let saturationValue = photoData["saturation"] as? Float {
                    self.saturationValue = saturationValue
                    print("   ↪ Saturazione caricata: \(saturationValue)")
                }
                
                if let sharpnessValue = photoData["sharpness"] as? Float {
                    self.sharpnessValue = sharpnessValue
                    print("   ↪ Nitidezza caricata: \(sharpnessValue)")
                }
                
                if let grainValue = photoData["grain"] as? Float {
                    self.grainAmountValue = grainValue
                    print("   ↪ Grana caricata: \(grainValue)")
                }
                
                // Salva il filtro da applicare inizialmente
                if let filterName = photoData["filter"] as? String {
                    self.appliedFilterName = filterName
                    self.currentXMP = filterName
                    print("   ↪ Filtro caricato: \(filterName)")
                    
                    // Impostiamo un flag per applicare il filtro dopo il caricamento dell'UI
                    self.hasFilterApplied = (filterName != "Nessun filtro")
                    
                    // Aggiorna l'indice del filtro selezionato
                    let availableFiltersNoXMP = ["Nessun filtro", "KodakGold200", "KodakPortra400", "KodakPortra800", "KodakEktar", "Ilford HP5", "CineStill800T"]
                    if let index = availableFiltersNoXMP.firstIndex(of: filterName) {
                        self.selectedFilterIndex = index
                    }
                }
            } else {
                print("⚠️ Nessun dato trovato per l'identificatore: \(identifier) nelle foto modificate")
                self.showRestoreButton = false
            }
        } else {
            print("⚠️ Nessuna foto modificata trovata in UserDefaults")
            self.showRestoreButton = false
        }
    }
    
    // MARK: - Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        // Debug all'avvio
        debugEditedPhotos()
        
        // Carica le modifiche salvate PRIMA di setupUI
        if let identifier = self.photoIdentifier {
            loadSavedEdits(identifier: identifier)
        }
        
        setupUI()
        
        // Assicura che le barre degli strumenti mostrino i valori corretti
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self = self else { return }
            self.updateToolsUI()
        }
        
        // Aggiungiamo un delay per applicare il filtro dopo che l'UI è completamente caricata
        if hasFilterApplied {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self = self else { return }
                print("🔄 Applicazione automatica del filtro: \(self.appliedFilterName)")
                self.applyFilterByName(self.appliedFilterName)
                
                // Forza l'aggiornamento della selezione visiva
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    self.updateFilterSelection(self.selectedFilterIndex)
                }
            }
        }
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        // Assicurati che lo zoom sia resettato anche dopo che la vista ha completato il layout
        if scrollView != nil && scrollView.zoomScale != minimumZoomScale {
            scrollView.zoomScale = minimumZoomScale
        }
        
        // Assicurati che l'immagine sia centrata nello scrollview
        scrollViewDidZoom(scrollView)
    }
    
    // MARK: - UI Setup
    
    private func setupUI() {
        // Configura lo sfondo
        view.backgroundColor = MOYAColors.background
        
        // Configura lo ScrollView e ImageView con zoom
        setupScrollViewForZoom()
        
        // Configura i pulsanti principali
        setupButtons()
        
        // Configura i pulsanti delle modalità di editing
        setupEditModeButtons()
        
        // Aggiungi il bottone per ripristinare l'immagine originale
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
    }

    private func setupScrollViewForZoom() {
        // Crea uno ScrollView che contiene l'ImageView per supportare zoom e panning
        scrollView = UIScrollView(frame: view.bounds)
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.delegate = self
        scrollView.minimumZoomScale = minimumZoomScale
        scrollView.maximumZoomScale = maximumZoomScale
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.clipsToBounds = false
        scrollView.backgroundColor = .clear
        // Assicurati che lo zoom iniziale sia impostato al minimo
        scrollView.zoomScale = minimumZoomScale
        view.addSubview(scrollView)
        
        // Crea il contenitore per l'immagine
        imageView = UIImageView(image: currentImage)
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.isUserInteractionEnabled = true // Necessario per i gesture recognizer
        scrollView.addSubview(imageView)
        
        // Posiziona lo ScrollView
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 60),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -150)
        ])
        
        // Imposta le dimensioni dell'ImageView
        let imgSize = currentImage.size
        let aspectRatio = imgSize.width / imgSize.height
        let screenWidth = view.bounds.width
        let screenHeight = view.bounds.height - 210 // Spazio per button e tools
        
        var imageWidth: CGFloat
        var imageHeight: CGFloat
        
        if aspectRatio > screenWidth / screenHeight {
            // L'immagine è più larga che alta
            imageWidth = screenWidth
            imageHeight = screenWidth / aspectRatio
        } else {
            // L'immagine è più alta che larga
            imageHeight = screenHeight
            imageWidth = screenHeight * aspectRatio
        }
        
        // Rimuovi la traduzione automatica dei constraints per usare frame
        imageView.translatesAutoresizingMaskIntoConstraints = true
        imageView.frame = CGRect(x: 0, y: 0, width: imageWidth, height: imageHeight)
        scrollView.contentSize = CGSize(width: imageWidth, height: imageHeight)
        
        // Centra l'immagine nello scrollview
        let horizontalPadding = max(0, (screenWidth - imageWidth) / 2)
        let verticalPadding = max(0, (screenHeight - imageHeight) / 2)
        scrollView.contentInset = UIEdgeInsets(top: verticalPadding, left: horizontalPadding, 
                                               bottom: verticalPadding, right: horizontalPadding)
        
        // Reset esplicito dello zoom e della posizione
        scrollView.zoomScale = minimumZoomScale
        scrollView.contentOffset = .zero
        
        // Aggiungi il doppio tap per reset zoom
        let doubleTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTapGesture.numberOfTapsRequired = 2
        imageView.addGestureRecognizer(doubleTapGesture)
    }

    // Nuovo handler per il doppio tap
    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > minimumZoomScale {
            // Se ingrandito, torna alla scala normale con animazione
            scrollView.setZoomScale(minimumZoomScale, animated: true)
        } else {
            // Altrimenti zoom verso il punto toccato
            let location = gesture.location(in: imageView)
            let zoomRect = calculateZoomRectForScale(scrollView.maximumZoomScale / 2, withCenter: location)
            scrollView.zoom(to: zoomRect, animated: true)
        }
    }

    // Helper per calcolare il rettangolo di zoom
    private func calculateZoomRectForScale(_ scale: CGFloat, withCenter center: CGPoint) -> CGRect {
        var zoomRect = CGRect.zero
        zoomRect.size.width = scrollView.frame.size.width / scale
        zoomRect.size.height = scrollView.frame.size.height / scale
        zoomRect.origin.x = center.x - (zoomRect.size.width / 2)
        zoomRect.origin.y = center.y - (zoomRect.size.height / 2)
        return zoomRect
    }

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
        // Cambiamo l'icona per indicare che ripristina all'originale
        resetButton.setImage(UIImage(systemName: "arrow.clockwise.circle"), for: .normal)
        resetButton.tintColor = .systemRed // Cambiato colore per indicare azione distruttiva
        resetButton.backgroundColor = MOYAColors.texture
        resetButton.layer.cornerRadius = 20
        resetButton.translatesAutoresizingMaskIntoConstraints = false
        // Assegniamo direttamente l'azione di ripristino originale
        resetButton.addTarget(self, action: #selector(restoreButtonTapped), for: .touchUpInside)
        view.addSubview(resetButton)
        
        // Posiziona il pulsante reset nello stesso "livello" dei pulsanti modalità ma all'estrema destra
        NSLayoutConstraint.activate([
            resetButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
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
        let availableFiltersNoXMP = ["Nessun filtro", "KodakGold200", "KodakPortra400", "KodakPortra800", "KodakEktar", "Ilford HP5", "CineStill800T"]
        
        // DEBUG: Verifica disponibilità dei filtri CUBE
        print("🧪 DEBUG disponibilità filtri:")
        print("- KodakGold200: \(KodakGoldFilter.shared.isCUBEFileAvailable)")
        print("- KodakPortra400: \(KodakPortra400Filter.shared.isCUBEFileAvailable)")
        print("- KodakPortra800: \(KodakPortra800Filter.shared.isCUBEFileAvailable)")
        print("- Kodak Ektar: \(KodakEktarFilter.shared.isCUBEFileAvailable)")
        print("- Ilford HP5: \(IlfordHP5Filter.shared.isCUBEFileAvailable)")
        print("- CineStill800T: \(CineStill800TFilter.shared.isCUBEFileAvailable)")
        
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
                set: { 
                    self.selectedFilterIndex = $0
                    // CORREZIONE: Assicurati che la selezione sia visivamente aggiornata
                    self.updateFilterSelection($0)
                }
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
                set: { newValue in 
                    self.exposureValue = newValue
                    self.debouncedApplyAdjustments()
                }
            ),
            contrastValue: Binding<Float>(
                get: { self.contrastValue },
                set: { newValue in 
                    self.contrastValue = newValue
                    self.debouncedApplyAdjustments()
                }
            ),
            saturationValue: Binding<Float>(
                get: { self.saturationValue },
                set: { newValue in 
                    self.saturationValue = newValue
                    self.debouncedApplyAdjustments()
                }
            ),
            sharpnessValue: Binding<Float>(
                get: { self.sharpnessValue },
                set: { newValue in 
                    self.sharpnessValue = newValue
                    self.debouncedApplyAdjustments()
                }
            ),
            grainValue: Binding<Float>(
                get: { self.grainAmountValue },
                set: { newValue in 
                    self.grainAmountValue = newValue
                    self.debouncedApplyAdjustments()
                }
            ),
            initialSelectedTool: getInitialSelectedTool() // Nuova proprietà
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
    private func debouncedApplyAdjustments() {
        // Annulla il timer precedente se esiste
        adjustmentTimer?.invalidate()
        
        // Debug per verificare che questo metodo venga chiamato
        print("🔄 Debouncing adjustments: exposure=\(exposureValue), contrast=\(contrastValue), saturation=\(saturationValue)")
        
        // Mostra immediatamente un'anteprima a bassa qualità per feedback rapido
        showLowQualityPreviewImmediate()
        
        // Crea un nuovo timer che applicherà le modifiche dopo un breve ritardo
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) { [weak self] _ in
            DispatchQueue.main.async {
                self?.applyAllAdjustments()
            }
        }
    }
    
    // Mostra una versione a bassa qualità dell'immagine durante l'editing
    private func showLowQualityPreviewImmediate() {
        // Assicuriamoci di non essere già in elaborazione
        guard !isCurrentlyProcessing else { return }
        
        isCurrentlyProcessing = true
        isLowQualityPreviewMode = true
        
        // Aggiungiamo un'indicazione visiva che il filtro è in elaborazione
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            
            // Applica subito un'anteprima veloce senza cambio thread per evitare ritardi
            if let previewImage = self.applyFastManualAdjustments(to: self.originalImage, skipExpensiveEffects: true) {
                self.imageView.image = previewImage
            }
            
            // Reset del flag di elaborazione per consentire nuove modifiche
            self.isCurrentlyProcessing = false
        }
    }
    
    // Add the missing applyAllAdjustments method with improved stability
    private func applyAllAdjustments() {
        print("✅ Applying all adjustments with high quality")
        
        // Flag that we want high quality now
        isLowQualityPreviewMode = false
        
        // Cancel any in-progress fast adjustments
        isCurrentlyProcessing = true
        
        // Process high-quality adjustment in background
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            // Usa l'immagine appropriata come base (filtrata o originale)
            let imageToAdjust = self.hasFilterApplied && self.filteredImage != nil ? 
                                self.filteredImage! : self.originalImage
            
            if let highQualityImage = self.applyManualAdjustments(to: imageToAdjust) {
                DispatchQueue.main.async {
                    // Usa il nuovo metodo invece di assegnare direttamente
                    self.updateImageWhileMaintainingZoom(highQualityImage)
                    self.isCurrentlyProcessing = false
                    
                    print("✅ High quality image applied successfully")
                }
            } else {
                DispatchQueue.main.async {
                    print("⚠️ Failed to apply high quality adjustments")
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
    
    // Fast manual adjustments with options to skip expensive operations - versione più sicura
    private func applyFastManualAdjustments(to image: UIImage, skipExpensiveEffects: Bool) -> UIImage? {
        return autoreleasepool { () -> UIImage? in
            // Riduzione dimensioni per preview rapida
            let thumbnailSize = CGSize(width: 1200, height: 1200)
            let thumbnailImage = createThumbnail(from: image, size: thumbnailSize)
            
            // Utilizza l'immagine filtrata se disponibile, altrimenti usa l'originale
            let baseImage = hasFilterApplied && filteredImage != nil ? 
                            createThumbnail(from: filteredImage!, size: thumbnailSize) : 
                            thumbnailImage
            
            // Usa il CGImage come fonte preferita per la CIImage
            var ciImage: CIImage?
            
            if let cgImage = baseImage.cgImage {
                ciImage = CIImage(cgImage: cgImage)
            } else {
                // Come fallback, crea dalla UIImage direttamente
                ciImage = CIImage(image: baseImage)
            }
            
            guard let outputImage = ciImage else { return nil }
            
            // Usa un contesto più semplice per rendering veloce
            let tempContext = CIContext(options: [
                .priorityRequestLow: true,
                .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
            ])
            
            var processedImage = outputImage
            
            // Limita gli errori durante l'applicazione dei filtri
            do {
                // Apply basic adjustments
                if self.exposureValue != 0 {
                    guard let filter = CIFilter(name: "CIExposureAdjust") else { return nil }
                    filter.setValue(processedImage, forKey: kCIInputImageKey)
                    filter.setValue(self.exposureValue, forKey: kCIInputEVKey)
                    if let output = filter.outputImage {
                        processedImage = output
                    }
                }
                
                if self.contrastValue != 0 || self.saturationValue != 0 {
                    guard let filter = CIFilter(name: "CIColorControls") else { return nil }
                    filter.setValue(processedImage, forKey: kCIInputImageKey)
                    filter.setValue(self.contrastValue + 1.0, forKey: kCIInputContrastKey)
                    filter.setValue(self.saturationValue + 1.0, forKey: kCIInputSaturationKey)
                    if let output = filter.outputImage {
                        processedImage = output
                    }
                }
                
                // Skip expensive effects during fast preview
                if !skipExpensiveEffects {
                    // Applica effetti più pesanti solo se necessario
                    if self.sharpnessValue > 0 {
                        guard let filter = CIFilter(name: "CISharpenLuminance") else { return nil }
                        filter.setValue(processedImage, forKey: kCIInputImageKey)
                        filter.setValue(self.sharpnessValue * 2.0, forKey: kCIInputSharpnessKey)
                        if let output = filter.outputImage {
                            processedImage = output
                        }
                    }
                    
                    // Per la preview veloce, usa un valore di grana più basso
                    if self.grainAmountValue > 0 {
                        // Salta completamente la grana in preview per risparmiare memoria
                        // o applica una grana molto leggera
                        if self.grainAmountValue > 0.3 {
                            if let temporaryImage = try? tempContext.createCGImage(processedImage, from: processedImage.extent) {
                                let tempUIImage = UIImage(cgImage: temporaryImage)
                                // Riduce drasticamente l'intensità della grana per l'anteprima
                                let previewGrainAmount = min(20.0, self.grainAmountValue * 50.0)
                                if let grainImage = KodakPortra400Filter.shared.enhanceWithGrain(
                                    image: tempUIImage, 
                                    amount: previewGrainAmount
                                ) {
                                    if let grainCIImage = CIImage(image: grainImage) {
                                        processedImage = grainCIImage
                                    }
                                }
                            }
                        }
                    }
                }
                
                // Crea un CGImage dal contesto temporaneo con gestione errori migliorata
                guard let cgImage = try? tempContext.createCGImage(processedImage, from: processedImage.extent) else {
                    return nil
                }
                
                // Crea una nuova UIImage con l'orientamento corretto
                return UIImage(cgImage: cgImage, scale: 1.0, orientation: baseImage.imageOrientation)
            } catch {
                print("⚠️ Errore durante l'applicazione dei filtri rapidi: \(error)")
                return baseImage  // Fallback all'immagine originale
            }
        }
    }
    
    // Optimize manual adjustments for better performance
    private func applyManualAdjustments(to image: UIImage) -> UIImage? {
        // CORREZIONE: Migliorata gestione dell'autoreleasepool
        return autoreleasepool { () -> UIImage? in
            // Utilizza l'immagine filtrata se disponibile
            let baseImage = hasFilterApplied && filteredImage != nil ? filteredImage! : image
            
            // Crea CIImage in modo protetto
            guard let ciImage = CIImage(image: baseImage) else { return nil }
            var processedImage = ciImage
            
            // Usa un nuovo contesto per ogni chiamata
            let adjustmentContext = CIContext(options: nil)
            
            // Apply all adjustments
            // Exposure
            if self.exposureValue != 0 {
                guard let filter = CIFilter(name: "CIExposureAdjust") else { return nil }
                filter.setValue(processedImage, forKey: kCIInputImageKey)
                filter.setValue(self.exposureValue, forKey: kCIInputEVKey)
                if let output = filter.outputImage {
                    processedImage = output
                }
            }
            
            // Color controls
            if self.contrastValue != 0 || self.saturationValue != 0 {
                guard let filter = CIFilter(name: "CIColorControls") else { return nil }
                filter.setValue(processedImage, forKey: kCIInputImageKey)
                filter.setValue(self.contrastValue + 1.0, forKey: kCIInputContrastKey)
                filter.setValue(self.saturationValue + 1.0, forKey: kCIInputSaturationKey)
                if let output = filter.outputImage {
                    processedImage = output
                }
            }
            
            // Sharpness
            if self.sharpnessValue > 0 {
                guard let filter = CIFilter(name: "CISharpenLuminance") else { return nil }
                filter.setValue(processedImage, forKey: kCIInputImageKey)
                filter.setValue(self.sharpnessValue * 2.0, forKey: kCIInputSharpnessKey)
                if let output = filter.outputImage {
                    processedImage = output
                }
            }
            
            // Grain - applicazione sicura
            if self.grainAmountValue > 0 {
                // CORREZIONE: Gestione più sicura della conversione dell'immagine
                if let cgImage = adjustmentContext.createCGImage(processedImage, from: processedImage.extent) {
                    let ciUIImage = UIImage(cgImage: cgImage)
                    // Limitazione del valore della grana per prevenire crash
                    let safeGrainAmount = min(100.0, self.grainAmountValue * 100.0)
                    if let grainImage = KodakPortra400Filter.shared.enhanceWithGrain(
                        image: ciUIImage, 
                        amount: safeGrainAmount
                    ) {
                        if let grainCIImage = CIImage(image: grainImage) {
                            processedImage = grainCIImage
                        }
                    }
                }
            }
            
            // Crea il risultato finale
            guard let cgImage = adjustmentContext.createCGImage(processedImage, from: processedImage.extent) else {
                return nil
            }
            
            return UIImage(cgImage: cgImage, scale: 1.0, orientation: baseImage.imageOrientation)
        }
    }
    
    // Nuovo metodo per applicare le modifiche manuali senza la grana (usato dopo l'applicazione del filtro)
    private func applyManualAdjustmentsWithoutGrain(to image: UIImage) -> UIImage? {
        var processedImage: CIImage
        if let ciImage = CIImage(image: image) {
            processedImage = ciImage
        } else {
            return nil
        }
        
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
            filter.setValue(sharpnessValue * 2.0, forKey: kCIInputSharpnessKey)
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // Non applichiamo la grana qui perché presumibilmente è già stata applicata dal filtro
        
        if let cgImage = context.createCGImage(processedImage, from: processedImage.extent) {
            return UIImage(cgImage: cgImage, scale: 1.0, orientation: image.imageOrientation)
        }
        
        return nil
    }
    
    // MARK: - Filter Generation and Application
    
    private func applyFilter(at index: Int) {
        selectedFilterIndex = index
        
        // Ottieni il filtro selezionato dall'array usato nella UI della barra filtri
        let availableFiltersNoXMP = ["Nessun filtro", "KodakGold200", "KodakPortra400", "KodakPortra800", "KodakEktar", "Ilford HP5", "CineStill800T"]
        
        // Assicuriamoci che l'indice sia valido
        guard index < availableFiltersNoXMP.count else {
            print("❌ Indice filtro non valido: \(index)")
            return
        }
        
        let filterName = availableFiltersNoXMP[index]
        
        // Aggiungi log di debug
        print("🔍 Tentativo di applicare filtro: \(filterName) (indice \(index))")
        
        // Salva il nome del filtro attualmente applicato
        self.appliedFilterName = filterName
        
        if filterName == "Nessun filtro" {
            // Ripristina l'immagine originale senza filtri
            currentImage = originalImage
            imageView.image = originalImage
            currentXMP = "Nessun filtro"
            
            // Reset dell'immagine con filtro
            self.filteredImage = nil
            self.hasFilterApplied = false
            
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
                    
                    // Applica tutte le altre regolazioni manuali
                    var imageToDisplay = finalImage
                    if self.exposureValue != 0 || self.contrastValue != 0 || 
                       self.saturationValue != 0 || self.sharpnessValue > 0 {
                        if let adjustedImage = self.applyManualAdjustmentsWithoutGrain(to: finalImage) {
                            imageToDisplay = adjustedImage
                        }
                    }
                    
                    // Torna al thread principale per aggiornare l'UI
                    DispatchQueue.main.async {
                        // Salva l'immagine filtrata
                        self.filteredImage = finalImage
                        self.hasFilterApplied = true
                        
                        // Aggiorna l'immagine visualizzata
                        self.currentImage = imageToDisplay
                        self.imageView.image = imageToDisplay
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
        } else if filterName == "KodakPortra400" && KodakPortra400Filter.shared.isCUBEFileAvailable {
            // Utilizzo del filtro KodakPortra400 con file CUBE
            
            // Mostra un indicatore di caricamento
            let loadingView = showLoadingIndicator()
            
            // Applica il filtro in background
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else {
                    DispatchQueue.main.async { loadingView.removeFromSuperview() }
                    return
                }
                
                // Applica il filtro CUBE KodakPortra400
                if let filteredImage = KodakPortra400Filter.shared.applyKodakPortra400(to: self.originalImage) {
                    // Applica grana aggiuntiva se necessario
                    let finalImage = self.grainAmountValue > 0 
                        ? KodakPortra400Filter.shared.enhanceWithGrain(image: filteredImage, amount: self.grainAmountValue) ?? filteredImage
                        : filteredImage
                    
                    // Applica tutte le altre regolazioni manuali
                    var imageToDisplay = finalImage
                    if self.exposureValue != 0 || self.contrastValue != 0 || 
                       self.saturationValue != 0 || self.sharpnessValue > 0 {
                        if let adjustedImage = self.applyManualAdjustmentsWithoutGrain(to: finalImage) {
                            imageToDisplay = adjustedImage
                        }
                    }
                    
                    // Torna al thread principale per aggiornare l'UI
                    DispatchQueue.main.async {
                        // Salva l'immagine filtrata
                        self.filteredImage = finalImage
                        self.hasFilterApplied = true
                        
                        // Aggiorna l'immagine visualizzata
                        self.currentImage = imageToDisplay
                        self.imageView.image = imageToDisplay
                        self.currentXMP = filterName
                        
                        // Rimuovi l'indicatore di caricamento
                        loadingView.removeFromSuperview()
                        
                        // Fornisci feedback aptico
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        
                        // Aggiorna la vista di debug con i parametri del filtro
                        self.updateFilterDebugInfo("KodakPortra400 (CUBE)\n\nUtilizzato il file LUT direttamente")
                        
                        print("✅ Filtro KodakPortra400 da CUBE applicato con successo")
                    }
                } else {
                    DispatchQueue.main.async {
                        loadingView.removeFromSuperview()
                        self.showToast(message: "Impossibile applicare il filtro")
                        print("❌ Filtro CUBE KodakPortra400 fallito")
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
                    
                    // Applica tutte le altre regolazioni manuali
                    var imageToDisplay = finalImage
                    if self.exposureValue != 0 || self.contrastValue != 0 || 
                       self.saturationValue != 0 || self.sharpnessValue > 0 {
                        if let adjustedImage = self.applyManualAdjustmentsWithoutGrain(to: finalImage) {
                            imageToDisplay = adjustedImage
                        }
                    }
                    
                    // Torna al thread principale per aggiornare l'UI
                    DispatchQueue.main.async {
                        // Salva l'immagine filtrata
                        self.filteredImage = finalImage
                        self.hasFilterApplied = true
                        
                        // Aggiorna l'immagine visualizzata
                        self.currentImage = imageToDisplay
                        self.imageView.image = imageToDisplay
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
        } else if filterName == "KodakEktar" && KodakEktarFilter.shared.isCUBEFileAvailable {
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
                    
                    // Applica tutte le altre regolazioni manuali
                    var imageToDisplay = finalImage
                    if self.exposureValue != 0 || self.contrastValue != 0 || 
                       self.saturationValue != 0 || self.sharpnessValue > 0 {
                        if let adjustedImage = self.applyManualAdjustmentsWithoutGrain(to: finalImage) {
                            imageToDisplay = adjustedImage
                        }
                    }
                    
                    // Torna al thread principale per aggiornare l'UI
                    DispatchQueue.main.async {
                        // Salva l'immagine filtrata
                        self.filteredImage = finalImage
                        self.hasFilterApplied = true
                        
                        // Aggiorna l'immagine visualizzata
                        self.currentImage = imageToDisplay
                        self.imageView.image = imageToDisplay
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
                    
                    // Applica tutte le altre regolazioni manuali
                    var imageToDisplay = finalImage
                    if self.exposureValue != 0 || self.contrastValue != 0 || 
                       self.saturationValue != 0 || self.sharpnessValue > 0 {
                        if let adjustedImage = self.applyManualAdjustmentsWithoutGrain(to: finalImage) {
                            imageToDisplay = adjustedImage
                        }
                    }
                    
                    // Torna al thread principale per aggiornare l'UI
                    DispatchQueue.main.async {
                        // Salva l'immagine filtrata
                        self.filteredImage = finalImage
                        self.hasFilterApplied = true
                        
                        // Aggiorna l'immagine visualizzata
                        self.currentImage = imageToDisplay
                        self.imageView.image = imageToDisplay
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
        } else if filterName == "CineStill800T" {
            // log di ingresso e disponibilità
            print("🔍 CineStill800T selezionato – isCUBEFileAvailable = \(CineStill800TFilter.shared.isCUBEFileAvailable)")
            let loadingView = showLoadingIndicator()
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else {
                    DispatchQueue.main.async { loadingView.removeFromSuperview() }
                    return
                }
                if CineStill800TFilter.shared.isCUBEFileAvailable,
                   let filteredImage = CineStill800TFilter.shared.applyCineStill800T(to: self.originalImage) {
                    print("✅ CineStill800T.cube applicato correttamente")
                    // Applica grana aggiuntiva se necessario
                    let finalImage = self.grainAmountValue > 0 
                        ? CineStill800TFilter.shared.enhanceWithGrain(image: filteredImage, amount: self.grainAmountValue) ?? filteredImage
                        : filteredImage
                    
                    // Applica tutte le altre regolazioni manuali
                    var imageToDisplay = finalImage
                    if self.exposureValue != 0 || self.contrastValue != 0 || 
                       self.saturationValue != 0 || self.sharpnessValue > 0 {
                        if let adjustedImage = self.applyManualAdjustmentsWithoutGrain(to: finalImage) {
                            imageToDisplay = adjustedImage
                        }
                    }
                    
                    // Torna al thread principale per aggiornare l'UI
                    DispatchQueue.main.async {
                        // Salva l'immagine filtrata
                        self.filteredImage = finalImage
                        self.hasFilterApplied = true
                        
                        // Aggiorna l'immagine visualizzata
                        self.currentImage = imageToDisplay
                        self.imageView.image = imageToDisplay
                        self.currentXMP = filterName
                        
                        // Rimuovi l'indicatore di caricamento
                        loadingView.removeFromSuperview()
                        
                        // Fornisci feedback aptico
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        
                        // Aggiorna la vista di debug con i parametri del filtro
                        self.updateFilterDebugInfo("CineStill800T (CUBE)\n\nUtilizzato il file LUT direttamente")
                    }
                } else {
                    DispatchQueue.main.async {
                        loadingView.removeFromSuperview()
                        print("❌ CineStill800T fallito – isCUBEFileAvailable=\(CineStill800TFilter.shared.isCUBEFileAvailable)")
                        self.showToast(message: "Impossibile applicare il filtro CineStill800T")
                    }
                }
            }
        }
    }
    
    // Nuovo metodo per applicare un filtro per nome - versione più sicura
    private func applyFilterByName(_ filterName: String) {
        let availableFiltersNoXMP = ["Nessun filtro", "KodakGold200", "KodakPortra400", "KodakPortra800", "KodakEktar", "Ilford HP5", "CineStill800T"]
        if let index = availableFiltersNoXMP.firstIndex(of: filterName) {
            // Aggiorna l'indice selezionato
            selectedFilterIndex = index
            
            // Aggiorna la UI della barra filtri per mostrare la selezione
            updateFilterSelection(index)
            
            // Applica il filtro in modo sicuro
            applyFilterSafely(at: index)
        }
    }
    
    // CORREZIONE: Nuovo metodo per aggiornare la selezione nella UI
    private func updateFilterSelection(_ index: Int) {
        print("🔄 Aggiornamento della selezione del filtro all'indice: \(index)")
        selectedFilterIndex = index
        
        // Aggiorna la barra dei filtri con il nuovo indice selezionato
        if let filtersBar = filtersBarController?.rootView as? FiltersBarView {
            // Crea una nuova vista con lo stesso contenuto ma indice selezionato aggiornato
            let updatedBarView = FiltersBarView(
                filters: filtersBar.filters,
                abbreviations: filtersBar.abbreviations,
                filterPreviews: filtersBar.filterPreviews,
                selectedIndex: .constant(index),
                onFilterSelected: filtersBar.onFilterSelected
            )
            
            // Sostituisci la rootView con la vista aggiornata
            DispatchQueue.main.async {
                self.filtersBarController?.rootView = updatedBarView
                print("✅ Vista filtri aggiornata con indice selezionato: \(index)")
            }
        } else {
            print("⚠️ Impossibile aggiornare la selezione del filtro - filtersBarController non disponibile")
        }
    }
    
    // Versione più sicura di apply filter con gestione degli errori migliorata
    private func applyFilterSafely(at index: Int) {
        selectedFilterIndex = index
        
        // Ottieni il filtro selezionato dall'array
        let availableFiltersNoXMP = ["Nessun filtro", "KodakGold200", "KodakPortra400", "KodakPortra800", "KodakEktar", "Ilford HP5", "CineStill800T"]
        
        guard index < availableFiltersNoXMP.count else {
            print("❌ Indice filtro non valido: \(index)")
            return
        }
        
        let filterName = availableFiltersNoXMP[index]
        print("🔍 Tentativo di applicare filtro: \(filterName) (indice \(index))")
        
        // Salva il nome del filtro attualmente applicato
        self.appliedFilterName = filterName
        
        // Mostra un indicatore di caricamento per tutti i filtri
        let loadingView = showLoadingIndicator()
        
        // Gestisci il filtro "Nessun filtro" immediatamente e localmente
        if filterName == "Nessun filtro" {
            currentImage = originalImage
            imageView.image = originalImage
            currentXMP = "Nessun filtro"
            
            // Reset delle variabili del filtro
            self.filteredImage = nil
            self.hasFilterApplied = false
            
            // Fornisci feedback aptico
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            
            // Aggiorna la vista di debug
            updateFilterDebugInfo("Nessun filtro selezionato")
            
            // Rimuovi l'indicatore di caricamento
            loadingView.removeFromSuperview()
            return
        }
        
        // Per altri filtri, usa un gestore comune
        applyFilterWithErrorHandling(filterName: filterName, loadingView: loadingView)
    }
    
    // Nuovo metodo che centralizza la gestione degli errori per l'applicazione dei filtri
    private func applyFilterWithErrorHandling(filterName: String, loadingView: UIView) {
        // Crea un timer che rimuoverà l'indicatore di caricamento dopo un timeout
        let safetyTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: false) { [weak self, weak loadingView] _ in
            DispatchQueue.main.async {
                loadingView?.removeFromSuperview()
                self?.showToast(message: "Operazione annullata per timeout")
            }
        }
        
        // Applica il filtro in background
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else {
                DispatchQueue.main.async {
                    loadingView.removeFromSuperview()
                    safetyTimer.invalidate()
                }
                return
            }
            
            var filterResult: UIImage?
            var filterApplied = false
            
            // Usa un blocco do-catch per gestire eventuali errori
            do {
                // Seleziona il filtro appropriato in base al nome
                switch filterName {
                case "KodakGold200" where KodakGoldFilter.shared.isCUBEFileAvailable:
                    filterResult = KodakGoldFilter.shared.applyKodakGold(to: self.originalImage)
                    filterApplied = true
                    
                case "KodakPortra400" where KodakPortra400Filter.shared.isCUBEFileAvailable:
                    filterResult = KodakPortra400Filter.shared.applyKodakPortra400(to: self.originalImage)
                    filterApplied = true
                    
                case "KodakPortra800" where KodakPortra800Filter.shared.isCUBEFileAvailable:
                    filterResult = KodakPortra800Filter.shared.applyKodakPortra800(to: self.originalImage)
                    filterApplied = true
                    
                case "KodakEktar" where KodakEktarFilter.shared.isCUBEFileAvailable:
                    filterResult = KodakEktarFilter.shared.applyKodakEktar(to: self.originalImage)
                    filterApplied = true
                    
                case "Ilford HP5" where IlfordHP5Filter.shared.isCUBEFileAvailable:
                    filterResult = IlfordHP5Filter.shared.applyIlfordHP5(to: self.originalImage)
                    filterApplied = true
                
                case "CineStill800T":
                    // Usa il filtro alternativo (attraverso applyFilter che già gestisce questo caso)
                    DispatchQueue.main.async {
                        safetyTimer.invalidate()
                        loadingView.removeFromSuperview()
                        self.applyFilter(at: self.selectedFilterIndex)
                    }
                    return
                    
                default:
                    filterApplied = false
                }
                
                // Processa l'immagine risultante se il filtro è stato applicato con successo
                if filterApplied && filterResult != nil {
                    let finalImage: UIImage
                    
                    // Applica grana aggiuntiva solo se necessario e se il filtro è stato applicato
                    if self.grainAmountValue > 0 {
                        // Usa una funzione sicura per applicare la grana
                        if let grainImage = self.applyGrainSafely(to: filterResult!, amount: self.grainAmountValue) {
                            finalImage = grainImage
                        } else {
                            finalImage = filterResult!
                        }
                    } else {
                        finalImage = filterResult!
                    }
                    
                    // Applica le altre regolazioni manuali solo se necessario
                    var imageToDisplay = finalImage
                    if self.exposureValue != 0 || self.contrastValue != 0 || 
                       self.saturationValue != 0 || self.sharpnessValue > 0 {
                        if let adjustedImage = self.applyManualAdjustmentsWithoutGrain(to: finalImage) {
                            imageToDisplay = adjustedImage
                        }
                    }
                    
                    // Torna al thread principale per aggiornare l'UI
                    DispatchQueue.main.async {
                        // Annulla il timer di sicurezza
                        safetyTimer.invalidate()
                        
                        // Salva l'immagine filtrata
                        self.filteredImage = finalImage
                        self.hasFilterApplied = true
                        
                        // Aggiorna l'immagine visualizzata
                        self.currentImage = imageToDisplay
                        self.imageView.image = imageToDisplay
                        self.currentXMP = filterName
                        
                        // Rimuovi l'indicatore di caricamento
                        loadingView.removeFromSuperview()
                        
                        // Fornisci feedback aptico
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        
                        // Aggiorna la vista di debug
                        self.updateFilterDebugInfo("\(filterName) (CUBE)\n\nUtilizzato il file LUT direttamente")
                        
                        print("✅ Filtro \(filterName) applicato con successo")
                    }
                } else {
                    // Il filtro non è stato applicato con successo
                    DispatchQueue.main.async {
                        safetyTimer.invalidate()
                        loadingView.removeFromSuperview()
                        self.showToast(message: "Impossibile applicare il filtro \(filterName)")
                        print("❌ Filtro \(filterName) fallito - risultato nullo o non disponibile")
                    }
                }
            } catch {
                // Gestione errori generica
                DispatchQueue.main.async {
                    safetyTimer.invalidate()
                    loadingView.removeFromSuperview()
                    self.showToast(message: "Errore nell'applicazione del filtro")
                    print("❌ Errore durante l'applicazione del filtro \(filterName): \(error)")
                }
            }
        }
    }
    
    // Nuovo metodo per applicare la grana in modo sicuro
    private func applyGrainSafely(to image: UIImage, amount: Float) -> UIImage? {
        // Usa un valore ridotto di grana per evitare crash
        let safeAmount = min(amount, 0.7) * 100
        
        switch currentXMP {
        case "KodakGold200":
            return KodakGoldFilter.shared.enhanceWithGrain(image: image, amount: safeAmount)
        case "KodakPortra400":
            return KodakPortra400Filter.shared.enhanceWithGrain(image: image, amount: safeAmount)
        case "KodakPortra800":
            return KodakPortra800Filter.shared.enhanceWithGrain(image: image, amount: safeAmount)
        case "KodakEktar":
            return KodakEktarFilter.shared.enhanceWithGrain(image: image, amount: safeAmount)
        case "Ilford HP5":
            return IlfordHP5Filter.shared.enhanceWithGrain(image: image, amount: safeAmount)
        case "CineStill800T":
            // Utilizziamo il filtro Kodak come fallback per CineStill800T
            return KodakPortra400Filter.shared.enhanceWithGrain(image: image, amount: safeAmount)
        default:
            return KodakPortra400Filter.shared.enhanceWithGrain(image: image, amount: safeAmount)
        }
    }
    
    // Nuovo metodo per aggiornare l'UI degli strumenti con i valori caricati
    private func updateToolsUI() {
        guard let toolsBarView = toolsBarController?.rootView as? ToolsBarView else {
            return
        }
        
        // Crea una nuova istanza di ToolsBarView con i valori aggiornati
        let updatedToolsBarView = ToolsBarView(
            exposureValue: Binding<Float>(
                get: { self.exposureValue },
                set: { newValue in 
                    self.exposureValue = newValue
                    self.debouncedApplyAdjustments()
                }
            ),
            contrastValue: Binding<Float>(
                get: { self.contrastValue },
                set: { newValue in 
                    self.contrastValue = newValue
                    self.debouncedApplyAdjustments()
                }
            ),
            saturationValue: Binding<Float>(
                get: { self.saturationValue },
                set: { newValue in 
                    self.saturationValue = newValue
                    self.debouncedApplyAdjustments()
                }
            ),
            sharpnessValue: Binding<Float>(
                get: { self.sharpnessValue },
                set: { newValue in 
                    self.sharpnessValue = newValue
                    self.debouncedApplyAdjustments()
                }
            ),
            grainValue: Binding<Float>(
                get: { self.grainAmountValue },
                set: { newValue in 
                    self.grainAmountValue = newValue
                    self.debouncedApplyAdjustments()
                }
            )
        )
        
        // Aggiorna la vista SwiftUI
        DispatchQueue.main.async {
            self.toolsBarController?.rootView = updatedToolsBarView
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
            print("🔑 Salvando modifiche con identificatore: \(identifier)")
            
            // Estrai i metadati EXIF dall'immagine originale 
            let imageMetadata = self.extractImageMetadata(from: self.originalImage)
            
            // Salva l'immagine originale in Documents directory se non è già salvata
            self.saveOriginalImage(self.originalImage, withIdentifier: identifier)
            
            // Salva i metadati per collegare la foto modificata all'originale, includendo i metadati EXIF
            self.saveEditMetadata(identifier: identifier, metadata: imageMetadata)
            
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
    
    // Salva i metadati dell'editing per collegare la foto modificata all'originale
    private func saveEditMetadata(identifier: String, metadata: [String: Any]?) {
        print("💾 Salvataggio metadati per identificatore: \(identifier)")
        
        let defaults = UserDefaults.standard
        var editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] ?? [:]
        
        // Aggiorna o crea i metadati della foto
        var photoData: [String: Any] = [
            "date": Date().timeIntervalSince1970,
            "filter": currentXMP,
            "exposure": exposureValue,
            "contrast": contrastValue,
            "saturation": saturationValue,
            "sharpness": sharpnessValue,
            "grain": grainAmountValue
        ]
        
        // Aggiungi i metadati EXIF se disponibili
        if let metadata = metadata {
            photoData["exifMetadata"] = metadata
        }
        
        editedPhotos[identifier] = photoData
        defaults.set(editedPhotos, forKey: "EditedPhotos")
        defaults.synchronize() // Forza il salvataggio immediato
        
        // Verifica dopo il salvataggio
        let savedData = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]]
        if let saved = savedData?[identifier] {
            print("✓ Verifica salvataggio: dati per \(identifier) salvati correttamente")
        } else {
            print("❌ Verifica salvataggio: dati per \(identifier) NON trovati dopo il salvataggio!")
        }
    }
    
    // Nuovo metodo per estrarre i metadati EXIF dall'immagine
    private func extractImageMetadata(from image: UIImage) -> [String: Any]? {
        guard let imageData = image.jpegData(compressionQuality: 1.0) else { return nil }
        
        let source = CGImageSourceCreateWithData(imageData as CFData, nil)
        guard let cgSource = source else { return nil }
        
        guard let metadata = CGImageSourceCopyPropertiesAtIndex(cgSource, 0, nil) as? [String: Any] else { 
            return nil 
        }
        
        // Log per debug
        print("📸 Metadati estratti: \(metadata)")
        
        // Creiamo una versione semplificata con i metadati più rilevanti
        var simplifiedMetadata: [String: Any] = [:]
        
        // Estrai metadati EXIF se presenti
        if let exif = metadata["{Exif}"] as? [String: Any] {
            // Estrai valori EXIF comuni
            if let aperture = exif["FNumber"] as? Double {
                simplifiedMetadata["aperture"] = "f/\(aperture)"
            }
            if let shutterSpeed = exif["ExposureTime"] as? Double {
                simplifiedMetadata["shutterSpeed"] = "\(1/shutterSpeed) s"
            }
            if let iso = exif["ISOSpeedRatings"] as? [Any], let isoValue = iso.first as? Int {
                simplifiedMetadata["iso"] = "ISO \(isoValue)"
            }
            if let focalLength = exif["FocalLength"] as? Double {
                simplifiedMetadata["focalLength"] = "\(Int(focalLength)) mm"
            }
            if let dateTimeOriginal = exif["DateTimeOriginal"] as? String {
                simplifiedMetadata["dateTimeOriginal"] = dateTimeOriginal
            }
        }
        
        // Aggiungi informazioni sulla fotocamera se presenti
        if let tiff = metadata["{TIFF}"] as? [String: Any] {
            if let make = tiff["Make"] as? String {
                simplifiedMetadata["cameraMake"] = make
            }
            if let model = tiff["Model"] as? String {
                simplifiedMetadata["cameraModel"] = model
            }
        }
        
        // Aggiungi metadati di geolocalizzazione se disponibili
        if let gps = metadata["{GPS}"] as? [String: Any] {
            var locationInfo: [String: Any] = [:]
            
            if let latitude = gps["Latitude"] as? Double, 
               let longitude = gps["Longitude"] as? Double {
                locationInfo["latitude"] = latitude
                locationInfo["longitude"] = longitude
            }
            
            if let altitude = gps["Altitude"] as? Double {
                locationInfo["altitude"] = altitude
            }
            
            if !locationInfo.isEmpty {
                simplifiedMetadata["location"] = locationInfo
            }
        }
        
        // Aggiungi informazioni sulla dimensione dell'immagine
        simplifiedMetadata["imageWidth"] = image.size.width
        simplifiedMetadata["imageHeight"] = image.size.height
        simplifiedMetadata["resolution"] = "\(Int(image.size.width))x\(Int(image.size.height))"
        
        return simplifiedMetadata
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
        print("🔄 Reset button tapped - Handling session reset")
        
        // Se abbiamo un ID foto, significa che ci possono essere modifiche salvate da ricaricare
        if let identifier = self.photoIdentifier {
            let defaults = UserDefaults.standard
            if let editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]],
               editedPhotos[identifier] != nil {
                
                print("✅ Trovate modifiche salvate, ricaricamento in corso...")
                
                // Salva lo stato attuale della UI (per poter animare il ripristino)
                let oldImage = imageView.image
                
                // Ricarica le modifiche salvate
                loadSavedEdits(identifier: identifier)
                
                // Aggiorna l'immagine visualizzata all'originale temporaneamente
                imageView.image = originalImage
                
                // Applica le modifiche salvate all'immagine
                if hasFilterApplied {
                    // Riapplica il filtro salvato
                    print("🔍 Riapplicazione del filtro salvato: \(appliedFilterName)")
                    applyFilterByName(appliedFilterName)
                    
                    // Animazione per un feedback visivo migliore
                    UIView.transition(with: imageView,
                                      duration: 0.3,
                                      options: .transitionCrossDissolve,
                                      animations: nil,
                                      completion: nil)
                } else {
                    // Se non c'è filtro, applica solo le regolazioni manuali
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                        self?.applyAllAdjustments()
                    }
                }
                
                // Aggiorna l'UI degli strumenti
                updateToolsUI()
                updateFilterSelection(selectedFilterIndex)
                
                // Forza l'aggiornamento della selezione del filtro
                if let filtersBar = filtersBarController?.rootView as? FiltersBarView {
                    let updatedBarView = FiltersBarView(
                        filters: filtersBar.filters,
                        abbreviations: filtersBar.abbreviations,
                        filterPreviews: filtersBar.filterPreviews,
                        selectedIndex: .constant(selectedFilterIndex),
                        onFilterSelected: filtersBar.onFilterSelected
                    )
                    
                    DispatchQueue.main.async {
                        self.filtersBarController?.rootView = updatedBarView
                    }
                }
                
                // Fornisci feedback aptico e visivo
                let generator = UIImpactFeedbackGenerator(style: .medium)
                generator.impactOccurred()
                
                showToast(message: "Modifiche ripristinate all'ultimo salvataggio")
                return
            }
        }
        
        // Se non ci sono modifiche salvate o non abbiamo un ID, ripristina all'originale
        currentImage = originalImage
        imageView.image = originalImage
        
        // Ripristina i valori degli strumenti
        exposureValue = 0.0
        contrastValue = 0.0
        saturationValue = 0.0
        sharpnessValue = 0.0
        grainAmountValue = 0.0
        
        // Ripristina il filtro e variabili correlate
        selectedFilterIndex = 0
        currentXMP = "Nessun filtro"
        hasFilterApplied = false
        filteredImage = nil
        appliedFilterName = "Nessun filtro"
        
        // Aggiorna l'interfaccia utente
        updateToolsUI()
        updateFilterSelection(0)
        
        // Fornisci feedback aptico
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // Mostra notifica di reset (messaggio più chiaro)
        showToast(message: "Modifiche annullate")
        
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
            message: "Sei sicuro di voler ripristinare la foto originale? Questa azione eliminerà tutte le modifiche salvate e non può essere annullata.",
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Annulla", style: .cancel))
        alert.addAction(UIAlertAction(title: "Ripristina", style: .destructive) { [weak self] _ in
            guard let self = self, let identifier = self.photoIdentifier else { return }
            
            // Elimina i metadati di modifica da UserDefaults
            self.deleteEditMetadata(identifier: identifier)
            
            // Carica l'immagine originale dal percorso di salvataggio
            let originalImage = self.loadOriginalImage(withIdentifier: identifier)
            
            // Se abbiamo trovato un'immagine originale salvata, usala
            if let originalImage = originalImage {
                print("✅ Immagine originale caricata con successo")
                self.currentImage = originalImage
                self.imageView.image = originalImage
                
                // Sovrascrive l'immagine originale in memoria con quella caricata dal file
                self.originalImage = originalImage
            } else {
                print("⚠️ Impossibile caricare l'immagine originale, uso quella in memoria")
                self.currentImage = self.originalImage
                self.imageView.image = self.originalImage
            }
            
            // Ripristina tutti i valori ai default
            self.resetAllValues()
            
            // Fornisci feedback aptico
            let generator = UIImpactFeedbackGenerator(style: .heavy)
            generator.impactOccurred()
            
            // Mostra messaggio di conferma
            self.showToast(message: "Foto ripristinata all'originale")
            
            // Chiudi la schermata di editing per tornare alla galleria
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                self.dismiss(animated: true) {
                    // Notifica alla vista chiamante che la foto è stata ripristinata
                    // Aggiungi l'identificatore al callback per facilitare il ripristino
                    self.onRestoreRequested?()
                }
            }
        })
        
        present(alert, animated: true)
    }

    // Nuovo metodo per caricare l'immagine originale salvata
    private func loadOriginalImage(withIdentifier identifier: String) -> UIImage? {
        // Crea il percorso nel Documents directory
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        
        // Prova diversi percorsi possibili per l'immagine originale
        let possiblePaths = [
            documentsPath.appendingPathComponent("OriginalImages/\(identifier).jpg"),
            documentsPath.appendingPathComponent("\(identifier)_original.jpg"),
            documentsPath.appendingPathComponent("OriginalImages").appendingPathComponent("\(identifier).jpg")
        ]
        
        print("🔍 Cercando l'immagine originale nelle posizioni:")
        
        for path in possiblePaths {
            print("   - \(path.path)")
            if FileManager.default.fileExists(atPath: path.path),
               let image = UIImage(contentsOfFile: path.path) {
                print("✅ Immagine originale trovata in: \(path.path)")
                return image
            }
        }
        
        print("❌ Nessuna immagine originale trovata per l'ID: \(identifier)")
        return nil
    }

    // Miglioriamo il salvataggio dell'immagine originale
    private func saveOriginalImage(_ image: UIImage, withIdentifier identifier: String) {
        // Create a path in the Documents directory
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        
        // Crea la directory OriginalImages se non esiste
        let originalImagesDirectory = documentsPath.appendingPathComponent("OriginalImages")
        if (!FileManager.default.fileExists(atPath: originalImagesDirectory.path)) {
            do {
                try FileManager.default.createDirectory(at: originalImagesDirectory, withIntermediateDirectories: true)
                print("✅ Directory OriginalImages creata")
            } catch {
                print("❌ Impossibile creare la directory OriginalImages: \(error.localizedDescription)")
            }
        }
        
        // Salva l'immagine sia nel formato vecchio che nel nuovo
        let oldPathFormat = documentsPath.appendingPathComponent("\(identifier)_original.jpg")
        let newPathFormat = originalImagesDirectory.appendingPathComponent("\(identifier).jpg")
        
        // Log per debug
        print("💾 Salvando l'immagine originale in:")
        print("   - \(oldPathFormat.path) (formato vecchio)")
        print("   - \(newPathFormat.path) (formato nuovo)")
        
        // Estrai i metadati dall'immagine originale
        let imageData = image.jpegData(compressionQuality: 0.95)
        
        // Verifica che abbiamo ottenuto dei dati
        guard let finalImageData = imageData else {
            print("❌ Impossibile convertire l'immagine in dati JPEG")
            return
        }
        
        // Salva in entrambe le posizioni per retrocompatibilità
        do {
            try finalImageData.write(to: oldPathFormat)
            try finalImageData.write(to: newPathFormat)
            print("✅ Immagine originale salvata con successo in entrambi i formati")
        } catch {
            print("❌ Errore durante il salvataggio dell'immagine originale: \(error.localizedDescription)")
        }
    }
    
    // Nuovo metodo per determinare quale strumento dovrebbe essere selezionato inizialmente
    private func getInitialSelectedTool() -> ToolsBarView.Tool? {
        // Seleziona automaticamente lo strumento più rilevante in base ai valori modificati
        if exposureValue != 0 {
            return .exposure
        } else if contrastValue != 0 {
            return .contrast
        } else if saturationValue != 0 {
            return .saturation
        } else if sharpnessValue > 0 {
            return .sharpness
        } else if grainAmountValue > 0 {
            return .grain
        }
        
        // Default a esposizione se nessun valore è impostato
        return .exposure
    }
    
    // Nuovo metodo per eliminare i metadati di modifica
    private func deleteEditMetadata(identifier: String) {
        let defaults = UserDefaults.standard
        if var editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] {
            // Rimuovi i metadati per questa foto specifica
            editedPhotos.removeValue(forKey: identifier)
            defaults.set(editedPhotos, forKey: "EditedPhotos")
            print("✅ Metadati eliminati per foto ID: \(identifier)")
        }
    }
    
    // Nuovo metodo per ripristinare tutti i valori ai default
    private func resetAllValues() {
        // Ripristina i valori degli strumenti
        exposureValue = 0.0
        contrastValue = 0.0
        saturationValue = 0.0
        sharpnessValue = 0.0
        grainAmountValue = 0.0
        
        // Ripristina il filtro e variabili correlate
        selectedFilterIndex = 0
        currentXMP = "Nessun filtro"
        hasFilterApplied = false
        filteredImage = nil
        appliedFilterName = "Nessun filtro"
        
        // Aggiorna l'interfaccia utente
        updateToolsUI()
        updateFilterSelection(0)
    }
    
    // Aggiungiamo questo nuovo metodo per il debug di UserDefaults
    private func debugEditedPhotos() {
        print("\n--- DEBUG EDITS ---")
        let defaults = UserDefaults.standard
        if let editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] {
            print("Foto modificate salvate: \(editedPhotos.count)")
            for (key, value) in editedPhotos {
                print("ID: \(key)")
                if let filter = value["filter"] as? String {
                    print("  - Filtro: \(filter)")
                }
                if let date = value["date"] as? TimeInterval {
                    let dateObj = Date(timeIntervalSince1970: date)
                    let formatter = DateFormatter()
                    formatter.dateStyle = .short
                    formatter.timeStyle = .short
                    print("  - Data: \(formatter.string(from: dateObj))")
                }
            }
        } else {
            print("Nessuna foto modificata trovata")
        }
        print("------------------\n")
    }
    
    // MARK: - Image Update Methods
    
    // Metodo modificato per aggiornare l'immagine mantenendo lo zoom corrente
    private func updateImageWhileMaintainingZoom(_ newImage: UIImage) {
        // Salva lo stato dello zoom corrente
        let currentScale = scrollView.zoomScale
        let oldContentOffset = scrollView.contentOffset
        
        // Aggiorna l'immagine
        imageView.image = newImage
        currentImage = newImage
        
        // Se lo zoom era attivo, mantienilo
        if currentScale > minimumZoomScale {
            scrollView.zoomScale = currentScale
            scrollView.contentOffset = oldContentOffset
        }
    }
    
    // Aggiungo un nuovo metodo per simulare l'effetto tungsten (blu) del CineStill800T
    private func applyCoolTone(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        // Crea un filtro di temperatura colore
        let colorFilter = CIFilter(name: "CITemperatureAndTint")
        colorFilter?.setValue(ciImage, forKey: kCIInputImageKey)
        
        // Imposta valori negativi per temperatura (più blu) e tinta leggermente magenta
        colorFilter?.setValue(CIVector(x: -3000, y: 0), forKey: "inputTargetNeutral")
        
        guard let outputImage = colorFilter?.outputImage else { return nil }
        
        // Aumenta leggermente il contrasto per simulare il look cinematografico
        let contrastFilter = CIFilter(name: "CIColorControls")
        contrastFilter?.setValue(outputImage, forKey: kCIInputImageKey)
        contrastFilter?.setValue(1.15, forKey: kCIInputContrastKey)  // Contrasto più alto
        contrastFilter?.setValue(1.05, forKey: kCIInputSaturationKey)  // Saturazione leggermente aumentata
        
        guard let finalImage = contrastFilter?.outputImage else { return nil }
        
        if let cgImage = CIContext().createCGImage(finalImage, from: finalImage.extent) {
            return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        }
        
        return nil
    }
}

// MARK: - UIScrollViewDelegate

// Implementa i metodi del delegate per gestire lo zoom
extension PhotoEditViewController: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return imageView
    }
    
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        // Aggiorna lo stato corrente dello zoom
        currentZoomScale = scrollView.zoomScale
        
        // Centra l'immagine durante lo zoom
        let offsetX = max((scrollView.bounds.width - scrollView.contentSize.width) * 0.5, 0)
        let offsetY = max((scrollView.bounds.height - scrollView.contentSize.height) * 0.5, 0)
        
        scrollView.contentInset = UIEdgeInsets(
            top: offsetY,
            left: offsetX,
            bottom: offsetY,
            right: offsetX
        )
    }
}
