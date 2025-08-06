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
    private var grainButton: UIButton!
    private var modeButtons: [UIButton] = []
    private var editModeSegmentedControl: UISegmentedControl!
    private var filtersBarHostingController: UIHostingController<AnyView>?
    private var toolsBarHostingController: UIHostingController<AnyView>?
    private var intensityViewHostingController: UIHostingController<AnyView>?
    
    // Stato dell'editing
    enum EditMode: Int {
        case filters = 0
        case tools = 1
        case grain = 2
    }
    
    private var currentEditMode: EditMode = .filters
    private let context = CIContext()
    private var selectedFilterIndex = 0
    private let filterManager = FilterManager.shared
    private var filters: [String] { filterManager.filters }
    
    // Callback per salvare l'immagine modificata
    var onImageEdited: ((UIImage) -> Void)?
    
    // Proprietà per l'identificatore univoco della foto
    private var photoIdentifier: String?
    
    // Timer di debouncing
    private var adjustmentTimer: Timer?
    private var intensityTimer: Timer?
    
    // Sistema di cancellazione per operazioni asincrone
    private var currentFilterOperation: DispatchWorkItem?
    private var currentIntensityOperation: DispatchWorkItem?
    private var currentAdjustmentOperation: DispatchWorkItem?
    
    // ID per tracciare le operazioni correnti
    private var currentFilterOperationID = UUID()
    private var currentIntensityOperationID = UUID()
    private var currentAdjustmentOperationID = UUID()
    
    // Queue seriali per evitare race conditions
    private let filterProcessingQueue = DispatchQueue(label: "com.simplecamera.filterProcessing", qos: .userInteractive)
    private let intensityProcessingQueue = DispatchQueue(label: "com.simplecamera.intensityProcessing", qos: .userInteractive)
    private let adjustmentProcessingQueue = DispatchQueue(label: "com.simplecamera.adjustmentProcessing", qos: .userInteractive)
    
    // Immagine con filtro applicato
    private var filteredImage: UIImage?
    
    // Proprietà per lo zoom
    private var scrollView: UIScrollView!
    private var currentZoomScale: CGFloat = 1.0
    private var minimumZoomScale: CGFloat = 1.0
    private var maximumZoomScale: CGFloat = 5.0
    
    // Proprietà per gestire il caricamento
    private var isLoadingFilters = false
    private var filtersLoadingIndicator: UIView!
    
    // Proprietà per l'intensità del filtro
    private var filterIntensity: CGFloat = 1.0
    private var filterGrain: CGFloat = 0.0
    private var filterFade: CGFloat = 0.0
    private var isShowingIntensityMode = false
    
    // Proprietà per la grana cinematografica
    private var selectedGrainType: FilmGrainType = .none
    private var grainIntensity: CGFloat = 0.5
    private var isShowingGrainMode = false
    private var grainViewHostingController: UIHostingController<AnyView>?
    
    // Proprietà per gli indicatori di grana
    private var grainIndicatorsContainer: UIView?
    private var grainIndicators: [UIView] = []
    private var grainIntensityLabel: UILabel?
    
    // Proprietà per gli strumenti di editing
    private var brightness: CGFloat = 0.0
    private var contrast: CGFloat = 1.0
    private var saturation: CGFloat = 1.0
    private var exposure: CGFloat = 0.0
    var highlights: CGFloat = 0.0
    var shadows: CGFloat = 0.0
    var temperature: CGFloat = 0.0
    var tint: CGFloat = 0.0
    var gamma: CGFloat = 1.0
    
    // Context condiviso per migliorare le performance
    private let ciContext = CIContext(options: [
        CIContextOption.useSoftwareRenderer: false,
        CIContextOption.priorityRequestLow: false,
        CIContextOption.cacheIntermediates: true,
        CIContextOption.allowLowPower: false // Forza GPU alta performance
    ])
    
    // CIImage dell'immagine originale per ottimizzazioni GPU
    private var originalCIImage: CIImage?
    private var currentCIImage: CIImage?
    
    // Cache GPU per performance massime
    private var preloader: PhotoEditPreloader?
    
    // MARK: - Advanced Systems Integration
    
    // Smart cache manager per apprendimento patterns
    private let smartCache = SmartCacheManager.shared
    
    // Background processor per preloading intelligente
    private let backgroundProcessor = BackgroundProcessor.shared
    
    // Metal GPU manager per performance estreme
    private var metalGPU: MetalGPUManager? = MetalGPUManager.shared
    
    // Memory manager avanzato
    private let memoryManager = AdvancedMemoryManager.shared
    
    // Performance monitoring
    private var performanceMetrics: [String: Double] = [:]
    
    // Proprietà per il prerendering low-res
    private var lowResImage: UIImage?
    private var isDraggingAdjustmentSlider = false
    private var isDraggingIntensitySlider = false
    
    // Add property for tracking low-quality preview mode
    private var isLowQualityPreviewMode = false
    
    // Add property to cache the base image for faster adjustments
    private var baseImageForAdjustment: CIImage?
    
    // Add property to store original image orientation
    private var originalImageOrientation: UIImage.Orientation = .up
    
    // Add more properties for optimization
    private var processingQueue = DispatchQueue(label: "com.editPhoto.processingQueue", qos: .userInteractive)
    private var isCurrentlyProcessing = false
    
    // Constraint di bottom dell'imageView
    private var imageViewBottomConstraint: NSLayoutConstraint!
    
    // Proprietà per tracciare se l'immagine è stata salvata
    private var hasBeenSaved = false
    
    // Undo/Redo system
    private var editHistory: [EditState] = []
    private var currentHistoryIndex: Int = -1
    private var undoRedoButton: UIView!
    private var undoButton: UIButton!
    private var redoButton: UIButton!
    private var isApplyingHistoryState = false

    // Haptic feedback generators
    private let selectionFeedback = UISelectionFeedbackGenerator()
    private let notificationFeedback = UINotificationFeedbackGenerator()

    
    // Tracks whether the UI chrome is hidden
    private var controlsAreHidden: Bool = false
    
    // Timer per il debouncing del salvataggio checkpoint
    private var checkpointTimer: Timer?
    
    // Riferimento per l'alert controller corrente
    private var currentAlertController: UIViewController?
    
    // Proprietà per il long press per vedere l'originale
    private var isShowingOriginal = false
    private var originalPreviewLabel: UILabel?
    
    // Struttura per salvare lo stato delle modifiche
    private struct EditState {
        let image: UIImage
        let filterIndex: Int
        let filterIntensity: CGFloat
        let filterGrain: CGFloat
        let filterFade: CGFloat
        let brightness: CGFloat
        let contrast: CGFloat
        let saturation: CGFloat
        let exposure: CGFloat
        let shadows: CGFloat
        let highlights: CGFloat
        let selectedGrainType: FilmGrainType
        let grainIntensity: CGFloat
        let description: String
    }

    // MARK: - Initialization

    init(image: UIImage) {
        self.originalImage = image
        self.currentImage = image
        
        super.init(nibName: nil, bundle: nil)
        
        self.originalImageOrientation = image.imageOrientation
        
        // Inizializza CIImage per GPU performance
        self.originalCIImage = CIImage(image: image)
        self.currentCIImage = self.originalCIImage
        
        if let cgImage = image.cgImage {
            self.baseImageForAdjustment = CIImage(cgImage: cgImage)
        }
        
        // Inizializza preloader GPU per cache ottimizzata
        self.preloader = PhotoEditPreloader(image: image)
        
        checkForSavedEdits()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        // Cancella tutte le operazioni in corso
        cancelAllOperations()
        
        adjustmentTimer?.invalidate()
        intensityTimer?.invalidate()
        checkpointTimer?.invalidate()
        
        performFinalCleanup()
        print("🗑️ PhotoEditViewController: Cleanup completo")
    }
    
    convenience init(image: UIImage, identifier: String?) {
        self.init(image: image)
        if let id = identifier {
            self.photoIdentifier = id
            print("📷 PhotoEditViewController inizializzato con identificatore: \(id)")
        } else {
            self.photoIdentifier = UUID().uuidString
            print("📷 PhotoEditViewController inizializzato con nuovo identificatore: \(self.photoIdentifier!)")
        }
    }
    
    // MARK: - Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        debugEditedPhotos()
        
        if let identifier = self.photoIdentifier {
            loadSavedEdits(identifier: identifier)
        }
        setupUI()
        
        // 🚀 INIZIALIZZAZIONE SISTEMI AVANZATI
        initializeAdvancedSystems()
        
        // Inizializza preloader GPU in background
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            self.preloader?.startPreloading(
                progress: { progress in
                    print("📦 GPU Preloader progress: \(Int(progress * 100))%")
                },
                completion: {
                    print("✅ GPU Preloader completato!")
                    
                    // Avvia background processing intelligente
                    if let originalCIImage = self.originalCIImage,
                       let preloader = self.preloader {
                        self.backgroundProcessor.startIntelligentPreprocessing(for: originalCIImage, preloader: preloader)
                    }
                }
            )
        }
        
        // Crea automaticamente la barra dei filtri all'avvio
        setupFiltersBarWithManager()
        updateUIForCurrentMode()
    }
    
    // MARK: - Advanced Systems Initialization
    
    /// Inizializza tutti i sistemi avanzati per performance ottimali
    private func initializeAdvancedSystems() {
        print("🚀 ADVANCED SYSTEMS: Inizializzazione...")
        
        // 1. Registra uso memoria iniziale
        let imageSize = originalImage.size
        let estimatedMemory = Int(imageSize.width * imageSize.height * 4) // RGBA
        memoryManager.registerCacheUsage(estimatedMemory, identifier: "original_image") { [weak self] in
            self?.cleanupOriginalImageCache()
        }
        
        // 2. Avvia Metal GPU se disponibile
        if metalGPU != nil {
            print("🔥 METAL: GPU disponibile per performance estreme")
        } else {
            print("⚠️ METAL: GPU non disponibile, usando Core Image")
        }
        
        // 3. Prepara smart cache learning
        if let photoId = photoIdentifier {
            smartCache.recordIntensityUsage(filterIntensity)
            smartCache.recordFilterUsage(selectedFilterIndex)
            print("🧠 SMART CACHE: Learning avviato per photo \(photoId)")
        }
        
        // 4. Monitor performance iniziale
        startPerformanceMonitoring()
        
        print("✅ ADVANCED SYSTEMS: Inizializzazione completata")
    }
    
    private func startPerformanceMonitoring() {
        performanceMetrics["session_start"] = CFAbsoluteTimeGetCurrent()
        
        // Monitor ogni 10 secondi
        Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            self?.logPerformanceMetrics()
        }
    }
    
    private func logPerformanceMetrics() {
        let memoryInfo = memoryManager.getMemoryInfo()
        let cacheInfo = preloader?.getGPUCacheInfo() ?? PhotoEditPreloader.GPUCacheInfo(filtersCIImage: 0, intensitiesCIImage: 0, grainsCIImage: 0, totalMemoryMB: 0.0)
        
        print("📊 PERFORMANCE METRICS:")
        print("   💾 Memory: \(memoryInfo.used/1024/1024)MB (\(memoryInfo.caches) caches)")
        print("   🎯 Cache: \(cacheInfo.intensitiesCIImage) intensities, \(cacheInfo.grainsCIImage) grains")
        print("   ⏱️ Session: \(Int(CFAbsoluteTimeGetCurrent() - (performanceMetrics["session_start"] ?? 0)))s")
    }
    
    private func cleanupOriginalImageCache() {
        originalCIImage = nil
        print("🗑️ CLEANUP: Original image cache cleared")
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        if scrollView != nil && scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
            scrollView.contentOffset = .zero
        }
        
        if let scrollView = scrollView {
            let imageViewSize = imageView.frame.size
            let scrollViewSize = scrollView.bounds.size
            
            let verticalPadding = imageViewSize.height < scrollViewSize.height ?
                (scrollViewSize.height - imageViewSize.height) / 2 : 0
            let horizontalPadding = imageViewSize.width < scrollViewSize.width ?
                (scrollViewSize.width - imageViewSize.width) / 2 : 0
            
            scrollView.contentInset = UIEdgeInsets(
                top: verticalPadding,
                left: horizontalPadding,
                bottom: verticalPadding,
                right: horizontalPadding
            )
        }
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        // Assicurati che la UI dei filtri sia sincronizzata
        if filtersBarHostingController != nil {
            updateUIForCurrentMode()
        }

        // Se ci sono filtri o regolazioni applicate, mostra direttamente l'immagine modificata
        let hasFilter = selectedFilterIndex > 0
        let hasAdjustments = brightness != 0.0 || contrast != 1.0 || saturation != 1.0 || exposure != 0.0 || shadows != 0.0 || highlights != 0.0

        if hasFilter || hasAdjustments {
            // Mostra subito l'immagine modificata
            self.imageView.image = self.currentImage
        } else {
            // Nessuna modifica: mostra l'originale
            self.currentImage = self.originalImage
            self.imageView.image = self.originalImage
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        // Cancella tutte le operazioni in corso quando il controller sta per scomparire
        cancelAllOperations()
        
        if scrollView != nil && scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
            scrollView.contentOffset = .zero
        }
    }
    
    /// Cleanup completo quando il controller viene deallocato
    private func performFinalCleanup() {
        // Stop background processing
        backgroundProcessor.stopProcessing()
        
        // Cleanup memory
        let imageSize = originalImage.size
        let estimatedMemory = Int(imageSize.width * imageSize.height * 4)
        memoryManager.unregisterCacheUsage(estimatedMemory, identifier: "original_image")
        
        // Final performance report
        if let sessionStart = performanceMetrics["session_start"] {
            let sessionDuration = CFAbsoluteTimeGetCurrent() - sessionStart
            print("📊 SESSION SUMMARY: \(Int(sessionDuration))s total")
        }
    }
    
    // MARK: - Missing Methods
    
    private func checkForSavedEdits() {
        if let identifier = self.photoIdentifier {
            let (filterIndex, intensity, adjustments) = filterManager.loadFilterState(identifier: identifier)
            
            if filterIndex > 0 {
                self.selectedFilterIndex = filterIndex
                self.filterIntensity = intensity
                
        if let adjustments = adjustments {
            self.brightness = adjustments["brightness"] as? CGFloat ?? 0.0
            self.contrast = adjustments["contrast"] as? CGFloat ?? 1.0
            self.saturation = adjustments["saturation"] as? CGFloat ?? 1.0
            self.exposure = adjustments["exposure"] as? CGFloat ?? 0.0
            self.shadows = adjustments["shadows"] as? CGFloat ?? 0.0
            self.highlights = adjustments["highlights"] as? CGFloat ?? 0.0
        }
            }
        }
    }
    
    private func loadOriginalImage(withIdentifier identifier: String) -> UIImage? {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let imageURL = documentsDirectory.appendingPathComponent("photo_\(identifier).jpg")
        
        if FileManager.default.fileExists(atPath: imageURL.path) {
            let loadedImage = UIImage(contentsOfFile: imageURL.path)
            print("✅ Immagine originale caricata dal disco: \(imageURL.path)")
            return loadedImage
        } else {
            print("⚠️ File immagine originale non trovato: \(imageURL.path)")
        }
        
        return nil
    }
    
    private func loadSavedEdits(identifier: String) {
        print("🔍 Cercando modifiche salvate per identificatore: \(identifier)")

        if let originalImageFromDisk = loadOriginalImage(withIdentifier: identifier) {
            print("✅ Immagine originale caricata dal disco per l'editing")
            self.originalImage = originalImageFromDisk
            self.currentImage = originalImageFromDisk

            if let imageView = self.imageView {
                imageView.image = originalImageFromDisk
            }
        } else {
            print("⚠️ Impossibile caricare l'immagine originale dal disco, uso quella in memoria")
        }

        let (filterIndex, intensity, adjustments) = filterManager.loadFilterState(identifier: identifier)

        var hasFilter = false
        var hasAdjustments = false

        if filterIndex > 0 {
            self.selectedFilterIndex = filterIndex
            self.filterIntensity = intensity
            self.filteredImage = nil
            hasFilter = true

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.updateFilterSelection(filterIndex)
                if let filterName = self.filterManager.filterName(at: filterIndex) {
                    print("🔄 UI filtri aggiornata per mostrare: \(filterName)")
                }
            }
        }

        if let adjustments = adjustments {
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

            if let savedShadows = adjustments["shadows"] as? CGFloat {
                self.shadows = savedShadows
                print("🌑 Ombre caricate: \(savedShadows)")
            }

            if let savedHighlights = adjustments["highlights"] as? CGFloat {
                self.highlights = savedHighlights
                print("☀️ Luci caricate: \(savedHighlights)")
            }

            if let savedGrain = adjustments["filterGrain"] as? CGFloat {
                self.filterGrain = savedGrain
                print("🌾 Grana caricata: \(savedGrain)")
            }

            if let savedFade = adjustments["filterFade"] as? CGFloat {
                self.filterFade = savedFade
                print("🌫️ Fade caricato: \(savedFade)")
            }
            
            // Carica i dati della grana cinematografica
            if let savedGrainTypeString = adjustments["grainType"] as? String,
               let savedGrainType = FilmGrainType(rawValue: savedGrainTypeString) {
                self.selectedGrainType = savedGrainType
                print("🎞️ Tipo grana caricato: \(savedGrainType.displayName)")
            }
            
            if let savedGrainIntensity = adjustments["grainIntensity"] as? CGFloat {
                self.grainIntensity = savedGrainIntensity
                print("🔆 Intensità grana caricata: \(savedGrainIntensity)")
            }

            hasAdjustments = true
        }

        // Applica subito filtri e regolazioni se presenti (sincrono, prima della UI)
        if hasFilter || hasAdjustments {
            if hasFilter, let filterName = self.filterManager.filterName(at: self.selectedFilterIndex) {
                // Applica filtro con intensità e aggiorna filteredImage/currentImage
                if let filtered = self.filterManager.applyFilterWithIntensity(
                    named: filterName,
                    to: self.originalImage,
                    intensity: self.filterIntensity,
                    grain: self.filterGrain,
                    fade: self.filterFade
                ) {
                    self.filteredImage = filtered
                    self.currentImage = filtered
                } else {
                    self.filteredImage = nil
                    self.currentImage = self.originalImage
                }
            } else {
                self.filteredImage = nil
                self.currentImage = self.originalImage
            }

            // Se ci sono regolazioni, applicale sopra il filtro (sincrono)
            if hasAdjustments {
                // Applica regolazioni direttamente su currentImage
                let baseImage = self.filteredImage ?? self.originalImage
                if let ciImage = CIImage(image: baseImage) {
                    var adjustedImage = ciImage
                    if self.brightness != 0.0 || self.contrast != 1.0 || self.saturation != 1.0 {
                        let colorControlsFilter = CIFilter(name: "CIColorControls")
                        colorControlsFilter?.setValue(adjustedImage, forKey: kCIInputImageKey)
                        colorControlsFilter?.setValue(self.brightness, forKey: kCIInputBrightnessKey)
                        colorControlsFilter?.setValue(self.contrast, forKey: kCIInputContrastKey)
                        colorControlsFilter?.setValue(self.saturation, forKey: kCIInputSaturationKey)
                        if let output = colorControlsFilter?.outputImage {
                            adjustedImage = output
                        }
                    }
                    if self.exposure != 0.0 {
                        let exposureFilter = CIFilter(name: "CIExposureAdjust")
                        exposureFilter?.setValue(adjustedImage, forKey: kCIInputImageKey)
                        exposureFilter?.setValue(self.exposure, forKey: kCIInputEVKey)
                        if let output = exposureFilter?.outputImage {
                            adjustedImage = output
                        }
                    }
                    if self.shadows != 0.0 || self.highlights != 0.0 {
                        if let highlightShadowFilter = CIFilter(name: "CIHighlightShadowAdjust") {
                            highlightShadowFilter.setValue(adjustedImage, forKey: kCIInputImageKey)
                            highlightShadowFilter.setValue(self.shadows, forKey: "inputShadowAmount")
                            highlightShadowFilter.setValue(self.highlights, forKey: "inputHighlightAmount")
                            if let output = highlightShadowFilter.outputImage {
                                adjustedImage = output
                            }
                        }
                    }
                    if let cgImage = self.ciContext.createCGImage(adjustedImage, from: adjustedImage.extent) {
                        let finalImage = UIImage(cgImage: cgImage, scale: baseImage.scale, orientation: baseImage.imageOrientation)
                        self.currentImage = finalImage
                    }
                }
            }
        } else {
            // Nessun filtro/regolazione: mostra originale
            self.currentImage = self.originalImage
        }
    }
    
    private func applyFilterOnStartup(_ index: Int) {
        if self.imageView != nil && index > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.applyFilter(at: index)
            }
        }
    }
    
    private func debugEditedPhotos() {
        let defaults = UserDefaults.standard
        if let editedPhotos = defaults.dictionary(forKey: "EditedPhotos") {
            print("🗃️ Foto modificate in UserDefaults:")
            for (key, value) in editedPhotos {
                print("   \(key): \(value)")
            }
        } else {
            print("🗃️ Nessuna foto modificata trovata in UserDefaults")
        }
    }
    
    // MARK: - UI Setup
    
    private func setupUI() {
        view.backgroundColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0) // #141416
        setupScrollViewForZoom()
        setupUndoRedoButtons()  // Prima creiamo i bottoni undo/redo
        setupButtons()          // Poi i bottoni che dipendono da loro
        setupEditModeButtons()
        
        // Salva lo stato iniziale
        saveCurrentState(description: "Immagine originale")
    }
    
    private func setupScrollViewForZoom() {
        scrollView = UIScrollView(frame: view.bounds)
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.delegate = self
        scrollView.minimumZoomScale = minimumZoomScale
        scrollView.maximumZoomScale = maximumZoomScale
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.clipsToBounds = true
        scrollView.backgroundColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0) // #141416
        scrollView.zoomScale = minimumZoomScale
        scrollView.bouncesZoom = false
        scrollView.alwaysBounceVertical = false
        scrollView.alwaysBounceHorizontal = false
        scrollView.bounces = false
        view.addSubview(scrollView)
        
        imageView = UIImageView(image: currentImage)
        // Aggiorna subito l'immagine, così non c'è flash blu
        imageView.image = currentImage
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.isUserInteractionEnabled = true
        imageView.layer.minificationFilter = .trilinear
        imageView.layer.magnificationFilter = .trilinear
        
        scrollView.addSubview(imageView)
        
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: -40),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -180)
        ])
        
        setupInitialImageFrame()
        
        let doubleTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTapGesture.numberOfTapsRequired = 2
        imageView.addGestureRecognizer(doubleTapGesture)

        // Single tap toggles UI chrome
        let singleTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
        singleTapGesture.numberOfTapsRequired = 1
        singleTapGesture.require(toFail: doubleTapGesture)
        scrollView.addGestureRecognizer(singleTapGesture)
        
        // Long press per mostrare l'immagine originale
        let longPressGesture = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPressGesture.minimumPressDuration = 0.3
        imageView.addGestureRecognizer(longPressGesture)
        
        // Pan gesture per cambiare tipo di grana con swipe orizzontale
        let panGesture = UIPanGestureRecognizer(target: self, action: #selector(handlePanGesture(_:)))
        imageView.addGestureRecognizer(panGesture)
    }
    
    private func setupInitialImageFrame() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self = self, let currentImg = self.imageView.image else { return }

            let imageSize = currentImg.size
            let imageAspect = imageSize.width / imageSize.height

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

            let topGuide = self.view.safeAreaInsets.top - 25
            let bottomGuide = self.view.bounds.height - 150
            let availableHeight = bottomGuide - topGuide

            // Offset verticale aumentato per spostare la preview più in basso su tutti i dispositivi
            var verticalOffset: CGFloat = 20

            let previewY = topGuide + (availableHeight - previewHeight) / 2 + verticalOffset
            let previewX = (self.view.bounds.width - previewWidth) / 2

            let previewFrame = CGRect(
                x: previewX,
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
    
    private func updateImageViewFrame() {
        print("ℹ️ updateImageViewFrame chiamato - mantengo dimensioni esistenti")
    }
    
    private func setupButtons() {
        cancelButton = UIButton(type: .system)
        cancelButton.setImage(UIImage(systemName: "chevron.left")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        cancelButton.tintColor = .white
        cancelButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        cancelButton.layer.cornerRadius = 25
        cancelButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        cancelButton.layer.borderWidth = 1
        cancelButton.layer.shadowColor = UIColor.black.cgColor
        cancelButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        cancelButton.layer.shadowRadius = 4
        cancelButton.layer.shadowOpacity = 0.25
        cancelButton.addTarget(self, action: #selector(cancelButtonTapped), for: .touchUpInside)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cancelButton)
        
        applyButton = UIButton(type: .system)
        // Stile uguale agli altri bottoni, icona checkmark per conferma
        applyButton.setImage(UIImage(systemName: "checkmark")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .bold)), for: .normal)
        applyButton.tintColor = .white
        applyButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        applyButton.layer.cornerRadius = 25
        applyButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        applyButton.layer.borderWidth = 1
        applyButton.layer.shadowColor = UIColor.black.cgColor
        applyButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        applyButton.layer.shadowRadius = 4
        applyButton.layer.shadowOpacity = 0.25
        applyButton.translatesAutoresizingMaskIntoConstraints = false
        applyButton.addTarget(self, action: #selector(saveButtonTapped), for: .touchUpInside)
        view.addSubview(applyButton)
        
        // Bottone grana
        grainButton = UIButton(type: .system)
        grainButton.setImage(UIImage(systemName: "sparkles")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        grainButton.setTitle("Grana".loc, for: .normal)
        grainButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        grainButton.tintColor = .white
        grainButton.setTitleColor(.white, for: .normal)
        grainButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        grainButton.layer.cornerRadius = 20
        grainButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        grainButton.layer.borderWidth = 1
        grainButton.layer.shadowColor = UIColor.black.cgColor
        grainButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        grainButton.layer.shadowRadius = 4
        grainButton.layer.shadowOpacity = 0.25
        
        // Imposta il layout del bottone (icona a sinistra, testo a destra)
        grainButton.titleEdgeInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: -6)
        grainButton.imageEdgeInsets = UIEdgeInsets(top: 0, left: -6, bottom: 0, right: 6)
        grainButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        
        grainButton.addTarget(self, action: #selector(grainButtonTapped), for: .touchUpInside)
        grainButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(grainButton)
        
        NSLayoutConstraint.activate([
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            cancelButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            cancelButton.widthAnchor.constraint(equalToConstant: 50),
            cancelButton.heightAnchor.constraint(equalToConstant: 50),
            
            applyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            applyButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            applyButton.widthAnchor.constraint(equalToConstant: 50),
            applyButton.heightAnchor.constraint(equalToConstant: 50),
            
            // Grain button - posizionato sotto i bottoni undo/redo
            grainButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            grainButton.topAnchor.constraint(equalTo: undoRedoButton.bottomAnchor, constant: 12),
            grainButton.heightAnchor.constraint(equalToConstant: 40)
        ])
    }
    
    private func setupEditModeButtons() {
        let filtersButton = createEditModeButton(title: "Filtri".loc, image: "camera.filters", mode: .filters)
        let toolsButton = createEditModeButton(title: "Strumenti".loc, image: "slider.horizontal.3", mode: .tools)
        
        modeButtons = [filtersButton, toolsButton]
        
        view.addSubview(filtersButton)
        // Nascondi il pulsante filtri
        filtersButton.isHidden = true
        view.addSubview(toolsButton)
        // Nascondi il pulsante strumenti
        toolsButton.isHidden = true
        
        NSLayoutConstraint.activate([
            filtersButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            filtersButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            filtersButton.widthAnchor.constraint(equalToConstant: 130),
            filtersButton.heightAnchor.constraint(equalToConstant: 44),
            
            toolsButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            toolsButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            toolsButton.widthAnchor.constraint(equalToConstant: 130),
            toolsButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
    
    private func createEditModeButton(title: String, image: String, mode: EditMode) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        button.setTitleColor(.white, for: .normal)
        button.setImage(UIImage(systemName: image), for: .normal)
        button.tintColor = .white
        button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        button.layer.cornerRadius = 22
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        button.layer.borderWidth = 1
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.layer.shadowRadius = 4
        button.layer.shadowOpacity = 0.25
        button.titleEdgeInsets = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: -8)
        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: -8, bottom: 0, right: 8)
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        button.tag = mode.rawValue
        
        button.addTarget(self, action: #selector(editModeButtonTapped), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }
    
    // MARK: - Actions
    
    @objc private func cancelButtonTapped() {
        if scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
        }
        
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        UIView.animate(withDuration: 0.1, animations: {
            self.cancelButton.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                self.cancelButton.transform = .identity
            }
        }
        
        // Controlla se ci sono modifiche prima di uscire
        if hasUnsavedChanges() {
            showSaveChangesAlert()
        } else {
            dismiss(animated: true)
        }
    }
    
    // MARK: - Save Changes Alert
    
    private func hasUnsavedChanges() -> Bool {
        // Se l'immagine è stata già salvata, non ci sono modifiche non salvate
        if hasBeenSaved {
            return false
        }
        
        // Controlla se ci sono filtri applicati (qualsiasi filtro diverso da "Normale")
        let hasFilterChanges = selectedFilterIndex > 0
        
        // Controlla se ci sono regolazioni degli strumenti (valori diversi da quelli predefiniti)
        let hasToolAdjustments = brightness != 0.0 || 
                                  contrast != 1.0 || 
                                  saturation != 1.0 || 
                                  exposure != 0.0 || 
                                  shadows != 0.0 || 
                                  highlights != 0.0
        
        // Controlla se l'intensità del filtro è stata modificata dal valore predefinito
        let hasIntensityChanges = selectedFilterIndex > 0 && filterIntensity != 1.0
        
        // Controlla se ci sono modifiche della grana
        let hasGrainChanges = selectedGrainType != .none || grainIntensity != 0.5
        
        // Controlla se ci sono modifiche nella cronologia (più di 1 stato = modifiche apportate)
        let hasHistoryChanges = editHistory.count > 1
        
        let hasChanges = hasFilterChanges || hasToolAdjustments || hasIntensityChanges || hasGrainChanges || hasHistoryChanges
        
        print("🔍 Controllo modifiche non salvate:")
        print("   - Immagine già salvata: \(hasBeenSaved)")
        print("   - Filtri applicati: \(hasFilterChanges) (indice: \(selectedFilterIndex))")
        print("   - Regolazioni strumenti: \(hasToolAdjustments)")
        print("   - Intensità modificata: \(hasIntensityChanges) (intensità: \(filterIntensity))")
        print("   - Grana modificata: \(hasGrainChanges) (tipo: \(selectedGrainType), intensità: \(grainIntensity))")
        print("   - Cronologia modifiche: \(hasHistoryChanges) (stati: \(editHistory.count))")
        print("   - Risultato finale: \(hasChanges)")
        
        return hasChanges
    }
    
    private func showSaveChangesAlert() {
        let alertView = SaveChangesAlertView(
            onSave: { [weak self] in
                self?.saveInApp()
                self?.dismissCurrentAlert {
                    self?.dismiss(animated: true)
                }
            },
            onDiscard: { [weak self] in
                self?.dismissCurrentAlert {
                    self?.dismiss(animated: true)
                }
            },
            onCancel: { [weak self] in
                self?.dismissCurrentAlert()
            }
        )
        
        let hostingController = UIHostingController(rootView: alertView)
        hostingController.modalPresentationStyle = UIModalPresentationStyle.overFullScreen
        hostingController.modalTransitionStyle = UIModalTransitionStyle.crossDissolve
        hostingController.view.backgroundColor = UIColor.clear
        
        // Salva il riferimento per poterlo dismissare successivamente
        self.currentAlertController = hostingController
        
        present(hostingController, animated: false) // Cambiato a false per usare l'animazione custom
    }
    
    private func dismissCurrentAlert(completion: (() -> Void)? = nil) {
        guard let alertController = currentAlertController else {
            completion?()
            return
        }
        
        // Dismissal immediato senza animazione aggiuntiva
        alertController.dismiss(animated: false) { [weak self] in
            self?.currentAlertController = nil
            completion?()
        }
    }
    
    private func saveInApp() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)

        saveCurrentEdits()

        if let identifier = photoIdentifier {
            saveOriginalImageToDisk(identifier: identifier)
        }

        onImageEdited?(currentImage)

        // Imposta il flag per indicare che l'immagine è stata salvata
        hasBeenSaved = true

        showSuccessPopup()

        // Non chiudere più automaticamente l'editor dopo il salvataggio
    }
    // Mostra un popup centrale con cerchio e checkmark per conferma salvataggio
    private func showSuccessPopup() {
        let popupSize: CGFloat = 110
        let popupView = UIView(frame: CGRect(x: 0, y: 0, width: popupSize, height: popupSize))
        popupView.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.92)
        popupView.layer.cornerRadius = popupSize / 2
        popupView.layer.shadowColor = MOYAColors.uiElements.cgColor
        popupView.layer.shadowOffset = CGSize(width: 0, height: 4)
        popupView.layer.shadowRadius = 12
        popupView.layer.shadowOpacity = 0.18
        popupView.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        popupView.alpha = 0.0
        popupView.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)

        // Checkmark
        let checkmark = UIImageView(image: UIImage(systemName: "checkmark")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 38, weight: .bold)))
        checkmark.tintColor = MOYAColors.uiElements
        checkmark.contentMode = .scaleAspectFit
        checkmark.translatesAutoresizingMaskIntoConstraints = false
        popupView.addSubview(checkmark)

        NSLayoutConstraint.activate([
            checkmark.centerXAnchor.constraint(equalTo: popupView.centerXAnchor),
            checkmark.centerYAnchor.constraint(equalTo: popupView.centerYAnchor),
            checkmark.widthAnchor.constraint(equalToConstant: 44),
            checkmark.heightAnchor.constraint(equalToConstant: 44)
        ])

        view.addSubview(popupView)
        popupView.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)

        UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 0.78, initialSpringVelocity: 0.45, options: [.curveEaseOut], animations: {
            popupView.alpha = 1.0
            popupView.transform = .identity
        }, completion: { _ in
            UIView.animate(withDuration: 0.22, delay: 0.7, options: [], animations: {
                popupView.alpha = 0.0
            }, completion: { _ in
                popupView.removeFromSuperview()
            })
        })
    }
    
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
    
    // Rimosso il metodo shareImage: ora non è più presente il tasto di condivisione
    
    // Rimosso il menu legacy e la condivisione: ora solo salvataggio

    @objc private func saveButtonTapped() {
        saveInApp()
    }
    
    @objc private func editModeButtonTapped(_ sender: UIButton) {
        guard let mode = EditMode(rawValue: sender.tag) else { return }
        currentEditMode = mode
        
        // Assicurati che la barra dei filtri sia sempre creata quando necessario
        if mode == .filters && filtersBarHostingController == nil {
            setupFiltersBarWithManager()
        }
        
        updateUIForCurrentMode()
        
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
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

    @objc private func handleSingleTap(_ gesture: UITapGestureRecognizer) {
        toggleControlsVisibility()
    }
    
    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            showOriginalImage()
        case .ended, .cancelled:
            hideOriginalImage()
        default:
            break
        }
    }
    
    @objc private func handlePanGesture(_ gesture: UIPanGestureRecognizer) {
        // Solo se la modalità grana è attiva
        guard isShowingGrainMode else { return }
        
        let translation = gesture.translation(in: gesture.view)
        let velocity = gesture.velocity(in: gesture.view)
        
        switch gesture.state {
        case .began:
            // Feedback leggero all'inizio del gesture
            let generator = UISelectionFeedbackGenerator()
            generator.selectionChanged()
            
        case .changed:
            // Determina la direzione principale basandoti su velocità e distanza
            let horizontalDistance = abs(translation.x)
            let verticalDistance = abs(translation.y)
            let horizontalVelocity = abs(velocity.x)
            let verticalVelocity = abs(velocity.y)
            
            // Soglie più alte per evitare confusione
            let minHorizontalDistance: CGFloat = 40
            let minVerticalDistance: CGFloat = 30
            let directionRatio: CGFloat = 2.0 // La direzione principale deve essere almeno 2x più forte
            
            // Movimenti orizzontali per cambiare tipo di grana
            if horizontalDistance > minHorizontalDistance && 
               horizontalDistance > verticalDistance * directionRatio &&
               horizontalVelocity > verticalVelocity {
                
                let currentIndex = FilmGrainType.allCases.firstIndex(of: selectedGrainType) ?? 0
                let sensitivity: CGFloat = 100 // Pixel necessari per cambiare tipo
                let indexChange = Int(translation.x / sensitivity)
                
                let newIndex = max(0, min(FilmGrainType.allCases.count - 1, currentIndex - indexChange))
                let newType = FilmGrainType.allCases[newIndex]
                
                if newType != selectedGrainType {
                    selectedGrainType = newType
                    applyGrainEffect()
                    updateGrainIndicators()
                    updateGrainIntensityLabel()
                    
                    // Feedback per cambio tipo
                    let generator = UIImpactFeedbackGenerator(style: .medium)
                    generator.impactOccurred()
                    
                    gesture.setTranslation(.zero, in: gesture.view)
                }
            }
            // Movimenti verticali per controllare l'intensità
            else if verticalDistance > minVerticalDistance && 
                    verticalDistance > horizontalDistance * directionRatio &&
                    verticalVelocity > horizontalVelocity &&
                    selectedGrainType != .none {
                
                let sensitivity: CGFloat = 250 // Pixel per variazione completa
                let intensityChange = -translation.y / sensitivity // Negativo perché su = aumento intensità
                let newIntensity = max(0.0, min(1.0, grainIntensity + intensityChange))
                
                if abs(newIntensity - grainIntensity) > 0.03 { // Soglia minima per evitare micro-cambiamenti
                    grainIntensity = newIntensity
                    applyGrainEffect()
                    updateGrainIntensityLabel()
                    
                    // Feedback più leggero per intensità
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    
                    gesture.setTranslation(.zero, in: gesture.view)
                }
            }
            
        case .ended, .cancelled:
            // Feedback finale
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
            
            gesture.setTranslation(.zero, in: gesture.view)
            
        default:
            break
        }
    }
    
    // MARK: - Helper Methods
    
    // Cancella tutte le operazioni asincrone in corso
    private func cancelAllOperations() {
        currentFilterOperation?.cancel()
        currentIntensityOperation?.cancel()
        currentAdjustmentOperation?.cancel()
        
        currentFilterOperation = nil
        currentIntensityOperation = nil
        currentAdjustmentOperation = nil
        
        // Genera nuovi ID per invalidare tutte le operazioni precedenti
        currentFilterOperationID = UUID()
        currentIntensityOperationID = UUID()
        currentAdjustmentOperationID = UUID()
    }
    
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

    // MARK: - Chrome Visibility
    private func toggleControlsVisibility() {
        controlsAreHidden.toggle()
        
        let targets: [UIView?] = [
            cancelButton,
            applyButton,
            undoRedoButton,
            filtersBarHostingController?.view,
            toolsBarHostingController?.view,
            intensityViewHostingController?.view,
            originalPreviewLabel
        ]
        
        UIView.animate(withDuration: 0.25) {
            targets.compactMap { $0 }.forEach { v in
                v.alpha = self.controlsAreHidden ? 0.0 : 1.0
            }
        }
    }

    private func updateFilterSelection(_ index: Int) {
        selectedFilterIndex = index
        print("✅ Filtro selezionato aggiornato all'indice: \(index)")
    }

    private func hideFiltersLoadingIndicator() {
        filtersLoadingIndicator?.removeFromSuperview()
        filtersLoadingIndicator = nil
    }
    
    // MARK: - Original Image Preview
    
    private func showOriginalImage() {
        guard !isShowingOriginal else { return }
        
        // Controlla se ci sono modifiche da mostrare
        let hasModifications = selectedFilterIndex > 0 || hasAnyAdjustments()
        
        if !hasModifications {
            // Se non ci sono modifiche, mostra un feedback breve che è già l'originale
            showNoModificationsLabel()
            return
        }
        
        isShowingOriginal = true
        
        // Mostra l'immagine originale
        imageView.image = originalImage
        
        // Feedback aptico
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // Mostra la label "Originale"
        showOriginalLabel()
        
        print("👁️ Mostrando immagine originale")
    }
    
    private func hideOriginalImage() {
        guard isShowingOriginal else { return }
        
        isShowingOriginal = false
        
        // Ripristina l'immagine modificata
        imageView.image = currentImage
        
        // Nascondi la label "Originale"
        hideOriginalLabel()
        
        print("🔄 Ripristinata immagine modificata")
    }
    
    private func showOriginalLabel() {
        guard originalPreviewLabel == nil else { return }
        
        let label = UILabel()
        label.text = "Originale".loc
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textAlignment = .center
        label.layer.cornerRadius = 12
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        
        view.addSubview(label)
        
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            label.widthAnchor.constraint(equalToConstant: 100),
            label.heightAnchor.constraint(equalToConstant: 32)
        ])
        
        originalPreviewLabel = label
        
        // Animazione di entrata
        label.alpha = 0.0
        label.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        
        UIView.animate(withDuration: 0.2, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [], animations: {
            label.alpha = 1.0
            label.transform = .identity
        })
    }
    
    private func hideOriginalLabel() {
        guard let label = originalPreviewLabel else { return }
        
        UIView.animate(withDuration: 0.15, animations: {
            label.alpha = 0.0
            label.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
        }) { _ in
            label.removeFromSuperview()
            self.originalPreviewLabel = nil
        }
    }
    
    private func hasAnyAdjustments() -> Bool {
        return brightness != 0.0 || 
               contrast != 1.0 || 
               saturation != 1.0 || 
               exposure != 0.0 || 
               shadows != 0.0 || 
               highlights != 0.0
    }
    
    private func showNoModificationsLabel() {
        // Feedback aptico leggero
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        let label = UILabel()
        label.text = "Nessuna modifica applicata".loc
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        label.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        label.textAlignment = .center
        label.layer.cornerRadius = 12
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        
        view.addSubview(label)
        
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.widthAnchor.constraint(lessThanOrEqualToConstant: 250),
            label.heightAnchor.constraint(equalToConstant: 32)
        ])
        
        // Animazione di entrata e uscita automatica
        label.alpha = 0.0
        label.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        
        UIView.animate(withDuration: 0.2, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [], animations: {
            label.alpha = 1.0
            label.transform = .identity
        }) { _ in
            UIView.animate(withDuration: 0.2, delay: 1.0, options: [], animations: {
                label.alpha = 0.0
                label.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
            }) { _ in
                label.removeFromSuperview()
            }
        }
    }
    
    // MARK: - Edit Mode Management
    
    @objc private func editModeChanged(_ sender: UISegmentedControl) {
        guard let newMode = EditMode(rawValue: sender.selectedSegmentIndex) else { return }
        currentEditMode = newMode
        updateUIForCurrentMode()
    }
    
    private func updateUIForCurrentMode() {
        print("🔄 updateUIForCurrentMode chiamato - modalità: \(currentEditMode)")
        
        // Cancella tutte le operazioni in corso quando si cambia modalità
        cancelAllOperations()
        
        filtersBarHostingController?.view.isHidden = true
        toolsBarHostingController?.view.isHidden = true
        intensityViewHostingController?.view.isHidden = true
        grainViewHostingController?.view.isHidden = true
        hideFiltersLoadingIndicator()
        
        for (index, button) in modeButtons.enumerated() {
            if index == currentEditMode.rawValue {
                button.backgroundColor = .white
                button.setTitleColor(.black, for: .normal)
                button.tintColor = .black
                button.layer.borderColor = UIColor.white.cgColor
                button.layer.shadowOpacity = 0.4
            } else {
                button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
                button.setTitleColor(.white, for: .normal)
                button.tintColor = .white
                button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
                button.layer.shadowOpacity = 0.25
            }
        }
        
        switch currentEditMode {
        case .filters:
            if filtersBarHostingController == nil {
                print("🔧 Creando nuova PhotoEditFiltersBarView")
                setupFiltersBarWithManager()
            }
            filtersBarHostingController?.view.isHidden = false
            print("✅ Modalità filtri attiva - PhotoEditFiltersBarView visibile")
        case .tools:
            if toolsBarHostingController == nil {
                setupToolsBar()
            }
            toolsBarHostingController?.view.isHidden = false
            print("✅ Modalità strumenti attiva")
        case .grain:
            // La modalità grana ora usa pallini e gesture direttamente
            // Non c'è più bisogno di hosting controller
            print("✅ Modalità grana attiva")
        }
    }
    
    private func setupFiltersBarWithManager() {
        // Debug: verifica se già esiste
        if filtersBarHostingController != nil {
            print("⚠️ PhotoEditFiltersBarView già esistente, rimuovo la precedente")
            filtersBarHostingController?.view.removeFromSuperview()
            filtersBarHostingController?.removeFromParent()
            filtersBarHostingController = nil
        }
        
        let filtersBar = createFiltersBarView()
        
        let hostingController = UIHostingController(rootView: AnyView(filtersBar))
        self.filtersBarHostingController = hostingController
        
        // Sfondo trasparente per il hosting controller
        hostingController.view.backgroundColor = UIColor.clear
        
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
        
        print("✅ PhotoEditFiltersBarView creata e configurata")
        print("📐 Frame atteso: bottom=-75, height=100")
        print("🎯 Filtro attualmente selezionato: \(selectedFilterIndex)")
    }

    private func setupToolsBar() {
        let toolsBar = PhotoEditToolsView(
            brightness: Binding(
                get: { self.brightness },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.brightness = value
                    self.applyAdjustments()
                    // NON salvare stato qui - viene gestito nel drag changed
                }
            ),
            contrast: Binding(
                get: { self.contrast },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.contrast = value
                    self.applyAdjustments()
                    // NON salvare stato qui - viene gestito nel drag changed
                }
            ),
            saturation: Binding(
                get: { self.saturation },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.saturation = value
                    self.applyAdjustments()
                    // NON salvare stato qui - viene gestito nel drag changed
                }
            ),
            exposure: Binding(
                get: { self.exposure },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.exposure = value
                    self.applyAdjustments()
                    // NON salvare stato qui - viene gestito nel drag changed
                }
            ),
            shadows: Binding(
                get: { self.shadows },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.shadows = value
                    self.applyAdjustments()
                    // NON salvare stato qui - viene gestito nel drag changed
                }
            ),
            highlights: Binding(
                get: { self.highlights },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.highlights = value
                    self.applyAdjustments()
                    // NON salvare stato qui - viene gestito nel drag changed
                }
            ),
            onBrightnessChanged: { [weak self] value in
                guard let self = self else { return }
                self.brightness = value
                self.applyAdjustments()
                
                // NON salvare qui lo stato - sarà salvato nel drag changed
            },
            onContrastChanged: { [weak self] value in
                guard let self = self else { return }
                self.contrast = value
                self.applyAdjustments()
                
                // NON salvare qui lo stato - sarà salvato nel drag changed
            },
            onSaturationChanged: { [weak self] value in
                guard let self = self else { return }
                self.saturation = value
                self.applyAdjustments()
                
                // NON salvare qui lo stato - sarà salvato nel drag changed
            },
            onExposureChanged: { [weak self] value in
                guard let self = self else { return }
                self.exposure = value
                self.applyAdjustments()
                
                // NON salvare qui lo stato - sarà salvato nel drag changed
            },
            onShadowsChanged: { [weak self] value in
                guard let self = self else { return }
                self.shadows = value
                self.applyAdjustments()
                
                // NON salvare qui lo stato - sarà salvato nel drag changed
            },
            onHighlightsChanged: { [weak self] value in
                guard let self = self else { return }
                self.highlights = value
                self.applyAdjustments()
                
                // NON salvare qui lo stato - sarà salvato nel drag changed
            },
            onAdjustmentDragChanged: { [weak self] isDragging, tool in
                guard let self = self else { return }
                let wasDragging = self.isDraggingAdjustmentSlider
                self.isDraggingAdjustmentSlider = isDragging
                
                if isDragging {
                    self.prepareLowResImageForAdjustment()
                    // Annulla il timer precedente
                    self.checkpointTimer?.invalidate()
                } else if wasDragging {
                    // Salva un checkpoint dopo un delay molto breve per evitare salvataggi multipli
                    self.checkpointTimer?.invalidate()
                    self.checkpointTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: false) { [weak self] _ in
                        guard let self = self, !self.isApplyingHistoryState else { return }
                        let toolName = tool?.rawValue ?? "Strumento"
                        self.saveCurrentState(description: "\(toolName) modificata")
                        print("📸 Checkpoint salvato: \(toolName) modificata")
                    }
                }
            }
        )
        
        let hostingController = UIHostingController(rootView: AnyView(toolsBar))
        self.toolsBarHostingController = hostingController
        
        // Sfondo trasparente per il hosting controller
        hostingController.view.backgroundColor = UIColor.clear
        // Start hidden (will remain out of view until explicitly shown)
        hostingController.view.isHidden = true
        
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -75),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
    }
    
    private func prepareLowResImageForAdjustment() {
        // Usa l'immagine filtrata se disponibile, altrimenti l'originale
        let base = self.filteredImage ?? self.originalImage
        let targetSize = CGSize(width: 720, height: 720 * base.size.height / base.size.width)
        if let resized = base.resized(to: targetSize) {
            self.lowResImage = resized
        }
    }
    
    private func prepareLowResImageForIntensity() {
        // Prepara immagine a bassa risoluzione per l'anteprima dell'intensità
        let targetSize = CGSize(width: 720, height: 720 * originalImage.size.height / originalImage.size.width)
        if let resized = originalImage.resized(to: targetSize) {
            self.lowResImage = resized
        }
    }
    
    private func setupGrainView() {
        // La modalità grana ora usa i pallini e gesture direttamente
        // Non c'è più bisogno di una vista separata
        print("✅ Modalità grana configurata con pallini e gesture")
    }
    
    private func applyGrainEffect() {
        print("🎬 Applying grain effect: \(selectedGrainType.displayName) with intensity \(grainIntensity)")
        
        // Applica la grana all'immagine corrente
        let baseImage = self.filteredImage ?? self.originalImage
        
        if selectedGrainType == .none {
            print("🎬 Removing grain - returning to base image")
            // Rimuovi la grana - torna all'immagine filtrata o originale
            self.currentImage = baseImage
            self.imageView.image = baseImage
        } else {
            print("🎬 Applying grain type: \(selectedGrainType)")
            // Applica la grana selezionata
            if let grainedImage = FilmGrainManager.shared.applyGrain(
                to: baseImage,
                type: selectedGrainType,
                globalIntensity: grainIntensity
            ) {
                print("🎬 ✅ Grain applied successfully")
                self.currentImage = grainedImage
                self.imageView.image = grainedImage
            } else {
                print("🎬 ❌ Failed to apply grain")
            }
        }
        
        // Applica eventuali regolazioni dopo la grana
        if hasAnyAdjustments() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self.applyAdjustments()
            }
        }
    }

    private func applyFilterWithIntensity() {
        // CORREZIONE SLIDER RESPONSIVE: Rimuovi debouncing che causa lentezza
        currentIntensityOperation?.cancel()
        intensityTimer?.invalidate()
        
        // Applica SEMPRE immediatamente per slider fluido
        // Rimuovi la distinzione tra dragging/non-dragging che causava l'apparizione dell'originale
        applyFilterWithIntensityImmediate(lowQuality: false)
    }
    
    /// Metodo avanzato per applicazione intensità con sistemi GPU ottimizzati
    private func applyFilterWithIntensityAdvanced() {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // Cancella operazioni precedenti
        currentIntensityOperation?.cancel()
        intensityTimer?.invalidate()
        
        // 🚀 STEP 1: Prova cache preloader ottimizzata
        if let preloader = preloader,
           let cachedCIImage = preloader.getPreloadedFilterWithIntensityCIImage(
            filterIndex: selectedFilterIndex,
            intensity: filterIntensity
           ) {
            
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                
                if let cgImage = self.ciContext.createCGImage(cachedCIImage, from: cachedCIImage.extent) {
                    let finalImage = UIImage(cgImage: cgImage)
                    self.displayResult(finalImage)
                    
                    let elapsed = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
                    print("✅ INTENSITY CACHE HIT: \(String(format: "%.2f", elapsed))ms")
                    return
                }
            }
        } else {
            print("❌ INTENSITY CACHE MISS: \(selectedFilterIndex)_\(filterIntensity)")
        }
        
        // 🚀 STEP 2: Usa dragging logic esistente ma con Metal GPU
        if isDraggingIntensitySlider {
            applyFilterWithIntensityImmediateAdvanced(lowQuality: true)
            intensityTimer = Timer.scheduledTimer(withTimeInterval: 0.025, repeats: false) { [weak self] _ in
                self?.applyFilterWithIntensityImmediateAdvanced(lowQuality: false)
            }
        } else {
            applyFilterWithIntensityImmediateAdvanced(lowQuality: false)
        }
    }
    
    private func applyFilterWithIntensityImmediateAdvanced(lowQuality: Bool) {
        currentIntensityOperation?.cancel()
        
        let startTime = CFAbsoluteTimeGetCurrent()
        let operationID = UUID()
        currentIntensityOperationID = operationID
        
        intensityProcessingQueue.async { [weak self] in
            guard let self = self else { return }
            
            autoreleasepool {
                guard self.currentIntensityOperationID == operationID else { return }
                
                // Usa Metal GPU se disponibile
                if let metalGPU = self.metalGPU,
                   let originalCIImage = self.originalCIImage {
                    
                    let filterName = self.filters[self.selectedFilterIndex]
                    
                    if let filteredCIImage = self.filterManager.applyCIFilter(
                        named: filterName,
                        to: originalCIImage,
                        context: self.ciContext
                    ) {
                        
                        let finalCIImage: CIImage
                        if self.filterIntensity == 1.0 {
                            finalCIImage = filteredCIImage
                        } else if self.filterIntensity == 0.0 {
                            finalCIImage = originalCIImage
                        } else {
                            // Metal blend per performance estreme
                            finalCIImage = metalGPU.blendIntensityMetal(
                                original: originalCIImage,
                                filtered: filteredCIImage,
                                intensity: self.filterIntensity
                            ) ?? filteredCIImage
                        }
                        
                        if let cgImage = self.ciContext.createCGImage(finalCIImage, from: finalCIImage.extent) {
                            let finalImage = UIImage(cgImage: cgImage)
                            
                            DispatchQueue.main.async {
                                guard self.currentIntensityOperationID == operationID else { return }
                                self.displayResult(finalImage)
                                
                                let elapsed = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
                                print("🔥 METAL INTENSITY: \(String(format: "%.2f", elapsed))ms")
                            }
                            return
                        }
                    }
                }
                
                // Fallback al metodo originale
                self.applyFilterWithIntensityImmediate(lowQuality: lowQuality)
            }
        }
    }
    
    private func applyFilterWithIntensityImmediate(lowQuality: Bool) {
        // Cancella l'operazione precedente per evitare sovrapposizioni
        currentIntensityOperation?.cancel()
        
        // Genera un nuovo ID per questa operazione
        let operationID = UUID()
        currentIntensityOperationID = operationID
        
        // Scegli l'immagine base in base alla qualità richiesta
        let baseImage: UIImage = lowQuality ? (lowResImage ?? originalImage) : originalImage
        let baseCIImage: CIImage = lowQuality ? (CIImage(image: lowResImage ?? originalImage) ?? originalCIImage ?? CIImage()) : (originalCIImage ?? CIImage())
        
        // Salva il frame corrente prima di modificare l'immagine
        let currentFrame = imageView.frame
        
        if self.selectedFilterIndex > 0 {
            // OTTIMIZZAZIONE GPU: Prima prova la cache precaricata
            if let preloader = self.preloader,
               let cachedCIImage = preloader.getPreloadedFilterWithIntensityCIImage(filterIndex: selectedFilterIndex, intensity: filterIntensity) {
                
                // Cache hit! Applica subito la grana se necessario
                var finalCIImage = cachedCIImage
                if self.selectedGrainType != .none,
                   let grainedCIImage = preloader.getPreloadedGrainCIImage(grainType: selectedGrainType, intensity: grainIntensity) {
                    // Blend grana con immagine filtrata usando GPU
                    finalCIImage = blendGrainWithImageGPU(baseImage: cachedCIImage, grainImage: grainedCIImage) ?? cachedCIImage
                }
                
                // Converti a UIImage solo alla fine
                if let cgImage = ciContext.createCGImage(finalCIImage, from: finalCIImage.extent) {
                    let finalUIImage = UIImage(cgImage: cgImage)
                    
                    DispatchQueue.main.async { [weak self] in
                        guard let self = self, self.currentIntensityOperationID == operationID else { return }
                        
                        self.currentImage = finalUIImage
                        self.currentCIImage = finalCIImage
                        self.imageView.image = finalUIImage
                        self.imageView.frame = currentFrame
                    }
                }
                return
            }
            
            // Cache miss: procedi con l'elaborazione tradizionale
            guard let filterName = self.filterManager.filterName(at: self.selectedFilterIndex) else { return }
            
            // Dichiarazione della variabile workItem
            var workItem: DispatchWorkItem!
            
            // Crea una nuova operazione cancellabile
            workItem = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                
                // Verifica se l'operazione è stata cancellata prima di procedere
                if Task.isCancelled { return }
                
                // USA GPU PER TUTTO IL PIPELINE
                var finalCIImage: CIImage?
                
                // Applica filtro con GPU usando il nuovo metodo ottimizzato
                if let filteredCIImage = self.filterManager.applyCIFilter(named: filterName, to: baseCIImage, context: self.ciContext) {
                    // Applica intensità con GPU
                    if self.filterIntensity == 1.0 {
                        finalCIImage = filteredCIImage
                    } else if self.filterIntensity == 0.0 {
                        finalCIImage = baseCIImage
                    } else {
                        // Blend con intensità usando GPU
                        finalCIImage = self.blendIntensityGPU(original: baseCIImage, filtered: filteredCIImage, intensity: self.filterIntensity)
                    }
                } else {
                    finalCIImage = baseCIImage
                }
                
                // Applica grana se necessario (GPU ottimizzata)
                if let currentCIImage = finalCIImage, self.selectedGrainType != .none {
                    if let grainedCIImage = FilmGrainManager.shared.applyGrainGPUOptimized(
                        to: currentCIImage,
                        type: self.selectedGrainType,
                        globalIntensity: self.grainIntensity,
                        sharedContext: self.ciContext
                    ) {
                        finalCIImage = grainedCIImage
                    }
                }
                
                // Converti a UIImage solo alla fine
                if let resultCIImage = finalCIImage,
                   let cgImage = self.ciContext.createCGImage(resultCIImage, from: resultCIImage.extent) {
                    let finalUIImage = UIImage(cgImage: cgImage)
                    
                    // Verifica di nuovo se l'operazione è stata cancellata prima di aggiornare l'UI
                    DispatchQueue.main.async { [weak self] in
                        guard let self = self else { return }
                        
                        // Verifica finale usando l'ID per evitare aggiornamenti da operazioni cancellate
                        if self.currentIntensityOperationID == operationID && !workItem.isCancelled {
                            self.currentImage = finalUIImage
                            self.currentCIImage = resultCIImage
                            self.imageView.image = finalUIImage
                            
                            // Ripristina il frame per evitare che l'immagine venga tagliata
                            self.imageView.frame = currentFrame
                        }
                    }
                }
            }
            
            // Salva il riferimento all'operazione corrente
            currentIntensityOperation = workItem
            
            // Esegui l'operazione sulla queue dedicata
            intensityProcessingQueue.async(execute: workItem)
        } else {
            // Filtro normale (nessun filtro) - operazione sincrona e veloce con GPU
            var finalCIImage = baseCIImage
            
            // Applica la grana anche al filtro normale se necessario (GPU ottimizzata)
            if self.selectedGrainType != .none {
                if let grainedCIImage = FilmGrainManager.shared.applyGrainGPUOptimized(
                    to: baseCIImage,
                    type: self.selectedGrainType,
                    globalIntensity: self.grainIntensity,
                    sharedContext: ciContext
                ) {
                    finalCIImage = grainedCIImage
                }
            }
            
            // Converti a UIImage solo alla fine
            if let cgImage = ciContext.createCGImage(finalCIImage, from: finalCIImage.extent) {
                let finalUIImage = UIImage(cgImage: cgImage)
                
                self.currentImage = finalUIImage
                self.currentCIImage = finalCIImage
                self.imageView.image = finalUIImage
                
                // Ripristina il frame anche per il filtro normale
                self.imageView.frame = currentFrame
            }
        }
    }

    
    // MARK: - GPU Helper Methods
    
    /// Blend intensità usando GPU pura - CORREZIONE LUMINOSITÀ
    private func blendIntensityGPU(original: CIImage, filtered: CIImage, intensity: CGFloat) -> CIImage? {
        // Per intensità molto basse, ritorna originale
        if intensity <= 0.01 {
            return original
        }
        
        // Per intensità molto alte, ritorna filtrato  
        if intensity >= 0.99 {
            return filtered
        }
        
        // USA DIRETTAMENTE CIBlendWithMask che sappiamo funzionare correttamente
        // Questo è più semplice e affidabile della formula matematica complessa
        return simpleLinearBlend(original: original, filtered: filtered, intensity: intensity)
    }
    
    /// Fallback blend lineare matematico semplice ma corretto
    private func simpleLinearBlend(original: CIImage, filtered: CIImage, intensity: CGFloat) -> CIImage? {
        print("🔍 simpleLinearBlend chiamato con intensità: \(intensity)")
        
        // Usa CIBlendWithMask con una maschera uniforme per blend preciso
        guard let maskFilter = CIFilter(name: "CIConstantColorGenerator") else {
            print("❌ Impossibile creare CIConstantColorGenerator")
            return filtered
        }
        
        // Crea una maschera grigia uniforme con il valore dell'intensità
        let maskColor = CIColor(red: intensity, green: intensity, blue: intensity, alpha: 1.0)
        maskFilter.setValue(maskColor, forKey: kCIInputColorKey)
        
        guard let mask = maskFilter.outputImage else { 
            print("❌ Impossibile generare maschera")
            return filtered 
        }
        
        // CORREZIONE CRITICA: Croppa la maschera alle dimensioni dell'immagine
        let croppedMask = mask.cropped(to: original.extent)
        print("🎭 Maschera croppata da infinita a: \(original.extent)")
        
        // Usa CIBlendWithMask per blend preciso
        // CORREZIONE: CIBlendWithMask = background * (1 - mask) + foreground * mask
        // Per intensità 0 -> mostra originale, per intensità 1 -> mostra filtrato
        guard let blendFilter = CIFilter(name: "CIBlendWithMask") else {
            print("❌ Impossibile creare CIBlendWithMask")
            return filtered
        }
        
        blendFilter.setValue(filtered, forKey: kCIInputImageKey)            // Immagine filtrata come foreground
        blendFilter.setValue(original, forKey: kCIInputBackgroundImageKey)  // Immagine originale come background
        blendFilter.setValue(croppedMask, forKey: kCIInputMaskImageKey)     // Maschera con intensità CROPPATA
        
        print("✅ Blending configurato: original(background) + filtered(foreground) con mask(\(intensity))")
        print("📐 Dimensioni: original=\(original.extent), filtered=\(filtered.extent), mask=\(croppedMask.extent)")
        
        return blendFilter.outputImage ?? filtered
    }
    
    /// Blend grana con immagine usando GPU
    private func blendGrainWithImageGPU(baseImage: CIImage, grainImage: CIImage) -> CIImage? {
        guard let blendFilter = CIFilter(name: "CISoftLightBlendMode") else {
            return baseImage
        }
        
        blendFilter.setValue(baseImage, forKey: kCIInputImageKey)
        blendFilter.setValue(grainImage, forKey: kCIInputBackgroundImageKey)
        
        return blendFilter.outputImage ?? baseImage
    }
    
    // MARK: - Filter Application
    
    /// Metodo avanzato di applicazione filtri con tutti i sistemi di ottimizzazione
    private func applyFilterAdvanced(at index: Int) {
        let startTime = CFAbsoluteTimeGetCurrent()
        
        // Cancella operazioni precedenti
        currentFilterOperation?.cancel()
        let operationID = UUID()
        currentFilterOperationID = operationID
        
        guard !isCurrentlyProcessing else {
            print("⚠️ Filter application already in progress, skipping")
            return
        }
        
        guard let _ = originalImage.cgImage else {
            print("❌ " + "Immagine originale non valida, impossibile applicare filtro".loc)
            return
        }
        
        // Reset zoom
        if scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
            scrollView.contentOffset = .zero
        }
        
        // 🚀 STEP 1: Prova cache smart
        if let cachedResult = trySmartCacheRetrieval(filterIndex: index, intensity: filterIntensity) {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.currentFilterOperationID == operationID else { return }
                self.displayResult(cachedResult)
                let elapsed = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
                print("✅ SMART CACHE HIT: \(String(format: "%.2f", elapsed))ms")
                self.performanceMetrics["last_operation_time"] = elapsed
            }
            return
        }
        
        // 🚀 STEP 2: Prova preloader cache
        if let preloader = preloader,
           let cachedCIImage = preloader.getPreloadedFilterWithIntensityCIImage(filterIndex: index, intensity: filterIntensity) {
            
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.currentFilterOperationID == operationID else { return }
                
                if let cgImage = self.ciContext.createCGImage(cachedCIImage, from: cachedCIImage.extent) {
                    let finalImage = UIImage(cgImage: cgImage)
                    self.displayResult(finalImage)
                    let elapsed = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
                    print("✅ PRELOADER CACHE HIT: \(String(format: "%.2f", elapsed))ms")
                    self.performanceMetrics["last_operation_time"] = elapsed
                }
            }
            return
        }
        
        // 🚀 STEP 3: Elabora con Metal GPU (se disponibile)
        applyFilterWithMetalGPU(at: index, operationID: operationID, startTime: startTime)
    }
    
    private func applyFilterWithMetalGPU(at index: Int, operationID: UUID, startTime: CFAbsoluteTime) {
        filterProcessingQueue.async { [weak self] in
            guard let self = self else { return }
            
            autoreleasepool {
                guard self.currentFilterOperationID == operationID else { return }
                
                let filterName = self.filters[index]
                
                // 🔥 METAL: Prova Metal GPU prima
                if let metalGPU = self.metalGPU,
                   let originalCIImage = self.originalCIImage,
                   let filteredCIImage = self.filterManager.applyCIFilter(named: filterName, to: originalCIImage, context: self.ciContext) {
                    
                    let finalCIImage: CIImage
                    if self.filterIntensity == 1.0 {
                        finalCIImage = filteredCIImage
                    } else if self.filterIntensity == 0.0 {
                        finalCIImage = originalCIImage
                    } else {
                        // Usa Metal per blend ultra-veloce
                        finalCIImage = metalGPU.blendIntensityMetal(
                            original: originalCIImage,
                            filtered: filteredCIImage,
                            intensity: self.filterIntensity
                        ) ?? filteredCIImage
                    }
                    
                    // Applica grana se necessaria
                    let finalWithGrain: CIImage
                    if self.selectedGrainType != .none {
                        finalWithGrain = FilmGrainManager.shared.applyGrainGPUOptimized(
                            to: finalCIImage,
                            type: self.selectedGrainType,
                            globalIntensity: self.grainIntensity,
                            sharedContext: self.ciContext
                        ) ?? finalCIImage
                    } else {
                        finalWithGrain = finalCIImage
                    }
                    
                    // Render finale
                    if let cgImage = self.ciContext.createCGImage(finalWithGrain, from: finalWithGrain.extent) {
                        let finalImage = UIImage(cgImage: cgImage)
                        
                        DispatchQueue.main.async {
                            guard self.currentFilterOperationID == operationID else { return }
                            self.displayResult(finalImage)
                            
                            let elapsed = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
                            print("🔥 METAL GPU: \(String(format: "%.2f", elapsed))ms")
                            self.performanceMetrics["last_operation_time"] = elapsed
                            
                            // Registra per smart cache
                            self.smartCache.recordIntensityUsage(self.filterIntensity)
                        }
                        return
                    }
                }
                
                // Fallback al metodo originale se Metal fallisce
                self.applyFilter(at: index)
            }
        }
    }
    
    private func trySmartCacheRetrieval(filterIndex: Int, intensity: CGFloat) -> UIImage? {
        // Implementazione cache smart - per ora placeholder
        // Qui potresti implementare una cache intelligente che salva risultati
        return nil
    }
    
    private func displayResult(_ image: UIImage) {
        self.currentImage = image
        self.imageView.image = image
        self.isCurrentlyProcessing = false
        
        // Aggiorna filteredImage per altre operazioni
        self.filteredImage = image
    }
    
    private func applyFilter(at index: Int) {
        // Cancella l'operazione di filtro precedente
        currentFilterOperation?.cancel()
        
        // Genera un nuovo ID per questa operazione
        let operationID = UUID()
        currentFilterOperationID = operationID
        
        guard !isCurrentlyProcessing else {
            print("⚠️ Filter application already in progress, skipping")
            return
        }
        
        guard let _ = originalImage.cgImage else {
            print("❌ " + "Immagine originale non valida, impossibile applicare filtro".loc)
            return
        }
        
        if scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
            scrollView.contentOffset = .zero
            print("🔄 Zoom resetato prima dell'applicazione filtro")
        }
        
        isCurrentlyProcessing = true
        
        selectedFilterIndex = index
        // selectionFeedback.prepare() -- removed feedback prepare
        
        let filters = self.filters
        
        guard index < filters.count else {
            print("❌ " + "Indice filtro non valido: ".loc + "\(index)")
            isCurrentlyProcessing = false
            return
        }
        
        let filterName = filters[index]
        print("🔍 GPU Applicazione filtro: \(filterName) (indice \(index)) con intensità: \(filterIntensity)")
        
        let currentFrame = imageView.frame
        print("📐 Frame salvato prima del filtro: \(currentFrame)")
        
        if filterName == "Normale" {
            print("🔄 Ripristino immagine originale senza filtri")
            
            self.filteredImage = nil
            self.currentImage = self.originalImage
            self.imageView.image = self.originalImage
            
            self.imageView.frame = currentFrame
            print("✅ Frame ripristinato dopo filtro normale: \(self.imageView.frame)")
            
            // selectionFeedback.selectionChanged() -- removed feedback here
            isCurrentlyProcessing = false
            
            // Salva lo stato dopo aver rimosso il filtro
            if !self.isApplyingHistoryState {
                self.checkpointTimer?.invalidate()
                self.checkpointTimer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: false) { [weak self] _ in
                    guard let self = self, !self.isApplyingHistoryState else { return }
                    self.saveCurrentState(description: "Filtro rimosso")
                    print("📸 Checkpoint salvato: Filtro rimosso")
                }
            }
            
            if brightness != 0.0 || contrast != 1.0 || saturation != 1.0 || exposure != 0.0 || shadows != 0.0 || highlights != 0.0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.applyAdjustments()
                }
            }
        } else {
            // Dichiarazione della variabile workItem
            var workItem: DispatchWorkItem!
            
            // Crea una nuova operazione cancellabile per il filtro
            workItem = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                
                // Verifica se l'operazione è stata cancellata
                if Task.isCancelled { 
                    DispatchQueue.main.async {
                        self.isCurrentlyProcessing = false
                    }
                    return 
                }
                
                let finalImage = self.filterManager.applyFilterWithIntensity(
                    named: filterName, 
                    to: self.originalImage, 
                    intensity: self.filterIntensity,
                    grain: self.filterGrain,
                    fade: self.filterFade
                )
                
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    
                    // Verifica finale usando l'ID per evitare aggiornamenti da operazioni cancellate
                    if self.currentFilterOperationID == operationID && !workItem.isCancelled {
                        autoreleasepool {
                            if let result = finalImage {
                                self.filteredImage = result
                                
                                // Applica la grana se necessario
                                var finalImageWithGrain = result
                                if self.selectedGrainType != .none {
                                    if let grainedImage = FilmGrainManager.shared.applyGrain(
                                        to: result,
                                        type: self.selectedGrainType,
                                        globalIntensity: self.grainIntensity
                                    ) {
                                        finalImageWithGrain = grainedImage
                                    }
                                }
                                
                                self.currentImage = finalImageWithGrain
                                self.imageView.image = finalImageWithGrain

                                self.imageView.frame = currentFrame
                                if self.scrollView.zoomScale != self.minimumZoomScale {
                                    self.scrollView.setZoomScale(self.minimumZoomScale, animated: false)
                                    self.scrollView.contentOffset = .zero
                                }
                                print("✅ Filtro \(filterName) applicato con intensità \(self.filterIntensity) - frame ripristinato: \(self.imageView.frame)")

                                // Salva lo stato dopo aver applicato il filtro
                                if !self.isApplyingHistoryState {
                                    self.checkpointTimer?.invalidate()
                                    self.checkpointTimer = Timer.scheduledTimer(withTimeInterval: 0.03, repeats: false) { [weak self] _ in
                                        guard let self = self, !self.isApplyingHistoryState else { return }
                                        self.saveCurrentState(description: "Filtro \(filterName)")
                                        print("📸 Checkpoint salvato: Filtro \(filterName)")
                                    }
                                }

                                if self.brightness != 0.0 || self.contrast != 1.0 || self.saturation != 1.0 || self.exposure != 0.0 || self.shadows != 0.0 || self.highlights != 0.0 {
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                        self.applyAdjustments()
                                    }
                                }
                                // self.notificationFeedback.notificationOccurred(.success) -- removed feedback here
                            } else {
                                self.currentImage = self.originalImage
                                self.imageView.image = self.originalImage
                                self.filteredImage = nil

                                self.imageView.frame = currentFrame
                                if self.scrollView.zoomScale != self.minimumZoomScale {
                                    self.scrollView.setZoomScale(self.minimumZoomScale, animated: false)
                                    self.scrollView.contentOffset = .zero
                                }
                                self.showToast(message: String(format: "Filtro %@ non disponibile".loc, filterName))
                                // self.notificationFeedback.notificationOccurred(.error) -- removed feedback here
                                print("⚠️ Filtro fallito - frame ripristinato e zoom resetato: \(self.imageView.frame)")
                            }
                        }
                    }
                    self.isCurrentlyProcessing = false
                }
            }
            
            // Salva il riferimento all'operazione corrente
            currentFilterOperation = workItem
            
            // Esegui l'operazione sulla queue dedicata
            filterProcessingQueue.async(execute: workItem)
        }
    }

    private func applyAdjustments() {
        // Cancella l'operazione precedente per evitare sovrapposizioni
        currentAdjustmentOperation?.cancel()
        
        adjustmentTimer?.invalidate()
        let debounce: TimeInterval = isDraggingAdjustmentSlider ? 0.005 : 0.01
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: debounce, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.performAdjustments()
        }
    }

    private func performAdjustments() {
        // Cancella l'operazione di adjustment precedente
        currentAdjustmentOperation?.cancel()
        
        // Genera un nuovo ID per questa operazione
        let operationID = UUID()
        currentAdjustmentOperationID = operationID
        
        let baseImage: UIImage
        if isDraggingAdjustmentSlider, let lowRes = self.lowResImage {
            baseImage = lowRes
        } else {
            baseImage = self.filteredImage ?? self.originalImage
        }

        guard let ciImage = CIImage(image: baseImage) else {
            print("❌ " + "Impossibile creare CIImage per le regolazioni".loc)
            return
        }

        // Crea una nuova operazione cancellabile per gli adjustments
        var workItem: DispatchWorkItem!
        workItem = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            
            // Verifica se l'operazione è stata cancellata
            if Task.isCancelled { return }
            
            var adjustedImage = ciImage

            if self.brightness != 0.0 || self.contrast != 1.0 || self.saturation != 1.0 {
                let colorControlsFilter = CIFilter(name: "CIColorControls")
                colorControlsFilter?.setValue(adjustedImage, forKey: kCIInputImageKey)
                colorControlsFilter?.setValue(self.brightness, forKey: kCIInputBrightnessKey)
                colorControlsFilter?.setValue(self.contrast, forKey: kCIInputContrastKey)
                colorControlsFilter?.setValue(self.saturation, forKey: kCIInputSaturationKey)
                if let output = colorControlsFilter?.outputImage {
                    adjustedImage = output
                }
            }
            
            // Verifica di nuovo se l'operazione è stata cancellata
            if Task.isCancelled { return }
            
            if self.exposure != 0.0 {
                let exposureFilter = CIFilter(name: "CIExposureAdjust")
                exposureFilter?.setValue(adjustedImage, forKey: kCIInputImageKey)
                exposureFilter?.setValue(self.exposure, forKey: kCIInputEVKey)
                if let output = exposureFilter?.outputImage {
                    adjustedImage = output
                }
            }
            
            // Verifica di nuovo se l'operazione è stata cancellata
            if Task.isCancelled { return }
            
            if self.shadows != 0.0 || self.highlights != 0.0 {
                if let highlightShadowFilter = CIFilter(name: "CIHighlightShadowAdjust") {
                    highlightShadowFilter.setValue(adjustedImage, forKey: kCIInputImageKey)
                    highlightShadowFilter.setValue(self.shadows, forKey: "inputShadowAmount")
                    highlightShadowFilter.setValue(self.highlights, forKey: "inputHighlightAmount")
                    if let output = highlightShadowFilter.outputImage {
                        adjustedImage = output
                    }
                }
            }

            // Verifica finale prima di creare l'immagine
            if Task.isCancelled { return }
            
            if let cgImage = self.ciContext.createCGImage(adjustedImage, from: adjustedImage.extent) {
                var finalImage = UIImage(cgImage: cgImage, scale: baseImage.scale, orientation: baseImage.imageOrientation)
                
                // Applica la grana alle regolazioni se necessario
                if self.selectedGrainType != .none {
                    if let grainedImage = FilmGrainManager.shared.applyGrain(
                        to: finalImage,
                        type: self.selectedGrainType,
                        globalIntensity: self.grainIntensity
                    ) {
                        finalImage = grainedImage
                    }
                }
                
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    
                    // Verifica finale usando l'ID per evitare aggiornamenti da operazioni cancellate
                    if self.currentAdjustmentOperationID == operationID && !workItem.isCancelled {
                        self.currentImage = finalImage
                        self.imageView.image = finalImage
                        
                        // NON salvare stato qui - viene gestito nel drag changed dei tools
                        
                        if let _ = self.photoIdentifier, !self.isDraggingAdjustmentSlider {
                            self.saveCurrentEdits()
                        }
                    }
                }
            }
        }
        
        // Salva il riferimento all'operazione corrente
        currentAdjustmentOperation = workItem
        
        // Esegui l'operazione sulla queue dedicata
        adjustmentProcessingQueue.async(execute: workItem)
    }
    
    private func saveCurrentEdits() {
        guard let identifier = photoIdentifier else {
            print("⚠️ Nessun identificatore foto disponibile per salvare le modifiche")
            return
        }
        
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
        if shadows != 0.0 {
            adjustments["shadows"] = shadows
        }
        if highlights != 0.0 {
            adjustments["highlights"] = highlights
        }
        if filterGrain != 0.0 {
            adjustments["filterGrain"] = filterGrain
        }
        if filterFade != 0.0 {
            adjustments["filterFade"] = filterFade
        }
        if selectedGrainType != .none {
            adjustments["grainType"] = selectedGrainType.rawValue
        }
        if grainIntensity != 0.5 {
            adjustments["grainIntensity"] = grainIntensity
        }
        
        let filterName = selectedFilterIndex > 0 ? filterManager.filterName(at: selectedFilterIndex) : nil
        filterManager.saveFilterState(
            identifier: identifier,
            filterName: filterName,
            intensity: filterIntensity,
            adjustments: adjustments.isEmpty ? nil : adjustments
        )
    }
    // MARK: - Tools Bar Visibility
    /// Hides the photo edit tools bar view.
    func hideToolsBar() {
        toolsBarHostingController?.view.isHidden = true
    }

    /// Shows the photo edit tools bar view.
    func showToolsBar() {
        toolsBarHostingController?.view.isHidden = false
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
        
        guard imageViewSize.width > 0 && imageViewSize.height > 0 &&
              scrollViewSize.width > 0 && scrollViewSize.height > 0 else {
            print("⚠️ Dimensioni non valide durante lo zoom")
            return
        }
        
        let verticalPadding = imageViewSize.height < scrollViewSize.height ?
            (scrollViewSize.height - imageViewSize.height) / 2 : 0
        let horizontalPadding = imageViewSize.width < scrollViewSize.width ?
            (scrollViewSize.width - imageViewSize.width) / 2 : 0
        
        scrollView.contentInset = UIEdgeInsets(
            top: verticalPadding,
            left: horizontalPadding,
            bottom: verticalPadding,
            right: horizontalPadding
        )
        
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
    
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // Nascondi la label "Originale" se l'utente inizia a scrollare/zoomare
        if isShowingOriginal {
            hideOriginalImage()
        }
        
        let imageViewSize = imageView.frame.size
        let scrollViewSize = scrollView.bounds.size
        
        guard imageViewSize.width > 0 && imageViewSize.height > 0 else { return }
        
        let maxOffsetX = max(0, imageViewSize.width - scrollViewSize.width)
        let maxOffsetY = max(0, imageViewSize.height - scrollViewSize.height)
        
        let currentOffset = scrollView.contentOffset
        let limitedOffsetX = max(0, min(currentOffset.x, maxOffsetX))
        let limitedOffsetY = max(0, min(currentOffset.y, maxOffsetY))
        
        if abs(currentOffset.x - limitedOffsetX) > 1 || abs(currentOffset.y - limitedOffsetY) > 1 {
            scrollView.contentOffset = CGPoint(x: limitedOffsetX, y: limitedOffsetY)
        }
    }
}

