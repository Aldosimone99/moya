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
    private var applyButton: UIButton!
    private var cancelButton: UIButton!
    
    // Aggiungi il bottone ripristina
    private var resetButton: UIButton!
    
    private var modeButtons: [UIButton] = []
    
    // Segmented control per la selezione della modalità di editing
    private var editModeSegmentedControl: UISegmentedControl!
    
    // SOSTITUISCO: Rimuovo filtersBarController e uso solo FiltersBarManager
    // private var filtersBarController: UIHostingController<FiltersBarView>?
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
        self.showRestoreButton = false
        
        // Call super.init 
        super.init(nibName: nil, bundle: nil)
        
        // Store the original orientation for reference
        self.originalImageOrientation = image.imageOrientation
        
        // CORRETTO: NON normalizzare l'orientamento - mantieni l'immagine originale intatta
        // L'orientamento verrà gestito durante la visualizzazione, non durante l'elaborazione
        
        // Pre-cache a CIImage version for faster processing - MANTIENI QUALITÀ ORIGINALE
        if let cgImage = image.cgImage {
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
        
        // Setup della barra filtri utilizzando FiltersBarManager DOPO setupUI
        setupFiltersBarWithManager()
        
        // IMPORTANTE: Mostra la barra filtri di default se siamo in modalità filtri
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            if self.currentEditMode == .filters {
                self.filtersBarHostingController?.view.isHidden = false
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
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        // NUOVO: Reset completo dello zoom quando la vista sta per scomparire
        if scrollView != nil && scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
            scrollView.contentOffset = .zero
            print("🔄 Zoom resetato prima di uscire dalla vista")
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
                    
                    // CORREZIONE: Usa esplicitamente FiltersBarManager.shared.cubeFilters
                    let filters = FiltersBarManager.shared.cubeFilters
                    
                    if let index = filters.firstIndex(of: filterName) {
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
                        print("📋 Filtri disponibili: \(filters)")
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
            
            // CORREZIONE: Non modificare l'immagine visualizzata prima di applicare il filtro
            // Mantieni la posizione esistente
            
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
        // CORREZIONE: Usa lo stesso sfondo nero OLED di CameraViewController
        view.backgroundColor = UIColor.black
        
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
        scrollView.clipsToBounds = true
        // CORREZIONE: Usa lo stesso sfondo nero OLED di CameraViewController
        scrollView.backgroundColor = UIColor.black
        scrollView.zoomScale = minimumZoomScale
        scrollView.bouncesZoom = false
        scrollView.alwaysBounceVertical = false
        scrollView.alwaysBounceHorizontal = false
        // NUOVO: Limita il movimento per tenere l'immagine nella zona preview
        scrollView.bounces = false
        view.addSubview(scrollView)
        
        // CORREZIONE: Crea ImageView con dimensioni fisse basate sullo scrollView
        imageView = UIImageView(image: currentImage)
        imageView.contentMode = .scaleAspectFit // CAMBIATO: da scaleAspectFill a scaleAspectFit per evitare overflow
        imageView.clipsToBounds = true
        imageView.isUserInteractionEnabled = true
        imageView.layer.minificationFilter = .trilinear
        imageView.layer.magnificationFilter = .trilinear
        
        scrollView.addSubview(imageView)
        
        // CORREZIONE: Posiziona la preview MOLTO più in alto, quasi al limite della safe area
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            // MODIFICATO: Preview vicinissima al limite superiore
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -150)
        ])
        
        // CORREZIONE: Setup frame fisso una sola volta
        setupInitialImageFrame()
        
        let doubleTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTapGesture.numberOfTapsRequired = 2
        imageView.addGestureRecognizer(doubleTapGesture)
    }
    
    // CORREZIONE: Adatta le dimensioni per la posizione al limite superiore con bordi smussati e zoom limitato
    private func setupInitialImageFrame() {
        // Increase delay to ensure imageView has the proper image and layout
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self = self, let currentImg = self.imageView.image else { return }
            
            // Calcola il rapporto d'aspetto originale
            let imageSize = currentImg.size
            let imageAspect = imageSize.width / imageSize.height
            
            // Usa il 90% della larghezza dello schermo e un massimo del 60% dell'altezza
            let maxPreviewWidth = self.view.bounds.width * 0.9
            let maxPreviewHeight = self.view.bounds.height * 0.6
            
            var previewWidth: CGFloat
            var previewHeight: CGFloat
            if maxPreviewWidth / imageAspect <= maxPreviewHeight {
                previewWidth = maxPreviewWidth
                previewHeight = maxPreviewWidth / imageAspect
            } else {
                previewHeight = maxPreviewHeight
                previewWidth = maxPreviewHeight * imageAspect
            }
            
            // Sposta la preview vicina al top (10pt dalla top safe area)
            let previewY = self.view.safeAreaLayoutGuide.layoutFrame.minY + 10
            let previewFrame = CGRect(
                x: (self.view.bounds.width - previewWidth) / 2,
                y: previewY,
                width: previewWidth,
                height: previewHeight
            )
            
            self.imageView.frame = previewFrame
            self.scrollView.contentSize = previewFrame.size
            self.scrollView.contentInset = .zero
            self.scrollView.contentOffset = .zero
            self.imageView.layer.cornerRadius = 16
            self.imageView.clipsToBounds = true
            
            print("🖼️ Nuovo frame preview: \(self.imageView.frame)")
        }
    }
    
    // CORREZIONE: Metodo semplificato che mantiene sempre le stesse dimensioni
    private func updateImageViewFrame() {
        // IMPORTANTE: Non modificare più le dimensioni - mantieni quelle esistenti
        // Questo metodo ora serve solo per aggiornare l'immagine senza cambiare il layout
        print("ℹ️ updateImageViewFrame chiamato - mantengo dimensioni esistenti")
    }
    
    private func setupButtons() {
        // Configura il pulsante Annulla con stile MOYA
        cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla", for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        cancelButton.setTitleColor(.white, for: .normal)
        cancelButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        cancelButton.layer.cornerRadius = 22 // Metà dell'altezza per bottone completamente arrotondato
        cancelButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        cancelButton.layer.borderWidth = 1
        // Aggiungi ombra per migliorare la visibilità
        cancelButton.layer.shadowColor = UIColor.black.cgColor
        cancelButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        cancelButton.layer.shadowRadius = 4
        cancelButton.layer.shadowOpacity = 0.25
        cancelButton.addTarget(self, action: #selector(cancelButtonTapped), for: .touchUpInside)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cancelButton)
        
        // Configura il pulsante Applica con stile MOYA evidenziato
        applyButton = UIButton(type: .system)
        applyButton.setTitle("Applica", for: .normal)
        applyButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        applyButton.setTitleColor(.black, for: .normal)
        applyButton.backgroundColor = .white
        applyButton.layer.cornerRadius = 22 // Metà dell'altezza per bottone completamente arrotondato
        // Aggiungi ombra per migliorare la visibilità
        applyButton.layer.shadowColor = UIColor.black.cgColor
        applyButton.layer.shadowOffset = CGSize(width: 0, height: 3)
        applyButton.layer.shadowRadius = 8
        applyButton.layer.shadowOpacity = 0.3
        applyButton.addTarget(self, action: #selector(applyButtonTapped), for: .touchUpInside)
        applyButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(applyButton)
        
        // Posiziona i pulsanti
        NSLayoutConstraint.activate([
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            cancelButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            cancelButton.widthAnchor.constraint(equalToConstant: 120),
            cancelButton.heightAnchor.constraint(equalToConstant: 44),
            
            applyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            applyButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            applyButton.widthAnchor.constraint(equalToConstant: 120),
            applyButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
    
    private func setupEditModeButtons() {
        // Crea i pulsanti per le due modalità con stile MOYA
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
            filtersButton.centerXAnchor.constraint(equalTo: view.centerXAnchor, constant: -70),
            filtersButton.widthAnchor.constraint(equalToConstant: 130),
            filtersButton.heightAnchor.constraint(equalToConstant: 44),
            
            toolsButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            toolsButton.centerXAnchor.constraint(equalTo: view.centerXAnchor, constant: 70),
            toolsButton.widthAnchor.constraint(equalToConstant: 130),
            toolsButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
    
    // Nuovo metodo per configurare il pulsante di ripristino con stile MOYA
    private func setupResetButton() {
        resetButton = UIButton(type: .system)
        // Usa icona restart più appropriata
        resetButton.setImage(UIImage(systemName: "arrow.clockwise.circle"), for: .normal)
        resetButton.tintColor = .white
        resetButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        resetButton.layer.cornerRadius = 20
        resetButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        resetButton.layer.borderWidth = 1
        // Aggiungi ombra per migliorare la visibilità
        resetButton.layer.shadowColor = UIColor.black.cgColor
        resetButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        resetButton.layer.shadowRadius = 4
        resetButton.layer.shadowOpacity = 0.25
        resetButton.translatesAutoresizingMaskIntoConstraints = false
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
    
    // Helper per creare i pulsanti delle modalità di editing con stile MOYA
    private func createEditModeButton(title: String, image: String, mode: EditMode) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        button.setTitleColor(.white, for: .normal)
        button.setImage(UIImage(systemName: image), for: .normal)
        button.tintColor = .white
        button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        button.layer.cornerRadius = 22 // Metà dell'altezza per bottone completamente arrotondato
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        button.layer.borderWidth = 1
        // Aggiungi ombra per migliorare la visibilità
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.layer.shadowRadius = 4
        button.layer.shadowOpacity = 0.25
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
    
    // MARK: - Actions con feedback haptico
    
    @objc private func cancelButtonTapped() {
        // CORREZIONE: Reset dello zoom prima di chiudere per evitare bug
        if scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
        }
        
        // Feedback haptico per annulla
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // Animazione di feedback visivo
        UIView.animate(withDuration: 0.1, animations: {
            self.cancelButton.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                self.cancelButton.transform = .identity
            }
        }
        
        dismiss(animated: true)
    }
    
    @objc private func applyButtonTapped() {
        // CORREZIONE: Reset dello zoom prima di applicare per evitare bug
        if scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
        }
        
        // Feedback haptico per applica
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        // Animazione di feedback visivo
        UIView.animate(withDuration: 0.1, animations: {
            self.applyButton.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                self.applyButton.transform = .identity
            }
        }
        
        onImageEdited?(currentImage)
        dismiss(animated: true)
    }
    
    @objc private func restoreButtonTapped() {
        // Feedback haptico per ripristino
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // Animazione di feedback visivo
        UIView.animate(withDuration: 0.1, animations: {
            self.resetButton.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                self.resetButton.transform = .identity
            }
        }
        
        onRestoreRequested?()
    }
    
    @objc private func editModeButtonTapped(_ sender: UIButton) {
        guard let mode = EditMode(rawValue: sender.tag) else { return }
        currentEditMode = mode
        updateUIForCurrentMode()
        
        // Feedback haptico per cambio modalità
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // Animazione di feedback visivo
        UIView.animate(withDuration: 0.1, animations: {
            sender.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                sender.transform = .identity
            }
        }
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

    // CORREZIONE: Metodo per aggiornare la selezione filtri nel FiltersBarManager
    private func updateFilterSelection(_ index: Int) {
        selectedFilterIndex = index
        // Il FiltersBarManager gestisce automaticamente l'aggiornamento UI tramite il binding
        print("✅ Filtro selezionato aggiornato all'indice: \(index)")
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
        filtersBarHostingController?.view.isHidden = true
        hideFiltersLoadingIndicator()
        
        // Update the appearance of mode buttons con stile MOYA
        for (index, button) in modeButtons.enumerated() {
            if index == currentEditMode.rawValue {
                // Bottone selezionato - stile evidenziato come CameraViewController
                button.backgroundColor = .white
                button.setTitleColor(.black, for: .normal)
                button.tintColor = .black
                button.layer.borderColor = UIColor.white.cgColor
                // Aumenta leggermente l'ombra per il bottone selezionato
                button.layer.shadowOpacity = 0.4
            } else {
                // Bottone non selezionato - stile normale
                button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
                button.setTitleColor(.white, for: .normal)
                button.tintColor = .white
                button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
                button.layer.shadowOpacity = 0.25
            }
        }
        
        // Mostra i controlli appropriati per la modalità corrente
        switch currentEditMode {
        case .filters:
            // CORREZIONE: Assicurati che la barra filtri sia configurata e visibile
            if filtersBarHostingController == nil {
                setupFiltersBarWithManager()
            }
            // Mostra la barra filtri gestita da FiltersBarManager
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self.filtersBarHostingController?.view.isHidden = false
                print("✅ Barra filtri mostrata per modalità filtri")
            }
        case .tools:
            break
        }
    }
    
    // NUOVO: Setup con FiltersBarManager - VERSIONE CORRETTA con posizione più alta
    private func setupFiltersBarWithManager() {
        // Rimuovi il controller esistente se presente
        if let existingController = filtersBarHostingController {
            existingController.willMove(toParent: nil)
            existingController.view.removeFromSuperview()
            existingController.removeFromParent()
        }
        
        // CORREZIONE: Configura la barra filtri con sfondo OLED nero
        let filtersBarView = FiltersBarManager.shared.createFiltersBarView(
            selectedIndex: Binding(
                get: { self.selectedFilterIndex },
                set: { self.selectedFilterIndex = $0 }
            ),
            onFilterSelected: { [weak self] idx in 
                print("🎯 Filtro selezionato all'indice: \(idx)")
                self?.applyFilter(at: idx) 
            }
        )
        
        // NUOVO: Usa sfondo completamente nero OLED
        let oledFiltersBarView = filtersBarView
            .background(Color.black) // Sfondo nero OLED
        
        filtersBarHostingController = UIHostingController(rootView: AnyView(oledFiltersBarView))
        filtersBarHostingController?.view.backgroundColor = UIColor.black // OLED puro
        filtersBarHostingController?.view.translatesAutoresizingMaskIntoConstraints = false
        filtersBarHostingController?.view.isHidden = true
        
        if let hostingController = filtersBarHostingController {
            addChild(hostingController)
            view.addSubview(hostingController.view)
            hostingController.didMove(toParent: self)
            
            // MODIFICATO: Applica constraints con posizione più alta della barra filtri
            NSLayoutConstraint.activate([
                hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                hostingController.view.bottomAnchor.constraint(equalTo: cancelButton.topAnchor, constant: -25), // Spostato più in alto da -10 a -25
                hostingController.view.heightAnchor.constraint(equalToConstant: 100)
            ])
            
            // Nascondi inizialmente solo se non siamo in modalità filtri
            hostingController.view.isHidden = (currentEditMode != .filters)
            
            print("✅ Barra filtri OLED configurata per PhotoEditViewController con posizione più alta")
        }
    }
    
    private func applyFilter(at index: Int) {
        // SICUREZZA: Protezione robusta contro accessi concorrenti e crash
        guard !isCurrentlyProcessing else {
            print("⚠️ Filter application already in progress, skipping")
            return
        }
        
        // SICUREZZA: Verifica che l'immagine sia valida prima di procedere
        guard let _ = originalImage.cgImage else {
            print("❌ Immagine originale non valida, impossibile applicare filtro")
            return
        }
        
        // CORREZIONE: Reset zoom prima di applicare filtro per evitare problemi di dimensioni
        if scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
            scrollView.contentOffset = .zero
            print("🔄 Zoom resetato prima dell'applicazione filtro")
        }
        
        isCurrentlyProcessing = true
        
        selectedFilterIndex = index
        
        // CORREZIONE: Usa esplicitamente FiltersBarManager.shared.cubeFilters
        let filters = FiltersBarManager.shared.cubeFilters
        
        guard index < filters.count else {
            print("❌ Indice filtro non valido: \(index)")
            isCurrentlyProcessing = false
            return
        }
        
        let filterName = filters[index]
        print("🔍 Tentativo di applicare filtro: \(filterName) (indice \(index))")
        
        // IMPORTANTE: Salva il frame corrente dell'ImageView PRIMA di applicare il filtro
        let currentFrame = imageView.frame
        print("📐 Frame salvato prima del filtro: \(currentFrame)")
        
        if filterName == "Normale" {
            print("🔄 Ripristino immagine originale senza filtri")
            
            // MODIFICATO: Applicazione immediata senza delay
            self.currentImage = self.originalImage
            self.imageView.image = self.originalImage
            self.filteredImage = nil
            
            // CORREZIONE CRITICA: Ripristina esattamente il frame salvato
            self.imageView.frame = currentFrame
            print("✅ Frame ripristinato dopo filtro normale: \(self.imageView.frame)")
            
            // Feedback haptico immediato
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            isCurrentlyProcessing = false
        } else {
            // L'applicazione del filtro viene eseguita in background.
            // È importante che ogni filtro usi un rendering (ad es. renderFinalImage o
            // renderOptimizedImage nel Portra400) che restituisca l'immagine con le dimensioni originali.
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else { return }
                
                // SICUREZZA: Usa autoreleasepool multipli per gestire meglio la memoria
                let filteredImage = autoreleasepool { () -> UIImage? in
                    var result: UIImage?
                    
                    do {
                        // SICUREZZA: Wrappa ogni filtro in un autoreleasepool separato
                        switch filterName {
                        case "MonoChrome" where MonoChromeFilter.shared.isCUBEFileAvailable:
                            result = autoreleasepool { 
                                MonoChromeFilter.shared.applyMonoChrome(to: self.originalImage) 
                            }
                        case "Kodak Ektar" where KodakEktarFilter.shared.isCUBEFileAvailable:
                            result = autoreleasepool { 
                                KodakEktarFilter.shared.applyKodakEktar(to: self.originalImage) 
                            }
                        case "KodakGold200" where KodakGoldFilter.shared.isCUBEFileAvailable:
                            result = autoreleasepool { 
                                // CORREZIONE: Applica KodakGold preservando l'orientamento
                                let filteredResult = KodakGoldFilter.shared.applyKodakGold(to: self.originalImage)
                                print("🔍 KodakGold200 applicato - Verifica orientamento: \(filteredResult?.imageOrientation.rawValue ?? -1)")
                                return filteredResult
                            }
                        case "KodakPortra400" where KodakPortra400Filter.shared.isCUBEFileAvailable:
                            result = autoreleasepool { 
                                KodakPortra400Filter.shared.applyKodakPortra400(to: self.originalImage) 
                            }
                        case "KodakPortra800" where KodakPortra800Filter.shared.isCUBEFileAvailable:
                            result = autoreleasepool { 
                                self.applyKodakPortra800ForPhotoEdit(to: self.originalImage)
                            }
                        case "CineStill800T" where CineStill800TFilter.shared.isCUBEFileAvailable:
                            result = autoreleasepool { 
                                self.applyCineStill800TForPhotoEdit(to: self.originalImage)
                            }
                        case "Ilford HP5" where IlfordHP5Filter.shared.isCUBEFileAvailable:
                            // SICUREZZA: Protezione speciale per Ilford HP5 che causa crash
                            print("⚠️ Applicazione protetta filtro Ilford HP5...")
                            result = autoreleasepool { 
                                IlfordHP5Filter.shared.applyIlfordHP5(to: self.originalImage) 
                            }
                        case "LomoChrome 92":
                            result = autoreleasepool { 
                                LomoChrome92Filter.shared.applyLomoChrome92(to: self.originalImage) 
                            }
                        case "Fuji Velvia" where FujiVelviaFilter.shared.isCUBEFileAvailable:
                            result = autoreleasepool { 
                                self.applyFujiVelviaForPhotoEdit(to: self.originalImage)
                            }
                        default:
                            print("❌ Filtro \(filterName) non disponibile o non riconosciuto")
                            result = nil
                        }
                    } catch {
                        print("❌ Eccezione durante applicazione filtro \(filterName): \(error)")
                        result = nil
                    }
                    
                    return result
                }
                
                // SICUREZZA: Aggiorna l'UI in modo sicuro
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    
                    autoreleasepool {
                        if let result = filteredImage {
                            // CORREZIONE: Verifica che l'orientamento sia preservato
                            print("🔍 DEBUG orientamento prima di assegnare:")
                            print("   📐 Orientamento immagine risultato: \(result.imageOrientation.rawValue)")
                            print("   📐 Orientamento immagine originale: \(self.originalImage.imageOrientation.rawValue)")
                            
                            // CORREZIONE: Non usare preserveOriginalImageProperties per i tre filtri problematici
                            self.filteredImage = result
                            self.currentImage = result
                            self.imageView.image = result
                            
                            // CORREZIONE CRITICA: Ripristina esattamente il frame salvato E reset zoom
                            self.imageView.frame = currentFrame
                            if self.scrollView.zoomScale != self.minimumZoomScale {
                                self.scrollView.setZoomScale(self.minimumZoomScale, animated: false)
                                self.scrollView.contentOffset = .zero
                            }
                            print("✅ Filtro \(filterName) applicato - frame ripristinato e zoom resetato: \(self.imageView.frame)")
                            
                            // DEBUG: Verifica che l'immagine sia delle dimensioni corrette
                            print("🔍 DEBUG finale:")
                            print("   📐 Dimensioni immagine finale: \(result.size)")
                            print("   📐 Frame ImageView finale: \(self.imageView.frame)")
                            print("   📐 Orientamento finale: \(result.imageOrientation.rawValue)")
                        } else {
                            // Se il filtro non è disponibile, ripristina l'originale
                            self.currentImage = self.originalImage
                            self.imageView.image = self.originalImage
                            self.filteredImage = nil
                            
                            // CORREZIONE CRITICA: Ripristina esattamente il frame salvato E reset zoom
                            self.imageView.frame = currentFrame
                            if self.scrollView.zoomScale != self.minimumZoomScale {
                                self.scrollView.setZoomScale(self.minimumZoomScale, animated: false)
                                self.scrollView.contentOffset = .zero
                            }
                            self.showToast(message: "Filtro \(filterName) non disponibile")
                            print("⚠️ Filtro fallito - frame ripristinato e zoom resetato: \(self.imageView.frame)")
                        }
                        
                        // Feedback haptico immediato dopo applicazione filtro
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        self.isCurrentlyProcessing = false
                    }
                }
            }
        }
    }
    
    // CORREZIONE: Versioni complete per PhotoEditViewController che preservano il frame esatto
    private func applyKodakPortra800ForPhotoEdit(to image: UIImage) -> UIImage? {
        print("🎞️ Applicando KodakPortra800 versione completa...")
        
        guard let ciImage = CIImage(image: image) else { return nil }
        
        var processedImage = ciImage
        
        // Usa direttamente il filtro CUBE se disponibile
        if KodakPortra800Filter.shared.isCUBEFileAvailable,
           let cubeData = KodakPortra800Filter.shared.colorCube?.value(forKey: "inputCubeData") as? Data {
            
            guard let filter = CIFilter(name: "CIColorCube") else {
                return applyPortraFallbackForPhotoEdit(to: ciImage, originalImage: image)
            }
            
            let dimension = 16
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            filter.setValue(ciImage, forKey: kCIInputImageKey)
            
            guard let outputCIImage = filter.outputImage else {
                return applyPortraFallbackForPhotoEdit(to: ciImage, originalImage: image)
            }
            
            processedImage = outputCIImage
        } else {
            print("⚠️ KodakPortra800: CUBE non disponibile, uso fallback")
            return applyPortraFallbackForPhotoEdit(to: ciImage, originalImage: image)
        }
        
        // Applica regolazioni colore come nell'originale
        let contrastFilter = CIFilter(name: "CIColorControls")!
        contrastFilter.setValue(processedImage, forKey: kCIInputImageKey)
        contrastFilter.setValue(0.92, forKey: kCIInputContrastKey)
        contrastFilter.setValue(0.02, forKey: kCIInputBrightnessKey)
        contrastFilter.setValue(1.05, forKey: kCIInputSaturationKey)
        
        if let output = contrastFilter.outputImage {
            processedImage = output
        }
        
        // Applica grana come nell'originale
        processedImage = applyGrainToCIImageForPhotoEdit(processedImage, amount: 25)
        
        // CORREZIONE CRITICA: Usa le dimensioni ESATTE dell'immagine originale per evitare zoom
        let context = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true
        ])
        
        // IMPORTANTE: Rendering che mantiene le dimensioni ESATTE
        let originalSize = image.size
        let targetRect = CGRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height)
        
        print("🔍 Rendering KodakPortra800 - Original size: \(originalSize), Target rect: \(targetRect)")
        
        guard let cgImage = context.createCGImage(processedImage, from: targetRect) else { return nil }
        
        // CORREZIONE: Crea l'immagine con dimensioni e orientamento IDENTICI all'originale
        let result = UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        print("✅ KodakPortra800: Filtro applicato - Final size: \(result.size) vs Original: \(image.size)")
        return result
    }
    
    private func applyCineStill800TForPhotoEdit(to image: UIImage) -> UIImage? {
        print("🎞️ Applicando CineStill800T versione completa...")
        
        guard let ciImage = CIImage(image: image),
              CineStill800TFilter.shared.isCUBEFileAvailable,
              let cubeFilter = CineStill800TFilter.shared.cubeFilter else {
            print("❌ CineStill800T: CUBE non disponibile")
            return nil
        }
        
        // Applica preprocessing come nell'originale
        let linear = ciImage.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 2.2])
        cubeFilter.setValue(linear, forKey: kCIInputImageKey)
        
        guard let cubed = cubeFilter.outputImage else { return nil }
        
        // Applica postprocessing come nell'originale
        let gammaEncoded = cubed.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 1/2.2])
        let faded = gammaEncoded.applyingFilter("CIColorControls", parameters: [
            kCIInputContrastKey: 0.9,
            kCIInputBrightnessKey: 0.01
        ])
        
        // Green tint for CineStill800T
        let greenTint = faded.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1.00, y: 0.00, z: 0.00, w: 0),
            "inputGVector": CIVector(x: 0.00, y: 1.05, z: 0.00, w: 0),
            "inputBVector": CIVector(x: 0.00, y: 0.00, z: 1.00, w: 0),
            "inputAVector": CIVector(x: 0.00, y: 0.00, z: 0.00, w: 1)
        ])
        
        // Applica grana come nell'originale
        let grainedImage = applyGrainToCIImageForPhotoEdit(greenTint, amount: 18)
        
        // CORREZIONE CRITICA: Usa le dimensioni ESATTE dell'immagine originale per evitare zoom
        let context = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true
        ])
        
        // IMPORTANTE: Rendering che mantiene le dimensioni ESATTE
        let originalSize = image.size
        let targetRect = CGRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height)
        
        print("🔍 Rendering CineStill800T - Original size: \(originalSize), Target rect: \(targetRect)")
        
        guard let cgImage = context.createCGImage(grainedImage, from: targetRect) else { return nil }
        
        // CORREZIONE: Crea l'immagine con dimensioni e orientamento IDENTICI all'originale
        let result = UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        print("✅ CineStill800T: Filtro applicato - Final size: \(result.size) vs Original: \(image.size)")
        return result
    }
    
    private func applyFujiVelviaForPhotoEdit(to image: UIImage) -> UIImage? {
        print("🎞️ Applicando FujiVelvia versione completa...")
        
        guard let ciImage = CIImage(image: image) else { return nil }
        
        var processedImage = ciImage
        
        // Usa direttamente il filtro CUBE se disponibile
        if FujiVelviaFilter.shared.isCUBEFileAvailable,
           let cubeData = FujiVelviaFilter.shared.colorCube?.value(forKey: "inputCubeData") as? Data {
            
            guard let filter = CIFilter(name: "CIColorCube") else {
                return applyVelviaFallbackForPhotoEdit(to: ciImage, originalImage: image)
            }
            
            let dimension = 16
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            filter.setValue(ciImage, forKey: kCIInputImageKey)
            
            guard let outputCIImage = filter.outputImage else {
                return applyVelviaFallbackForPhotoEdit(to: ciImage, originalImage: image)
            }
            
            processedImage = outputCIImage
        } else {
            print("⚠️ FujiVelvia: CUBE non disponibile, uso fallback")
            return applyVelviaFallbackForPhotoEdit(to: ciImage, originalImage: image)
        }
        
        // Applica regolazioni colore come nell'originale
        let colorControls = CIFilter(name: "CIColorControls")!
        colorControls.setValue(processedImage, forKey: kCIInputImageKey)
        colorControls.setValue(1.02, forKey: kCIInputContrastKey)
        colorControls.setValue(0.005, forKey: kCIInputBrightnessKey)
        colorControls.setValue(1.08, forKey: kCIInputSaturationKey)
        
        if let output = colorControls.outputImage {
            processedImage = output
        }
        
        // Applica grana come nell'originale
        processedImage = applyGrainToCIImageForPhotoEdit(processedImage, amount: 20)
        
        // CORREZIONE CRITICA: Usa le dimensioni ESATTE dell'immagine originale per evitare zoom
        let context = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true
        ])
        
        // IMPORTANTE: Rendering che mantiene le dimensioni ESATTE
        let originalSize = image.size
        let targetRect = CGRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height)
        
        print("🔍 Rendering FujiVelvia - Original size: \(originalSize), Target rect: \(targetRect)")
        
        guard let cgImage = context.createCGImage(processedImage, from: targetRect) else { return nil }
        
        // CORREZIONE: Crea l'immagine con dimensioni e orientamento IDENTICI all'originale
        let result = UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        print("✅ FujiVelvia: Filtro applicato - Final size: \(result.size) vs Original: \(image.size)")
        return result
    }
    
    // Helper methods per fallback e grana - CORREZIONE: Anche questi mantengono dimensioni originali
    private func applyPortraFallbackForPhotoEdit(to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        var processedImage = ciImage
        
        if let colorControls = CIFilter(name: "CIColorControls") {
            colorControls.setValue(processedImage, forKey: kCIInputImageKey)
            colorControls.setValue(1.1, forKey: kCIInputSaturationKey)
            colorControls.setValue(0.92, forKey: kCIInputContrastKey)
            colorControls.setValue(0.04, forKey: kCIInputBrightnessKey)
            if let output = colorControls.outputImage {
                processedImage = output
            }
        }
        
        let grainedImage = applyGrainToCIImageForPhotoEdit(processedImage, amount: 25)
        
        let context = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
        ])
        
        // IMPORTANTE: Usa dimensioni ESATTE anche per fallback
        let originalSize = originalImage.size
        let targetRect = CGRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height)
        
        guard let cgImage = context.createCGImage(grainedImage, from: targetRect) else { return nil }
        return UIImage(cgImage: cgImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
    }
    
    private func applyVelviaFallbackForPhotoEdit(to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        var processedImage = ciImage
        
        if let colorControls = CIFilter(name: "CIColorControls") {
            colorControls.setValue(processedImage, forKey: kCIInputImageKey)
            colorControls.setValue(1.25, forKey: kCIInputSaturationKey)
            colorControls.setValue(1.08, forKey: kCIInputContrastKey)
            colorControls.setValue(0.02, forKey: kCIInputBrightnessKey)
            if let output = colorControls.outputImage {
                processedImage = output
            }
        }
        
        let grainedImage = applyGrainToCIImageForPhotoEdit(processedImage, amount: 20)
        
        let context = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
        ])
        
        // IMPORTANTE: Usa dimensioni ESATTE anche per fallback
        let originalSize = originalImage.size
        let targetRect = CGRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height)
        
        guard let cgImage = context.createCGImage(grainedImage, from: targetRect) else { return nil }
        return UIImage(cgImage: cgImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
    }
    
    private func applyGrainToCIImageForPhotoEdit(_ image: CIImage, amount: Float) -> CIImage {
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage?.cropped(to: image.extent) else {
            return image
        }
        
        let noiseScale: CGFloat = 1.2
        let scaledNoise = noise.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls", parameters: [
            kCIInputImageKey: scaledNoise,
            kCIInputSaturationKey: 0,
            kCIInputContrastKey: 1.5,
            kCIInputBrightnessKey: 0
        ])?.outputImage else {
            return image
        }
        
        let grainAmount = min(max(CGFloat(amount) / 100.0, 0), 0.5)
        
        guard let alphaGrain = CIFilter(name: "CIColorMatrix", parameters: [
            kCIInputImageKey: grayNoiseFilter,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: grainAmount)
        ])?.outputImage else {
            return image
        }
        
        guard let blendFilter = CIFilter(name: "CISoftLightBlendMode", parameters: [
            kCIInputImageKey: alphaGrain,
            kCIInputBackgroundImageKey: image
        ])?.outputImage else {
            return image
        }
        
        return blendFilter
    }

    // MARK: - UI Helper Methods con stile MOYA e sfondo nero OLED
    private func showFilterApplicationIndicator() -> UIView {
        let loadingView = UIView(frame: view.bounds)
        // CORREZIONE: Usa sfondo nero OLED più intenso come CameraViewController
        loadingView.backgroundColor = UIColor.black.withAlphaComponent(0.95)
        loadingView.alpha = 1.0
        
        let containerView = UIView()
        containerView.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.9)
        containerView.layer.cornerRadius = 20
        containerView.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        containerView.layer.borderWidth = 1
        // Aggiungi ombra per migliorare la visibilità
        containerView.layer.shadowColor = UIColor.black.cgColor
        containerView.layer.shadowOffset = CGSize(width: 0, height: 3)
        containerView.layer.shadowRadius = 8
        containerView.layer.shadowOpacity = 0.4
        containerView.translatesAutoresizingMaskIntoConstraints = false
        
        let activityIndicator = UIActivityIndicatorView(style: .large)
        activityIndicator.color = .white
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        activityIndicator.startAnimating()
        
        let label = UILabel()
        label.text = "Applicando filtro..."
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        
        containerView.addSubview(activityIndicator)
        containerView.addSubview(label)
        loadingView.addSubview(containerView)
        
        // IMPORTANTE: Aggiungi sopra tutti gli altri elementi
        view.addSubview(loadingView)
        view.bringSubviewToFront(loadingView)
        
        NSLayoutConstraint.activate([
            containerView.centerXAnchor.constraint(equalTo: loadingView.centerXAnchor),
            containerView.centerYAnchor.constraint(equalTo: loadingView.centerYAnchor),
            containerView.widthAnchor.constraint(equalToConstant: 200),
            containerView.heightAnchor.constraint(equalToConstant: 100),
            
            activityIndicator.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
            activityIndicator.topAnchor.constraint(equalTo: containerView.topAnchor, constant: 20),
            
            label.centerXAnchor.constraint(equalTo: containerView.centerXAnchor),
            label.bottomAnchor.constraint(equalTo: containerView.bottomAnchor, constant: -15),
            label.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -10)
        ])
        
        print("🔄 Loading indicator mostrato con stile MOYA e sfondo nero OLED")
        return loadingView
    }
}

