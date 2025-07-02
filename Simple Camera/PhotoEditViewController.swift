import UIKit
import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import MobileCoreServices
import Foundation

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
    private var toolsBarHostingController: UIHostingController<AnyView>?
    
    // Rimuovo tutte le proprietà relative al ritaglio
    
    // Stato dell'editing - rimuovo il caso crop
    enum EditMode: Int {
        case filters = 0
        case tools = 1
    }
    
    private var currentEditMode: EditMode = .filters
    
    // Context per l'elaborazione delle immagini
    private let context = CIContext()
    
    

    private var selectedFilterIndex = 0

    private let filters: [String] = [
        "Normale",
        "Kodak Ektar",
        "KodakGold200",
        "KodakPortra400",
        "KodakPortra800",
        "CineStill800T",
        "Ilford HP5",
        "Fuji Velvia",
        // AGGIUNTA: Filtri expired da 1 a 17
        "Expired 1",
        "Expired 2",
        "Expired 3",
        "Expired 4",
        "Expired 5",
        "Expired 6",
        "Expired 7",
        "Expired 8",
        "Expired 9",
        "Expired 10",
        "Expired 11",
        "Expired 12",
        "Expired 13",
        "Expired 14",
        "Expired 15",
        "Expired 16",
        "Expired 17",
        "Expired BW",      // <--- aggiunto
        "Expired Sepia",   // <--- aggiunto
        // Filtri cinematic
        "Cinematic 1",
        "Cinematic 2",
        "Cinematic 3",
        "Cinematic 4",
        "Cinematic 5",
        "Cinematic 6",
        "Cinematic 7",
        "Cinematic 8",
        "Cinematic 9",
        "Cinematic 10",
        "Cinematic 11",
        "Cinematic 12",
        "Cinematic 13",
        "Cinematic 14",
        "Cinematic 15",
        "Cinematic 16",
        "Cinematic 17"
    ]
    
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

    // RIMOSSO: FiltersManager non più necessario
    // private let filtersManager = FiltersManager.shared

    // Aggiungi proprietà per l'intensità del filtro
    private var filterIntensity: CGFloat = 1.0

    // Aggiungi proprietà per gli strumenti di editing
    private var brightness: CGFloat = 0.0
    private var contrast: CGFloat = 1.0
    private var saturation: CGFloat = 1.0
    private var exposure: CGFloat = 0.0
    
    // Photo editing adjustment properties
    var highlights: CGFloat = 0.0
    var shadows: CGFloat = 0.0
    var temperature: CGFloat = 0.0
    var tint: CGFloat = 0.0
    var gamma: CGFloat = 1.0
    
    // Context condiviso per migliorare le performance
    private let ciContext = CIContext(options: [CIContextOption.useSoftwareRenderer: false])

    // Aggiungi proprietà per il prerendering low-res
    private var lowResImage: UIImage?
    private var isDraggingAdjustmentSlider = false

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
        // RIMOSSO: setupFiltersBarWithManager()
        // RIMOSSO: DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { ... }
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
        // 🔄 Aggiorna la barra filtri se l'orientamento è cambiato
        // setupFiltersBarWithManager()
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
        
        // NUOVO: Applica le regolazioni degli strumenti se necessario
        if brightness != 0.0 || contrast != 1.0 || saturation != 1.0 || exposure != 0.0 {
            print("🔧 Applicazione regolazioni necessaria all'avvio")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.applyAdjustments()
            }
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
        // CORREZIONE: Carica l'immagine originale dal DocumentsDirectory
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let imageURL = documentsDirectory.appendingPathComponent("photo_\(identifier).jpg")
        
        if FileManager.default.fileExists(atPath: imageURL.path) {
            if let originalImage = UIImage(contentsOfFile: imageURL.path) {
                print("✅ Immagine originale caricata dal disco: \(imageURL.path)")
                return originalImage
            } else {
                print("❌ Errore nel caricamento dell'immagine dal disco")
            }
        } else {
            print("⚠️ File immagine originale non trovato: \(imageURL.path)")
        }
        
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

                    // Usa la property filters invece di FiltersBarManager.shared.cubeFilters
                    let filters = self.filters

                    if let index = filters.firstIndex(of: filterName) {
                        self.selectedFilterIndex = index
                        print("✅ Filtro trovato all'indice \(index): \(filterName)")

                        // Carica intensità del filtro se disponibile
                        if let intensity = photoData["filterIntensity"] as? CGFloat {
                            self.filterIntensity = intensity
                            print("🎚️ Intensità filtro caricata: \(intensity)")
                        }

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
                
                // NUOVO: Carica le regolazioni degli strumenti
                if let adjustments = photoData["adjustments"] as? [String: Any] {
                    print("🔧 Regolazioni trovate nei dati salvati")
                    
                    if let savedBrightness = adjustments["brightness"] as? CGFloat {
                        self.brightness = savedBrightness
                        print("☀️ Luminosità caricata: \(savedBrightness)")
                    }
                    
                    if let savedContrast = adjustments["contrast"] as? CGFloat {
                        self.contrast = savedContrast
                        print("🔄 Contrasto caricato: \(savedContrast)")
                    }
                    
                    if let savedSaturation = adjustments["saturation"] as? CGFloat {
                        self.saturation = savedSaturation
                        print("🎨 Saturazione caricata: \(savedSaturation)")
                    }
                    
                    if let savedExposure = adjustments["exposure"] as? CGFloat {
                        self.exposure = savedExposure
                        print("📸 Esposizione caricata: \(savedExposure)")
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
        
        // RIMOSSO: setupResetButton() - non mostrare più il pulsante di ripristino
        // RIMOSSO: updateUIForCurrentMode() - non chiamare più questo metodo all'avvio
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
    
    // CORREZIONE: Adatta le dimensioni per la posizione al limite superiore con zoom limitato (senza bordi smussati)
    private func setupInitialImageFrame() {
        // Increase delay to ensure imageView has the proper image and layout
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self = self, let currentImg = self.imageView.image else { return }

            // Calcola il rapporto d'aspetto originale
            let imageSize = currentImg.size
            let imageAspect = imageSize.width / imageSize.height

            // Usa il 98% della larghezza dello schermo e un massimo dell'85% dell'altezza
            let maxPreviewWidth = self.view.bounds.width * 0.98
            let maxPreviewHeight = self.view.bounds.height * 0.85

            var previewWidth: CGFloat
            var previewHeight: CGFloat
            if maxPreviewWidth / imageAspect <= maxPreviewHeight {
                previewWidth = maxPreviewWidth
                previewHeight = maxPreviewWidth / imageAspect
            } else {
                previewHeight = maxPreviewHeight
                previewWidth = maxPreviewHeight * imageAspect
            }

            // Portrait: centro tra scritta e barra (come ora)
            let topGuide = self.view.safeAreaInsets.top + 0
            let bottomGuide = self.view.bounds.height - 150
            let availableHeight = bottomGuide - topGuide
            let verticalOffset: CGFloat = -80
            let previewY = topGuide + (availableHeight - previewHeight) / 2 + verticalOffset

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
        // MODIFICATO: Pulsante indietro con dimensioni ridotte
        cancelButton = UIButton(type: .system)
        cancelButton.setImage(UIImage(systemName: "chevron.left")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal) // RIDOTTO: da 18 a 16
        cancelButton.tintColor = .white
        cancelButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        cancelButton.layer.cornerRadius = 25 // RIDOTTO: da 30 a 25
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
        
        // MODIFICATO: Inizializza applyButton prima di usarlo
        applyButton = UIButton(type: .system)
        
        // Menu nativo per iOS 14+ e fallback per versioni precedenti
        if #available(iOS 14.0, *) {
            // Crea il menu nativo per iOS 14+
            let saveAction = UIAction(title: "Salva", image: UIImage(systemName: "square.and.arrow.down")) { _ in
                self.saveInApp()
            }
            
            let shareAction = UIAction(title: "Condividi", image: UIImage(systemName: "square.and.arrow.up")) { _ in
                self.shareImage()
            }
            
            applyButton.menu = UIMenu(title: "", children: [saveAction, shareAction])
            applyButton.showsMenuAsPrimaryAction = true
        } else {
            // Fallback per iOS 13 e precedenti
            applyButton.addTarget(self, action: #selector(showLegacyMenu), for: .touchUpInside)
        }
        
        applyButton.setImage(UIImage(systemName: "square.and.arrow.up")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        applyButton.tintColor = .white
        applyButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        applyButton.layer.cornerRadius = 25 // RIDOTTO: da 30 a 25
        applyButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        applyButton.layer.borderWidth = 1
        // Aggiungi ombra per migliorare la visibilità
        applyButton.layer.shadowColor = UIColor.black.cgColor
        applyButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        applyButton.layer.shadowRadius = 4
        applyButton.layer.shadowOpacity = 0.25
        applyButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(applyButton)
        
        // MODIFICATO: Posizionamento più in alto riducendo il constant
        NSLayoutConstraint.activate([
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            cancelButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            cancelButton.widthAnchor.constraint(equalToConstant: 50), // RIDOTTO: da 60 a 50
            cancelButton.heightAnchor.constraint(equalToConstant: 50), // RIDOTTO: da 60 a 50
            
            applyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            applyButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            applyButton.widthAnchor.constraint(equalToConstant: 50), // RIDOTTO: da 60 a 50
            applyButton.heightAnchor.constraint(equalToConstant: 50) // RIDOTTO: da 60 a 50
        ])
    }
    
    private func setupEditModeButtons() {
        let filtersButton = createEditModeButton(title: "Filtri", image: "camera.filters", mode: .filters)
        let toolsButton = createEditModeButton(title: "Strumenti", image: "slider.horizontal.3", mode: .tools)
        
        // Store references to the buttons
        modeButtons = [filtersButton, toolsButton]
        
        // Aggiungi i pulsanti alla vista
        view.addSubview(filtersButton)
        view.addSubview(toolsButton)
        
        // MODIFICATO: Posizionamento ancora più in basso
        NSLayoutConstraint.activate([
            filtersButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            filtersButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20), // MODIFICATO: da -40 a -60
            filtersButton.widthAnchor.constraint(equalToConstant: 130),
            filtersButton.heightAnchor.constraint(equalToConstant: 44),
            
            toolsButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            toolsButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20), // MODIFICATO: da -40 a -60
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
    
    // NUOVO: Salva nell'app con tutte le modifiche
    private func saveInApp() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        // Salva tutte le modifiche correnti prima di salvare l'immagine
        saveCurrentEdits()
        
        // NUOVO: Sistema duale - salva originale su disco e processata per HomeViewController
        if let identifier = photoIdentifier {
            saveOriginalImageToDisk(identifier: identifier)
        }
        
        // MODIFICATO: Salva l'immagine corrente (con modifiche applicate) per la preview
        // ma mantieni anche l'originale per l'editing futuro
        onImageEdited?(currentImage)
        
        // Mostra un toast di conferma
        showToast(message: "Immagine salvata nell'app")
        
        // Chiudi dopo un breve delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.dismiss(animated: true)
        }
    }
    
    // NUOVO: Salva l'immagine originale su disco per editing futuro
    private func saveOriginalImageToDisk(identifier: String) {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let imageURL = documentsDirectory.appendingPathComponent("photo_\(identifier).jpg")
        
        guard let imageData = originalImage.jpegData(compressionQuality: 0.9) else {
            print("❌ Errore nella conversione dell'immagine originale in Data")
            return
        }
        
        do {
            try imageData.write(to: imageURL)
            print("✅ Immagine originale salvata su disco: \(imageURL.path)")
        } catch {
            print("❌ Errore nel salvataggio dell'immagine originale: \(error)")
        }
    }
    
    // NUOVO: Condividi immagine processata al momento
    private func shareImage() {
        // Per la condivisione, usa l'immagine attualmente visualizzata (con filtri applicati)
        let imageToShare = currentImage
        
        let activityViewController = UIActivityViewController(activityItems: [imageToShare], applicationActivities: nil)
        
        // Configura per iPad
        if let popover = activityViewController.popoverPresentationController {
            popover.sourceView = applyButton
            popover.sourceRect = applyButton.bounds
            popover.permittedArrowDirections = [.up, .down]
        }
        
        // Callback per quando la condivisione è completata
        activityViewController.completionWithItemsHandler = { [weak self] activityType, completed, items, error in
            if completed {
                let generator = UINotificationFeedbackGenerator()
                generator.notificationOccurred(.success)
                self?.showToast(message: "Immagine condivisa")
            }
        }
        
        present(activityViewController, animated: true)
    }
    
    // Menu MOYA unificato per tutte le versioni iOS
    @objc private func showMOYAStyleMenu() {
        let alertController = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        
        // Applica stile MOYA al menu
        alertController.view.tintColor = .white
        alertController.overrideUserInterfaceStyle = .dark
        
        // Personalizza l'aspetto del background
        DispatchQueue.main.async {
            if let bgView = alertController.view.subviews.first?.subviews.first?.subviews.first {
                bgView.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.95)
                bgView.layer.cornerRadius = 16
                bgView.layer.borderColor = UIColor.white.withAlphaComponent(0.3).cgColor
                bgView.layer.borderWidth = 1
            }
        }
        
        let saveAction = UIAlertAction(title: "Salva", style: .default) { _ in
            self.saveInApp()
        }
        saveAction.setValue(UIImage(systemName: "square.and.arrow.down"), forKey: "image")
        
        let shareAction = UIAlertAction(title: "Condividi", style: .default) { _ in
            self.shareImage()
        }
        shareAction.setValue(UIImage(systemName: "square.and.arrow.up"), forKey: "image")
        
        let cancelAction = UIAlertAction(title: "Annulla", style: .cancel)
        
        alertController.addAction(saveAction)
        alertController.addAction(shareAction)
        alertController.addAction(cancelAction)
        
        // Configura per iPad
        if let popover = alertController.popoverPresentationController {
            popover.sourceView = applyButton
            popover.sourceRect = applyButton.bounds
            popover.permittedArrowDirections = [.up, .down]
            popover.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.95)
        }
        
        present(alertController, animated: true)
    }
    
    // Fallback menu per iOS 13 e precedenti con stile MOYA
    @objc private func showLegacyMenu() {
        let alertController = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        
        // Applica stile MOYA al menu
        alertController.view.tintColor = .white
        if let bgView = alertController.view.subviews.first?.subviews.first?.subviews.first {
            bgView.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.9)
            bgView.layer.cornerRadius = 16
        }
        
        let saveAction = UIAlertAction(title: "Salva", style: .default) { _ in
            self.saveInApp()
        }
        saveAction.setValue(UIImage(systemName: "square.and.arrow.down"), forKey: "image")
        
        let shareAction = UIAlertAction(title: "Condividi", style: .default) { _ in
            self.shareImage()
        }
        shareAction.setValue(UIImage(systemName: "square.and.arrow.up"), forKey: "image")
        
        let cancelAction = UIAlertAction(title: "Annulla", style: .cancel)
        
        alertController.addAction(saveAction)
        alertController.addAction(shareAction)
        alertController.addAction(cancelAction)
        
        // Configura per iPad
        if let popover = alertController.popoverPresentationController {
            popover.sourceView = applyButton
            popover.sourceRect = applyButton.bounds
            popover.permittedArrowDirections = [.up, .down]
            popover.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.9)
        }
        
        present(alertController, animated: true)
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
        
        // Mostra alert di conferma stile VSCO
        showRestoreAlert()
    }
    
    // NUOVO: Alert per confermare il ripristino delle modifiche
    private func showRestoreAlert() {
        let alert = UIAlertController(
            title: "Ripristina modifiche", 
            message: "Tutte le modifiche salvate verranno rimosse e l'immagine tornerà all'originale.", 
            preferredStyle: .alert
        )
        
        // Stile MOYA per l'alert
        alert.overrideUserInterfaceStyle = .dark
        
        let restoreAction = UIAlertAction(title: "Ripristina", style: .destructive) { _ in
            self.restoreToOriginal()
        }
        
        let cancelAction = UIAlertAction(title: "Annulla", style: .cancel)
        
        alert.addAction(restoreAction)
        alert.addAction(cancelAction)
        
        present(alert, animated: true)
    }
    
    // NUOVO: Ripristina l'immagine all'originale rimuovendo tutte le modifiche
    private func restoreToOriginal() {
        guard let identifier = photoIdentifier else { return }
        
        // Rimuovi le modifiche salvate
        let defaults = UserDefaults.standard
        var editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] ?? [:]
        editedPhotos.removeValue(forKey: identifier)
        defaults.set(editedPhotos, forKey: "EditedPhotos")
        defaults.synchronize()
        
        // Reset tutti i valori ai default
        selectedFilterIndex = 0
        filterIntensity = 1.0
        brightness = 0.0
        contrast = 1.0
        saturation = 1.0
        exposure = 0.0
        
        // NUOVO: Reset completo delle immagini e forza riapplicazione
        filteredImage = nil
        currentImage = originalImage
        imageView.image = originalImage
        
        // NUOVO: Forza l'aggiornamento della UI dei filtri se esistente
        if let filtersBar = filtersBarHostingController {
            // Rimuove e ricrea la barra per forzare l'aggiornamento del binding
            filtersBar.view.removeFromSuperview()
            filtersBar.removeFromParent()
            filtersBarHostingController = nil
            
            // Se la modalità filtri è attiva, ricrea la barra
            if currentEditMode == .filters {
                setupFiltersBarWithManager()
                filtersBarHostingController?.view.isHidden = false
            }
        }
        
        // NUOVO: Aggiorna anche la barra strumenti se visibile
        if let toolsBar = toolsBarHostingController {
            toolsBar.view.removeFromSuperview()
            toolsBar.removeFromParent()
            toolsBarHostingController = nil
            
            // Se la modalità strumenti è attiva, ricrea la barra
            if currentEditMode == .tools {
                setupToolsBar()
                toolsBarHostingController?.view.isHidden = false
            }
        }
        
        // Nasconde il pulsante di ripristino
        showRestoreButton = false
        resetButton?.removeFromSuperview()
        resetButton = nil
        
        // Feedback di successo
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        showToast(message: "Immagine ripristinata all'originale")
        
        print("✅ Foto ripristinata all'originale - tutte le modifiche e filtri rimossi")
    }
    
    @objc private func editModeButtonTapped(_ sender: UIButton) {
        guard let mode = EditMode(rawValue: sender.tag) else { return }
        currentEditMode = mode
        
        // NUOVO: Solo quando l'utente preme "Filtri", crea e mostra la barra
        if mode == .filters && filtersBarHostingController == nil {
            setupFiltersBarWithManager()
            filtersBarHostingController?.view.isHidden = false
        }
        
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
        
        // NUOVO: Forza l'aggiornamento della UI della barra filtri se esiste
        if let filtersBar = filtersBarHostingController {
            // Rimuove e ricrea la barra per forzare l'aggiornamento del binding
            filtersBar.view.removeFromSuperview()
            filtersBar.removeFromParent()
            
            // Ricrea la barra con il nuovo indice selezionato
            setupFiltersBarWithManager()
            filtersBarHostingController?.view.isHidden = false
        }
        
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
        toolsBarHostingController?.view.isHidden = true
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
            // MODIFICATO: Solo se la barra è già stata creata, la rende visibile
            if let filtersBar = filtersBarHostingController {
                filtersBar.view.isHidden = false
            }
            // NON creare più automaticamente la barra se non esiste
            print("✅ Modalità filtri attiva - barra visibile solo se già esistente")
        case .tools:
            // Crea e mostra la barra strumenti se non esiste
            if toolsBarHostingController == nil {
                setupToolsBar()
            }
            toolsBarHostingController?.view.isHidden = false
            print("✅ Modalità strumenti attiva")
        }
    }
    
    // NUOVO: Setup barra filtri con thumbnail centralizzate come CameraViewController
    private func setupFiltersBarWithManager() {
        let filterThumbnailNames = filters.map {
            if $0 == "Expired 1" {
                return "expiredfilm1" // Usa l'asset corretto per l'icona del filtro
            }
            if $0 == "Expired BW" {
                return "expiredbw" // Usa l'asset expiredbw per il filtro Expired BW
            }
            if $0 == "Expired Sepia" {
                return "expiredsepia" // Usa l'asset expiredsepia per il filtro Expired Sepia
            }
            return $0.replacingOccurrences(of: " ", with: "").lowercased()
        }
        
        let filtersBar = PhotoEditFiltersBarView(
            filters: filters,
            filterThumbnailNames: filterThumbnailNames,
            selectedIndex: Binding(
                get: { self.selectedFilterIndex },
                set: { [weak self] newIndex in
                    guard let self = self else { return }
                    self.selectedFilterIndex = newIndex
                    self.applyFilter(at: newIndex)
                }
            ),
            filterIntensity: Binding(
                get: { self.filterIntensity },
                set: { [weak self] newIntensity in
                    guard let self = self else { return }
                    self.filterIntensity = newIntensity
                    self.applyFilterWithIntensity()
                }
            ),
            onFilterSelected: { [weak self] index in
                guard let self = self else { return }
                self.selectedFilterIndex = index
                self.applyFilter(at: index)
            },
            onIntensityChanged: { [weak self] intensity in
                guard let self = self else { return }
                self.filterIntensity = intensity
                self.applyFilterWithIntensity()
            }
        )
        
        let hostingController = UIHostingController(rootView: AnyView(filtersBar))
        self.filtersBarHostingController = hostingController
        
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        // MODIFICATO: Abbasso la barra quando c'è lo slider dell'intensità
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110), // ABBASSATO: da -110 a -90
            hostingController.view.heightAnchor.constraint(equalToConstant: 60)
        ])
    }

    // NUOVO: Setup barra strumenti di editing con PhotoEditToolsView
    private func setupToolsBar() {
        let toolsBar = PhotoEditToolsView(
            brightness: Binding(
                get: { self.brightness },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.brightness = value
                    self.applyAdjustments()
                }
            ),
            contrast: Binding(
                get: { self.contrast },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.contrast = value
                    self.applyAdjustments()
                }
            ),
            saturation: Binding(
                get: { self.saturation },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.saturation = value
                    self.applyAdjustments()
                }
            ),
            exposure: Binding(
                get: { self.exposure },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.exposure = value
                    self.applyAdjustments()
                }
            ),
            shadows: Binding(
                get: { self.shadows },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.shadows = value
                    self.applyAdjustments()
                }
            ),
            onBrightnessChanged: { [weak self] value in
                guard let self = self else { return }
                self.brightness = value
                self.applyAdjustments()
            },
            onContrastChanged: { [weak self] value in
                guard let self = self else { return }
                self.contrast = value
                self.applyAdjustments()
            },
            onSaturationChanged: { [weak self] value in
                guard let self = self else { return }
                self.saturation = value
                self.applyAdjustments()
            },
            onExposureChanged: { [weak self] value in
                guard let self = self else { return }
                self.exposure = value
                self.applyAdjustments()
            },
            onShadowsChanged: { [weak self] value in
                guard let self = self else { return }
                self.shadows = value
                self.applyAdjustments()
            },
            onAdjustmentDragChanged: { [weak self] isDragging in
                guard let self = self else { return }
                self.isDraggingAdjustmentSlider = isDragging
                if isDragging {
                    self.prepareLowResImageForAdjustment()
                }
            }
        )
        
        let hostingController = UIHostingController(rootView: AnyView(toolsBar))
        self.toolsBarHostingController = hostingController
        
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110),
            hostingController.view.heightAnchor.constraint(equalToConstant: 60)
        ])
    }
    
    // NUOVO: Prepara una versione low-res dell'immagine per regolazioni fluide
    private func prepareLowResImageForAdjustment() {
        // Usa l'immagine filtrata se presente, altrimenti l'originale
        let base = self.filteredImage ?? self.originalImage
        let targetSize = CGSize(width: 320, height: 320 * base.size.height / base.size.width)
        if let resized = base.resized(to: targetSize) {
            self.lowResImage = resized
        }
    }

    // NUOVO: Metodo per applicare il filtro con intensità
    private func applyFilterWithIntensity() {
        adjustmentTimer?.invalidate()
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: false) { [weak self] _ in
            guard let self = self else { return }

            if let baseFiltered = self.filteredImage, self.selectedFilterIndex > 0 {
                // Applica l'intensità del filtro utilizzando il metodo blendImages
                let blended = self.blendImages(original: self.originalImage, filtered: baseFiltered, intensity: self.filterIntensity)
                if let blendedImage = blended {
                    self.currentImage = blendedImage
                    self.imageView.image = blendedImage
                    print("🎚️ [SLIDER] Blend aggiornata con intensità: \(self.filterIntensity)")
                } else {
                    print("❌ [SLIDER] Errore durante il blending delle immagini")
                }
            } else {
                // Ripristina immagine originale se nessun filtro è selezionato
                self.currentImage = self.originalImage
                self.imageView.image = self.originalImage
                print("🎚️ [SLIDER] Normale - immagine originale mostrata")
            }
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
        
        // NUOVO: Aggiorna sempre selectedFilterIndex per permettere cambio filtro
        selectedFilterIndex = index
        
        // Usa la proprietà filters per coerenza
        let filters = self.filters
        
        guard index < filters.count else {
            print("❌ Indice filtro non valido: \(index)")
            isCurrentlyProcessing = false
            return
        }
        
        let filterName = filters[index]
        print("🔍 Applicazione filtro: \(filterName) (indice \(index)) con intensità: \(filterIntensity)")
        
        // IMPORTANTE: Salva il frame corrente dell'ImageView PRIMA di applicare il filtro
        let currentFrame = imageView.frame
        print("📐 Frame salvato prima del filtro: \(currentFrame)")
        
        if filterName == "Normale" {
            print("🔄 Ripristino immagine originale senza filtri")
            
            // NUOVO: Reset completo per filtro "Normale"
            self.filteredImage = nil
            self.currentImage = self.originalImage
            self.imageView.image = self.originalImage
            
            // CORREZIONE CRITICA: Ripristina esattamente il frame salvato
            self.imageView.frame = currentFrame
            print("✅ Frame ripristinato dopo filtro normale: \(self.imageView.frame)")
            
            // Feedback haptico immediato
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            isCurrentlyProcessing = false
            
            // NUOVO: Applica regolazioni se presenti anche senza filtro
            if brightness != 0.0 || contrast != 1.0 || saturation != 1.0 || exposure != 0.0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.applyAdjustments()
                }
            }
        } else {
            // L'applicazione del filtro viene eseguita in background.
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
                                KodakPortra800Filter.shared.applyKodakPortra800(to: self.originalImage)
                            }
                        case "CineStill800T" where CineStill800TFilter.shared.isCUBEFileAvailable:
                            result = autoreleasepool {
                                CineStill800TFilter.shared.applyCineStill800T(to: self.originalImage)
                            }
                        case "Ilford HP5" where IlfordHP5Filter.shared.isCUBEFileAvailable:
                            print("⚠️ Applicazione protetta filtro Ilford HP5...")
                            result = autoreleasepool {
                                IlfordHP5Filter.shared.applyIlfordHP5(to: self.originalImage)
                            }
                        case "Fuji Velvia" where FujiVelviaFilter.shared.isCUBEFileAvailable:
                            result = autoreleasepool {
                                FujiVelviaFilter.shared.applyFujiVelvia(to: self.originalImage)
                            }
                        case "Cinematic 1":
                            result = autoreleasepool {
                                Cinematic1Filter.shared.apply(to: self.originalImage)
                            }
                        case "Cinematic 2":
                            result = autoreleasepool {
                                Cinematic2Filter.shared.apply(to: self.originalImage)
                            }
                        case "Cinematic 3":
                            result = autoreleasepool {
                                Cinematic3Filter.shared.apply(to: self.originalImage)
                            }
                        case "Cinematic 4":
                            result = autoreleasepool {
                                Cinematic4Filter.shared.apply(to: self.originalImage)
                            }
                        case "Cinematic 5":
                            result = autoreleasepool {
                                Cinematic5Filter.shared.apply(to: self.originalImage)
                            }
                        case "Cinematic 6":
                            result = autoreleasepool {
                                Cinematic6Filter.shared.apply(to: self.originalImage)
                            }
                        case "Cinematic 7":
                            result = autoreleasepool {
                                Cinematic7Filter.shared.apply(to: self.originalImage)
                            }
                         case "Cinematic 8":
                            result = autoreleasepool {
                                Cinematic8Filter.shared.apply(to: self.originalImage)
                            }
                         case "Cinematic 9":
                            result = autoreleasepool {
                                Cinematic9Filter.shared.apply(to: self.originalImage)
                            }
                        case "Cinematic 10":
                            result = autoreleasepool {
                                Cinematic10Filter.shared.apply(to: self.originalImage)
                            }
                         case "Cinematic 11":
                            result = autoreleasepool {
                                Cinematic11Filter.shared.apply(to: self.originalImage)
                            }
                         case "Cinematic 12":
                            result = autoreleasepool {
                                Cinematic12Filter.shared.apply(to: self.originalImage)
                            }
                         case "Cinematic 13":
                            result = autoreleasepool {
                                Cinematic13Filter.shared.apply(to: self.originalImage)
                            }
                         case "Cinematic 14":
                            result = autoreleasepool {
                                Cinematic14Filter.shared.apply(to: self.originalImage)
                            }
                        case "Cinematic 15":
                            result = autoreleasepool {
                                Cinematic15Filter.shared.apply(to: self.originalImage)
                            }
                        case "Cinematic 16":
                            result = autoreleasepool {
                                Cinematic16Filter.shared.apply(to: self.originalImage)
                            }
                        case "Cinematic 17":
                            result = autoreleasepool {
                                Cinematic17Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 1":
                            result = autoreleasepool {
                                Expired1Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 2":
                            result = autoreleasepool {
                                Expired2Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 3":
                            result = autoreleasepool {
                                Expired3Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 4":
                            result = autoreleasepool {
                                Expired4Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 5":
                            result = autoreleasepool {
                                Expired5Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 6":
                            result = autoreleasepool {
                                Expired6Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 7":
                            result = autoreleasepool {
                                Expired7Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 8":
                            result = autoreleasepool {
                                Expired8Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 9":
                            result = autoreleasepool {
                                Expired9Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 10":
                            result = autoreleasepool {
                                Expired10Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 11":
                            result = autoreleasepool {
                                Expired11Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 12":
                            result = autoreleasepool {
                                Expired12Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 13":
                            result = autoreleasepool {
                                Expired13Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 14":
                            result = autoreleasepool {
                                Expired14Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 15":
                            result = autoreleasepool {
                                Expired15Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 16":
                            result = autoreleasepool {
                                Expired16Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired 17":
                            result = autoreleasepool {
                                Expired17Filter.shared.apply(to: self.originalImage)
                            }
                        case "Expired BW":
                            result = autoreleasepool {
                                ExpiredBWFilter.shared.apply(to: self.originalImage)
                            }
                        case "Expired Sepia":
                            result = autoreleasepool {
                                ExpiredSepiaFilter.shared.apply(to: self.originalImage)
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
                
                // NUOVO: Applica l'intensità del filtro se disponibile
                let finalImage: UIImage?
                if let filteredImage = filteredImage, self.filterIntensity < 1.0 {
                    finalImage = self.blendImages(original: self.originalImage, filtered: filteredImage, intensity: self.filterIntensity)
                    print("🎚️ Intensità filtro applicata: \(self.filterIntensity)")
                } else {
                    finalImage = filteredImage
                }
                
                // SICUREZZA: Aggiorna l'UI in modo sicuro
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    
                    autoreleasepool {
                        if let result = finalImage {
                            // NUOVO: Salva sempre l'immagine filtrata per permettere modifiche successive
                            self.filteredImage = result
                            self.currentImage = result
                            self.imageView.image = result
                            
                            // CORREZIONE CRITICA: Ripristina esattamente il frame salvato E reset zoom
                            self.imageView.frame = currentFrame
                            if self.scrollView.zoomScale != self.minimumZoomScale {
                                self.scrollView.setZoomScale(self.minimumZoomScale, animated: false)
                                self.scrollView.contentOffset = .zero
                            }
                            print("✅ Filtro \(filterName) applicato con intensità \(self.filterIntensity) - frame ripristinato: \(self.imageView.frame)")
                            
                            // NUOVO: Applica regolazioni aggiuntive se presenti
                            if self.brightness != 0.0 || self.contrast != 1.0 || self.saturation != 1.0 || self.exposure != 0.0 {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                    self.applyAdjustments()
                                }
                            }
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

    // NUOVO: Metodo per mescolare immagine originale e filtrata basato sull'intensità
    private func blendImages(original: UIImage, filtered: UIImage, intensity: CGFloat) -> UIImage? {
        guard let originalCIImage = CIImage(image: original),
              let filteredCIImage = CIImage(image: filtered) else {
            print("❌ [BLEND] Immagini non valide per il blending")
            return filtered
        }

        // Usa il filtro CIAffineClamp per evitare bordi trasparenti
        let clampedOriginal = originalCIImage.clampedToExtent()
        let clampedFiltered = filteredCIImage.clampedToExtent()

        // Usa il filtro CISourceOverCompositing per mescolare le immagini
        let blendFilter = CIFilter(name: "CISourceOverCompositing")
        blendFilter?.setValue(clampedFiltered, forKey: kCIInputImageKey)
        blendFilter?.setValue(clampedOriginal, forKey: kCIInputBackgroundImageKey)

        // Applica l'intensità come maschera
        let maskFilter = CIFilter(name: "CIBlendWithAlphaMask")
        let alphaMask = CIImage(color: CIColor(red: intensity, green: intensity, blue: intensity, alpha: intensity))
            .cropped(to: originalCIImage.extent)
        maskFilter?.setValue(blendFilter?.outputImage, forKey: kCIInputImageKey)
        maskFilter?.setValue(clampedOriginal, forKey: kCIInputBackgroundImageKey)
        maskFilter?.setValue(alphaMask, forKey: kCIInputMaskImageKey)

        guard let outputImage = maskFilter?.outputImage else {
            print("❌ [BLEND] Errore durante il blending delle immagini")
            return filtered
        }

        let context = CIContext()
        guard let cgImage = context.createCGImage(outputImage, from: originalCIImage.extent) else {
            print("❌ [BLEND] Errore durante la creazione dell'immagine finale")
            return filtered
        }

        return UIImage(cgImage: cgImage, scale: original.scale, orientation: original.imageOrientation)
    }

    // NUOVO: Metodo per applicare le regolazioni degli strumenti con debouncing e low-res
    private func applyAdjustments() {
        adjustmentTimer?.invalidate()
        // Se si sta trascinando, usa un debouncing più breve
        let debounce: TimeInterval = isDraggingAdjustmentSlider ? 0.01 : 0.02
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: debounce, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.performAdjustments()
        }
    }

    private func performAdjustments() {
        // Usa lowResImage durante il drag, altrimenti l'immagine filtrata o originale
        let baseImage: UIImage
        if isDraggingAdjustmentSlider, let lowRes = self.lowResImage {
            baseImage = lowRes
        } else {
            baseImage = self.filteredImage ?? self.originalImage
        }

        guard let ciImage = CIImage(image: baseImage) else {
            print("❌ Impossibile creare CIImage per le regolazioni")
            return
        }

        var adjustedImage = ciImage

        // Crea un filtro combinato per migliori performance
        if brightness != 0.0 || contrast != 1.0 || saturation != 1.0 {
            let colorControlsFilter = CIFilter(name: "CIColorControls")
            colorControlsFilter?.setValue(adjustedImage, forKey: kCIInputImageKey)
            colorControlsFilter?.setValue(brightness, forKey: kCIInputBrightnessKey)
            colorControlsFilter?.setValue(contrast, forKey: kCIInputContrastKey)
            colorControlsFilter?.setValue(saturation, forKey: kCIInputSaturationKey)
            if let output = colorControlsFilter?.outputImage {
                adjustedImage = output
            }
        }
        
        if exposure != 0.0 {
            let exposureFilter = CIFilter(name: "CIExposureAdjust")
            exposureFilter?.setValue(adjustedImage, forKey: kCIInputImageKey)
            exposureFilter?.setValue(exposure, forKey: kCIInputEVKey)
            if let output = exposureFilter?.outputImage {
                adjustedImage = output
            }
        }
        
        // Applica filtro ombre se necessario
        if shadows != 0.0 || highlights != 0.0 {
            if let highlightShadowFilter = CIFilter(name: "CIHighlightShadowAdjust") {
                highlightShadowFilter.setValue(adjustedImage, forKey: kCIInputImageKey)
                highlightShadowFilter.setValue(shadows, forKey: "inputShadowAmount")
                highlightShadowFilter.setValue(highlights, forKey: "inputHighlightAmount") // AGGIUNTA: alte luci
                if let output = highlightShadowFilter.outputImage {
                    adjustedImage = output
                }
            }
        }

        // Elabora in background con priorità alta
        DispatchQueue.global(qos: .userInteractive).async {
            if let cgImage = self.ciContext.createCGImage(adjustedImage, from: adjustedImage.extent) {
                let finalImage = UIImage(cgImage: cgImage, scale: baseImage.scale, orientation: baseImage.imageOrientation)
                
                DispatchQueue.main.async {
                    self.currentImage = finalImage
                    self.imageView.image = finalImage
                    
                    // Salva solo se NON si sta trascinando (così non salva ogni frame low-res)
                    if let _ = self.photoIdentifier, !self.isDraggingAdjustmentSlider {
                        self.saveCurrentEdits()
                    }
                }
            }
        }
    }
    
    // NUOVO: Salva le modifiche correnti in UserDefaults stile VSCO
    private func saveCurrentEdits() {
        guard let identifier = photoIdentifier else {
            print("⚠️ Nessun identificatore foto disponibile per salvare le modifiche")
            return
        }
        
        let defaults = UserDefaults.standard
        var editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] ?? [:]
        
        // Crea il dizionario delle modifiche
        var photoEdits: [String: Any] = [:]
        
        // Salva il filtro selezionato
        if selectedFilterIndex > 0 && selectedFilterIndex < filters.count {
            photoEdits["filter"] = filters[selectedFilterIndex]
            photoEdits["filterIntensity"] = filterIntensity
        }
        
        // Salva le regolazioni degli strumenti solo se sono state modificate
        var adjustments: [String: Any] = [:]
        if brightness != 0.0 {
            adjustments["brightness"] = brightness
        }
        if contrast != 1.0 {
            adjustments["contrast"] = contrast
        }
        if saturation != 1.0 {
            adjustments["saturation"] = saturation
        }
        if exposure != 0.0 {
            adjustments["exposure"] = exposure
        }
 
        
        if !adjustments.isEmpty {
            photoEdits["adjustments"] = adjustments
        }
        
        // Salva timestamp dell'ultima modifica
        photoEdits["lastEdited"] = Date().timeIntervalSince1970
        
        // Se ci sono modifiche, salvale; altrimenti rimuovi l'entry
        if !photoEdits.isEmpty {
            editedPhotos[identifier] = photoEdits
            print("✅ Modifiche salvate per foto \(identifier): \(photoEdits)")
        } else {
            editedPhotos.removeValue(forKey: identifier)
            print("🗑️ Nessuna modifica da salvare, rimossa entry per foto \(identifier)")
        }
        
        defaults.set(editedPhotos, forKey: "EditedPhotos")
        defaults.synchronize()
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

extension CGRect {
    func scaled(to size: CGSize) -> CGRect {
        let aspectRatio = min(size.width / width, size.height / height)
        let scaledSize = CGSize(width: width * aspectRatio, height: height * aspectRatio)
        return CGRect(origin: .zero, size: scaledSize)
    }
}