// MARK: - UIImage Extension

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

// MARK: - Intensity Screen Management
    
extension PhotoEditViewController {
    private func showIntensityScreen() {
        guard selectedFilterIndex > 0 else { return }
        
        let filterName = filterManager.filterName(at: selectedFilterIndex) ?? "Filtro"
        isShowingIntensityMode = true
        
        // Nasconde la barra dei filtri
        filtersBarHostingController?.view.isHidden = true
        
        let intensityBarView = FilterIntensityBarView(
            intensity: Binding(
                get: { self.filterIntensity },
                set: { [weak self] newIntensity in
                    guard let self = self else { return }
                    self.filterIntensity = newIntensity
                    self.applyFilterWithIntensity()
                }
            ),
            filterName: filterName,
            onIntensityChanged: { [weak self] intensity in
                guard let self = self else { return }
                
                // 🧠 SMART CACHE: Registra uso intensità per apprendimento
                self.smartCache.recordIntensityUsage(intensity)
                
                self.filterIntensity = intensity
                self.applyFilterWithIntensityAdvanced()
            },
            onBack: { [weak self] in
                self?.hideIntensityScreen()
            },
            onDragChanged: { [weak self] isDragging in
                guard let self = self else { return }
                let wasDragging = self.isDraggingIntensitySlider
                self.isDraggingIntensitySlider = isDragging
                
                if isDragging {
                    self.prepareLowResImageForIntensity()
                    // Annulla il timer precedente
                    self.checkpointTimer?.invalidate()
                } else if wasDragging {
                    // Salva un checkpoint dopo un breve delay
                    self.checkpointTimer?.invalidate()
                    self.checkpointTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in
                        guard let self = self, !self.isApplyingHistoryState else { return }
                        if let filterName = self.filterManager.filterName(at: self.selectedFilterIndex) {
                            self.saveCurrentState(description: "Intensità \(filterName) modificata")
                            print("📸 Checkpoint salvato: Intensità \(filterName) modificata")
                        }
                    }
                }
            }
        )
        
