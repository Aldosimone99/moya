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
    
    // AGGIUNGI: Proprietà mancante per FiltersBarManager
    private var filtersBarHostingController: UIHostingController<AnyView>?
    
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
    
    // Mappa nomi immagini filtri
    private let filterThumbnailNames: [String: String] = [
        "Nessun filtro": "NoFilter",
        "KodakGold200": "KodakGold200",
        "KodakPortra400": "KodakPortra400",
        "KodakPortra800": "KodakPortra800",
        "KodakEktar": "KodakEktar",
        "Ilford HP5": "IlfordHP5",
        "LomoChrome 92": "LomoChrome92",
        "Fuji Velvia": "FujiVelvia100",
        "CineStill800T": "CineStill800T"
    ]
    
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
        
        // RIMUOVO: Setup della barra filtri utilizzando FiltersBarManager
        // setupFiltersBarSwiftUI()
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Assicurati che lo zoom sia resettato anche dopo che la vista ha completato il layout
        if scrollView != nil && scrollView.zoomScale != minimumZoomScale {
            scrollView.zoomScale = minimumZoomScale
        }
        // Assicurati che l'immagine sia centrata nello scrollview
        if let scrollView = scrollView {
            scrollViewDidZoom(scrollView)
        }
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
    
    // MARK: - Missing Methods
    
    private func checkForSavedEdits() {
        if let identifier = self.photoIdentifier {
            loadSavedEdits(identifier: identifier)
        }
    }
    
    private func loadOriginalImage(withIdentifier identifier: String) -> UIImage? {
        // Implementazione per caricare l'immagine originale dal disco
        // Placeholder - implementa secondo la tua logica di storage
        return nil
    }
    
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
    
    private func debugEditedPhotos() {
        // Debug per le foto modificate
        let defaults = UserDefaults.standard
        if let editedPhotos = defaults.dictionary(forKey: "EditedPhotos") {
            print("📋 Debug foto modificate: \(editedPhotos)")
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
        
        // Mostra l'UI appropriata per la modalità corrente
        updateUIForCurrentMode()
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
    
    // MARK: - Actions
    
    @objc private func cancelButtonTapped() {
        dismiss(animated: true)
    }
    
    @objc private func applyButtonTapped() {
        onImageEdited?(currentImage)
        dismiss(animated: true)
    }
    
    @objc private func restoreButtonTapped() {
        onRestoreRequested?()
    }
    
    @objc private func editModeButtonTapped(_ sender: UIButton) {
        guard let mode = EditMode(rawValue: sender.tag) else { return }
        currentEditMode = mode
        updateUIForCurrentMode()
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }
    
    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: true)
        } else {
            let location = gesture.location(in: imageView)
            let zoomRect = calculateZoomRectForScale(scrollView.maximumZoomScale / 2, withCenter: location)
            scrollView.zoom(to: zoomRect, animated: true)
        }
    }
    
    // MARK: - Helper Methods
    
    private func calculateZoomRectForScale(_ scale: CGFloat, withCenter center: CGPoint) -> CGRect {
        var zoomRect = CGRect.zero
        zoomRect.size.width = scrollView.frame.size.width / scale
        zoomRect.size.height = scrollView.frame.size.height / scale
        zoomRect.origin.x = center.x - (zoomRect.size.width / 2)
        zoomRect.origin.y = center.y - (zoomRect.size.height / 2)
        return zoomRect
    }
    
    private func showToast(message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        present(alert, animated: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            alert.dismiss(animated: true)
        }
    }
    
    private func hideFiltersLoadingIndicator() {
        filtersLoadingIndicator?.removeFromSuperview()
        filtersLoadingIndicator = nil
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
        // RIMUOVO: filtersBarHostingController?.view.isHidden = true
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
            
            let endTime = CFAbsoluteTimeGetCurrent()
            let timeElapsed = endTime - startTime
            print("⚡ Filtri preparati in \(String(format: "%.2f", timeElapsed))s")
            
            DispatchQueue.main.async {
                self.setupFiltersBarWithStaticImages(availableFiltersNoXMP)
                self.hideFiltersLoadingIndicator()
                self.isLoadingFilters = false
            }
        }
    }
    
    // Nuovo metodo per configurare la barra filtri con immagini statiche
    private func setupFiltersBarWithStaticImages(_ filters: [String]) {
        let filtersBarView = FiltersBarView(
            filters: filters,
            abbreviations: filtersManager.filterAbbreviations,
            filterThumbnailNames: filterThumbnailNames,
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
        
        print("✅ Barra filtri configurata con immagini statiche")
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
                    case "LomoChrome 92":
                        // CORREZIONE: Usa sempre la simulazione per LomoChrome92
                        print("🎨 Applicando simulazione LomoChrome92...")
                        filteredImage = LomoChrome92Filter.shared.applyLomoChrome92(to: self.originalImage)
                    case "Fuji Velvia" where FujiVelviaFilter.shared.isCUBEFileAvailable:
                        filteredImage = FujiVelviaFilter.shared.applyFujiVelvia(to: self.originalImage)
                    case "CineStill800T" where CineStill800TFilter.shared.isCUBEFileAvailable:
                        filteredImage = CineStill800TFilter.shared.applyCineStill800T(to: self.originalImage)
                    default:
                        print("❌ Filtro \(filterName) non disponibile o non riconosciuto")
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
        
        let updatedBarView = FiltersBarView(
            filters: availableFiltersNoXMP,
            abbreviations: filtersManager.filterAbbreviations,
            filterThumbnailNames: filterThumbnailNames, // Usa la mappa dei nomi delle immagini
            selectedIndex: .constant(index),
            onFilterSelected: { [weak self] idx in self?.applyFilter(at: idx) }
        )
        
        DispatchQueue.main.async {
            self.filtersBarController?.rootView = updatedBarView
            print("✅ Vista filtri aggiornata con indice selezionato: \(index)")
        }
    }
}

// MARK: - UIScrollViewDelegate

extension PhotoEditViewController: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return imageView
    }
    
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let imageViewSize = imageView.frame.size
        let scrollViewSize = scrollView.bounds.size
        
        let verticalPadding = imageViewSize.height < scrollViewSize.height ? (scrollViewSize.height - imageViewSize.height) / 2 : 0
        let horizontalPadding = imageViewSize.width < scrollViewSize.width ? (scrollViewSize.width - imageViewSize.width) / 2 : 0
        
        scrollView.contentInset = UIEdgeInsets(top: verticalPadding, left: horizontalPadding, bottom: verticalPadding, right: horizontalPadding)
    }
}