// MARK: - UIScrollViewDelegate

extension PhotoEditViewController: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return imageView
    }
    
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        // CORREZIONE: Sistema di centratura migliorato che mantiene l'immagine nella zona preview
        let imageViewSize = imageView.frame.size
        let scrollViewSize = scrollView.bounds.size
        
        // SICUREZZA: Verifica che le dimensioni siano valide
        guard imageViewSize.width > 0 && imageViewSize.height > 0 && 
              scrollViewSize.width > 0 && scrollViewSize.height > 0 else {
            print("⚠️ Dimensioni non valide durante lo zoom")
            return
        }
        
        // NUOVO: Calcola il padding per centrare l'immagine SOLO quando è più piccola dello scroll view
        let verticalPadding = imageViewSize.height < scrollViewSize.height ? 
            (scrollViewSize.height - imageViewSize.height) / 2 : 0
        let horizontalPadding = imageViewSize.width < scrollViewSize.width ? 
            (scrollViewSize.width - imageViewSize.width) / 2 : 0
        
        // CORREZIONE: Applica contentInset solo per centrare, senza permettere scroll oltre i bordi
        scrollView.contentInset = UIEdgeInsets(
            top: verticalPadding, 
            left: horizontalPadding, 
            bottom: verticalPadding, 
            right: horizontalPadding
        )
        
        // NUOVO: Limita il contentOffset per evitare che l'immagine esca dalla zona preview
        let maxOffsetX = max(0, imageViewSize.width - scrollViewSize.width)
        let maxOffsetY = max(0, imageViewSize.height - scrollViewSize.height)
        
        let currentOffset = scrollView.contentOffset
        let limitedOffsetX = max(0, min(currentOffset.x, maxOffsetX))
        let limitedOffsetY = max(0, min(currentOffset.y, maxOffsetY))
        
        if currentOffset.x != limitedOffsetX || currentOffset.y != limitedOffsetY {
            scrollView.contentOffset = CGPoint(x: limitedOffsetX, y: limitedOffsetY)
        }
        
        print("🔍 Zoom: \(scrollView.zoomScale), ImageView size: \(imageViewSize), ScrollView size: \(scrollViewSize)")
        print("🔍 ContentOffset limitato: \(scrollView.contentOffset), Max offset: (\(maxOffsetX), \(maxOffsetY))")
    }
    
    // NUOVO: Delegate method per limitare il panning
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // CORREZIONE: Assicurati che l'immagine non esca mai dalla zona preview durante il panning
        let imageViewSize = imageView.frame.size
        let scrollViewSize = scrollView.bounds.size
        
        guard imageViewSize.width > 0 && imageViewSize.height > 0 else { return }
        
        // Calcola i limiti massimi di offset
        let maxOffsetX = max(0, imageViewSize.width - scrollViewSize.width)
        let maxOffsetY = max(0, imageViewSize.height - scrollViewSize.height)
        
        let currentOffset = scrollView.contentOffset
        let limitedOffsetX = max(0, min(currentOffset.x, maxOffsetX))
        let limitedOffsetY = max(0, min(currentOffset.y, maxOffsetY))
        
        // Correggi solo se necessario per evitare loop infiniti
        if abs(currentOffset.x - limitedOffsetX) > 1 || abs(currentOffset.y - limitedOffsetY) > 1 {
            scrollView.contentOffset = CGPoint(x: limitedOffsetX, y: limitedOffsetY)
        }
    }
}

// MARK: - UIImage Extension per ridimensionamento controllato

extension UIImage {
    func resized(to size: CGSize) -> UIImage? {
        UIGraphicsBeginImageContextWithOptions(size, false, self.scale)
        defer { UIGraphicsEndImageContext() }
        
        draw(in: CGRect(origin: .zero, size: size))
        return UIGraphicsGetImageFromCurrentImageContext()
    }
}