        let hostingController = UIHostingController(rootView: AnyView(intensityBarView))
        self.intensityViewHostingController = hostingController
        
        hostingController.view.backgroundColor = UIColor.clear
        
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)

        // Forza l'interazione abilitata
        hostingController.view.isUserInteractionEnabled = true
        view.isUserInteractionEnabled = true

        // Porta la view in primo piano per coprire gli altri elementi
        view.bringSubviewToFront(hostingController.view)

        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16), // Allineata come la filtersbar
            hostingController.view.heightAnchor.constraint(equalToConstant: 100) // Stessa altezza della barra filtri
        ])

        print("✅ Barra intensità mostrata per: \(filterName)")
    }
    
    private func hideIntensityScreen() {
        isShowingIntensityMode = false
        isDraggingIntensitySlider = false
        
        // Assicurati di applicare il filtro ad alta qualità prima di uscire
        if selectedFilterIndex > 0 {
            applyFilterWithIntensityImmediate(lowQuality: false)
        }
        
        // Rimuove la barra dell'intensità
        intensityViewHostingController?.view.removeFromSuperview()
        intensityViewHostingController?.removeFromParent()
        intensityViewHostingController = nil
        
        // Mostra sempre la barra dei filtri quando si esce dalla barra intensità
        filtersBarHostingController?.view.isHidden = false
        
        print("✅ Barra intensità nascosta - tornato ai filtri")
    }
    
    private func createFiltersBarView() -> PhotoEditFiltersBarView {
        return PhotoEditFiltersBarView(
            selectedIndex: Binding(
                get: {
                    return self.selectedFilterIndex
                },
                set: { [weak self] newIndex in
                    guard let self = self else { return }
                    self.selectedFilterIndex = newIndex
                }
            ),
            filterIntensity: Binding(
                get: {
                    return self.filterIntensity
                },
                set: { [weak self] newIntensity in
                    guard let self = self else { return }
                    self.filterIntensity = newIntensity
                    self.applyFilterWithIntensity()
                }
            ),
            onFilterSelected: { [weak self] index in
                guard let self = self else { return }
                print("🎯 PhotoEditFiltersBarView - onFilterSelected: \(index)")

                // 🧠 SMART CACHE: Registra uso filtro per apprendimento
                self.smartCache.recordFilterUsage(index)
                
                // 📊 PERFORMANCE: Monitora cambio filtro
                let startTime = CFAbsoluteTimeGetCurrent()
                self.performanceMetrics["filter_selection_start"] = startTime

                // Forza l'aggiornamento dell'UI prima di applicare il filtro
                DispatchQueue.main.async {
                    self.selectionFeedback.selectionChanged()
                    self.selectedFilterIndex = index

                    // Forza il refresh della barra dei filtri per triggare l'animazione
                    if let hostingController = self.filtersBarHostingController {
                        hostingController.rootView = AnyView(self.createFiltersBarView())
                    }

                    self.applyFilterAdvanced(at: index)
                }
            },
            onIntensityChanged: { [weak self] intensity in
                guard let self = self else { return }
                self.filterIntensity = intensity
                self.applyFilterWithIntensity()
            },
            onDoubleTap: { [weak self] in
                guard let self = self else { return }
                self.showIntensityScreen()
            }
        )
    }
}

