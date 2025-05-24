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
    
    // Filtri disponibili - usiamo FiltersManager
    private let availableFilters = FiltersManager.shared.availableFilters
    
    private var selectedFilterIndex = 0
    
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
    
    // Aggiungi proprietà per lo zoom
    private var scrollView: UIScrollView!
    private var currentZoomScale: CGFloat = 1.0
    private var minimumZoomScale: CGFloat = 1.0
    private var maximumZoomScale: CGFloat = 5.0 // L'utente può ingrandire fino a 5 volte
    
    // Aggiungi proprietà per gestire il caricamento
    private var isLoadingFilters = false
    private var filtersLoadingIndicator: UIView!
    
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
            
            // IMPORTANTE: Se abbiamo un identificatore, proviamo subito a caricare l'originale
            if let originalFromDisk = loadOriginalImage(withIdentifier: id) {
                print("✅ Immagine originale caricata durante l'inizializzazione")
                self.originalImage = originalFromDisk
                self.currentImage = originalFromDisk
            }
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
    
    // Modifico il metodo loadSavedEdits per caricare l'immagine originale dal disco
    private func loadSavedEdits(identifier: String) {
        print("🔍 Cercando modifiche salvate per identificatore: \(identifier)")
        
        let defaults = UserDefaults.standard
        if let editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] {
            print("📋 Elenco foto modificate trovate in UserDefaults: \(editedPhotos.keys)")
            
            if let photoData = editedPhotos[identifier] {
                print("✅ Trovati dati salvati per l'identificatore: \(identifier)")
                
                // CORREZIONE IMPORTANTE: Carica l'immagine originale dal disco
                if let originalImageFromDisk = loadOriginalImage(withIdentifier: identifier) {
                    print("✅ Immagine originale caricata dal disco per l'editing")
                    self.originalImage = originalImageFromDisk
                    self.currentImage = originalImageFromDisk
                    
                    // Aggiorna l'imageView se già esiste
                    if let imageView = self.imageView {
                        imageView.image = originalImageFromDisk
                    }
                } else {
                    print("⚠️ Impossibile caricare l'immagine originale dal disco, uso quella in memoria")
                }
                
                // Attiva il pulsante di ripristino poiché questa foto ha modifiche salvate
                self.showRestoreButton = true
                print("✅ Pulsante ripristino attivato: showRestoreButton = \(self.showRestoreButton)")
                
                // Salva il filtro da applicare inizialmente
                if let filterName = photoData["filter"] as? String {
                    print("🎞️ Filtro trovato nei dati salvati: \(filterName)")
                    
                    let availableFiltersNoXMP = [
                        "Nessun filtro", 
                        "KodakGold200", 
                        "KodakPortra400", 
                        "KodakPortra800", 
                        "KodakEktar", 
                        "Ilford HP5", 
                        "LomoChrome 92", 
                        "Fuji Velvia", 
                        "CineStill800T"
                    ]
                    
                    if let index = availableFiltersNoXMP.firstIndex(of: filterName) {
                        self.selectedFilterIndex = index
                        print("✅ Filtro trovato all'indice \(index): \(filterName)")
                        
                        // IMPORTANTE: Reset della variabile filteredImage per forzare riapplicazione
                        self.filteredImage = nil
                        
                        // CORREZIONE: Aggiorna la UI per mostrare il filtro corretto
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            self.updateFilterSelection(index)
                            print("🔄 UI filtri aggiornata per mostrare: \(filterName)")
                        }
                    } else {
                        print("❌ Filtro non trovato negli array disponibili: \(filterName)")
                        print("📋 Filtri disponibili: \(availableFiltersNoXMP)")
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
    
    // Nuovo metodo per applicare il filtro all'avvio
    private func applyFilterOnStartup(_ index: Int) {
        // Applica il filtro solo se necessario
        if self.imageView != nil && index > 0 {
            print("🔄 Applicazione filtro \(index) all'avvio su immagine originale")
            
            // Assicurati che l'imageView mostri l'immagine originale prima di applicare il filtro
            self.imageView.image = self.originalImage
            self.currentImage = self.originalImage
            
            // Reset esplicito per forzare riapplicazione del filtro
            self.filteredImage = nil
            
            // Ora applica il filtro all'immagine originale
            self.applyFilter(at: index)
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
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        // Applica il filtro se necessario
        if selectedFilterIndex > 0 {
            print("🔄 Applicazione filtro necessaria all'avvio - Filtro: \(selectedFilterIndex)")
            DispatchQueue.main.async {
                self.applyFilterOnStartup(self.selectedFilterIndex)
            }
        } else {
            print("ℹ️ Nessun filtro da applicare all'avvio")
        }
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
        
        // Mostra l'UI appropriata per la modalità corrente
        updateUIForCurrentMode()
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
        
        // Configura il pulsante Applica (nascosta inizialmente)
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
        hideFiltersLoadingIndicator()
        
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
            // Se la barra filtri non esiste ancora, caricala
            if filtersBarController == nil && !isLoadingFilters {
                showFiltersLoadingIndicator()
                loadFiltersAsync()
            } else if let filtersBar = filtersBarController {
                // Se esiste già, mostrala semplicemente
                filtersBar.view.isHidden = false
            }
        case .tools:
            break
        }
    }
    
    // Nuovo metodo per mostrare l'indicatore di caricamento filtri
    private func showFiltersLoadingIndicator() {
        guard filtersLoadingIndicator == nil else { return }
        
        let containerView = UIView()
        containerView.backgroundColor = UIColor.clear
        containerView.translatesAutoresizingMaskIntoConstraints = false
        
        let activityIndicator = UIActivityIndicatorView(style: .medium)
        activityIndicator.color = MOYAColors.uiElements
        activityIndicator.startAnimating()
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        
        let loadingLabel = UILabel()
        loadingLabel.text = "Caricamento filtri..."
        loadingLabel.textColor = MOYAColors.uiElements
        loadingLabel.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        loadingLabel.textAlignment = .center
        loadingLabel.translatesAutoresizingMaskIntoConstraints = false
        
        containerView.addSubview(activityIndicator)
        containerView.addSubview(loadingLabel)
        view.addSubview(containerView)
        
        NSLayoutConstraint.activate([
            containerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            containerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            containerView.bottomAnchor.constraint(equalTo: cancelButton.topAnchor, constant: -10),
            containerView.heightAnchor.constraint(equalToConstant: 90),
            
            activityIndicator.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
            activityIndicator.centerYAnchor.constraint(equalTo: containerView.centerYAnchor, constant: -10),
            
            loadingLabel.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
            loadingLabel.topAnchor.constraint(equalTo: activityIndicator.bottomAnchor, constant: 8)
        ])
        
        filtersLoadingIndicator = containerView
    }
    
    // Nuovo metodo per caricare i filtri in modo asincrono - ottimizzato
    private func loadFiltersAsync() {
        guard !isLoadingFilters else { return }
        isLoadingFilters = true
        
        // Verifica se i filtri sono già stati precaricati
        let startTime = CFAbsoluteTimeGetCurrent()
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            let availableFiltersNoXMP = [
                "Nessun filtro", 
                "KodakGold200", 
                "KodakPortra400", 
                "KodakPortra800", 
                "KodakEktar", 
                "Ilford HP5", 
                "LomoChrome 92", 
                "Fuji Velvia", 
                "CineStill800T"
            ]
            
            // Crea anteprime per la barra filtri con miniature e filtri applicati
            let thumbnail = self.originalImage.resized(to: self.thumbnailSize)
            let filterPreviews: [UIImage] = availableFiltersNoXMP.map { filterName in
                switch filterName {
                case "Nessun filtro":
                    return thumbnail
                case "KodakGold200" where KodakGoldFilter.shared.isCUBEFileAvailable:
                    return KodakGoldFilter.shared.applyKodakGold(to: thumbnail) ?? thumbnail
                case "KodakPortra400" where KodakPortra400Filter.shared.isCUBEFileAvailable:
                    return KodakPortra400Filter.shared.applyKodakPortra400(to: thumbnail) ?? thumbnail
                case "KodakPortra800" where KodakPortra800Filter.shared.isCUBEFileAvailable:
                    return KodakPortra800Filter.shared.applyKodakPortra800(to: thumbnail) ?? thumbnail
                case "KodakEktar" where KodakEktarFilter.shared.isCUBEFileAvailable:
                    return KodakEktarFilter.shared.applyKodakEktar(to: thumbnail) ?? thumbnail
                case "Ilford HP5" where IlfordHP5Filter.shared.isCUBEFileAvailable:
                    return IlfordHP5Filter.shared.applyIlfordHP5(to: thumbnail) ?? thumbnail
                case "LomoChrome 92" where LomoChrome92Filter.shared.isCUBEFileAvailable:
                    return LomoChrome92Filter.shared.applyLomoChrome92(to: thumbnail) ?? thumbnail
                case "Fuji Velvia" where FujiVelviaFilter.shared.isCUBEFileAvailable:
                    return FujiVelviaFilter.shared.applyFujiVelvia(to: thumbnail) ?? thumbnail
                case "CineStill800T" where CineStill800TFilter.shared.isCUBEFileAvailable:
                    return CineStill800TFilter.shared.applyCineStill800T(to: thumbnail) ?? thumbnail
                default:
                    return thumbnail
                }
            }
            
            let endTime = CFAbsoluteTimeGetCurrent()
            let timeElapsed = endTime - startTime
            print("⚡ Anteprime filtri generate in \(String(format: "%.2f", timeElapsed))s")
            
            DispatchQueue.main.async {
                self.setupFiltersBarWithPreviews(availableFiltersNoXMP, filterPreviews)
                self.hideFiltersLoadingIndicator()
                self.isLoadingFilters = false
            }
        }
    }
    
    // Nuovo metodo per nascondere l'indicatore di caricamento filtri
    private func hideFiltersLoadingIndicator() {
        filtersLoadingIndicator?.removeFromSuperview()
        filtersLoadingIndicator = nil
    }
    
    // Nuovo metodo separato per configurare la barra filtri con anteprime pre-generate
    private func setupFiltersBarWithPreviews(_ filters: [String], _ previews: [UIImage]) {
        let filtersBarView = FiltersBarView(
            filters: filters,
            abbreviations: filtersManager.filterAbbreviations,
            filterPreviews: previews,
            selectedIndex: Binding<Int>(
                get: { self.selectedFilterIndex },
                set: { 
                    self.selectedFilterIndex = $0
                    self.updateFilterSelection($0)
                }
            ),
            onFilterSelected: { [weak self] index in
                self?.applyFilter(at: index)
            }
        )
        
        let hostingController = UIHostingController(rootView: filtersBarView)
        
        // Rimuovi il vecchio controller se esiste
        if let oldController = filtersBarController {
            oldController.willMove(toParent: nil)
            oldController.view.removeFromSuperview()
            oldController.removeFromParent()
        }
        
        filtersBarController = hostingController
        
        // Configura il nuovo controller
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = false
        
        // Aggiungi alla gerarchia delle view
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Posiziona la barra dei filtri
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: cancelButton.topAnchor, constant: -10),
            hostingController.view.heightAnchor.constraint(equalToConstant: 90)
        ])
        
        print("✅ Barra filtri configurata e visibile")
    }
    
    // Modifica il metodo setupFiltersBar esistente per essere più leggero
    private func setupFiltersBar() {
        // Non fare nulla qui inizialmente - i filtri verranno caricati quando necessario
        print("🧪 DEBUG disponibilità filtri:")
        print("- KodakGold200: \(KodakGoldFilter.shared.isCUBEFileAvailable)")
        print("- KodakPortra400: \(KodakPortra400Filter.shared.isCUBEFileAvailable)")
        print("- KodakPortra800: \(KodakPortra800Filter.shared.isCUBEFileAvailable)")
        print("- Kodak Ektar: \(KodakEktarFilter.shared.isCUBEFileAvailable)")
        print("- Ilford HP5: \(IlfordHP5Filter.shared.isCUBEFileAvailable)")
        print("- CineStill800T: \(CineStill800TFilter.shared.isCUBEFileAvailable)")
    }
    
    // MARK: - Filters Mode
    
    // MARK: - Filter Generation and Application
    
    // Versione ottimizzata dell'indicatore per apparizione ISTANTANEA
    private func showFilterApplicationIndicator() -> UIView {
        // Container con frame predefinito per velocità
        let containerView = UIView(frame: self.view.bounds)
        containerView.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        containerView.tag = 999
        
        // Dimensioni fisse pre-calcolate
        let contentWidth: CGFloat = 220
        let contentHeight: CGFloat = 100
        let contentX = (view.bounds.width - contentWidth) / 2
        let contentY = (view.bounds.height - contentHeight) / 2
        
        // Contenuto con frame fisso
        let contentView = UIView(frame: CGRect(x: contentX, y: contentY, width: contentWidth, height: contentHeight))
        contentView.backgroundColor = MOYAColors.texture
        contentView.layer.cornerRadius = 20
        
        // Activity indicator con frame fisso
        let activityIndicator = UIActivityIndicatorView(style: .large)
        activityIndicator.color = MOYAColors.uiElements
        activityIndicator.frame = CGRect(x: 90, y: 20, width: 40, height: 40)
        activityIndicator.startAnimating()
        
        // Label con frame fisso
        let loadingLabel = UILabel(frame: CGRect(x: 12, y: 68, width: 196, height: 20))
        loadingLabel.text = "Applicazione filtro..."
        loadingLabel.textColor = MOYAColors.uiElements
        loadingLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        loadingLabel.textAlignment = .center
        
        // Assemblaggio immediato
        contentView.addSubview(activityIndicator)
        contentView.addSubview(loadingLabel)
        containerView.addSubview(contentView)
        
        // Aggiungi IMMEDIATAMENTE alla view
        self.view.addSubview(containerView)
        
        return containerView
    }
    
    private func applyFilter(at index: Int) {
        // Mostra l'indicatore IMMEDIATAMENTE come prima cosa
        let loadingView = showFilterApplicationIndicator()
        
        selectedFilterIndex = index
        
        let availableFiltersNoXMP = [
            "Nessun filtro", 
            "KodakGold200", 
            "KodakPortra400", 
            "KodakPortra800", 
            "KodakEktar", 
            "Ilford HP5", 
            "LomoChrome 92", 
            "Fuji Velvia", 
            "CineStill800T"
        ]
        
        guard index < availableFiltersNoXMP.count else {
            print("❌ Indice filtro non valido: \(index)")
            loadingView.removeFromSuperview()
            return
        }
        
        let filterName = availableFiltersNoXMP[index]
        print("🔍 Tentativo di applicare filtro: \(filterName) (indice \(index))")
        
        // Debug specifico per KodakGold200
        if filterName == "KodakGold200" {
            print("🧪 DEBUG KodakGold200:")
            print("   - File nel bundle presente: \(Bundle.main.url(forResource: "KodakGold200", withExtension: "cube") != nil)")
            print("   - isCUBEFileAvailable: \(KodakGoldFilter.shared.isCUBEFileAvailable)")
            print("   - Immagine originale size: \(originalImage.size)")
            
            // Verifica diretta del file
            if let cubeURL = Bundle.main.url(forResource: "KodakGold200", withExtension: "cube") {
                print("   - File trovato al percorso: \(cubeURL.path)")
                if let cubeData = try? Data(contentsOf: cubeURL) {
                    print("   - File leggibile, dimensione: \(cubeData.count) bytes")
                } else {
                    print("   - ❌ File non leggibile!")
                }
            } else {
                print("   - ❌ File KodakGold200.cube NON trovato nel bundle!")
            }
        }
        
        // Tempo fisso per TUTTI i filtri - 2 secondi
        let displayDuration: TimeInterval = 2.0
        
        // Avvia timer che nasconderà l'indicatore dopo il tempo fisso
        let hideTimer = DispatchWorkItem {
            UIView.animate(withDuration: 0.3, animations: {
                loadingView.alpha = 0
            }, completion: { _ in
                loadingView.removeFromSuperview()
                let generator = UIImpactFeedbackGenerator(style: filterName == "Nessun filtro" ? .light : .medium)
                generator.impactOccurred()
            })
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + displayDuration, execute: hideTimer)
        
        if filterName == "Nessun filtro" {
            print("🔄 Ripristino immagine originale senza filtri")
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                self.currentImage = self.originalImage
                self.imageView.image = self.originalImage
                self.filteredImage = nil
            }
        } else {
            // Applica il filtro in background
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else { return }
                
                var filteredImage: UIImage?
                
                // Debug e applicazione per KodakGold200
                if filterName == "KodakGold200" {
                    print("🎞️ Inizio applicazione KodakGold200...")
                    let startTime = CFAbsoluteTimeGetCurrent()
                    
                    filteredImage = KodakGoldFilter.shared.applyKodakGold(to: self.originalImage)
                    
                    let endTime = CFAbsoluteTimeGetCurrent()
                    let timeElapsed = endTime - startTime
                    
                    print("🎞️ Applicazione KodakGold200 completata in \(String(format: "%.2f", timeElapsed))s")
                    print("🎞️ Risultato: \(filteredImage != nil ? "✅ Successo" : "❌ Fallimento")")
                    
                    if filteredImage == nil {
                        print("🔍 Debug fallimento KodakGold200:")
                        print("   - Filtro shared disponibile: \(KodakGoldFilter.shared.isCUBEFileAvailable)")
                        print("   - Immagine input valida: \(self.originalImage.cgImage != nil)")
                    }
                } else {
                    // Applica altri filtri
                    switch filterName {
                    case "KodakPortra400" where KodakPortra400Filter.shared.isCUBEFileAvailable:
                        filteredImage = KodakPortra400Filter.shared.applyKodakPortra400(to: self.originalImage)
                    case "KodakPortra800" where KodakPortra800Filter.shared.isCUBEFileAvailable:
                        filteredImage = KodakPortra800Filter.shared.applyKodakPortra800(to: self.originalImage)
                    case "KodakEktar" where KodakEktarFilter.shared.isCUBEFileAvailable:
                        filteredImage = KodakEktarFilter.shared.applyKodakEktar(to: self.originalImage)
                    case "Ilford HP5" where IlfordHP5Filter.shared.isCUBEFileAvailable:
                        filteredImage = IlfordHP5Filter.shared.applyIlfordHP5(to: self.originalImage)
                    case "LomoChrome 92" where LomoChrome92Filter.shared.isCUBEFileAvailable:
                        filteredImage = LomoChrome92Filter.shared.applyLomoChrome92(to: self.originalImage)
                    case "Fuji Velvia" where FujiVelviaFilter.shared.isCUBEFileAvailable:
                        filteredImage = FujiVelviaFilter.shared.applyFujiVelvia(to: self.originalImage)
                    case "CineStill800T" where CineStill800TFilter.shared.isCUBEFileAvailable:
                        filteredImage = CineStill800TFilter.shared.applyCineStill800T(to: self.originalImage)
                    default:
                        print("⚠️ Filtro non disponibile o non riconosciuto: \(filterName)")
                        break
                    }
                }
                
                // Aggiorna l'UI quando il filtro è pronto
                DispatchQueue.main.async {
                    if let result = filteredImage {
                        self.filteredImage = result
                        self.currentImage = result
                        self.imageView.image = result
                        print("✅ Filtro \(filterName) applicato con successo")
                    } else {
                        // Se il filtro non è disponibile, ripristina l'originale
                        self.currentImage = self.originalImage
                        self.imageView.image = self.originalImage
                        self.filteredImage = nil
                        self.showToast(message: "Filtro \(filterName) non disponibile")
                    }
                }
            }
        }
        
        updateFilterSelection(index)
    }
    
    // Nuovo metodo per applicare un filtro per nome - versione più sicura
    private func applyFilterByName(_ filterName: String) {
        let availableFiltersNoXMP = ["Nessun filtro", "KodakGold200", "KodakPortra400", "KodakPortra800", "KodakEktar", "Ilford HP5", "LomoChrome 92", "Fuji Velvia", "CineStill800T"]
        if let index = availableFiltersNoXMP.firstIndex(of: filterName) {
            // Aggiorna l'indice selezionato
            selectedFilterIndex = index
            // Aggiorna la UI della barra filtri per mostrare la selezione
            updateFilterSelection(index)
            // Applica il filtro in modo sicuro
            applyFilter(at: index)
        } else {
            showToast(message: "Filtro \(filterName) non disponibile")
            return
        }
    }
    
    // CORREZIONE: Nuovo metodo per aggiornare la selezione nella UI
    private func updateFilterSelection(_ index: Int) {
        print("🔄 Aggiornamento della selezione del filtro all'indice: \(index)")
        selectedFilterIndex = index
        
        // Aggiorna la barra dei filtri con il nuovo indice selezionato
        let availableFiltersNoXMP = [
            "Nessun filtro", 
            "KodakGold200", 
            "KodakPortra400", 
            "KodakPortra800", 
            "KodakEktar", 
            "Ilford HP5", 
            "LomoChrome 92", 
            "Fuji Velvia", 
            "CineStill800T"
        ]
        // ▶️ ricostruisci sempre previews da availableFiltersNoXMP, non da filtersBarController
        let previews: [UIImage] = availableFiltersNoXMP.map { filterName in
            let thumb = originalImage.resized(to: thumbnailSize)
            switch filterName {
            case "KodakGold200" where KodakGoldFilter.shared.isCUBEFileAvailable:
                return KodakGoldFilter.shared.applyKodakGold(to: thumb) ?? thumb
            case "KodakPortra400" where KodakPortra400Filter.shared.isCUBEFileAvailable:
                return KodakPortra400Filter.shared.applyKodakPortra400(to: thumb) ?? thumb
            case "KodakPortra800" where KodakPortra800Filter.shared.isCUBEFileAvailable:
                return KodakPortra800Filter.shared.applyKodakPortra800(to: thumb) ?? thumb
            case "KodakEktar" where KodakEktarFilter.shared.isCUBEFileAvailable:
                return KodakEktarFilter.shared.applyKodakEktar(to: thumb) ?? thumb
            case "Ilford HP5" where IlfordHP5Filter.shared.isCUBEFileAvailable:
                return IlfordHP5Filter.shared.applyIlfordHP5(to: thumb) ?? thumb
            case "Fuji Velvia" where FujiVelviaFilter.shared.isCUBEFileAvailable:
                return FujiVelviaFilter.shared.applyFujiVelvia(to: thumb) ?? thumb
            case "CineStill800T" where CineStill800TFilter.shared.isCUBEFileAvailable:
                return CineStill800TFilter.shared.applyCineStill800T(to: thumb) ?? thumb
            default:
                return thumb
            }
        }
        
        let updatedBarView = FiltersBarView(
            filters: availableFiltersNoXMP,
            abbreviations: filtersManager.filterAbbreviations,
            filterPreviews: previews,
            selectedIndex: .constant(index),
            onFilterSelected: { [weak self] idx in self?.applyFilter(at: idx) }
        )
        
        DispatchQueue.main.async {
            self.filtersBarController?.rootView = updatedBarView
            print("✅ Vista filtri aggiornata con indice selezionato: \(index)")
        }
    }
    
    // Nuovo metodo per aggiornare l'UI degli strumenti con i valori caricati
    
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
        
        // Ottieni l'array completo di filtri
        let availableFiltersNoXMP = [
            "Nessun filtro", 
            "KodakGold200", 
            "KodakPortra400", 
            "KodakPortra800", 
            "KodakEktar", 
            "Ilford HP5", 
            "LomoChrome 92", 
            "Fuji Velvia", 
            "CineStill800T"
        ]
        
        // Usa il nome diretto del filtro, non l'array FiltersManager che potrebbe essere diverso
        let filterName = selectedFilterIndex < availableFiltersNoXMP.count ? 
            availableFiltersNoXMP[selectedFilterIndex] : "Nessun filtro"
        
        var photoData: [String: Any] = [
            "date": Date().timeIntervalSince1970,
            "filter": filterName
        ]
        print("💾 Salvando filtro: \(filterName) (indice \(selectedFilterIndex))")
        
        // Aggiungi i metadati EXIF se disponibili
        if let metadata = metadata {
            photoData["exifMetadata"] = metadata
        }
        
        editedPhotos[identifier] = photoData
        defaults.set(editedPhotos, forKey: "EditedPhotos")
        defaults.synchronize() // Forza il salvataggio immediato
        
        // Verifica dopo il salvataggio
        if let savedData = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]],
           let saved = savedData[identifier],
           let savedFilter = saved["filter"] as? String {
            print("✓ Verifica salvataggio: filtro \(savedFilter) salvato per \(identifier)")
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
        
        // Log per debug il salvataggio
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
        toastContainer.alpha = 0.0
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
        print("🔄 Reset button tapped")
        
        if let identifier = photoIdentifier,
           let editedPhotos = UserDefaults.standard.dictionary(forKey: "EditedPhotos") as? [String: Any],
           editedPhotos[identifier] != nil {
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
                    applyFilterByName(availableFilters[selectedFilterIndex])
                    
                    // Animazione per un feedback visivo migliore
                    UIView.transition(with: imageView,
                                      duration: 0.3,
                                      options: .transitionCrossDissolve,
                                      animations: nil,
                                      completion: nil)
                    
                    // Aggiorna l'UI degli strumenti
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
        } else {
            // reset image and filter selection
            currentImage = originalImage
            imageView.image = originalImage
            selectedFilterIndex = 0
            updateFilterSelection(0)
            
            // ▶️ aggiungi self. quando usi selectedFilterIndex in closure
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
                    
            // Mostra notifica di reset (messaggio più chiaro)
            showToast(message: "Modifiche annullate")
        }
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
        
        // Ripristina il filtro e variabili correlate
        selectedFilterIndex = 0
        
        // Aggiorna l'interfaccia utente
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
    
    // Aggiungi un nuovo metodo statico per creare un PhotoEditViewController per foto già modificate
    static func forEditingExistingPhoto(withIdentifier identifier: String) -> PhotoEditViewController? {
        // Carica l'immagine originale dal disco
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let possiblePaths = [
            documentsPath.appendingPathComponent("OriginalImages/\(identifier).jpg"),
            documentsPath.appendingPathComponent("\(identifier)_original.jpg"),
            documentsPath.appendingPathComponent("OriginalImages").appendingPathComponent("\(identifier).jpg")
        ]
        
        for path in possiblePaths {
            if FileManager.default.fileExists(atPath: path.path),
               let originalImage = UIImage(contentsOfFile: path.path) {
                print("✅ Immagine originale caricata per editing: \(path.path)")
                
                // Crea il controller con l'immagine originale
                let editController = PhotoEditViewController(image: originalImage, identifier: identifier)
                return editController
            }
        }
        
        print("❌ Impossibile caricare l'immagine originale per l'editing dell'ID: \(identifier)")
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

// Aggiungi extension per ridimensionare l'immagine per anteprima filtri
extension UIImage {
    func resized(to size: CGSize) -> UIImage {
        UIGraphicsBeginImageContextWithOptions(size, false, self.scale)
        draw(in: CGRect(origin: .zero, size: size))
        let result = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return result ?? self
    }
}