// MARK: - Undo/Redo Management

extension PhotoEditViewController {
    private func setupUndoRedoButtons() {
        // Container pillola
        undoRedoButton = UIView()
        undoRedoButton.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        undoRedoButton.layer.cornerRadius = 22
        undoRedoButton.layer.borderColor = UIColor.white.withAlphaComponent(0.2).cgColor
        undoRedoButton.layer.borderWidth = 1
        undoRedoButton.layer.shadowColor = UIColor.black.cgColor
        undoRedoButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        undoRedoButton.layer.shadowRadius = 8
        undoRedoButton.layer.shadowOpacity = 0.3
        undoRedoButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(undoRedoButton)
        
        // Bottone Undo
        undoButton = UIButton(type: .system)
        undoButton.setImage(UIImage(systemName: "arrow.uturn.backward")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        undoButton.tintColor = .white
        undoButton.addTarget(self, action: #selector(undoButtonTapped), for: .touchUpInside)
        undoButton.translatesAutoresizingMaskIntoConstraints = false
        undoRedoButton.addSubview(undoButton)
        
        // Separatore
        let separator = UIView()
        separator.backgroundColor = UIColor.white.withAlphaComponent(0.3)
        separator.translatesAutoresizingMaskIntoConstraints = false
        undoRedoButton.addSubview(separator)
        
        // Bottone Redo
        redoButton = UIButton(type: .system)
        redoButton.setImage(UIImage(systemName: "arrow.uturn.forward")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        redoButton.tintColor = .white
        redoButton.addTarget(self, action: #selector(redoButtonTapped), for: .touchUpInside)
        redoButton.translatesAutoresizingMaskIntoConstraints = false
        undoRedoButton.addSubview(redoButton)
        
        // Constraints
        NSLayoutConstraint.activate([
            // Container pillola
            undoRedoButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            undoRedoButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            undoRedoButton.widthAnchor.constraint(equalToConstant: 100),
            undoRedoButton.heightAnchor.constraint(equalToConstant: 44),
            
            // Bottone Undo
            undoButton.leadingAnchor.constraint(equalTo: undoRedoButton.leadingAnchor, constant: 8),
            undoButton.centerYAnchor.constraint(equalTo: undoRedoButton.centerYAnchor),
            undoButton.widthAnchor.constraint(equalToConstant: 36),
            undoButton.heightAnchor.constraint(equalToConstant: 36),
            
            // Separatore
            separator.centerXAnchor.constraint(equalTo: undoRedoButton.centerXAnchor),
            separator.centerYAnchor.constraint(equalTo: undoRedoButton.centerYAnchor),
            separator.widthAnchor.constraint(equalToConstant: 1),
            separator.heightAnchor.constraint(equalToConstant: 24),
            
            // Bottone Redo
            redoButton.trailingAnchor.constraint(equalTo: undoRedoButton.trailingAnchor, constant: -8),
            redoButton.centerYAnchor.constraint(equalTo: undoRedoButton.centerYAnchor),
            redoButton.widthAnchor.constraint(equalToConstant: 36),
            redoButton.heightAnchor.constraint(equalToConstant: 36)
        ])
        
        // Inizialmente entrambi i bottoni sono disabilitati
        updateUndoRedoButtonsState()
    }
    
    // MARK: - Undo/Redo System
    
    private func saveCurrentState(description: String) {
        // Non salvare lo stato se stiamo applicando uno stato di undo/redo
        guard !isApplyingHistoryState else { 
            print("🚫 Salvataggio stato bloccato: applicando stato undo/redo")
            return 
        }
        
        // Reset del flag di salvataggio quando vengono apportate nuove modifiche
        // (eccetto per lo stato iniziale)
        if !editHistory.isEmpty {
            hasBeenSaved = false
        }
        
        // Rimuove tutti gli stati successivi se siamo nel mezzo dello storico
        if currentHistoryIndex < editHistory.count - 1 {
            editHistory.removeSubrange((currentHistoryIndex + 1)...)
        }
        
        let currentState = EditState(
            image: currentImage,
            filterIndex: selectedFilterIndex,
            filterIntensity: filterIntensity,
            filterGrain: filterGrain,
            filterFade: filterFade,
            brightness: brightness,
            contrast: contrast,
            saturation: saturation,
            exposure: exposure,
            shadows: shadows,
            highlights: highlights,
            selectedGrainType: selectedGrainType,
            grainIntensity: grainIntensity,
            description: description
        )
        
        editHistory.append(currentState)
        currentHistoryIndex = editHistory.count - 1
        
        // Limita la cronologia a 20 stati per evitare problemi di memoria
        if editHistory.count > 20 {
            editHistory.removeFirst()
            currentHistoryIndex = editHistory.count - 1
        }
        
        updateUndoRedoButtonsState()
        print("💾 Stato salvato: \(description) - Indice: \(currentHistoryIndex), Filtro: \(selectedFilterIndex), Luminosità: \(brightness)")
    }
    
    private func updateUndoRedoButtonsState() {
        let canUndo = currentHistoryIndex > 0
        let canRedo = currentHistoryIndex < editHistory.count - 1
        
        undoButton.isEnabled = canUndo
        redoButton.isEnabled = canRedo
        
        undoButton.tintColor = canUndo ? .white : .white.withAlphaComponent(0.3)
        redoButton.tintColor = canRedo ? .white : .white.withAlphaComponent(0.3)
        
        print("🔄 Undo/Redo state - Undo: \(canUndo), Redo: \(canRedo), Index: \(currentHistoryIndex)/\(editHistory.count)")
    }
    
    @objc private func undoButtonTapped() {
        guard currentHistoryIndex > 0 else { return }
        
        currentHistoryIndex -= 1
        let previousState = editHistory[currentHistoryIndex]
        
        // Applica lo stato precedente
        applyEditState(previousState)
        
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        print("⬅️ Undo applicato: \(previousState.description)")
    }
    
    @objc private func redoButtonTapped() {
        guard currentHistoryIndex < editHistory.count - 1 else { return }
        
        currentHistoryIndex += 1
        let nextState = editHistory[currentHistoryIndex]
        
        // Applica lo stato successivo
        applyEditState(nextState)
        
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        print("➡️ Redo applicato: \(nextState.description)")
    }
    
    @objc private func grainButtonTapped() {
        print("Grain button tapped - enabling grain mode")
        isShowingGrainMode = !isShowingGrainMode
        
        if isShowingGrainMode {
            // Attiva modalità grana
            grainButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.8) // Più visibile quando attivo
            showGrainIndicators()
            showGrainIntensityLabel()
            showGrainModeHint()
        } else {
            // Disattiva modalità grana
            grainButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
            hideGrainIndicators()
            hideGrainIntensityLabel()
            hideGrainModeHint()
        }
    }
    
    private func showGrainModeHint() {
        // Mostra un hint che spiega come usare la modalità grana
        let hintLabel = UILabel()
        hintLabel.text = "Scorri orizzontalmente per cambiare tipo • Verticalmente per intensità"
        hintLabel.textColor = MOYAColors.mainText
        hintLabel.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.95)
        hintLabel.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        hintLabel.textAlignment = .center
        hintLabel.layer.cornerRadius = 14
        hintLabel.clipsToBounds = true
        hintLabel.numberOfLines = 2
        hintLabel.tag = 999 // Tag per identificare il label
        
        // Bordo più scuro stile MOYA
        hintLabel.layer.borderWidth = 2
        hintLabel.layer.borderColor = MOYAColors.uiElements.cgColor
        
        // Ombra più marcata stile MOYA
        hintLabel.layer.shadowColor = MOYAColors.mainText.cgColor
        hintLabel.layer.shadowOffset = CGSize(width: 0, height: 4)
        hintLabel.layer.shadowRadius = 8
        hintLabel.layer.shadowOpacity = 0.3
        
        view.addSubview(hintLabel)
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            hintLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hintLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -25),
            hintLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 20),
            hintLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20),
            hintLabel.heightAnchor.constraint(equalToConstant: 60)
        ])
        
        // Animazione di fade in elegante
        hintLabel.alpha = 0
        hintLabel.transform = CGAffineTransform(translationX: 0, y: 20)
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [.curveEaseOut], animations: {
            hintLabel.alpha = 1
            hintLabel.transform = .identity
        })
        
        // Auto-hide dopo 4 secondi (più tempo per leggere)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
            self.hideGrainModeHint()
        }
    }
    
    private func hideGrainModeHint() {
        if let hintLabel = view.viewWithTag(999) {
            UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [.curveEaseIn], animations: {
                hintLabel.alpha = 0
                hintLabel.transform = CGAffineTransform(translationX: 0, y: 20)
            }) { _ in
                hintLabel.removeFromSuperview()
            }
        }
    }
    
    private func showGrainTypeIndicator() {
        // Rimuove il precedente indicatore se presente
        if let existingIndicator = view.viewWithTag(888) {
            existingIndicator.removeFromSuperview()
        }
        
        let indicator = UIView()
        indicator.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        indicator.layer.cornerRadius = 12
        indicator.tag = 888
        
        let iconImageView = UIImageView()
        iconImageView.image = UIImage(systemName: selectedGrainType.iconName)
        iconImageView.tintColor = .white
        iconImageView.contentMode = .scaleAspectFit
        
        let titleLabel = UILabel()
        titleLabel.text = selectedGrainType.displayName
        titleLabel.textColor = .white
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        titleLabel.textAlignment = .center
        
        let descriptionLabel = UILabel()
        descriptionLabel.text = selectedGrainType.description
        descriptionLabel.textColor = .white.withAlphaComponent(0.8)
        descriptionLabel.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        descriptionLabel.textAlignment = .center
        descriptionLabel.numberOfLines = 2
        
        indicator.addSubview(iconImageView)
        indicator.addSubview(titleLabel)
        indicator.addSubview(descriptionLabel)
        view.addSubview(indicator)
        
        // Layout
        indicator.translatesAutoresizingMaskIntoConstraints = false
        iconImageView.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        descriptionLabel.translatesAutoresizingMaskIntoConstraints = false
        
        NSLayoutConstraint.activate([
            // Indicator
            indicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            indicator.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            indicator.widthAnchor.constraint(equalToConstant: 280),
            indicator.heightAnchor.constraint(equalToConstant: 120),
            
            // Icon
            iconImageView.topAnchor.constraint(equalTo: indicator.topAnchor, constant: 16),
            iconImageView.centerXAnchor.constraint(equalTo: indicator.centerXAnchor),
            iconImageView.widthAnchor.constraint(equalToConstant: 24),
            iconImageView.heightAnchor.constraint(equalToConstant: 24),
            
            // Title
            titleLabel.topAnchor.constraint(equalTo: iconImageView.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: indicator.leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: indicator.trailingAnchor, constant: -16),
            
            // Description
            descriptionLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 4),
            descriptionLabel.leadingAnchor.constraint(equalTo: indicator.leadingAnchor, constant: 16),
            descriptionLabel.trailingAnchor.constraint(equalTo: indicator.trailingAnchor, constant: -16),
            descriptionLabel.bottomAnchor.constraint(lessThanOrEqualTo: indicator.bottomAnchor, constant: -16)
        ])
        
        // Animazione di fade in
        indicator.alpha = 0
        indicator.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        
        UIView.animate(withDuration: 0.3, animations: {
            indicator.alpha = 1
            indicator.transform = .identity
        })
        
        // Auto-hide dopo 2 secondi
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            UIView.animate(withDuration: 0.3, animations: {
                indicator.alpha = 0
                indicator.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
            }) { _ in
                indicator.removeFromSuperview()
            }
        }
    }
    
    private func applyEditState(_ state: EditState) {
        isApplyingHistoryState = true
        
        print("🔄 Applicando stato: \(state.description)")
        print("   - Filtro: \(state.filterIndex), Intensità: \(state.filterIntensity)")
        print("   - Grana: \(state.filterGrain), Fade: \(state.filterFade)")
        print("   - Luminosità: \(state.brightness), Contrasto: \(state.contrast)")
        
        // Aggiorna l'immagine PRIMA di cambiare i valori per evitare doppia applicazione
        currentImage = state.image
        imageView.image = state.image
        
        // Aggiorna i valori dei filtri
        selectedFilterIndex = state.filterIndex
        filterIntensity = state.filterIntensity
        filterGrain = state.filterGrain
        filterFade = state.filterFade
        
        // Aggiorna i valori degli strumenti SENZA applicare regolazioni automatiche
        // perché l'immagine è già quella finale dallo stato salvato
        brightness = state.brightness
        contrast = state.contrast
        saturation = state.saturation
        exposure = state.exposure
        shadows = state.shadows
        highlights = state.highlights
        
        // Aggiorna i valori della grana
        selectedGrainType = state.selectedGrainType
        grainIntensity = state.grainIntensity
        
        // Aggiorna anche l'immagine filtrata se necessario
        if selectedFilterIndex > 0 {
            // L'immagine current è già quella finale con filtro + regolazioni applicati
            // Quindi dobbiamo ricostruire la filteredImage dal filtro base
            if let filterName = filterManager.filterName(at: selectedFilterIndex) {
                if let baseFiltered = filterManager.applyFilterWithIntensity(
                    named: filterName, 
                    to: originalImage, 
                    intensity: filterIntensity,
                    grain: filterGrain,
                    fade: filterFade
                ) {
                    filteredImage = baseFiltered
                }
            }
        } else {
            filteredImage = nil
        }
        
        // Aggiorna l'UI
        updateUndoRedoButtonsState()
        
        // Aggiorna l'UI delle barre se necessario
        if let hostingController = filtersBarHostingController {
            hostingController.rootView = AnyView(createFiltersBarView())
        }
        
        // Per la barra degli strumenti, ricreiamola per assicurare che i binding siano aggiornati
        if currentEditMode == .tools && toolsBarHostingController != nil {
            // Rimuovi la barra esistente
            toolsBarHostingController?.view.removeFromSuperview()
            toolsBarHostingController?.removeFromParent()
            toolsBarHostingController = nil
            
            // Ricrea la barra con i nuovi valori
            setupToolsBar()
        }
        
        // Aggiorna l'UI della grana se necessario
        if currentEditMode == .grain {
            // La modalità grana ora usa pallini e gesture direttamente
            // Non c'è più bisogno di ricreare componenti
            print("🔄 Modalità grana: nessun aggiornamento necessario")
        }
        
        print("🔄 Stato applicato: i valori dei tools sono ora aggiornati")
        print("   - Luminosità: \(brightness)")
        print("   - Contrasto: \(contrast)")
        print("   - Saturazione: \(saturation)")
        print("   - Esposizione: \(exposure)")
        print("   - Ombre: \(shadows)")
        print("   - Luci: \(highlights)")
        
        isApplyingHistoryState = false
    }
    
    // MARK: - Grain Indicators
    
    private func showGrainIndicators() {
        hideGrainIndicators() // Rimuovi eventuali indicatori esistenti
        
        let container = UIView()
        container.backgroundColor = UIColor.clear
        view.addSubview(container)
        grainIndicatorsContainer = container
        
        container.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            container.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            container.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -50), // Sopra la barra orizzontale
            container.heightAnchor.constraint(equalToConstant: 16),
            container.widthAnchor.constraint(equalToConstant: CGFloat(FilmGrainType.allCases.count * 24))
        ])
        
        // Crea i pallini per ogni tipo di grana
        grainIndicators.removeAll()
        for (index, grainType) in FilmGrainType.allCases.enumerated() {
            let indicator = UIView()
            
            // Colori MOYA più scuri per i pallini
            if grainType == selectedGrainType {
                indicator.backgroundColor = MOYAColors.uiElements // Marrone scuro per la selezione
            } else {
                indicator.backgroundColor = MOYAColors.mainText.withAlphaComponent(0.4) // Nero/grigio scuro per gli altri
            }
            
            indicator.layer.cornerRadius = 6
            
            // Bordo più scuro e visibile
            indicator.layer.borderWidth = 2
            indicator.layer.borderColor = MOYAColors.mainText.withAlphaComponent(0.6).cgColor
            
            // Ombra stile MOYA
            indicator.layer.shadowColor = MOYAColors.mainText.cgColor
            indicator.layer.shadowOffset = CGSize(width: 0, height: 1)
            indicator.layer.shadowRadius = 3
            indicator.layer.shadowOpacity = 0.15
            
            container.addSubview(indicator)
            grainIndicators.append(indicator)
            
            indicator.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                indicator.widthAnchor.constraint(equalToConstant: 12),
                indicator.heightAnchor.constraint(equalToConstant: 12),
                indicator.centerYAnchor.constraint(equalTo: container.centerYAnchor),
                indicator.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: CGFloat(index * 24))
            ])
        }
        
        // Animazione di fade in elegante
        container.alpha = 0
        container.transform = CGAffineTransform(translationX: 0, y: 10)
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [.curveEaseOut], animations: {
            container.alpha = 1
            container.transform = .identity
        })
    }
    
    private func hideGrainIndicators() {
        guard let container = grainIndicatorsContainer else { return }
        
        UIView.animate(withDuration: 0.3, animations: {
            container.alpha = 0
        }) { _ in
            container.removeFromSuperview()
            self.grainIndicatorsContainer = nil
            self.grainIndicators.removeAll()
        }
    }
    
    private func updateGrainIndicators() {
        for (index, indicator) in grainIndicators.enumerated() {
            let grainType = FilmGrainType.allCases[index]
            let isSelected = grainType == selectedGrainType
            
            UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.5, options: [.curveEaseOut], animations: {
                if isSelected {
                    indicator.backgroundColor = MOYAColors.uiElements // Marrone scuro per la selezione
                    indicator.transform = CGAffineTransform(scaleX: 1.2, y: 1.2)
                    indicator.layer.borderColor = MOYAColors.mainText.cgColor
                } else {
                    indicator.backgroundColor = MOYAColors.mainText.withAlphaComponent(0.4) // Nero/grigio scuro
                    indicator.transform = .identity
                    indicator.layer.borderColor = MOYAColors.mainText.withAlphaComponent(0.6).cgColor
                }
            })
        }
    }
    
    private func showGrainIntensityLabel() {
        hideGrainIntensityLabel() // Rimuovi eventuali label esistenti
        
        let label = UILabel()
        
        // Mostra "No Grain" se il tipo è .none, altrimenti mostra l'intensità
        if selectedGrainType == .none {
            label.text = "No Grain"
            label.textColor = MOYAColors.mainText
        } else {
            label.text = "Intensità: \(Int(grainIntensity * 100))%"
            label.textColor = MOYAColors.mainText
        }
        
        label.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.95)
        label.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        label.textAlignment = .center
        label.layer.cornerRadius = 14
        label.clipsToBounds = true
        label.numberOfLines = 1
        
        // Bordo più scuro nello stile MOYA
        label.layer.borderWidth = 1.5
        label.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.8).cgColor
        
        // Ombra leggera
        label.layer.shadowColor = MOYAColors.mainText.cgColor
        label.layer.shadowOffset = CGSize(width: 0, height: 2)
        label.layer.shadowRadius = 4
        label.layer.shadowOpacity = 0.1
        
        view.addSubview(label)
        grainIntensityLabel = label
        
        label.translatesAutoresizingMaskIntoConstraints = false
        
        // Posizionamento intelligente: sopra ai pallini se presenti, altrimenti sopra al carosello
        if let indicatorsContainer = grainIndicatorsContainer {
            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                label.bottomAnchor.constraint(equalTo: indicatorsContainer.topAnchor, constant: -15),
                label.heightAnchor.constraint(equalToConstant: 36),
                label.widthAnchor.constraint(equalToConstant: 140)
            ])
        } else {
            NSLayoutConstraint.activate([
                label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                label.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -85), // Sopra i pallini quando non presenti
                label.heightAnchor.constraint(equalToConstant: 36),
                label.widthAnchor.constraint(equalToConstant: 140)
            ])
        }
        
        // Animazione di fade in elegante
        label.alpha = 0
        label.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [.curveEaseOut], animations: {
            label.alpha = 1
            label.transform = .identity
        })
    }
    
    private func hideGrainIntensityLabel() {
        guard let label = grainIntensityLabel else { return }
        
        UIView.animate(withDuration: 0.3, animations: {
            label.alpha = 0
        }) { _ in
            label.removeFromSuperview()
            self.grainIntensityLabel = nil
        }
    }
    
    private func updateGrainIntensityLabel() {
        guard let label = grainIntensityLabel else { return }
        
        // Aggiorna il testo e il colore in base al tipo di grana
        if selectedGrainType == .none {
            label.text = "No Grain"
            label.textColor = MOYAColors.mainText
        } else {
            label.text = "Intensità: \(Int(grainIntensity * 100))%"
            label.textColor = MOYAColors.mainText
        }
        
        // Animazione di pulsazione elegante per indicare il cambiamento
        UIView.animate(withDuration: 0.15, animations: {
            label.transform = CGAffineTransform(scaleX: 1.05, y: 1.05)
        }) { _ in
            UIView.animate(withDuration: 0.15) {
                label.transform = .identity
            }
        }
    }
}

// MARK: - Advanced Systems Debug & Cleanup

extension PhotoEditViewController {
    
    /// Stampa report completo di tutti i sistemi avanzati
    func printAdvancedSystemsReport() {
        print("🚀 ADVANCED SYSTEMS REPORT:")
        
        // Smart Cache
        smartCache.printAnalytics()
        
        // Memory Manager
        memoryManager.printMemoryReport()
        
        // Preloader Cache
        preloader?.printCacheReport()
        
        // Performance Metrics
        print("📊 PERFORMANCE METRICS:")
        for (metric, value) in performanceMetrics {
            if metric.contains("time") {
                print("   ⏱️ \(metric): \(String(format: "%.2f", value))ms")
            } else {
                print("   📈 \(metric): \(value)")
            }
        }
        
        // Metal GPU Status
        if metalGPU != nil {
            print("🔥 METAL GPU: ✅ Disponibile e attivo")
        } else {
            print("⚠️ METAL GPU: ❌ Non disponibile")
        }
    }
}
