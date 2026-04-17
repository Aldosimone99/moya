import UIKit
import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import MobileCoreServices
import Foundation
import MetalKit

class PhotoEditViewController: UIViewController {
    
    // MARK: - Properties
    
    private var originalImage: UIImage
    private var currentImage: UIImage
    private var imageView: UIImageView!
    private var applyButton: UIButton!
    private var cancelButton: UIButton!
    private var smartVintageButton: UIButton!
    private var effectsToolsButton: UIButton!
    private var grainButton: UIButton!
    private var modeButtons: [UIButton] = []
    private var editModeSegmentedControl: UISegmentedControl!
    private var filtersBarHostingController: UIHostingController<AnyView>?
    private var toolsBarHostingController: UIHostingController<AnyView>?
    private var effectsToolsBarHostingController: UIHostingController<AnyView>?
    
    // MARK: - Old Grain System (DEPRECATED) - Removed
    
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
    
    // Traccia se la foto corrente è stata sbloccata tramite pubblicità
    private var isCurrentPhotoUnlocked: Bool = false
    
    // Timer di debouncing
    private var adjustmentTimer: Timer?
    
    // Sistema di cancellazione per operazioni asincrone
    private var currentFilterOperation: DispatchWorkItem?
    private var currentAdjustmentOperation: DispatchWorkItem?
    
    // ID per tracciare le operazioni correnti
    private var currentFilterOperationID = UUID()
    private var currentAdjustmentOperationID = UUID()
    
    // Queue seriali per evitare race conditions
    private let filterProcessingQueue = DispatchQueue(label: "com.simplecamera.filterProcessing", qos: .userInteractive)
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
    
    // MARK: - Old Grain System Properties (DEPRECATED) - Removed
    // The old grain system has been removed. Use filmGrainIntensity and filmGrainSize instead.
    
    // MARK: - New Film Grain System (VSCO-style)
    
    /// Nuove proprietà per il sistema Film Grain VSCO con controlli Intensità e Dimensione
    private var filmGrainIntensity: CGFloat = 0.0
    private var filmGrainSize: CGFloat = 1.0
    private var isFilmGrainControlsVisible = false
    private var filmGrainControlsHostingController: UIHostingController<FilmGrainControlsViewWrapper>?
    
    // Proprietà per l'effetto blur vintage
    private var blurButton: UIButton!
    private var blurIntensity: CGFloat = 0.0
    private var isShowingBlurMode = false
    private var blurIntensityBarHostingController: UIHostingController<BlurIntensityBarView>?
    private var isBlurIntensityBarVisible = false
    private var filterAIIntensityBarHostingController: UIHostingController<FilterAIIntensityBarView>?
    private var isFilterAIIntensityBarVisible = false
    private var exposureIntensityBarHostingController: UIHostingController<ExposureIntensityBarView>?
    private var isExposureIntensityBarVisible = false
    private var highlightsIntensityBarHostingController: UIHostingController<HighlightsIntensityBarView>?
    private var isHighlightsIntensityBarVisible = false
    private var isEffectsToolsBarVisible = false
    
    // Pillola unificata per grana e blur
    private var effectsPillContainer: UIView!
    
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
    var filterGrain: CGFloat = 0.0
    var filterFade: CGFloat = 0.0
    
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
    
    // Add property for tracking low-quality preview mode
    private var isLowQualityPreviewMode = false
    
    // Add property to cache the base image for faster adjustments
    private var baseImageForAdjustment: CIImage?
    
    // Add property to store original image orientation
    private var originalImageOrientation: UIImage.Orientation = .up
    
    // Add more properties for optimization
    private var processingQueue = DispatchQueue(label: "com.editPhoto.processingQueue", qos: .userInteractive)
    private var isCurrentlyProcessing = false
    
    // CRASH FIX: Aggiunti per prevenire crash su iPhone 13
    private var isFilterOperationInProgress = false
    private let filterOperationLock = NSLock()
    private var lastFilterSelectionTime: TimeInterval = 0
    
    // Proprietà per il ridimensionamento intelligente
    private var isImageResizedForEditing = false
    private var editingScale: CGFloat = 1.0

    // Smart vintage look basato su analisi on-device
    private var smartVintageEnabled = false
    private var filterAIIntensity: CGFloat = 0.0
    private var smartVintageLook = SmartVintageLook.neutral
    private var hasLoadedSmartVintageLook = false

    // Layout condiviso per barre flottanti e pannelli regolazione
    private let floatingSelectionBarBottomInset: CGFloat = -2
    private let floatingSelectionBarHeight: CGFloat = 168
    private let floatingAdjustmentPanelBottomInset: CGFloat = -6
    private let floatingAdjustmentPanelHeight: CGFloat = 168
    
    // Constraint di bottom dell'imageView
    private var imageViewBottomConstraint: NSLayoutConstraint!
    
    // Proprietà per tracciare se l'immagine è stata salvata
    private var hasBeenSaved = false
    
    // Haptic feedback generators
    private let selectionFeedback = UISelectionFeedbackGenerator()
    private let notificationFeedback = UINotificationFeedbackGenerator()

    
    // Riferimento per l'alert controller corrente
    private var currentAlertController: UIViewController?
    
    // Proprietà per il long press per vedere l'originale
    private var isShowingOriginal = false
    private var originalPreviewLabel: UILabel?

    // MARK: - Initialization

    init(image: UIImage) {
        // DEBUG: Log delle informazioni dell'immagine in ingresso
        print("🔍 DEBUG PhotoEditViewController.init:")
        print("   📷 Image size: \(image.size)")
        print("   🔄 Image orientation: \(image.imageOrientation.rawValue)")
        print("   💾 Estimated memory: \(Int(image.size.width * image.size.height * 4 / 1024 / 1024))MB")
        
        // SMART RESIZE: Ottimizza le immagini grandi per editing fluido
        let originalPixels = image.size.width * image.size.height
        let maxEditingPixels: CGFloat = 2048 * 1536 // ~3MP per editing fluido (ottimizzato per ProRAW)
        
        let scaledImage: UIImage
        if originalPixels > maxEditingPixels {
            // Calcola la scala per ridurre a dimensioni gestibili
            let scale = sqrt(maxEditingPixels / originalPixels)
            let targetSize = CGSize(
                width: image.size.width * scale,
                height: image.size.height * scale
            )
            
            print("🔧 RESIZE: Immagine troppo grande (\(Int(originalPixels/1000000))MP), ridimensionamento per editing fluido")
            print("   🎯 Target size: \(targetSize)")
            print("   📉 Scale factor: \(String(format: "%.2f", scale))")
            
            scaledImage = image.resized(to: targetSize) ?? image
            
            print("📐 Immagine ridimensionata per editing: \(scaledImage.size)")
            print("💾 Memoria stimata (editing): \(Int(scaledImage.size.width * scaledImage.size.height * 4 / 1024 / 1024))MB")
        } else {
            scaledImage = image
            print("📐 Immagine mantenuta alla risoluzione originale: \(image.size)")
            print("💾 Memoria stimata: \(Int(image.size.width * image.size.height * 4 / 1024 / 1024))MB")
        }
        
        // IMPORTANTE: Mantieni SEMPRE l'originale intatta per il salvataggio finale
        self.originalImage = image  // Originale completa (anche 48MP)
        self.currentImage = scaledImage  // Versione ottimizzata per editing
        
        // Traccia se è stato applicato il ridimensionamento
        self.isImageResizedForEditing = (originalPixels > maxEditingPixels)
        if self.isImageResizedForEditing {
            self.editingScale = sqrt(maxEditingPixels / originalPixels)
            print("⚡ SMART RESIZE: Attivato (scale: \(String(format: "%.2f", self.editingScale)))")
            print("🧹 CLEAN STATE: currentImage è una versione pulita ridimensionata")
        } else {
            print("🧹 CLEAN STATE: currentImage è l'originale pulita")
        }
        
        super.init(nibName: nil, bundle: nil)
        
        self.originalImageOrientation = scaledImage.imageOrientation
        
        // Inizializza CIImage per GPU performance
        self.originalCIImage = CIImage(image: scaledImage)
        self.currentCIImage = self.originalCIImage
        
        if let cgImage = scaledImage.cgImage {
            self.baseImageForAdjustment = CIImage(cgImage: cgImage)
        }
        
        // Inizializza preloader GPU per cache ottimizzata
        self.preloader = PhotoEditPreloader(image: scaledImage)
        
        print("✅ PhotoEditViewController inizializzato con immagine ottimizzata")
        
        // Rimuovo temporaneamente per evitare crash - sarà chiamato in viewDidLoad
        // checkForSavedEdits()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {

        NotificationCenter.default.removeObserver(self)
        // Cancella tutte le operazioni in corso
        cancelAllOperations()
        
        adjustmentTimer?.invalidate()
        
        // CRASH FIX: Pulisci gli stati delle operazioni
        filterOperationLock.lock()
        isFilterOperationInProgress = false
        isCurrentlyProcessing = false
        filterOperationLock.unlock()
        
        performFinalCleanup()
        print("🗑️ PhotoEditViewController: Cleanup completo")
    }
    
    convenience init(image: UIImage, identifier: String?) {
        // 🔧 FIX: Carica prima l'immagine originale se esiste
        var imageToUse = image
        if let id = identifier {
            if let originalImageFromDisk = Self.loadOriginalImageStatic(withIdentifier: id) {
                print("🔍 DEBUG: Costruttore - trovata immagine ORIGINALE su disco per ID \(id)")
                print("🔍 DEBUG: Sostituendo immagine modificata (\(image.size)) con originale (\(originalImageFromDisk.size))")
                imageToUse = originalImageFromDisk
            } else {
                print("🔍 DEBUG: Costruttore - nessuna immagine originale trovata per ID \(id), uso quella ricevuta")
            }
        }
        
        self.init(image: imageToUse)
        if let id = identifier {
            self.photoIdentifier = id
            print("📷 PhotoEditViewController inizializzato con identificatore: \(id)")
            
            // Precarica i parametri per verificare se ci sono modifiche da mostrare
            let (filterIndex, _, adjustments) = filterManager.loadFilterState(identifier: id)
            if filterIndex > 0 || adjustments != nil {
                print("✅ Foto ha modifiche precedenti che verranno caricate (filtro: \(filterIndex))")
            }
        } else {
            self.photoIdentifier = UUID().uuidString
            print("📷 PhotoEditViewController inizializzato con nuovo identificatore: \(self.photoIdentifier!)")
        }
    }
    
    // MARK: - Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        // Pulisce i timestamp di sblocco scaduti
        GlobalPremiumUnlockManager.cleanupExpiredUnlocks()
        
        // Controlla se l'accesso premium globale tramite pubblicità è ancora valido (3 minuti)
        self.isCurrentPhotoUnlocked = GlobalPremiumUnlockManager.isPremiumUnlockedGlobally()
        
        debugEditedPhotos()
        
        // SMART RESIZE: Mostra info se l'immagine è stata ottimizzata
        if isImageResizedForEditing {
            print("⚡ SMART RESIZE ATTIVO:")
            print("   📷 Risoluzione originale: \(originalImage.size) (\(Int(originalImage.size.width * originalImage.size.height / 1000000))MP)")
            print("   🎯 Risoluzione editing: \(currentImage.size) (\(Int(currentImage.size.width * currentImage.size.height / 1000000))MP)")
            print("   📉 Fattore scala: \(String(format: "%.2f", editingScale))")
            print("   💾 Riduzione memoria: \(Int((1 - editingScale * editingScale) * 100))%")
            print("   💡 Il salvataggio finale userà la risoluzione originale completa")
        }
        
        setupUI()
        
        // 🚀 INIZIALIZZAZIONE SISTEMI AVANZATI
        initializeAdvancedSystems()
        
        // ⚠️ IMPORTANTE: Carica le modifiche salvate DOPO aver configurato l'UI
        if let identifier = self.photoIdentifier {
            print("🔍 viewDidLoad: Caricamento modifiche per ID - \(identifier)")
            checkForSavedEdits()
        } else {
            print("⚠️ viewDidLoad: Nessun ID foto - creazione nuovo identificatore")
            self.photoIdentifier = UUID().uuidString
        }
        
        // Inizializza preloader GPU in background
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            self.preloader?.startPreloading(
                progress: { progress in
                    print("📦 GPU Preloader progress: \(Int(progress * 100))%")
                },
                completion: {
                    print("✅ GPU Preloader completato!")
                    
                    // Avvia background processing intelligente solo per foto nuove
                    // (non per foto con modifiche già salvate per evitare conflitti di cache)
                    let hasSavedEdits = self.selectedFilterIndex > 0 || 
                                       self.brightness != 0.0 || 
                                       self.contrast != 1.0 || 
                                       self.saturation != 1.0
                    
                    if !hasSavedEdits, 
                       let originalCIImage = self.originalCIImage,
                       let preloader = self.preloader {
                        self.backgroundProcessor.startIntelligentPreprocessing(for: originalCIImage, preloader: preloader)
                        print("🚀 Background processing avviato per foto nuova")
                    } else {
                        print("⚠️ Background processing disabilitato per foto con modifiche salvate")
                    }
                }
            )
        }
        
        // Crea automaticamente la barra dei filtri all'avvio
        updateUIForCurrentMode()
        // Old grain system notification observers removed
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
        
        // Riconfigura il frame dello scrollView e dell'immagine se necessario
        if let image = imageView?.image, scrollView != nil {
            let imageSize = image.size
            
            // Ricalcola il riquadro per l'immagine
            let aspect = imageSize.width / imageSize.height
            let safeTop = view.safeAreaInsets.top
            let safeBottom = view.safeAreaInsets.bottom
            
            let topReserved: CGFloat = safeTop + 6 + 50 + 6
            let hasFiltersBar = (filtersBarHostingController != nil)
            let bottomReserved: CGFloat = safeBottom + 16 + (hasFiltersBar ? 100 : 0)
            
            let availableH = max(0, view.bounds.height - topReserved - bottomReserved)
            let availableW = max(0, view.bounds.width - 24)
            
            var imageW: CGFloat
            var imageH: CGFloat
            if availableW / aspect <= availableH {
                imageW = availableW
                imageH = availableW / aspect
            } else {
                imageH = availableH
                imageW = availableH * aspect
            }
            
            let imageX = (view.bounds.width - imageW) / 2
            let imageY = topReserved + (availableH - imageH) / 2
            let newScrollFrame = CGRect(x: imageX, y: imageY, width: imageW, height: imageH)
            
            // Aggiorna il frame dello scrollView solo se è cambiato
            if !scrollView.frame.equalTo(newScrollFrame) {
                // Salva il vecchio stato di zoom
                let wasAtMinimum = abs(scrollView.zoomScale - scrollView.minimumZoomScale) < 0.01
                
                // Aggiorna il frame dello scrollView
                scrollView.frame = newScrollFrame
                imageView.frame = CGRect(x: 0, y: 0, width: imageW, height: imageH)
                
                // Ricalcola gli zoom scale
                let widthScale = imageW / imageSize.width
                let heightScale = imageH / imageSize.height
                let minScale = min(widthScale, heightScale)
                let maxScale = max(3.0, minScale * 3.0)
                
                scrollView.minimumZoomScale = minScale
                scrollView.maximumZoomScale = maxScale
                
                // Se eravamo al minimo zoom, torna al nuovo minimo 
                if wasAtMinimum {
                    scrollView.zoomScale = minScale
                    scrollView.contentSize = CGSize(width: imageW, height: imageH)
                    scrollView.contentInset = .zero
                    scrollView.contentOffset = .zero
                }
                
                print("📐 Layout cambiato - ScrollView aggiornato a: \(newScrollFrame)")
            }
        }
        
        // Old Metal preview removed
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        // Assicurati che la UI dei filtri sia sincronizzata solo se necessario
        // Evita chiamate inutili che potrebbero causare flash
        if filtersBarHostingController != nil && currentEditMode == .filters {
            // Solo se la barra non è già visibile correttamente
            let barView = filtersBarHostingController?.view
            let needsUpdate = barView?.isHidden == true || barView?.alpha != 1.0 || barView?.superview == nil
            
            if needsUpdate {
                print("🔄 viewDidAppear: Aggiornamento UI filtri necessario")
                updateUIForCurrentMode()
            } else {
                print("✅ viewDidAppear: UI filtri già configurata correttamente")
            }
        }

        // DEBUG: Controlla stato immagini
        print("🔍 DEBUG viewDidAppear:")
        print("   📷 Original image: \(originalImage.size), orientation: \(originalImage.imageOrientation.rawValue)")
        print("   🎯 Current image: \(currentImage.size), orientation: \(currentImage.imageOrientation.rawValue)")
        print("   🖼️ ImageView frame: \(imageView?.frame ?? CGRect.zero)")
        print("   🎛️ ImageView image: \(imageView?.image != nil ? "✅ Presente" : "❌ Mancante")")

        // Mostra sempre l'immagine corrente (modificata se esiste, altrimenti originale)
        self.imageView.image = self.currentImage
        
        // FORZA aggiornamento visuale
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.imageView.image = self.currentImage
            self.imageView.setNeedsDisplay()
            self.scrollView.setNeedsLayout()
            self.view.setNeedsLayout()
            
            // IMPORTANTE: Verifica e forza l'aggiornamento della UI per foto modificate
            if self.selectedFilterIndex > 0 {
                print("🔄 VIEWDIDAPPEAR: Filtro \(self.selectedFilterIndex) rilevato, forzando aggiornamento UI")
                
                // Se non esiste la barra filtri, creala
                if self.filtersBarHostingController == nil {
                    print("🔧 Creando barra filtri in viewDidAppear")
                    self.setupFiltersBarWithManager()
                }
                
                // Poi aggiorna la selezione dopo un piccolo delay
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    if self.filtersBarHostingController != nil {
                        print("🎯 Aggiornamento finale UI filtri in viewDidAppear per indice: \(self.selectedFilterIndex)")
                        self.refreshFiltersBarUI()
                    }
                }
            } else if self.filtersBarHostingController != nil {
                // Anche per il filtro "Normale", assicurati che la UI sia corretta
                print("🔄 Aggiornamento UI per filtro Normale")
                self.refreshFiltersBarUI()
            }
        }
        
        print("🎯 Interfaccia pronta - immagine corrente mostrata")
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        // Cancella tutte le operazioni in corso quando il controller sta per scomparire
        cancelAllOperations()
        
        // Reset zoom al minimo quando usciamo dalla vista
        if scrollView != nil && scrollView.zoomScale != scrollView.minimumZoomScale {
            scrollView.setZoomScale(scrollView.minimumZoomScale, animated: false)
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
        guard let identifier = self.photoIdentifier else {
            print("❌ checkForSavedEdits: Nessun identificatore foto")
            return
        }
        
        print("🔍 ===== checkForSavedEdits INIZIO =====")
        print("🔍 checkForSavedEdits per identifier: \(identifier)")
        
        // 1. CARICA L'IMMAGINE ORIGINALE DAL DISCO (se esiste e non l'abbiamo già caricata)
        // Se abbiamo già caricato l'originale nel costruttore, saltiamo questo step
        print("🔍 DEBUG: Controllo se devo ricaricare l'immagine originale...")
        
        // 2. CARICA I PARAMETRI SALVATI
        print("🔍 Caricamento parametri salvati...")
        let (filterIndex, _, adjustments) = filterManager.loadFilterState(identifier: identifier)
        
        var hasModifications = false
        
        // 3. CARICA FILTRO
        if filterIndex > 0 {
            print("🎯 Filtro trovato: indice \(filterIndex)")
            self.selectedFilterIndex = filterIndex
            hasModifications = true
            print("✅ selectedFilterIndex aggiornato a: \(self.selectedFilterIndex)")
        } else {
            print("ℹ️ Nessun filtro salvato (indice: \(filterIndex))")
        }
        
        // 4. CARICA REGOLAZIONI
        if let adjustments = adjustments {
            print("🔧 Regolazioni trovate: \(adjustments.count) parametri")
            self.brightness = adjustments["brightness"] as? CGFloat ?? 0.0
            self.contrast = adjustments["contrast"] as? CGFloat ?? 1.0
            self.saturation = adjustments["saturation"] as? CGFloat ?? 1.0
            self.exposure = adjustments["exposure"] as? CGFloat ?? 0.0
            self.shadows = adjustments["shadows"] as? CGFloat ?? 0.0
            self.highlights = adjustments["highlights"] as? CGFloat ?? 0.0
            self.temperature = adjustments["temperature"] as? CGFloat ?? 0.0
            self.tint = adjustments["tint"] as? CGFloat ?? 0.0
            self.gamma = adjustments["gamma"] as? CGFloat ?? 1.0
            self.filterGrain = adjustments["filterGrain"] as? CGFloat ?? 0.0
            self.filterFade = adjustments["filterFade"] as? CGFloat ?? 0.0
            
            // Old grain loading removed
            
            // Carica blur
            if let savedBlurIntensity = adjustments["blurIntensity"] as? CGFloat {
                self.blurIntensity = savedBlurIntensity
                print("🌫️ Blur caricato con intensità: \(savedBlurIntensity)")
            }
            
            // Carica parametri del nuovo sistema Film Grain VSCO
            if let savedFilmGrainIntensity = adjustments["filmGrainIntensity"] as? CGFloat {
                self.filmGrainIntensity = savedFilmGrainIntensity
                print("🎞️ Film Grain VSCO intensità caricata: \(savedFilmGrainIntensity)")
            }
            if let savedFilmGrainSize = adjustments["filmGrainSize"] as? CGFloat {
                self.filmGrainSize = savedFilmGrainSize
                print("🎞️ Film Grain VSCO dimensione caricata: \(savedFilmGrainSize)")
            }

            let savedFilterAIEnabled = (adjustments["filterAIEnabled"] as? Bool) ?? (adjustments["smartVintageEnabled"] as? Bool)

            if let savedFilterAIEnabled {
                self.smartVintageEnabled = savedFilterAIEnabled
                self.filterAIIntensity = savedFilterAIEnabled ? 1.0 : 0.0
                if savedFilterAIEnabled {
                    self.smartVintageLook = SmartVintageLook(
                        brightness: (adjustments["filterAIBrightness"] as? CGFloat) ?? (adjustments["smartVintageBrightness"] as? CGFloat) ?? 0.0,
                        contrast: (adjustments["filterAIContrast"] as? CGFloat) ?? (adjustments["smartVintageContrast"] as? CGFloat) ?? 1.0,
                        saturation: (adjustments["filterAISaturation"] as? CGFloat) ?? (adjustments["smartVintageSaturation"] as? CGFloat) ?? 1.0,
                        exposure: (adjustments["filterAIExposure"] as? CGFloat) ?? (adjustments["smartVintageExposure"] as? CGFloat) ?? 0.0,
                        shadows: (adjustments["filterAIShadows"] as? CGFloat) ?? (adjustments["smartVintageShadows"] as? CGFloat) ?? 0.0,
                        fade: (adjustments["filterAIFade"] as? CGFloat) ?? (adjustments["smartVintageFade"] as? CGFloat) ?? 0.0,
                        blackLift: (adjustments["filterAIBlackLift"] as? CGFloat) ?? (adjustments["smartVintageBlackLift"] as? CGFloat) ?? 0.0,
                        coolTint: (adjustments["filterAICoolTint"] as? CGFloat) ?? (adjustments["smartVintageCoolTint"] as? CGFloat) ?? 0.0,
                        vignetteIntensity: (adjustments["filterAIVignette"] as? CGFloat) ?? (adjustments["smartVintageVignette"] as? CGFloat) ?? 0.0,
                        blurIntensity: (adjustments["filterAIBlur"] as? CGFloat) ?? (adjustments["smartVintageBlur"] as? CGFloat) ?? 0.0,
                        filmGrainIntensity: (adjustments["filterAIFilmGrainIntensity"] as? CGFloat) ?? (adjustments["smartVintageFilmGrainIntensity"] as? CGFloat) ?? 0.0,
                        filmGrainSize: (adjustments["filterAIFilmGrainSize"] as? CGFloat) ?? (adjustments["smartVintageFilmGrainSize"] as? CGFloat) ?? 1.0
                    )
                    self.hasLoadedSmartVintageLook = false
                } else {
                    self.clearSmartVintageLook()
                }
            } else {
                self.smartVintageEnabled = false
                self.filterAIIntensity = 0.0
                self.clearSmartVintageLook()
            }
            
            if self.brightness != 0.0 || self.contrast != 1.0 || self.saturation != 1.0 || self.exposure != 0.0 || self.shadows != 0.0 || self.highlights != 0.0 || self.blurIntensity > 0.0 || self.filmGrainIntensity > 0.0 || self.isFilterAIActive {
                hasModifications = true
                print("✅ Regolazioni caricate - brightness: \(self.brightness), contrast: \(self.contrast), blur: \(self.blurIntensity), filmGrain: \(self.filmGrainIntensity)")
            }
        } else {
            print("ℹ️ Nessuna regolazione salvata")
            if filterIndex > 0 {
                self.smartVintageEnabled = false
                self.filterAIIntensity = 0.0
                self.clearSmartVintageLook()
            }
        }

        // 5. APPLICA IMMEDIATAMENTE LE MODIFICHE SE PRESENTI
        if hasModifications {
            if self.isFilterAIActive && !self.hasLoadedSmartVintageLook {
                self.filterAI(forceReanalysis: true)
            }
            print("🔄 APPLICAZIONE modifiche immediate...")
            applyAllModifications()
            
            // Old grain system initialization removed
            
            // 6. PROGRAMMA L'AGGIORNAMENTO DELL'UI DOPO CHE LA VISTA È CARICATA
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                self.updateUIAfterLoadingSavedEdits()
            }
            print("✅ Modifiche applicate e UI programmata")
        } else {
            print("ℹ️ Nessuna modifica da applicare")
        }
        
        print("🎯 selectedFilterIndex finale: \(self.selectedFilterIndex)")
        print("🔍 ===== checkForSavedEdits FINE =====")
    }
    
    /// Applica tutte le modifiche caricate (filtro + regolazioni + grana) sull'immagine appropriata per l'editing
    private func applyAllModifications() {
        print("🔄 applyAllModifications: ricomponendo immagine con tutte le modifiche")

        if isFilterAIActive && !hasLoadedSmartVintageLook {
            filterAI(forceReanalysis: true)
        }
        
        // IMPORTANT: Inizia SEMPRE dall'immagine originale pulita per evitare sovrapposizioni
        let cleanBaseImage = getCleanBaseImageForEditing()
        print("🧹 Usando immagine pulita per applyAllModifications: \(cleanBaseImage.size)")
        
        var workingImage = applyFilterAIPreFilterAdjustments(to: cleanBaseImage)

        if let filterName = currentSelectedFilterName() {
            print("🎨 Applicando filtro dopo regolazioni AI: \(filterName)")
            workingImage = applySelectedFilterIfNeeded(to: workingImage)
            print("✅ Filtro applicato con blend: \(effectiveFilterBlendIntensity(for: filterName))")
        } else {
            self.filteredImage = nil
        }
        
        workingImage = applyCurrentToneAndVintageEffects(to: workingImage, highResolution: false)
        
        // 5. Aggiorna l'immagine corrente
        self.currentImage = workingImage
        
        // 6. Aggiorna l'interfaccia se disponibile
        DispatchQueue.main.async {
            if let imageView = self.imageView {
                imageView.image = workingImage
                print("🖼️ Immagine aggiornata nell'interfaccia")
            }
        }
        
        print("🎯 applyAllModifications completato")
    }
    
    /// Applica tutte le modifiche all'immagine originale ad alta risoluzione (per il salvataggio finale)
    private func applyAllModificationsToOriginalImage() -> UIImage {
        print("🔧 applyAllModificationsToOriginalImage: processing high-res version...")

        if isFilterAIActive && !hasLoadedSmartVintageLook {
            filterAI(forceReanalysis: true)
        }
        
        // Inizia sempre dall'immagine originale ad alta risoluzione
        var workingImage = applyFilterAIPreFilterAdjustments(to: originalImage)

        if let filterName = currentSelectedFilterName() {
            print("🎨 Applicando filtro ad alta risoluzione dopo regolazioni AI: \(filterName)")
            workingImage = applySelectedFilterIfNeeded(to: workingImage)
            print("✅ Filtro ad alta risoluzione applicato con blend: \(effectiveFilterBlendIntensity(for: filterName))")
        } else {
            self.filteredImage = nil
        }
        
        workingImage = applyCurrentToneAndVintageEffects(to: workingImage, highResolution: true)
        
        print("🎯 applyAllModificationsToOriginalImage completato - risoluzione finale: \(workingImage.size)")
        return workingImage
    }
    
    /// Restituisce l'immagine base pulita appropriata per l'editing (originale o ridimensionata)
    private func getCleanBaseImageForEditing() -> UIImage {
        // CRASH FIX: Verifica che l'immagine originale sia valida
        guard originalImage.size.width > 0 && originalImage.size.height > 0,
              originalImage.cgImage != nil else {
            print("❌ Immagine originale non valida, usando immagine corrente come fallback")
            return currentImage
        }
        
        if isImageResizedForEditing {
            // Ricalcola la versione ridimensionata dell'originale per assicurarsi che sia pulita
            let originalPixels = originalImage.size.width * originalImage.size.height
            let maxEditingPixels: CGFloat = 2048 * 1536
            
            // CRASH FIX: Verifica divisione per zero
            guard originalPixels > 0 else {
                print("❌ Dimensioni immagine non valide, usando originale")
                return originalImage
            }
            
            let scale = sqrt(maxEditingPixels / originalPixels)
            let targetSize = CGSize(
                width: originalImage.size.width * scale,
                height: originalImage.size.height * scale
            )
            
            // CRASH FIX: Verifica che le dimensioni target siano valide
            guard targetSize.width > 0 && targetSize.height > 0 else {
                print("❌ Dimensioni target non valide, usando originale")
                return originalImage
            }
            
            return originalImage.resized(to: targetSize) ?? originalImage
        } else {
            return originalImage
        }
    }
    
    /// Ricompone l'immagine finale combinando filtro, regolazioni e grana senza sovrapposizioni
    private func clamp(_ value: CGFloat, min lower: CGFloat, max upper: CGFloat) -> CGFloat {
        Swift.max(lower, Swift.min(upper, value))
    }

    private var isFilterAIActive: Bool {
        smartVintageEnabled
    }

    private func clearSmartVintageLook() {
        smartVintageLook = .neutral
        hasLoadedSmartVintageLook = false
    }

    private func currentSelectedFilterName() -> String? {
        guard selectedFilterIndex > 0 else {
            return nil
        }

        return filterManager.filterName(at: selectedFilterIndex)
    }

    private func filterAI(forceReanalysis: Bool = false) {
        guard isFilterAIActive else {
            clearSmartVintageLook()
            updateSmartVintageButtonAppearance()
            return
        }

        guard forceReanalysis || !hasLoadedSmartVintageLook else {
            updateSmartVintageButtonAppearance()
            return
        }

        let sourceImage = getCleanBaseImageForEditing()
        smartVintageLook = SmartVintageEngine.shared.recommendLook(for: sourceImage, filterName: nil)
        hasLoadedSmartVintageLook = true

        print("✨ filterAI ricalcolato su immagine base")
        print("   exposure: \(smartVintageLook.exposure)")
        print("   contrast: \(smartVintageLook.contrast)")
        print("   saturation: \(smartVintageLook.saturation)")
        print("   fade: \(smartVintageLook.fade)")
        print("   blackLift: \(smartVintageLook.blackLift)")
        print("   coolTint: \(smartVintageLook.coolTint)")
        print("   vignette: \(smartVintageLook.vignetteIntensity)")
        print("   grain: \(smartVintageLook.filmGrainIntensity)")
        print("   blur: \(smartVintageLook.blurIntensity)")

        updateSmartVintageButtonAppearance()
    }

    private func effectiveFilterBlendIntensity(for filterName: String) -> CGFloat {
        _ = filterName
        return 1.0
    }

    private func applySelectedFilterIfNeeded(to image: UIImage) -> UIImage {
        guard let filterName = currentSelectedFilterName() else {
            filteredImage = nil
            return image
        }

        let blendIntensity = effectiveFilterBlendIntensity(for: filterName)
        let filteredImage: UIImage?

        if blendIntensity >= 0.999 {
            filteredImage = filterManager.applyFilter(named: filterName, to: image)
        } else {
            filteredImage = filterManager.applyFilterWithIntensity(
                named: filterName,
                to: image,
                intensity: blendIntensity
            )
        }

        if let filteredImage {
            self.filteredImage = filteredImage
            return filteredImage
        }

        self.filteredImage = nil
        return image
    }

    private func resolvedFilterAILook() -> SmartVintageLook {
        guard isFilterAIActive else {
            return .neutral
        }

        return smartVintageLook
    }

    private func imageScaleFactorForHighResolutionOutput() -> CGFloat {
        let previewSize = getCleanBaseImageForEditing().size
        guard previewSize.width > 0,
              previewSize.height > 0 else {
            return 1.0
        }

        let widthScale = originalImage.size.width / previewSize.width
        let heightScale = originalImage.size.height / previewSize.height
        return max(1.0, min(widthScale, heightScale))
    }

    private func applyFilterAIPreFilterAdjustments(to baseImage: UIImage) -> UIImage {
        let smartLook = resolvedFilterAILook()
        let effectiveBrightness = clamp(brightness + smartLook.brightness, min: -0.3, max: 0.3)
        let effectiveContrast = clamp(contrast * smartLook.contrast, min: 0.7, max: 1.6)
        let effectiveSaturation = clamp(saturation, min: 0.0, max: 2.0)
        let effectiveExposure = clamp(exposure + smartLook.exposure, min: -1.5, max: 1.5)
        let effectiveShadows = clamp(shadows + smartLook.shadows, min: 0.0, max: 1.0)
        let effectiveHighlights = clamp(highlights, min: 0.0, max: 1.0)

        var workingImage = applyToneAdjustments(
            to: baseImage,
            brightness: effectiveBrightness,
            contrast: effectiveContrast,
            saturation: effectiveSaturation,
            exposure: effectiveExposure,
            shadows: effectiveShadows,
            highlights: effectiveHighlights
        )

        return workingImage
    }

    private func applyCurrentToneAndVintageEffects(to baseImage: UIImage, highResolution: Bool) -> UIImage {
        let smartLook = resolvedFilterAILook()
        let smoothAreaProtection = clamp(smartLook.smoothAreaProtection, min: 0.0, max: 1.0)
        let effectiveFade = clamp(
            filterFade + (smartLook.fade * (1.0 - (0.40 * smoothAreaProtection))),
            min: 0.0,
            max: 1.0
        )
        let effectiveBlackLift = clamp(
            smartLook.blackLift * (1.0 - (0.34 * smoothAreaProtection)),
            min: 0.0,
            max: 1.0
        )
        let effectiveVignetteIntensity = clamp(
            smartLook.vignetteIntensity * (1.0 - (0.20 * smoothAreaProtection)),
            min: 0.0,
            max: 1.0
        )
        let effectiveBlurIntensity = clamp(blurIntensity + smartLook.blurIntensity, min: 0.0, max: 1.0)
        let manualGrainIntensity = clamp(filmGrainIntensity, min: 0.0, max: 1.0)
        let aiGrainIntensity: CGFloat = 0.0
        let manualGrainSize = clamp(filmGrainSize, min: 0.4, max: 2.0)

        var workingImage = baseImage

        if effectiveBlackLift > 0.0 {
            workingImage = applyVintageLiftCurve(to: workingImage, intensity: effectiveBlackLift) ?? workingImage
        }

        if effectiveFade > 0.0 {
            workingImage = applyVintageFadeEffect(to: workingImage, intensity: effectiveFade) ?? workingImage
        }

        if effectiveBlurIntensity > 0.0 {
            let blurScaleFactor = highResolution ? imageScaleFactorForHighResolutionOutput() : 1.0
            workingImage = applyVintageBlurEffect(
                to: workingImage,
                intensity: effectiveBlurIntensity,
                scaleFactor: blurScaleFactor
            ) ?? workingImage
        }

        if effectiveVignetteIntensity > 0.0 {
            workingImage = applyVintageVignetteEffect(to: workingImage, intensity: effectiveVignetteIntensity) ?? workingImage
        }

        if manualGrainIntensity > 0.0 {
            let grainScaleFactor = highResolution ? imageScaleFactorForHighResolutionOutput() : 1.0
            let grainConfig = CleanGrainConfig(
                intensity: manualGrainIntensity,
                size: manualGrainSize / grainScaleFactor,
                shadowBias: 0.38,
                blend: .softLight
            )

            if let grainedImage = CleanGrainProcessor.shared.apply(to: workingImage, config: grainConfig) {
                workingImage = grainedImage
            }
        }

        return workingImage
    }

    private func applyToneAdjustments(
        to image: UIImage,
        brightness: CGFloat,
        contrast: CGFloat,
        saturation: CGFloat,
        exposure: CGFloat,
        shadows: CGFloat,
        highlights: CGFloat
    ) -> UIImage {
        let hasAdjustments = brightness != 0.0 ||
            contrast != 1.0 ||
            saturation != 1.0 ||
            exposure != 0.0 ||
            shadows != 0.0 ||
            highlights != 0.0

        guard hasAdjustments, let ciImage = CIImage(image: image) else {
            return image
        }

        var processedImage = ciImage

        if brightness != 0.0 || contrast != 1.0 || saturation != 1.0 {
            if let colorFilter = CIFilter(name: "CIColorControls") {
                colorFilter.setValue(processedImage, forKey: kCIInputImageKey)
                colorFilter.setValue(brightness, forKey: kCIInputBrightnessKey)
                colorFilter.setValue(contrast, forKey: kCIInputContrastKey)
                colorFilter.setValue(saturation, forKey: kCIInputSaturationKey)
                if let output = colorFilter.outputImage {
                    processedImage = output
                }
            }
        }

        if exposure != 0.0 {
            if let exposureFilter = CIFilter(name: "CIExposureAdjust") {
                exposureFilter.setValue(processedImage, forKey: kCIInputImageKey)
                exposureFilter.setValue(exposure, forKey: kCIInputEVKey)
                if let output = exposureFilter.outputImage {
                    processedImage = output
                }
            }
        }

        if shadows != 0.0 || highlights != 0.0 {
            if let highlightShadowFilter = CIFilter(name: "CIHighlightShadowAdjust") {
                highlightShadowFilter.setValue(processedImage, forKey: kCIInputImageKey)
                highlightShadowFilter.setValue(shadows, forKey: "inputShadowAmount")
                highlightShadowFilter.setValue(highlights, forKey: "inputHighlightAmount")
                if let output = highlightShadowFilter.outputImage {
                    processedImage = output
                }
            }
        }

        guard let cgImage = ciContext.createCGImage(processedImage, from: processedImage.extent) else {
            return image
        }

        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }

    private func applyVintageFadeEffect(to image: UIImage, intensity: CGFloat) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            return image
        }

        let fade = clamp(intensity, min: 0.0, max: 1.0) * 0.22
        let colorFilter = CIFilter.colorMatrix()
        colorFilter.inputImage = ciImage
        colorFilter.rVector = CIVector(x: 1.0 + fade * 0.08, y: fade * 0.015, z: 0.0, w: 0.0)
        colorFilter.gVector = CIVector(x: fade * 0.01, y: 1.0, z: fade * 0.012, w: 0.0)
        colorFilter.bVector = CIVector(x: 0.0, y: fade * 0.02, z: 1.0 - fade * 0.08, w: 0.0)
        colorFilter.biasVector = CIVector(x: fade * 0.06, y: fade * 0.04, z: fade * 0.02, w: 0.0)

        guard let outputImage = colorFilter.outputImage,
              let cgImage = ciContext.createCGImage(outputImage, from: outputImage.extent) else {
            return image
        }

        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }

    private func applyVintageLiftCurve(to image: UIImage, intensity: CGFloat) -> UIImage? {
        guard let ciImage = CIImage(image: image),
              let toneCurve = CIFilter(name: "CIToneCurve") else {
            return image
        }

        let lift = clamp(intensity, min: 0.0, max: 1.0)
        toneCurve.setValue(ciImage, forKey: kCIInputImageKey)
        toneCurve.setValue(CIVector(x: 0.0, y: 0.018 + (0.11 * lift)), forKey: "inputPoint0")
        toneCurve.setValue(CIVector(x: 0.22, y: 0.19 + (0.08 * lift)), forKey: "inputPoint1")
        toneCurve.setValue(CIVector(x: 0.5, y: 0.49 - (0.03 * lift)), forKey: "inputPoint2")
        toneCurve.setValue(CIVector(x: 0.76, y: 0.77 - (0.05 * lift)), forKey: "inputPoint3")
        toneCurve.setValue(CIVector(x: 1.0, y: 0.98 - (0.08 * lift)), forKey: "inputPoint4")

        guard let outputImage = toneCurve.outputImage,
              let cgImage = ciContext.createCGImage(outputImage, from: outputImage.extent) else {
            return image
        }

        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }

    private func applyVintageColorCast(to image: UIImage, coolTint: CGFloat) -> UIImage? {
        guard let ciImage = CIImage(image: image),
              let colorFilter = CIFilter(name: "CIColorMatrix") else {
            return image
        }

        let coolAmount = clamp(coolTint, min: -1.0, max: 1.0)
        let coolComponent = max(0.0, coolAmount)
        let warmComponent = max(0.0, -coolAmount)

        colorFilter.setValue(ciImage, forKey: kCIInputImageKey)
        colorFilter.setValue(
            CIVector(x: 1.0 - (0.18 * coolComponent) + (0.10 * warmComponent), y: 0.0, z: 0.0, w: 0.0),
            forKey: "inputRVector"
        )
        colorFilter.setValue(
            CIVector(x: 0.0, y: 1.0 - (0.04 * coolComponent) + (0.03 * warmComponent), z: 0.0, w: 0.0),
            forKey: "inputGVector"
        )
        colorFilter.setValue(
            CIVector(x: 0.0, y: 0.0, z: 1.0 + (0.22 * coolComponent) - (0.10 * warmComponent), w: 0.0),
            forKey: "inputBVector"
        )
        colorFilter.setValue(
            CIVector(
                x: (-0.020 * coolComponent) + (0.015 * warmComponent),
                y: (-0.004 * coolComponent) + (0.004 * warmComponent),
                z: (0.028 * coolComponent) - (0.012 * warmComponent),
                w: 0.0
            ),
            forKey: "inputBiasVector"
        )

        guard let outputImage = colorFilter.outputImage,
              let cgImage = ciContext.createCGImage(outputImage, from: outputImage.extent) else {
            return image
        }

        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }

    private func applyVintageVignetteEffect(to image: UIImage, intensity: CGFloat) -> UIImage? {
        guard let ciImage = CIImage(image: image),
              let vignetteFilter = CIFilter(name: "CIVignette") else {
            return image
        }

        let vignette = clamp(intensity, min: 0.0, max: 1.0)
        let minSide = min(ciImage.extent.width, ciImage.extent.height)

        vignetteFilter.setValue(ciImage, forKey: kCIInputImageKey)
        vignetteFilter.setValue(vignette * 1.45, forKey: kCIInputIntensityKey)
        vignetteFilter.setValue(minSide * (0.74 + ((1.0 - vignette) * 0.12)), forKey: kCIInputRadiusKey)

        guard let outputImage = vignetteFilter.outputImage,
              let cgImage = ciContext.createCGImage(outputImage, from: outputImage.extent) else {
            return image
        }

        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }

    private func applyVintageBlurEffect(to image: UIImage, intensity: CGFloat, scaleFactor: CGFloat = 1.0) -> UIImage? {
        guard let ciImage = CIImage(image: image),
              let blurFilter = CIFilter(name: "CIGaussianBlur") else {
            return image
        }

        let blurRadius = intensity * 15.0 * scaleFactor
        blurFilter.setValue(ciImage, forKey: kCIInputImageKey)
        blurFilter.setValue(blurRadius, forKey: kCIInputRadiusKey)

        guard let blurredCIImage = blurFilter.outputImage else {
            return image
        }

        let croppedImage = blurredCIImage.cropped(to: ciImage.extent)
        guard let cgImage = ciContext.createCGImage(croppedImage, from: ciImage.extent) else {
            return image
        }

        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }

    private func refreshCurrentImage() {
        print("🔄 refreshCurrentImage: ricomponendo immagine finale")

        if isFilterAIActive && !hasLoadedSmartVintageLook {
            filterAI(forceReanalysis: true)
        }
        
        // IMPORTANT: Inizia SEMPRE dall'immagine originale pulita per evitare sovrapposizioni
        let cleanBaseImage = getCleanBaseImageForEditing()
        print("🧹 Usando immagine pulita: \(cleanBaseImage.size)")
        
        var baseImage = applyFilterAIPreFilterAdjustments(to: cleanBaseImage)

        if let filterName = currentSelectedFilterName() {
            print("🎨 Applicando filtro '\(filterName)' dopo regolazioni AI")
            baseImage = applySelectedFilterIfNeeded(to: baseImage)
            print("✅ Filtro '\(filterName)' applicato correttamente")
        } else {
            self.filteredImage = nil
            print("🧹 Nessun filtro da applicare - immagine con sole regolazioni AI/manuali")
        }
        
        let finalImage = applyCurrentToneAndVintageEffects(to: baseImage, highResolution: false)
        
        // 5. Aggiorna l'immagine corrente
        self.currentImage = finalImage
        self.imageView.image = finalImage
        
        print("🎯 refreshCurrentImage completato")
    }
    
    /// CRASH FIX: Versione thread-safe di refreshCurrentImage per iPhone 13
    private func refreshCurrentImageSafely() {
        print("🔄 refreshCurrentImageSafely: ricomponendo immagine finale in background")

        if isFilterAIActive && !hasLoadedSmartVintageLook {
            filterAI(forceReanalysis: true)
        }
        
        // Verifica che non siamo nel main thread
        guard !Thread.isMainThread else {
            print("❌ refreshCurrentImageSafely non dovrebbe essere chiamato nel main thread")
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.refreshCurrentImageSafely()
            }
            return
        }
        
        // IMPORTANT: Inizia SEMPRE dall'immagine originale pulita per evitare sovrapposizioni
        let cleanBaseImage = getCleanBaseImageForEditing()
        print("🧹 Usando immagine pulita: \(cleanBaseImage.size)")
        
        var baseImage = applyFilterAIPreFilterAdjustments(to: cleanBaseImage)

        if let filterName = currentSelectedFilterName() {
            print("🎨 Applicando filtro '\(filterName)' dopo regolazioni AI (thread-safe)")

            autoreleasepool {
                baseImage = applySelectedFilterIfNeeded(to: baseImage)

                DispatchQueue.main.async { [weak self] in
                    self?.filteredImage = baseImage
                }

                print("✅ Filtro '\(filterName)' applicato correttamente (thread-safe)")
            }
        } else {
            // Aggiorna filteredImage in modo thread-safe
            DispatchQueue.main.async { [weak self] in
                self?.filteredImage = nil
            }
            print("🧹 Nessun filtro da applicare - immagine con sole regolazioni AI/manuali (thread-safe)")
        }
        
        let finalImage = autoreleasepool { () -> UIImage in
            applyCurrentToneAndVintageEffects(to: baseImage, highResolution: false)
        }
        
        // 5. Aggiorna l'immagine corrente nel main thread
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            
            self.currentImage = finalImage
            self.imageView.image = finalImage
            
            print("🎯 refreshCurrentImageSafely completato")
        }
    }
    
    // MARK: - Static Helper Methods
    private static func loadOriginalImageStatic(withIdentifier identifier: String) -> UIImage? {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        // Cerca sempre l'immagine ORIGINALE intatta
        let originalImageURL = documentsDirectory.appendingPathComponent("original_\(identifier).jpg")
        
        print("🔍 DEBUG loadOriginalImageStatic:")
        print("   🆔 Identifier: \(identifier)")
        print("   📂 Cercando: \(originalImageURL.path)")
        
        if FileManager.default.fileExists(atPath: originalImageURL.path) {
            let loadedImage = UIImage(contentsOfFile: originalImageURL.path)
            print("✅ Immagine ORIGINALE caricata dal disco (statico): \(originalImageURL.path)")
            return loadedImage
        } else {
            print("⚠️ File immagine originale non trovato (statico): \(originalImageURL.path)")
            return nil
        }
    }

    private func loadOriginalImage(withIdentifier identifier: String) -> UIImage? {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        // Cerca sempre l'immagine ORIGINALE intatta
        let originalImageURL = documentsDirectory.appendingPathComponent("original_\(identifier).jpg")
        
        print("🔍 DEBUG loadOriginalImage:")
        print("   🆔 Identifier: \(identifier)")
        print("   📂 Cercando: \(originalImageURL.path)")
        
        // Lista tutti i file nella directory per debug
        if let files = try? FileManager.default.contentsOfDirectory(atPath: documentsDirectory.path) {
            let relevantFiles = files.filter { $0.contains(identifier) || $0.hasPrefix("original_") }
            print("   📁 File correlati all'identifier nella directory:")
            for file in relevantFiles {
                print("      📄 \(file)")
            }
        }
        
        if FileManager.default.fileExists(atPath: originalImageURL.path) {
            let loadedImage = UIImage(contentsOfFile: originalImageURL.path)
            print("✅ Immagine ORIGINALE caricata dal disco: \(originalImageURL.path)")
            return loadedImage
        } else {
            print("⚠️ File immagine originale non trovato: \(originalImageURL.path)")
            // Fallback al vecchio formato per compatibilità
            let legacyImageURL = documentsDirectory.appendingPathComponent("photo_\(identifier).jpg")
            if FileManager.default.fileExists(atPath: legacyImageURL.path) {
                let loadedImage = UIImage(contentsOfFile: legacyImageURL.path)
                print("✅ Immagine legacy caricata dal disco: \(legacyImageURL.path)")
                return loadedImage
            }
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

        let (filterIndex, _, adjustments) = filterManager.loadFilterState(identifier: identifier)

        var hasFilter = false
        var hasAdjustments = false

        if filterIndex > 0 {
            self.selectedFilterIndex = filterIndex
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

            let savedFilterAIEnabled = (adjustments["filterAIEnabled"] as? Bool) ?? (adjustments["smartVintageEnabled"] as? Bool)

            if let savedFilterAIEnabled {
                self.smartVintageEnabled = savedFilterAIEnabled
                self.filterAIIntensity = savedFilterAIEnabled ? 1.0 : 0.0
                if savedFilterAIEnabled {
                    self.smartVintageLook = SmartVintageLook(
                        brightness: (adjustments["filterAIBrightness"] as? CGFloat) ?? (adjustments["smartVintageBrightness"] as? CGFloat) ?? 0.0,
                        contrast: (adjustments["filterAIContrast"] as? CGFloat) ?? (adjustments["smartVintageContrast"] as? CGFloat) ?? 1.0,
                        saturation: (adjustments["filterAISaturation"] as? CGFloat) ?? (adjustments["smartVintageSaturation"] as? CGFloat) ?? 1.0,
                        exposure: (adjustments["filterAIExposure"] as? CGFloat) ?? (adjustments["smartVintageExposure"] as? CGFloat) ?? 0.0,
                        shadows: (adjustments["filterAIShadows"] as? CGFloat) ?? (adjustments["smartVintageShadows"] as? CGFloat) ?? 0.0,
                        fade: (adjustments["filterAIFade"] as? CGFloat) ?? (adjustments["smartVintageFade"] as? CGFloat) ?? 0.0,
                        blackLift: (adjustments["filterAIBlackLift"] as? CGFloat) ?? (adjustments["smartVintageBlackLift"] as? CGFloat) ?? 0.0,
                        coolTint: (adjustments["filterAICoolTint"] as? CGFloat) ?? (adjustments["smartVintageCoolTint"] as? CGFloat) ?? 0.0,
                        vignetteIntensity: (adjustments["filterAIVignette"] as? CGFloat) ?? (adjustments["smartVintageVignette"] as? CGFloat) ?? 0.0,
                        blurIntensity: (adjustments["filterAIBlur"] as? CGFloat) ?? (adjustments["smartVintageBlur"] as? CGFloat) ?? 0.0,
                        filmGrainIntensity: (adjustments["filterAIFilmGrainIntensity"] as? CGFloat) ?? (adjustments["smartVintageFilmGrainIntensity"] as? CGFloat) ?? 0.0,
                        filmGrainSize: (adjustments["filterAIFilmGrainSize"] as? CGFloat) ?? (adjustments["smartVintageFilmGrainSize"] as? CGFloat) ?? 1.0
                    )
                    self.hasLoadedSmartVintageLook = false
                } else {
                    self.clearSmartVintageLook()
                }
            } else {
                self.smartVintageEnabled = false
                self.filterAIIntensity = 0.0
                self.clearSmartVintageLook()
            }
            
            // Old grain loading removed

            hasAdjustments = true
        } else if hasFilter {
            self.smartVintageEnabled = false
            self.filterAIIntensity = 0.0
            self.clearSmartVintageLook()
        }

        // Applica subito filtri e regolazioni se presenti (sincrono, prima della UI)
        if hasFilter || hasAdjustments {
            if self.isFilterAIActive && !self.hasLoadedSmartVintageLook {
                self.filterAI(forceReanalysis: true)
            }

            self.applyAllModifications()
        } else {
            // Nessun filtro/regolazione: mostra originale
            self.currentImage = self.originalImage
        }
        
        // IMPORTANTE: Aggiorna l'interfaccia per mostrare le selezioni caricate
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            self.updateUIAfterLoadingSavedEdits()
        }
    }
    
    /// Aggiorna l'interfaccia per mostrare correttamente le selezioni caricate (filtro, grana, ecc.)
    private func updateUIAfterLoadingSavedEdits() {
        print("🔄 Aggiornamento interfaccia per modifiche caricate...")
        
        // Assicurati che la vista sia caricata prima di aggiornare la UI
        guard viewIfLoaded != nil else {
            print("⚠️ Vista non ancora caricata, rimando aggiornamento UI")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.updateUIAfterLoadingSavedEdits()
            }
            return
        }
        
        // 1. Aggiorna la selezione del filtro nella barra dei filtri
        if selectedFilterIndex > 0 {
            // Assicurati che la barra dei filtri sia creata prima di aggiornarla
            if filtersBarHostingController == nil {
                print("🔧 Creando barra filtri perché non esiste ancora")
                setupFiltersBarWithManager()
                
                // Aspetta che la barra sia creata, poi aggiorna la selezione
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    if self.filtersBarHostingController != nil {
                        print("✅ Barra filtri creata, ora aggiornando selezione a indice \(self.selectedFilterIndex)")
                        self.updateFiltersBarSelection()
                    }
                }
            } else {
                // La barra esiste già, aggiorna direttamente
                print("🔄 Barra filtri esiste già, aggiornando selezione a indice \(selectedFilterIndex)")
                updateFiltersBarSelection()
            }
        } else {
            // Anche se è 0 (Normale), forza l'aggiornamento se la barra esiste
            if filtersBarHostingController != nil {
                print("🔄 Aggiornando barra filtri per filtro Normale (indice 0)")
                updateFiltersBarSelection()
            }
        }
        
        // 2. Old grain UI update removed
        
        // 3. Aggiorna la visualizzazione del blur
        if blurIntensity > 0.0 {
            // Aggiorna solo l'aspetto del bottone blur per indicare che c'è blur applicato
            // NON attivare la modalità blur - deve rimanere disattivata all'apertura
            isShowingBlurMode = false // IMPORTANTE: assicurati che la modalità sia disattivata
            updateBlurButtonAppearance()
            
            print("✅ Blur caricato: intensità \(blurIntensity) - bottone aggiornato senza attivare modalità")
        } else {
            // Assicurati che la modalità blur sia disattivata se non c'è blur
            isShowingBlurMode = false
            updateBlurButtonAppearance()
        }

        updateSmartVintageButtonAppearance()
        updateGrainButtonAppearance()
        
        // 4. Se necessario, aggiorna altri elementi dell'interfaccia
        // (per future estensioni)
        
        print("🎯 updateUIAfterLoadingSavedEdits completato - forza aggiornamento filtri")
        
        // FORZA l'aggiornamento della UI appropriata in base allo stato
        // Nota: la presenza di grana non significa che siamo in modalità grana
        if filtersBarHostingController != nil {
            print("🔥 FORZA ricreazione vista filtri con selectedIndex: \(selectedFilterIndex)")
            let newView = createFiltersBarView()
            filtersBarHostingController!.rootView = AnyView(newView)
        }
    }
    
    // syncGrainUIWithLoadedValues method removed (old grain system)
    
    /// Resetta tutte le modifiche e torna all'immagine originale
    private func resetToOriginal() {
        print("🔄 Reset completo a immagine originale (stile VSCO)")
        
        // Reset tutti i parametri ai valori di default
        selectedFilterIndex = 0
        brightness = 0.0
        contrast = 1.0
        saturation = 1.0
        exposure = 0.0
        shadows = 0.0
        highlights = 0.0
        temperature = 0.0
        tint = 0.0
        gamma = 1.0
        filterGrain = 0.0
        filterFade = 0.0
        blurIntensity = 0.0
        filterAIIntensity = 0.0
        smartVintageEnabled = false
        clearSmartVintageLook()
        // Old grain system reset removed
        
        // Reset immagini - usa l'immagine base pulita appropriata
        let cleanBaseImage = getCleanBaseImageForEditing()
        currentImage = cleanBaseImage
        filteredImage = nil
        imageView.image = cleanBaseImage
        
        print("🧹 Reset: usando immagine pulita (\(cleanBaseImage.size))")
        
        // Se esiste un'immagine modificata salvata, cancella i file per un reset completo
        if let identifier = photoIdentifier {
            let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let editedImageURL = documentsDirectory.appendingPathComponent("edited_\(identifier).jpg")
            
            // Rimuovi l'immagine modificata salvata per permettere reset completo
            if FileManager.default.fileExists(atPath: editedImageURL.path) {
                do {
                    try FileManager.default.removeItem(at: editedImageURL)
                    print("🗑️ Immagine modificata cancellata per reset completo")
                } catch {
                    print("⚠️ Errore nella cancellazione dell'immagine modificata: \(error)")
                }
            }
            
            // Cancella anche i parametri salvati
            filterManager.saveFilterState(
                identifier: identifier,
                filterName: nil,
                intensity: 1.0,
                adjustments: nil
            )
            print("🗑️ Parametri salvati cancellati per reset completo")
        }
        
        // Feedback aptico per conferma reset
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        // Reset UI per riflettere i valori azzerati
        refreshFiltersBarUI()
        
        // Aggiorna l'aspetto dei bottoni
        updateSmartVintageButtonAppearance()
        updateGrainButtonAppearance()
        updateBlurButtonAppearance()
        
        // Se c'è la toolbar degli strumenti, la ricrea per mostrare i valori resettati
        if let toolsBarHostingController = toolsBarHostingController {
            toolsBarHostingController.view.removeFromSuperview()
            toolsBarHostingController.removeFromParent()
            self.toolsBarHostingController = nil
            setupToolsBar()
        }
        
        print("✅ Reset completo - tutti i parametri azzerati e UI aggiornata")
    }
    
    // MARK: - VSCO-Style Reset & Parameter Control
    
    /// Controlla se ci sono modifiche che possono essere resettate
    private func hasResetableChanges() -> Bool {
        return selectedFilterIndex > 0 || 
               hasAnyAdjustments() || 
               blurIntensity > 0.0 ||
               filmGrainIntensity > 0.0 ||
               isFilterAIActive
    }
    
    /// Mostra feedback visivo per il reset dei parametri (come VSCO)
    private func showResetFeedback(for resetType: String) {
        // Feedback aptico
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // Toast rapido per confermare il reset
        let label = UILabel()
        label.text = "\(resetType) rimosso"
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        label.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        label.textAlignment = .center
        label.layer.cornerRadius = 16
        label.clipsToBounds = true
        label.alpha = 0.0
        label.translatesAutoresizingMaskIntoConstraints = false
        
        view.addSubview(label)
        
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -100),
            label.widthAnchor.constraint(equalToConstant: 120),
            label.heightAnchor.constraint(equalToConstant: 32)
        ])
        
        // Animazione di fade in/out
        UIView.animate(withDuration: 0.3, animations: {
            label.alpha = 1.0
        }) { _ in
            UIView.animate(withDuration: 0.3, delay: 0.8, animations: {
                label.alpha = 0.0
            }) { _ in
                label.removeFromSuperview()
            }
        }
    }
    
    // MARK: - Public Reset Methods (VSCO-style)
    
    /// Reset pubblico per permettere reset completo da UI esterna
    func resetAllEditsToOriginal() {
        resetToOriginal()
    }
    
    /// Reset solo del filtro corrente (mantiene altre modifiche)
    func resetCurrentFilter() {
        if selectedFilterIndex > 0 {
            let oldFilterName = filterManager.filterName(at: selectedFilterIndex) ?? "Unknown"
            selectedFilterIndex = 0
            hasLoadedSmartVintageLook = false
            if isFilterAIActive {
                filterAI(forceReanalysis: true)
            } else {
                clearSmartVintageLook()
            }
            
            // IMPORTANT: Ricomponi l'immagine senza filtri per evitare sovrapposizioni
            refreshCurrentImage()
            refreshFiltersBarUI()
            updateSmartVintageButtonAppearance()
            
            showResetFeedback(for: "Filtro \(oldFilterName)")
            print("🧹 Filtro '\(oldFilterName)' rimosso - immagine ricomposta senza filtri")
        }
    }
    
    /// Reset solo degli strumenti (brightness, contrast, etc.)
    func resetToolsAdjustments() {
        let hadAdjustments = brightness != 0.0 ||
            contrast != 1.0 ||
            saturation != 1.0 ||
            exposure != 0.0 ||
            shadows != 0.0 ||
            highlights != 0.0 ||
            temperature != 0.0 ||
            tint != 0.0 ||
            gamma != 1.0
        
        if hadAdjustments {
            brightness = 0.0
            contrast = 1.0
            saturation = 1.0
            exposure = 0.0
            shadows = 0.0
            highlights = 0.0
            temperature = 0.0
            tint = 0.0
            gamma = 1.0
            
            refreshCurrentImage()
            
            // Se c'è la toolbar degli strumenti, la ricrea
            if let toolsBarHostingController = toolsBarHostingController {
                toolsBarHostingController.view.removeFromSuperview()
                toolsBarHostingController.removeFromParent()
                self.toolsBarHostingController = nil
                setupToolsBar()
            }
            
            showResetFeedback(for: "Regolazioni")
            print("🔄 Reset regolazioni strumenti completato")
        }
    }
    
    /// Reset solo della grana (nuovo sistema VSCO)
    func resetGrain() {
        var wasGrainActive = false
        
        // Old grain system removed
        
        // Reset del nuovo sistema Film Grain VSCO
        if filmGrainIntensity > 0.0 || filmGrainSize != 1.0 {
            filmGrainIntensity = 0.0
            filmGrainSize = 1.0
            wasGrainActive = true
        }
        
        if wasGrainActive {
            refreshCurrentImage()
            updateGrainButtonAppearance()
            
            showResetFeedback(for: "Grana")
            print("🔄 Reset grana completato (entrambi i sistemi)")
        }
    }
    
    /// Reset solo del blur
    func resetBlur() {
        if blurIntensity > 0.0 {
            blurIntensity = 0.0
            refreshCurrentImage()
            updateBlurButtonAppearance()
            
            showResetFeedback(for: "Blur")
            print("🔄 Reset blur completato")
        }
    }
    
    /// Aggiorna l'aspetto del bottone grana per riflettere lo stato corrente
    private func updateGrainButtonAppearance() {
        updateEffectsToolsButtonAppearance()
    }
    
    /// Aggiorna l'aspetto del bottone blur per riflettere lo stato corrente
    private func updateBlurButtonAppearance() {
        updateEffectsToolsButtonAppearance()
    }

    private func updateSmartVintageButtonAppearance() {
        guard let smartVintageButton = smartVintageButton else {
            return
        }

        effectsPillContainer?.subviews.filter { $0.tag == 997 }.forEach { $0.removeFromSuperview() }

        let isButtonActive = isFilterAIActive

        if isButtonActive {
            let selectionOverlay = UIView()
            selectionOverlay.backgroundColor = MOYAColors.buttons.withAlphaComponent(currentSelectedFilterName() == nil ? 0.24 : 0.34)
            selectionOverlay.tag = 997
            selectionOverlay.translatesAutoresizingMaskIntoConstraints = false
            selectionOverlay.isUserInteractionEnabled = false

            effectsPillContainer?.insertSubview(selectionOverlay, at: 0)

            NSLayoutConstraint.activate([
                selectionOverlay.leadingAnchor.constraint(equalTo: smartVintageButton.leadingAnchor),
                selectionOverlay.topAnchor.constraint(equalTo: effectsPillContainer!.topAnchor),
                selectionOverlay.bottomAnchor.constraint(equalTo: effectsPillContainer!.bottomAnchor),
                selectionOverlay.trailingAnchor.constraint(equalTo: smartVintageButton.trailingAnchor)
            ])
        }

        smartVintageButton.backgroundColor = .clear
        smartVintageButton.layer.borderWidth = 0
        smartVintageButton.layer.cornerRadius = 0
        smartVintageButton.layer.maskedCorners = []
    }

    private func updateEffectsToolsButtonAppearance() {
        guard let effectsToolsButton = effectsToolsButton else {
            return
        }

        if isEffectsToolsBarVisible {
            effectsToolsBarHostingController?.rootView = AnyView(createEffectsToolsBarView())
        }

        effectsPillContainer?.subviews.filter { $0.tag == 996 }.forEach { $0.removeFromSuperview() }

        let isButtonActive = isEffectsToolsBarVisible ||
            isFilmGrainControlsVisible ||
            isBlurIntensityBarVisible ||
            isExposureIntensityBarVisible ||
            isHighlightsIntensityBarVisible ||
            filmGrainIntensity > 0.0 ||
            blurIntensity > 0.0 ||
            exposure != 0.0 ||
            highlights != 0.0

        if isButtonActive {
            let selectionOverlay = UIView()
            selectionOverlay.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.30)
            selectionOverlay.tag = 996
            selectionOverlay.translatesAutoresizingMaskIntoConstraints = false
            selectionOverlay.isUserInteractionEnabled = false

            effectsPillContainer?.insertSubview(selectionOverlay, at: 0)

            NSLayoutConstraint.activate([
                selectionOverlay.leadingAnchor.constraint(equalTo: effectsToolsButton.leadingAnchor),
                selectionOverlay.topAnchor.constraint(equalTo: effectsPillContainer!.topAnchor),
                selectionOverlay.bottomAnchor.constraint(equalTo: effectsPillContainer!.bottomAnchor),
                selectionOverlay.trailingAnchor.constraint(equalTo: effectsToolsButton.trailingAnchor)
            ])
        }

        effectsToolsButton.backgroundColor = .clear
        effectsToolsButton.layer.borderWidth = 0
        effectsToolsButton.layer.cornerRadius = 0
        effectsToolsButton.layer.maskedCorners = []
    }
    
    /// Configura la pillola unificata contenente Smart Vintage e strumenti
    private func setupEffectsPill() {
        effectsPillContainer = UIView()
        effectsPillContainer.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        effectsPillContainer.layer.cornerRadius = 25
        effectsPillContainer.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        effectsPillContainer.layer.borderWidth = 1
        effectsPillContainer.layer.shadowColor = UIColor.black.cgColor
        effectsPillContainer.layer.shadowOffset = CGSize(width: 0, height: 2)
        effectsPillContainer.layer.shadowRadius = 4
        effectsPillContainer.layer.shadowOpacity = 0.25
        effectsPillContainer.clipsToBounds = true // Importante per far funzionare il clipping
        effectsPillContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(effectsPillContainer)
        
        smartVintageButton = UIButton(type: .system)
        smartVintageButton.setImage(
            UIImage(systemName: "wand.and.stars")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)),
            for: .normal
        )
        smartVintageButton.setTitle("AI", for: .normal)
        smartVintageButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .semibold)
        smartVintageButton.tintColor = .white
        smartVintageButton.setTitleColor(.white, for: .normal)
        smartVintageButton.backgroundColor = .clear
        smartVintageButton.titleEdgeInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: -6)
        smartVintageButton.imageEdgeInsets = UIEdgeInsets(top: 0, left: -6, bottom: 0, right: 6)
        smartVintageButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        smartVintageButton.addTarget(self, action: #selector(filterAIButtonTapped), for: .touchUpInside)
        smartVintageButton.translatesAutoresizingMaskIntoConstraints = false
        effectsPillContainer.addSubview(smartVintageButton)

        let firstSeparatorView = UIView()
        firstSeparatorView.backgroundColor = UIColor.white.withAlphaComponent(0.3)
        firstSeparatorView.translatesAutoresizingMaskIntoConstraints = false
        effectsPillContainer.addSubview(firstSeparatorView)

        effectsToolsButton = UIButton(type: .system)
        effectsToolsButton.setImage(UIImage(systemName: "slider.horizontal.3")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        effectsToolsButton.setTitle("Strumenti".loc, for: .normal)
        effectsToolsButton.titleLabel?.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        effectsToolsButton.tintColor = .white
        effectsToolsButton.setTitleColor(.white, for: .normal)
        effectsToolsButton.backgroundColor = UIColor.clear
        effectsToolsButton.titleEdgeInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: -6)
        effectsToolsButton.imageEdgeInsets = UIEdgeInsets(top: 0, left: -6, bottom: 0, right: 6)
        effectsToolsButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        effectsToolsButton.addTarget(self, action: #selector(effectsToolsButtonTapped), for: .touchUpInside)
        effectsToolsButton.translatesAutoresizingMaskIntoConstraints = false
        effectsPillContainer.addSubview(effectsToolsButton)

        NSLayoutConstraint.activate([
            smartVintageButton.leadingAnchor.constraint(equalTo: effectsPillContainer.leadingAnchor),
            smartVintageButton.topAnchor.constraint(equalTo: effectsPillContainer.topAnchor),
            smartVintageButton.bottomAnchor.constraint(equalTo: effectsPillContainer.bottomAnchor),

            firstSeparatorView.leadingAnchor.constraint(equalTo: smartVintageButton.trailingAnchor),
            firstSeparatorView.centerYAnchor.constraint(equalTo: effectsPillContainer.centerYAnchor),
            firstSeparatorView.widthAnchor.constraint(equalToConstant: 1),
            firstSeparatorView.heightAnchor.constraint(equalToConstant: 24),

            effectsToolsButton.leadingAnchor.constraint(equalTo: firstSeparatorView.trailingAnchor),
            effectsToolsButton.topAnchor.constraint(equalTo: effectsPillContainer.topAnchor),
            effectsToolsButton.bottomAnchor.constraint(equalTo: effectsPillContainer.bottomAnchor),
            effectsToolsButton.trailingAnchor.constraint(equalTo: effectsPillContainer.trailingAnchor)
        ])
        
        DispatchQueue.main.async { [weak self] in
            self?.updateSmartVintageButtonAppearance()
            self?.updateEffectsToolsButtonAppearance()
            self?.isShowingBlurMode = false
            print("🔧 Bottoni effects pill inizializzati in stato neutro")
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
    
    // MARK: - Grain Preview (Metal/CI)
    // setupMetalPreviewIfNeeded and previewScaleForCurrentImage methods removed (old grain system)

    // Prepara la sessione live della grana (full o preview in base alla scala)
    // MARK: - Old Grain Session Methods (REMOVED)
    // These methods have been removed as part of old grain system deprecation

    // MARK: - Old Grain Rendering Methods (REMOVED)

    // renderGrainPreviewNow method removed

    // setGrainType method removed (old grain system deprecated)

    // updateGrainIntensity method removed (old grain system deprecated)

    // Notifiche dalla FiltersBar (intensità, tipo, stato editing)
    // MARK: - Old Grain System Notification Handlers (REMOVED)
    // These methods have been removed as the old grain system is deprecated

    // MARK: - UI Setup
    
    private func setupUI() {
        view.backgroundColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0) // #141416
        setupScrollViewForZoom()
        setupButtons()
        setupEditModeButtons()
    }
    
    private func setupScrollViewForZoom() {
        scrollView = UIScrollView()
        scrollView.delegate = self
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.clipsToBounds = true
        scrollView.backgroundColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0) // #141416
        scrollView.bouncesZoom = true // Abilita bounce per comportamento naturale
        scrollView.alwaysBounceVertical = false
        scrollView.alwaysBounceHorizontal = false
        scrollView.bounces = true // Abilita bounce generale
        scrollView.decelerationRate = UIScrollView.DecelerationRate.fast
        view.addSubview(scrollView)
        
        // DEBUG: Controlla l'immagine prima di creare imageView
        print("🔍 DEBUG setupScrollViewForZoom:")
        print("   📷 Current image size: \(currentImage.size)")
        print("   🎯 Current image orientation: \(currentImage.imageOrientation.rawValue)")
        
        imageView = UIImageView(image: currentImage)
        imageView.image = currentImage
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = false // Importante per zoom naturale
        imageView.isUserInteractionEnabled = true
        imageView.layer.minificationFilter = .trilinear
        imageView.layer.magnificationFilter = .trilinear
        
        // DEBUG: Controlla imageView dopo creazione
        print("   🖼️ ImageView created with image: \(imageView.image != nil ? "✅" : "❌")")
        print("   📐 ImageView frame: \(imageView.frame)")
        
        scrollView.addSubview(imageView)
        
        // Configureremo il frame dello scrollView dinamicamente quando abbiamo le dimensioni
        // Per ora impostiamo solo che non usi Auto Layout
        scrollView.translatesAutoresizingMaskIntoConstraints = true
        
        // Configura content inset adjustment per evitare sovrapposizioni
        scrollView.contentInsetAdjustmentBehavior = .never
        
        setupInitialImageFrame()
        
        let doubleTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTapGesture.numberOfTapsRequired = 2
        imageView.addGestureRecognizer(doubleTapGesture)
        
        // Long press per mostrare l'immagine originale
        let longPressGesture = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPressGesture.minimumPressDuration = 0.3
        imageView.addGestureRecognizer(longPressGesture)
    }
    
    private func setupInitialImageFrame() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self = self, let currentImg = self.imageView.image else { return }

            let imageSize = currentImg.size
            
            // Usa il metodo originale per calcolare il frame corretto
            let aspect = imageSize.width / imageSize.height
            let safeTop = self.view.safeAreaInsets.top
            let safeBottom = self.view.safeAreaInsets.bottom
            
            // Spazio riservato in alto: safe area + margini (6) + altezza bottoni (50) + margine inferiore (6)
            let topReserved: CGFloat = safeTop + 6 + 50 + 6
            
            // Spazio riservato in basso: se la filters bar esiste, 100pt di altezza + 16pt di gap + safe area
            let hasFiltersBar = (self.filtersBarHostingController != nil)
            let bottomReserved: CGFloat = safeBottom + 16 + (hasFiltersBar ? 100 : 0)
            
            // Area utile
            let availableH = max(0, self.view.bounds.height - topReserved - bottomReserved)
            let availableW = max(0, self.view.bounds.width - 24) // 12pt padding per lato
            
            // Calcolo dimensioni preview mantenendo l'aspect ratio
            var pw: CGFloat
            var ph: CGFloat
            if availableW / aspect <= availableH {
                pw = availableW
                ph = availableW / aspect
            } else {
                ph = availableH
                pw = availableH * aspect
            }
            
            // Centra nell'area utile
            let px = (self.view.bounds.width - pw) / 2
            let py = topReserved + (availableH - ph) / 2
            
            // Il riquadro finale dell'immagine
            let imageFrame = CGRect(x: px, y: py, width: pw, height: ph)
            
            // IMPORTANTE: Lo scrollView deve avere esattamente le stesse dimensioni del riquadro dell'immagine
            self.scrollView.frame = imageFrame
            
            // L'imageView all'interno dello scrollView inizia a (0,0) con le dimensioni del riquadro
            self.imageView.frame = CGRect(x: 0, y: 0, width: pw, height: ph)
            
            // Calcola zoom scale iniziale
            let widthScale = pw / imageSize.width
            let heightScale = ph / imageSize.height
            let minScale = min(widthScale, heightScale)
            
            // OTTIMIZZAZIONE ZOOM PER FOTO ORIZZONTALI
            // Per foto orizzontali, simula il comportamento delle foto 3:4 per un migliore utilizzo dello spazio
            var optimizedMinScale = minScale
            let originalMinScale = minScale
            var optimizedImageFrame = imageFrame
            var optimizedImageViewFrame = CGRect(x: 0, y: 0, width: pw, height: ph)
            
            // Identifica foto orizzontali (landscape)
            let isLandscape = aspect > 1.0
            let isWideScreen = aspect > 1.4  // Foto molto orizzontali (es. 16:9 o simili)
            
            if isLandscape {
                print("📷 OTTIMIZZAZIONE: Foto orizzontale rilevata (aspect: \(aspect))")
                
                // Per foto orizzontali, calcola uno zoom iniziale più aggressivo
                // Simula il comportamento delle foto 3:4: riempi di più l'altezza disponibile
                let targetAspect: CGFloat = isWideScreen ? 4.0/3.0 : 3.0/2.0  // Aspetto target simulato
                
                // Calcola le dimensioni come se fosse una foto con aspect ratio target
                let simulatedWidth = availableH * targetAspect
                let simulatedHeight = availableH
                
                if simulatedWidth <= availableW {
                    // La foto "simulata" entra nella larghezza disponibile
                    let newPw = simulatedWidth
                    let newPh = simulatedHeight
                    let newPx = (self.view.bounds.width - newPw) / 2
                    let newPy = topReserved + (availableH - newPh) / 2
                    
                    optimizedImageFrame = CGRect(x: newPx, y: newPy, width: newPw, height: newPh)
                    
                    // CRUCIALE: L'imageView deve essere più grande per permettere l'espansione oltre i bordi del frame
                    // Calcola le dimensioni massime che l'immagine può raggiungere con zoom massimo
                    let maxZoomScale: CGFloat = 5.0
                    let maxImageWidth = imageSize.width * maxZoomScale * (newPh / imageSize.height)
                    let maxImageHeight = imageSize.height * maxZoomScale * (newPh / imageSize.height)
                    
                    // L'imageView deve essere abbastanza grande da contenere l'immagine al massimo zoom
                    optimizedImageViewFrame = CGRect(
                        x: (newPw - maxImageWidth) / 2,
                        y: (newPh - maxImageHeight) / 2,
                        width: maxImageWidth,
                        height: maxImageHeight
                    )
                    
                    // Il minScale deve riempire l'altezza disponibile (comportamento simile alle foto 3:4)
                    optimizedMinScale = newPh / imageSize.height
                    
                    print("🔍 Zoom ottimizzato - Originale: \(originalMinScale), Ottimizzato: \(optimizedMinScale)")
                    print("📐 Frame ottimizzato: \(optimizedImageFrame)")
                    print("🖼️ ImageView ottimizzato: \(optimizedImageViewFrame)")
                    print("📏 MaxZoom dimensions: \(maxImageWidth) x \(maxImageHeight)")
                } else {
                    print("ℹ️ Ottimizzazione non applicabile - foto troppo orizzontale per l'area")
                }
            }
            
            // Usa i valori ottimizzati o originali
            self.scrollView.frame = optimizedImageFrame
            self.imageView.frame = optimizedImageViewFrame
            
            // Per foto orizzontali ottimizzate, assicurati che l'imageView usi il contentMode corretto
            if isLandscape && optimizedMinScale > originalMinScale {
                self.imageView.contentMode = .scaleAspectFit
                print("🖼️ ContentMode impostato per espansione ottimizzata")
            }
            
            // Calcola zoom scales con il minimo ottimizzato
            let maxScale = max(5.0, optimizedMinScale * 5.0)  // Zoom massimo più generoso
            
            // Imposta zoom scales
            self.scrollView.minimumZoomScale = optimizedMinScale
            self.scrollView.maximumZoomScale = maxScale
            self.scrollView.zoomScale = optimizedMinScale
            self.minimumZoomScale = optimizedMinScale
            self.maximumZoomScale = maxScale
            
            // Content size deve permettere lo scroll completo dell'immagine ingrandita
            // Per l'ottimizzazione orizzontale, usa le dimensioni massime possibili
            let contentSize: CGSize
            if isLandscape && optimizedMinScale > originalMinScale {
                // Per foto orizzontali ottimizzate, content size deve essere abbastanza grande 
                // per contenere l'immagine al massimo zoom
                contentSize = CGSize(width: optimizedImageViewFrame.width, height: optimizedImageViewFrame.height)
                print("🔄 Content size ottimizzato per espansione: \(contentSize)")
            } else {
                contentSize = CGSize(width: optimizedImageViewFrame.width, height: optimizedImageViewFrame.height)
            }
            
            self.scrollView.contentSize = contentSize
            self.scrollView.contentInset = .zero
            self.scrollView.contentOffset = .zero
            
            // Non servono più insets per scroll indicators perché lo scrollView è limitato al riquadro
            self.scrollView.scrollIndicatorInsets = .zero
            
            // Old grain system calls removed
            
            print("🎯 ScrollView frame ottimizzato: \(optimizedImageFrame)")
            print("📐 ImageView frame ottimizzato: \(optimizedImageViewFrame)")
            print("🔍 Zoom scales ottimizzati - Min: \(optimizedMinScale), Max: \(maxScale)")
            if isLandscape {
                print("✅ OTTIMIZZAZIONE APPLICATA per foto orizzontale")
            }
            
            print("📱 ScrollView frame limitato al riquadro: \(optimizedImageFrame)")
            print("📐 ImageView frame: \(optimizedImageViewFrame)")
            print("🔍 Zoom scales - Min: \(optimizedMinScale), Max: \(maxScale)")
        }
    }
    
    /// Calcola la posizione di riferimento per la barra della grana e i pallini
    /// - Per foto 9:16 (verticali): usa la posizione reale dell'immagine
    /// - Per foto 3:4 e orizzontali: simula sempre una posizione come foto 3:4
    private func calculateGrainElementsReferencePosition() -> CGFloat {
        guard let imageSize = imageView?.image?.size else { 
            return scrollView.frame.maxY 
        }
        
        let aspect = imageSize.width / imageSize.height
        let isVertical916 = aspect <= (9.0/16.0 + 0.1) && aspect >= (9.0/16.0 - 0.1) // Tolleranza per 9:16
        
        if isVertical916 {
            // Per foto 9:16, usa la posizione reale dell'immagine
            print("📐 Grain UI: Foto 9:16 rilevata - usando posizione reale dell'immagine")
            return scrollView.frame.maxY
        } else {
            // Per tutte le altre foto (3:4, orizzontali, ecc.), simula posizione fissa 3:4
            print("📐 Grain UI: Foto non-9:16 rilevata (aspect: \(aspect)) - usando posizione fissa simulata 3:4")
            
            // Calcola dove sarebbe il bottom di una foto 3:4 nella stessa area disponibile
            let safeTop = self.view.safeAreaInsets.top
            let topReserved: CGFloat = safeTop + 6 + 50 + 6 // Stesso calcolo di setupInitialImageFrame
            let safeBottom = self.view.safeAreaInsets.bottom
            let hasFiltersBar = (self.filtersBarHostingController != nil)
            let bottomReserved: CGFloat = safeBottom + 16 + (hasFiltersBar ? 100 : 0)
            
            // Area utile disponibile
            let availableH = max(0, self.view.bounds.height - topReserved - bottomReserved)
            let availableW = max(0, self.view.bounds.width - 24)
            
            // Simula dimensioni di una foto 3:4
            let target34Aspect: CGFloat = 3.0/4.0
            var simulatedWidth: CGFloat
            var simulatedHeight: CGFloat
            
            if availableW / target34Aspect <= availableH {
                simulatedWidth = availableW
                simulatedHeight = availableW / target34Aspect
            } else {
                simulatedHeight = availableH
                simulatedWidth = availableH * target34Aspect
            }
            
            // Posizione Y dove finirebbe una foto 3:4
            let simulatedY = topReserved + (availableH - simulatedHeight) / 2
            let simulatedBottom = simulatedY + simulatedHeight
            
            print("📐 Simulazione 3:4: simulatedBottom=\(simulatedBottom), reale=\(scrollView.frame.maxY)")
            return simulatedBottom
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
        
        // Pillola unificata per Grana e Blur
        setupEffectsPill()
        
        NSLayoutConstraint.activate([
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            cancelButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            cancelButton.widthAnchor.constraint(equalToConstant: 50),
            cancelButton.heightAnchor.constraint(equalToConstant: 50),
            
            // Pillola effetti centrata
            effectsPillContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            effectsPillContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            effectsPillContainer.heightAnchor.constraint(equalToConstant: 50),
            
            applyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            applyButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            applyButton.widthAnchor.constraint(equalToConstant: 50),
            applyButton.heightAnchor.constraint(equalToConstant: 50)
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
        
        if false { // NAVIGAZIONE GERARCHICA: Old grain mode navigation removed
            // Update grain button appearance to neutral state
            updateGrainButtonAppearance()
            // Assicurati che la modalità corrente sia impostata su filtri
            currentEditMode = .filters
            // Piccolo delay per permettere alle animazioni di completarsi
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.updateUIForCurrentMode() // Questo si occuperà di mostrare la barra filtri
            }
            return
        }
        
        if isShowingBlurMode || isBlurIntensityBarVisible {
            print("🔙 Uscita da modalità blur - ritorno ai filtri")
            isShowingBlurMode = false
            hideBlurIntensityBar(showFiltersBar: false) // Non mostrare qui la barra filtri
            // Update blur button appearance to neutral state
            updateBlurButtonAppearance()
            // Assicurati che la modalità corrente sia impostata su filtri
            currentEditMode = .filters
            // Piccolo delay per permettere alle animazioni di completarsi
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.updateUIForCurrentMode() // Questo si occuperà di mostrare la barra filtri
            }
            return
        }
        
        // Se non siamo in modalità grana/blur, procedi con il comportamento normale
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
                                  highlights != 0.0 ||
                                  filterFade != 0.0
        
        // Controlla se ci sono modifiche della grana (new system only)
        let hasGrainChanges = filmGrainIntensity > 0.0
        
        // Controlla se ci sono modifiche del blur
        let hasBlurChanges = blurIntensity > 0.0
        let hasFilterAIChanges = isFilterAIActive

        let hasChanges = hasFilterChanges || hasToolAdjustments || hasGrainChanges || hasBlurChanges || hasFilterAIChanges
        
        print("🔍 Controllo modifiche non salvate:")
        print("   - Immagine già salvata: \(hasBeenSaved)")
        print("   - Filtri applicati: \(hasFilterChanges) (indice: \(selectedFilterIndex))")
        print("   - Regolazioni strumenti: \(hasToolAdjustments)")
        print("   - Grana modificata: \(hasGrainChanges) (film grain intensità: \(filmGrainIntensity))")
        print("   - Blur modificato: \(hasBlurChanges) (intensità: \(blurIntensity))")
        print("   - FilterAI attiva: \(hasFilterAIChanges) (intensità: \(filterAIIntensity))")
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
    
    private func saveInApp(showSuccessPopup: Bool = true, completion: (() -> Void)? = nil) {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)

        // SMART SAVE: Se l'immagine è stata ridimensionata per l'editing, applica le modifiche all'originale
        let imageToSave: UIImage
        
        if isImageResizedForEditing {
            print("🔧 SMART SAVE: Applicando modifiche all'immagine originale ad alta risoluzione...")
            print("   📷 Originale: \(originalImage.size)")
            print("   🎞️ Grana attiva: \("Grain System Removed")")
            print("   🔆 Intensità grana: \(0.0)")
            print("   🎨 Filtro attivo: \(selectedFilterIndex)")
            
            // Applica tutte le modifiche all'immagine originale ad alta risoluzione
            let highResImage = applyAllModificationsToOriginalImage()
            // Ottimizza per il salvataggio finale
            imageToSave = highResImage.optimizedForSaving()
            print("📊 Immagine finale ottimizzata: \(imageToSave.size)")
        } else {
            print("💾 Salvataggio: verificando che l'immagine abbia tutte le modifiche...")
            print("   🎞️ Grana attiva: \("Grain System Removed")")
            print("   🔆 Intensità grana: \(0.0)")
            print("   🎨 Filtro attivo: \(selectedFilterIndex)")
            
            // Se c'è grana ma l'immagine potrebbe non averla, riapplica tutto
            if false {
                print("🔄 Riapplicando modifiche finali prima del salvataggio...")
                refreshCurrentImage()
            }
            
            // Ottimizza l'immagine corrente per il salvataggio
            imageToSave = currentImage.optimizedForSaving()
        }

        saveCurrentEdits()

        if let identifier = photoIdentifier {
            saveOriginalImageToDisk(identifier: identifier)
        }

        onImageEdited?(imageToSave)

        // Imposta il flag per indicare che l'immagine è stata salvata
        hasBeenSaved = true

        // Mostra il popup di successo solo se richiesto
        if showSuccessPopup {
            self.showSuccessPopup(completion: completion)
        } else {
            // Se non mostriamo il popup, chiama subito il completion
            completion?()
        }

        // Non chiudere più automaticamente l'editor dopo il salvataggio
    }
    // Mostra un popup centrale con cerchio e checkmark per conferma salvataggio
    private func showSuccessPopup(completion: (() -> Void)? = nil) {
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
                // Chiama il completion handler dopo che il popup è scomparso
                completion?()
            })
        })
    }
    
    private func saveOriginalImageToDisk(identifier: String) {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        
        // Salva sempre l'immagine ORIGINALE intatta (una sola volta)
        let originalImageURL = documentsDirectory.appendingPathComponent("original_\(identifier).jpg")
        if !FileManager.default.fileExists(atPath: originalImageURL.path) {
            // Ottimizza l'immagine per il salvataggio (rimuove alpha se non necessario)
            let optimizedImage = originalImage.optimizedForSaving()
            
            guard let originalImageData = optimizedImage.jpegData(compressionQuality: 0.95) else {
                print("❌ Errore nella conversione dell'immagine originale ottimizzata in Data")
                return
            }
            
            do {
                try originalImageData.write(to: originalImageURL)
                print("✅ Immagine ORIGINALE ottimizzata salvata su disco: \(originalImageURL.path)")
                print("📊 Dimensioni originali: \(originalImage.size), ottimizzate: \(optimizedImage.size)")
            } catch {
                print("❌ Errore nel salvataggio dell'immagine originale: \(error)")
            }
        } else {
            print("📁 Immagine originale già esistente, non sovrascritta")
        }
        
        // I parametri sono già salvati tramite saveCurrentEdits()
        // Non salviamo più l'immagine "edited" - le modifiche vengono applicate sempre al volo sull'originale
        print("✅ Salvataggio completato - parametri memorizzati per riapplicazione successiva")
    }
    
    // Rimosso il metodo shareImage: ora non è più presente il tasto di condivisione
    
    // Rimosso il menu legacy e la condivisione: ora solo salvataggio

    @objc private func saveButtonTapped() {
        // Salva la foto nell'app mostrando il popup di successo
        saveInApp(showSuccessPopup: true) { [weak self] in
            // Dopo che l'utente ha visto il popup di conferma,
            // torna automaticamente alla HomeViewController
            self?.dismiss(animated: true)
        }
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
        let currentScale = scrollView.zoomScale
        let minScale = scrollView.minimumZoomScale
        let maxScale = scrollView.maximumZoomScale
        
        if currentScale == minScale {
            // Se siamo al minimo, zoom al punto toccato con una scala intermedia
            let location = gesture.location(in: imageView)
            let targetScale = min(maxScale, minScale * 2.5)
            let zoomRect = calculateZoomRectForScale(targetScale, withCenter: location)
            scrollView.zoom(to: zoomRect, animated: true)
        } else {
            // Se siamo zoomati, torna al minimo (fit to screen)
            scrollView.setZoomScale(minScale, animated: true)
        }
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
    
    // MARK: - Helper Methods
    
    // Cancella tutte le operazioni asincrone in corso
    private func cancelAllOperations() {
        currentFilterOperation?.cancel()
        currentAdjustmentOperation?.cancel()
        
        currentFilterOperation = nil
        currentAdjustmentOperation = nil
        
        // Genera nuovi ID per invalidare tutte le operazioni precedenti
        currentFilterOperationID = UUID()
        currentAdjustmentOperationID = UUID()
    }
    
    private func calculateZoomRectForScale(_ scale: CGFloat, withCenter center: CGPoint) -> CGRect {
        // Converti il centro dall'immagine allo scroll view
        let scrollViewSize = scrollView.bounds.size
        
        // Calcola la dimensione del rettangolo di zoom
        let zoomWidth = scrollViewSize.width / scale
        let zoomHeight = scrollViewSize.height / scale
        
        // Centra il rettangolo sul punto toccato
        let zoomX = center.x - (zoomWidth / 2)
        let zoomY = center.y - (zoomHeight / 2)
        
        return CGRect(x: zoomX, y: zoomY, width: zoomWidth, height: zoomHeight)
    }
    
    private func showToast(message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        present(alert, animated: true)
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            alert.dismiss(animated: true)
        }
    }

    private func updateFilterSelection(_ index: Int) {
        selectedFilterIndex = index
        print("✅ Filtro selezionato aggiornato all'indice: \(index)")
        updateFiltersBarSelection()
    }

    private func hideFiltersLoadingIndicator() {
        filtersLoadingIndicator?.removeFromSuperview()
        filtersLoadingIndicator = nil
    }
    
    // MARK: - Original Image Preview
    
    private func showOriginalImage() {
        guard !isShowingOriginal else { return }
        
        // Controlla se ci sono modifiche da mostrare (inclusa la grana)
        let hasModifications = selectedFilterIndex > 0 || hasAnyAdjustments()
        
        if !hasModifications {
            // Se non ci sono modifiche, mostra un feedback breve che è già l'originale
            showNoModificationsLabel()
            return
        }
        
        isShowingOriginal = true
        
        // Usa l'immagine base pulita appropriata per l'editing (stesse dimensioni dell'immagine corrente)
        let cleanBaseImage = getCleanBaseImageForEditing()
        imageView.image = cleanBaseImage
        
        // Feedback aptico
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // Mostra la label "Originale"
        showOriginalLabel()
        
        print("👁️ Mostrando immagine originale (versione editing)")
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
        label.textColor = MOYAColors.mainText
        label.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.95)
        label.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        label.textAlignment = .center
        label.layer.cornerRadius = 14
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        
        // Bordo stile MOYA
        label.layer.borderWidth = 2
        label.layer.borderColor = MOYAColors.uiElements.cgColor
        
        // Ombra stile MOYA
        label.layer.shadowColor = MOYAColors.mainText.cgColor
        label.layer.shadowOffset = CGSize(width: 0, height: 3)
        label.layer.shadowRadius = 6
        label.layer.shadowOpacity = 0.25
        
        view.addSubview(label)
        
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            label.heightAnchor.constraint(equalToConstant: 40),
            label.widthAnchor.constraint(greaterThanOrEqualToConstant: 120),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -20)
        ])
        
        originalPreviewLabel = label
        
        // Animazione di entrata elegante
        label.alpha = 0.0
        label.transform = CGAffineTransform(scaleX: 0.8, y: 0.8).translatedBy(x: 0, y: -10)
        
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [.curveEaseOut], animations: {
            label.alpha = 1.0
            label.transform = .identity
        })
    }
    
    private func hideOriginalLabel() {
        guard let label = originalPreviewLabel else { return }
        
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [.curveEaseIn], animations: {
            label.alpha = 0.0
            label.transform = CGAffineTransform(scaleX: 0.9, y: 0.9).translatedBy(x: 0, y: -5)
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
               highlights != 0.0 ||
               filterFade != 0.0 ||
               blurIntensity > 0.0 ||
               filmGrainIntensity > 0.0 ||
               isFilterAIActive
    }
    
    private func showNoModificationsLabel() {
        // Feedback aptico leggero
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // Contenitore con padding per simulare contentInsets
        let containerView = UIView()
        containerView.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.95)
        containerView.layer.cornerRadius = 20
        containerView.clipsToBounds = true
        containerView.translatesAutoresizingMaskIntoConstraints = false
        
        // Bordo stile MOYA
        containerView.layer.borderWidth = 2
        containerView.layer.borderColor = MOYAColors.uiElements.cgColor
        
        // Ombra stile MOYA
        containerView.layer.shadowColor = MOYAColors.mainText.cgColor
        containerView.layer.shadowOffset = CGSize(width: 0, height: 3)
        containerView.layer.shadowRadius = 6
        containerView.layer.shadowOpacity = 0.25
        
        let label = UILabel()
        label.text = "Nessuna modifica applicata".loc
        label.textColor = MOYAColors.mainText
        label.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        label.textAlignment = .center
        label.numberOfLines = 0 // Permette linee illimitate
        label.lineBreakMode = .byWordWrapping
        label.translatesAutoresizingMaskIntoConstraints = false
        
        containerView.addSubview(label)
        view.addSubview(containerView)
        
        NSLayoutConstraint.activate([
            // Container constraints
            containerView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            containerView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            containerView.heightAnchor.constraint(greaterThanOrEqualToConstant: 70),
            containerView.widthAnchor.constraint(lessThanOrEqualToConstant: 320),
            containerView.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 30),
            containerView.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -30),
            
            // Label constraints with padding inside container
            label.topAnchor.constraint(equalTo: containerView.topAnchor, constant: 16),
            label.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 20),
            label.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            label.bottomAnchor.constraint(equalTo: containerView.bottomAnchor, constant: -16)
        ])
        
        // Animazione di entrata e uscita automatica elegante
        containerView.alpha = 0.0
        containerView.transform = CGAffineTransform(scaleX: 0.8, y: 0.8).translatedBy(x: 0, y: 20)
        
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: [.curveEaseOut], animations: {
            containerView.alpha = 1.0
            containerView.transform = .identity
        }) { _ in
            UIView.animate(withDuration: 0.3, delay: 1.2, options: [.curveEaseIn], animations: {
                containerView.alpha = 0.0
                containerView.transform = CGAffineTransform(scaleX: 0.9, y: 0.9).translatedBy(x: 0, y: -10)
            }) { _ in
                containerView.removeFromSuperview()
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
                // Prima creazione: mostra immediatamente senza animazione
                if let barView = filtersBarHostingController?.view {
                    view.bringSubviewToFront(barView)
                    barView.isHidden = false
                    barView.alpha = 1.0
                }
            } else {
                // Barra già esistente: animazione fluida per la comparsa
                if let barView = filtersBarHostingController?.view {
                    view.bringSubviewToFront(barView)
                    
                    // Se la barra è nascosta, animala in entrata
                    if barView.isHidden || barView.alpha < 1.0 {
                        barView.isHidden = false
                        barView.alpha = 0
                        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn]) {
                            barView.alpha = 1
                        }
                    } else {
                        barView.isHidden = false
                    }
                }
            }
            print("✅ Modalità filtri attiva - PhotoEditFiltersBarView visibile")
        case .tools:
            if toolsBarHostingController == nil {
                setupToolsBar()
            } else {
                // Anche se esiste già, potrebbero essere cambiati i parametri
                // quindi ricreiamola per essere sicuri che mostri i valori corretti
                toolsBarHostingController?.view.removeFromSuperview()
                toolsBarHostingController?.removeFromParent()
                toolsBarHostingController = nil
                setupToolsBar()
                print("🔄 Interfaccia strumenti ricreata con parametri aggiornati")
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
        
        let filtersBar = self.createFiltersBarView()
        
        let hostingController = UIHostingController(rootView: AnyView(filtersBar))
        self.filtersBarHostingController = hostingController
        
        // Sfondo trasparente per il hosting controller
        hostingController.view.backgroundColor = UIColor.clear
        
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Assicurati che la barra dei filtri sia sempre sopra tutto
        view.bringSubviewToFront(hostingController.view)
        
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingSelectionBarBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingSelectionBarHeight)
        ])
        
        print("✅ PhotoEditFiltersBarView creata e configurata")
        print("📐 Frame atteso: bottom=\(floatingSelectionBarBottomInset), height=\(floatingSelectionBarHeight)")
        print("🎯 Filtro attualmente selezionato: \(selectedFilterIndex)")
    }

    private func createEffectsToolsBarView() -> PhotoEditEffectsToolsBarView {
        PhotoEditEffectsToolsBarView(
            grainActive: isFilmGrainControlsVisible || filmGrainIntensity > 0.0,
            blurActive: isBlurIntensityBarVisible || blurIntensity > 0.0,
            exposureActive: isExposureIntensityBarVisible || exposure != 0.0,
            highlightsActive: isHighlightsIntensityBarVisible || highlights != 0.0
        ) { [weak self] tool in
            self?.handleEffectsToolSelection(tool)
        }
    }

    private func setupEffectsToolsBar() {
        if let effectsToolsBarHostingController {
            effectsToolsBarHostingController.view.removeFromSuperview()
            effectsToolsBarHostingController.removeFromParent()
            self.effectsToolsBarHostingController = nil
        }

        let hostingController = UIHostingController(rootView: AnyView(createEffectsToolsBarView()))
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.isHidden = true

        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)

        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingSelectionBarBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingSelectionBarHeight)
        ])

        effectsToolsBarHostingController = hostingController
    }

    private func showEffectsToolsBar() {
        if effectsToolsBarHostingController == nil {
            setupEffectsToolsBar()
        } else {
            effectsToolsBarHostingController?.rootView = AnyView(createEffectsToolsBarView())
        }

        guard let barView = effectsToolsBarHostingController?.view else { return }

        filtersBarHostingController?.view.isHidden = true
        toolsBarHostingController?.view.isHidden = true
        isEffectsToolsBarVisible = true
        barView.isHidden = false
        barView.alpha = 0
        view.bringSubviewToFront(barView)

        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn]) {
            barView.alpha = 1
        }

        updateEffectsToolsButtonAppearance()
    }

    private func hideEffectsToolsBar(showFiltersBar: Bool = true) {
        guard let barView = effectsToolsBarHostingController?.view else {
            isEffectsToolsBarVisible = false
            updateEffectsToolsButtonAppearance()
            if showFiltersBar {
                filtersBarHostingController?.view.isHidden = false
            }
            return
        }

        isEffectsToolsBarVisible = false

        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut]) {
            barView.alpha = 0
        } completion: { _ in
            barView.isHidden = true
            barView.alpha = 1

            if showFiltersBar {
                self.filtersBarHostingController?.view.isHidden = false
                if let filtersBar = self.filtersBarHostingController?.view {
                    self.view.bringSubviewToFront(filtersBar)
                }
            }
        }

        updateEffectsToolsButtonAppearance()
    }

    private func handleEffectsToolSelection(_ tool: PhotoEditEffectsToolsBarView.Tool) {
        hideEffectsToolsBar(showFiltersBar: false)

        switch tool {
        case .grain:
            grainButtonTapped()
        case .blur:
            blurButtonTapped()
        case .exposure:
            if isFilmGrainControlsVisible {
                hideFilmGrainControls(showFiltersBar: false)
            }
            if isBlurIntensityBarVisible {
                hideBlurIntensityBar(showFiltersBar: false)
            }
            if isHighlightsIntensityBarVisible {
                hideHighlightsIntensityBar(showFiltersBar: false)
            }
            showExposureIntensityBar()
        case .highlights:
            if isFilmGrainControlsVisible {
                hideFilmGrainControls(showFiltersBar: false)
            }
            if isBlurIntensityBarVisible {
                hideBlurIntensityBar(showFiltersBar: false)
            }
            if isExposureIntensityBarVisible {
                hideExposureIntensityBar(showFiltersBar: false)
            }
            showHighlightsIntensityBar()
        }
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
                } else if wasDragging {
                    // Timer disabilitato - rimozione sistema stati per memoria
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
    
    private func setupGrainView() {
        // La modalità grana ora usa i pallini e gesture direttamente
        // Non c'è più bisogno di una vista separata
        print("✅ Modalità grana configurata con pallini e gesture")
    }
    
    private func applyGrainEffect() {
        print("🎞️ applyGrainEffect: usando refreshCurrentImage per ricomporre")
        refreshCurrentImage()
    }
    
    private func applyBlurEffect() {
        print("🌫️ applyBlurEffect: usando refreshCurrentImage per ricomporre")
        refreshCurrentImage()
    }
    
    // MARK: - GPU Helper Methods
    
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
        if let cachedResult = trySmartCacheRetrieval(filterIndex: index) {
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
           let cachedCIImage = preloader.getPreloadedFilterCIImage(at: index) {
            
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.currentFilterOperationID == operationID else { return }
                
                if let cgImage = self.ciContext.createCGImage(cachedCIImage, from: cachedCIImage.extent) {
                    // PRESERVA L'ORIENTAMENTO ORIGINALE per evitare rotazioni indesiderate
                    let finalImage = UIImage(cgImage: cgImage, scale: self.originalImage.scale, orientation: self.originalImage.imageOrientation)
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
                    
                    let finalCIImage: CIImage = filteredCIImage
                    
                    // Render finale
                    if let cgImage = self.ciContext.createCGImage(finalCIImage, from: finalCIImage.extent) {
                        // PRESERVA L'ORIENTAMENTO ORIGINALE per evitare rotazioni indesiderate
                        let finalImage = UIImage(cgImage: cgImage, scale: self.originalImage.scale, orientation: self.originalImage.imageOrientation)
                        
                        DispatchQueue.main.async {
                            guard self.currentFilterOperationID == operationID else { return }
                            self.displayResult(finalImage)
                            
                            let elapsed = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
                            print("🔥 METAL GPU: \(String(format: "%.2f", elapsed))ms")
                            self.performanceMetrics["last_operation_time"] = elapsed
                            
                            // Registra per smart cache
                            self.smartCache.recordFilterUsage(self.selectedFilterIndex)
                        }
                        return
                    }
                }
                
                // Fallback al metodo originale se Metal fallisce
                self.applyFilter(at: index)
            }
        }
    }
    
    private func trySmartCacheRetrieval(filterIndex: Int) -> UIImage? {
        // Implementazione cache smart - per ora placeholder
        // Qui potresti implementare una cache intelligente che salva risultati
        return nil
    }
    
    /// Nuovo metodo per selezionare un filtro usando la logica di ricomposizione
    func selectFilter(at index: Int) {
        guard index >= 0 && index < filters.count else {
            print("❌ Indice filtro non valido: \(index)")
            return
        }
        
        let filterName = filters[index]
        print("🎯 Selezione filtro: \(filterName) (indice \(index))")
        
        // Aggiorna l'indice del filtro selezionato
        selectedFilterIndex = index
        filterAI(forceReanalysis: true)
        
        // Ricomponi l'immagine finale con tutti gli effetti
        refreshCurrentImage()
        
        // Feedback aptico
        let generator = UISelectionFeedbackGenerator()
        generator.selectionChanged()
        
        print("✅ Filtro selezionato e applicato")
    }
    
    /// CRASH FIX: Versione thread-safe per selezionare filtri (iPhone 13 fix)
    private func selectFilterSafely(at index: Int) {
        guard index >= 0 && index < filters.count else {
            print("❌ Indice filtro non valido: \(index)")
            return
        }
        
        let filterName = filters[index]
        print("🎯 Selezione filtro thread-safe: \(filterName) (indice \(index))")
        
        // Marca come in elaborazione per prevenire doppi tap
        DispatchQueue.main.async { [weak self] in
            self?.isCurrentlyProcessing = true
        }
        
        // Controlla se l'oggetto esiste ancora
        guard !Thread.isMainThread else {
            print("❌ selectFilterSafely chiamato nel main thread")
            return
        }
        
        // Ricomponi l'immagine finale in background
        autoreleasepool {
            refreshCurrentImageSafely()
        }
        
        // Torna al main thread per aggiornare l'UI
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            
            // Feedback aptico solo se ancora valido
            if !self.isCurrentlyProcessing {
                return
            }
            
            let generator = UISelectionFeedbackGenerator()
            generator.selectionChanged()
            
            // Termina elaborazione
            self.isCurrentlyProcessing = false
            
            print("✅ Filtro selezionato e applicato in modo thread-safe")
        }
    }
    
    /// CRASH FIX: Nuova implementazione completamente thread-safe per iPhone 13
    private func applyFilterThreadSafe(at index: Int) {
        // Cancella operazioni precedenti
        currentFilterOperation?.cancel()
        
        // Aggiorna subito l'indice del filtro selezionato
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.selectedFilterIndex = index
            self.filterAI(forceReanalysis: true)
            
            // Usa refreshCurrentImage per mantenere tutti gli effetti (inclusa la grana)
            self.refreshCurrentImage()
            
            // Cleanup
            self.releaseFilterOperation()
            
            let filterName = index < self.filters.count ? self.filters[index] : "Sconosciuto"
            print("✅ Filtro applicato mantenendo grana: \(filterName) (indice \(index))")
        }
    }
    
    /// Rilascia l'operazione filtro corrente (thread-safe)
    private func releaseFilterOperation() {
        filterOperationLock.lock()
        isFilterOperationInProgress = false
        filterOperationLock.unlock()
    }
    
    private func displayResult(_ image: UIImage) {
        self.currentImage = image
        self.imageView.image = image
        self.isCurrentlyProcessing = false
        
        // Aggiorna filteredImage per altre operazioni
        self.filteredImage = image
    }
    
    private func applyFilter(at index: Int) {
        guard index >= 0 && index < filters.count else {
            print("❌ Indice filtro non valido: \(index)")
            return
        }

        if scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
            scrollView.contentOffset = .zero
        }

        isCurrentlyProcessing = true
        selectedFilterIndex = index

        if isFilterAIActive {
            filterAI(forceReanalysis: true)
        }

        refreshCurrentImage()
        isCurrentlyProcessing = false

        let filterName = filters[index]
        print("✅ Filtro applicato con pipeline AI -> filtro -> finitura: \(filterName)")
    }

    private func applyAdjustments() {
        print("🎯 applyAdjustments: usando refreshCurrentImage per ricomporre")
        
        // Cancella il timer precedente se esiste
        adjustmentTimer?.invalidate()
        
        // Debounce per evitare troppi aggiornamenti
        let debounce: TimeInterval = isDraggingAdjustmentSlider ? 0.02 : 0.08
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: debounce, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.refreshCurrentImage()
        }
    }
    
    private func saveCurrentEdits() {
        guard let identifier = photoIdentifier else {
            print("⚠️ Nessun identificatore foto disponibile per salvare le modifiche")
            return
        }
        
        // Salva tutti i parametri di editing per permettere la modifica successiva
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
        if self.filterGrain != 0.0 {
            adjustments["filterGrain"] = self.filterGrain
        }
        if self.filterFade != 0.0 {
            adjustments["filterFade"] = self.filterFade
        }

        if blurIntensity > 0.0 {
            adjustments["blurIntensity"] = blurIntensity
            print("💾 Salvando blur con intensità: \(blurIntensity)")
        }
        
        // Salva i parametri del nuovo sistema Film Grain VSCO
        if filmGrainIntensity > 0.0 {
            adjustments["filmGrainIntensity"] = filmGrainIntensity
            print("💾 Salvando Film Grain VSCO intensità: \(filmGrainIntensity)")
        }
        if filmGrainSize != 1.0 {
            adjustments["filmGrainSize"] = filmGrainSize
            print("💾 Salvando Film Grain VSCO dimensione: \(filmGrainSize)")
        }

        let hasOtherEdits = selectedFilterIndex > 0 ||
            brightness != 0.0 ||
            contrast != 1.0 ||
            saturation != 1.0 ||
            exposure != 0.0 ||
            shadows != 0.0 ||
            highlights != 0.0 ||
            filterGrain != 0.0 ||
            filterFade != 0.0 ||
            blurIntensity > 0.0 ||
            filmGrainIntensity > 0.0 ||
            filmGrainSize != 1.0

        if isFilterAIActive || hasOtherEdits {
            adjustments["filterAIEnabled"] = smartVintageEnabled
            adjustments["filterAIIntensity"] = filterAIIntensity
            adjustments["smartVintageEnabled"] = smartVintageEnabled
        }

        if isFilterAIActive && hasLoadedSmartVintageLook {
            adjustments["filterAIBrightness"] = smartVintageLook.brightness
            adjustments["filterAIContrast"] = smartVintageLook.contrast
            adjustments["filterAISaturation"] = smartVintageLook.saturation
            adjustments["filterAIExposure"] = smartVintageLook.exposure
            adjustments["filterAIShadows"] = smartVintageLook.shadows
            adjustments["filterAIFade"] = smartVintageLook.fade
            adjustments["filterAIBlackLift"] = smartVintageLook.blackLift
            adjustments["filterAICoolTint"] = smartVintageLook.coolTint
            adjustments["filterAIVignette"] = smartVintageLook.vignetteIntensity
            adjustments["filterAIBlur"] = smartVintageLook.blurIntensity
            adjustments["filterAIFilmGrainIntensity"] = smartVintageLook.filmGrainIntensity
            adjustments["filterAIFilmGrainSize"] = smartVintageLook.filmGrainSize
            adjustments["smartVintageBrightness"] = smartVintageLook.brightness
            adjustments["smartVintageContrast"] = smartVintageLook.contrast
            adjustments["smartVintageSaturation"] = smartVintageLook.saturation
            adjustments["smartVintageExposure"] = smartVintageLook.exposure
            adjustments["smartVintageShadows"] = smartVintageLook.shadows
            adjustments["smartVintageFade"] = smartVintageLook.fade
            adjustments["smartVintageBlackLift"] = smartVintageLook.blackLift
            adjustments["smartVintageCoolTint"] = smartVintageLook.coolTint
            adjustments["smartVintageVignette"] = smartVintageLook.vignetteIntensity
            adjustments["smartVintageBlur"] = smartVintageLook.blurIntensity
            adjustments["smartVintageFilmGrainIntensity"] = smartVintageLook.filmGrainIntensity
            adjustments["smartVintageFilmGrainSize"] = smartVintageLook.filmGrainSize
        }
        
        let filterName = selectedFilterIndex > 0 ? filterManager.filterName(at: selectedFilterIndex) : nil
        filterManager.saveFilterState(
            identifier: identifier,
            filterName: filterName,
            intensity: 1.0,
            adjustments: adjustments.isEmpty ? nil : adjustments
        )
        
        print("💾 Parametri di editing salvati per foto \(identifier)")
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
// MARK: - Zoom & Chrome helpers
}
extension PhotoEditViewController {
    private var filtersBarHeight: CGFloat { 100 }
    private var filtersBarGap: CGFloat { 16 }

    private func setFiltersBarHidden(_ hidden: Bool, animated: Bool = true) {
        guard let bar = filtersBarHostingController?.view else { return }
        
        let changes = {
            bar.alpha = hidden ? 0 : 1
            bar.isUserInteractionEnabled = !hidden
            // Quando la barra diventa visibile, assicurati che sia sopra tutto
            if !hidden {
                self.view.bringSubviewToFront(bar)
            }
        }
        animated ? UIView.animate(withDuration: 0.2, animations: changes) : changes()
    }

    private func applyContentInsetsForChrome(hidden: Bool) {
        guard let scrollView = scrollView else { return }
        let safeB = view.safeAreaInsets.bottom
        let bottom = hidden ? safeB : (safeB + filtersBarGap + filtersBarHeight)
        var inset = scrollView.contentInset
        inset.bottom = max(inset.top, bottom)
        scrollView.contentInset = inset
        scrollView.scrollIndicatorInsets = inset
    }

    private func centerImageAfterZoom() {
        guard let scrollView = scrollView, let imageView = imageView else { return }
        
        let zoomScale = scrollView.zoomScale
        let scrollSize = scrollView.bounds.size
        
        // Se siamo al zoom minimo, non fare nulla - lascio che resetToOriginalPosition() gestisca
        if abs(zoomScale - scrollView.minimumZoomScale) < 0.01 {
            return
        }
        
        // Centra semplicemente l'immagine nello scrollView limitato
        let imageSize = imageView.frame.size
        let hPad = max(0, (scrollSize.width - imageSize.width) / 2)
        let vPad = max(0, (scrollSize.height - imageSize.height) / 2)
        
        let inset = UIEdgeInsets(top: vPad, left: hPad, bottom: vPad, right: hPad)
        
        scrollView.contentInset = inset
        scrollView.scrollIndicatorInsets = inset
        scrollView.contentSize = imageSize
    }
}

// MARK: - UIScrollViewDelegate

extension PhotoEditViewController: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return imageView
    }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        // Non nascondere più la barra filtri durante lo zoom
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        // Se siamo tornati al zoom minimo, ripristina immediatamente la posizione originale
        if abs(scale - scrollView.minimumZoomScale) < 0.01 {
            // Reset immediato senza animazione per evitare scatti
            resetToOriginalPosition()
        } else {
            centerImageAfterZoom()
        }
    }
    
    /// Reset completo alla posizione originale dell'immagine
    private func resetToOriginalPosition() {
        guard let currentImg = imageView.image else { return }
        
        let imageSize = currentImg.size
        let aspect = imageSize.width / imageSize.height
        let safeTop = view.safeAreaInsets.top
        let safeBottom = view.safeAreaInsets.bottom
        
        // Calcola esattamente come nel setup iniziale
        let topReserved: CGFloat = safeTop + 6 + 50 + 6
        let hasFiltersBar = (filtersBarHostingController != nil)
        let bottomReserved: CGFloat = safeBottom + 16 + (hasFiltersBar ? 100 : 0)
        
        let availableH = max(0, view.bounds.height - topReserved - bottomReserved)
        let availableW = max(0, view.bounds.width - 24)
        
        var pw: CGFloat
        var ph: CGFloat
        if availableW / aspect <= availableH {
            pw = availableW
            ph = availableW / aspect
        } else {
            ph = availableH
            pw = availableH * aspect
        }
        
        let px = (view.bounds.width - pw) / 2
        let py = topReserved + (availableH - ph) / 2
        
        // Con il nuovo sistema, aggiorna solo zoom e content del scrollView
        // Il frame dello scrollView rimane fisso al riquadro dell'immagine
        scrollView.contentInset = .zero
        scrollView.contentOffset = .zero
        scrollView.contentSize = CGSize(width: pw, height: ph)
        
        // L'imageView nell'origine del scrollView
        imageView.frame = CGRect(x: 0, y: 0, width: pw, height: ph)
        
        print("🔄 Reset: ScrollView mantiene frame, ImageView resettata a: \(CGRect(x: 0, y: 0, width: pw, height: ph))")
    }
    
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerImageAfterZoom()
    }
    
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // Nascondi la label "Originale" se l'utente inizia a scrollare/zoomare
        if isShowingOriginal {
            hideOriginalImage()
        }
    }
}

// MARK: - UIImage Extension

extension UIImage {
    func resized(to size: CGSize) -> UIImage? {
        // Per immagini opache (foto normali), usa opaque=true per ottimizzare memoria e prestazioni
        let isOpaque = !hasAlphaChannel()
        
        UIGraphicsBeginImageContextWithOptions(size, isOpaque, self.scale)
        defer { UIGraphicsEndImageContext() }
        
        // Se l'immagine è opaca, riempi con bianco per evitare artefatti
        if isOpaque {
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
        }
        
        draw(in: CGRect(origin: .zero, size: size))
        return UIGraphicsGetImageFromCurrentImageContext()
    }
    
    /// Verifica se l'immagine ha un canale alpha effettivo
    private func hasAlphaChannel() -> Bool {
        guard let cgImage = self.cgImage else { return false }
        
        let alphaInfo = cgImage.alphaInfo
        switch alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return false
        case .first, .last, .premultipliedFirst, .premultipliedLast, .alphaOnly:
            return true
        @unknown default:
            return false
        }
    }
    
    /// Crea una versione ottimizzata per il salvataggio (senza alpha se non necessario)
    func optimizedForSaving() -> UIImage {
        // Se l'immagine non ha alpha, restituisci l'originale
        if !hasAlphaChannel() {
            return self
        }
        
        // Se ha alpha ma è completamente opaca, crea versione senza alpha
        let size = self.size
        UIGraphicsBeginImageContextWithOptions(size, true, self.scale) // opaque = true
        defer { UIGraphicsEndImageContext() }
        
        // Riempi con bianco come background
        UIColor.white.setFill()
        UIRectFill(CGRect(origin: .zero, size: size))
        
        // Disegna l'immagine sopra
        draw(in: CGRect(origin: .zero, size: size))
        
        return UIGraphicsGetImageFromCurrentImageContext() ?? self
    }
}

extension CGRect {
    func scaled(to size: CGSize) -> CGRect {
        let aspectRatio = min(size.width / width, size.height / height)
        let scaledSize = CGSize(width: width * aspectRatio, height: height * aspectRatio)
        return CGRect(origin: .zero, size: scaledSize)
    }
}

// MARK: - PhotoEditViewController + Filters

extension PhotoEditViewController {
    private func createFiltersBarView() -> PhotoEditFiltersBarView {
        print("🏗️ Creando PhotoEditFiltersBarView con selectedFilterIndex: \(selectedFilterIndex)")
        return PhotoEditFiltersBarView(
            selectedIndex: Binding(
                get: { [weak self] in
                    let currentIndex = self?.selectedFilterIndex ?? 0
                    print("� PhotoEditFiltersBarView binding GET: \(currentIndex)")
                    return currentIndex
                },
                set: { [weak self] newIndex in
                    guard let self = self else { return }
                    print("� PhotoEditFiltersBarView binding SET: \(newIndex) (old: \(self.selectedFilterIndex))")
                    if self.selectedFilterIndex != newIndex {
                        self.selectedFilterIndex = newIndex
                        print("✅ selectedFilterIndex aggiornato a: \(self.selectedFilterIndex)")
                    }
                }
            ),
            onFilterSelected: { [weak self] index in
                guard let self = self else { return }
                print("🎯 PhotoEditFiltersBarView - onFilterSelected: \(index)")

                // CRASH FIX: Protezione contro tap rapidi multipli
                let currentTime = Date().timeIntervalSince1970
                if currentTime - self.lastFilterSelectionTime < 0.3 {
                    print("⚠️ Tap troppo rapido, ignorando per evitare crash")
                    return
                }
                self.lastFilterSelectionTime = currentTime

                // Controllo di sicurezza per indice valido
                guard index >= 0 && index < self.filters.count else {
                    print("❌ Indice filtro non valido: \(index)")
                    return
                }

                // CRASH FIX: Nuova protezione thread-safe per iPhone 13
                self.filterOperationLock.lock()
                let wasInProgress = self.isFilterOperationInProgress
                if !wasInProgress {
                    self.isFilterOperationInProgress = true
                }
                self.filterOperationLock.unlock()
                
                guard !wasInProgress else {
                    print("⚠️ Operazione filtro già in corso, ignorando selezione")
                    return
                }

                // 🧠 SMART CACHE: Registra uso filtro per apprendimento (thread-safe)
                DispatchQueue.global(qos: .utility).async {
                    self.smartCache.recordFilterUsage(index)
                }
                
                // 📊 PERFORMANCE: Monitora cambio filtro
                let startTime = CFAbsoluteTimeGetCurrent()
                self.performanceMetrics["filter_selection_start"] = startTime

                // Aggiorna la selezione immediatamente per l'UI
                self.selectedFilterIndex = index
                
                // Feedback aptico immediato
                self.selectionFeedback.selectionChanged()
                
                // Aggiorna l'UI subito per responsività
                self.filtersBarHostingController?.rootView = AnyView(self.createFiltersBarView())
                
                // CRASH FIX: Nuova implementazione completamente thread-safe per iPhone 13
                self.applyFilterThreadSafe(at: index)
            },
            onPremiumRequired: { [weak self] in
                guard let self = self else { return }
                print("💎 PhotoEdit - Richiesto premium per cartella filtri")
                self.showPremiumRequiredForFoldersAlert()
            },
            isCurrentPhotoUnlocked: self.isCurrentPhotoUnlocked
        )
    }
    
    private func refreshFiltersBarUI() {
        guard let filtersBarHostingController = filtersBarHostingController else { return }
        
        print("🔄 refreshFiltersBarUI con selectedFilterIndex: \(selectedFilterIndex)")
        
        DispatchQueue.main.async {
            // Ricrea completamente la vista con il nuovo index
            let newView = self.createFiltersBarView()
            filtersBarHostingController.rootView = AnyView(newView)
        }
    }
    
    private func updateFiltersBarSelection() {
        guard let filtersBarHostingController = filtersBarHostingController else { 
            print("⚠️ filtersBarHostingController è nil")
            return 
        }
        print("🔄 Aggiornamento selezione filtro nella barra: \(selectedFilterIndex)")
        
        // Metodo più semplice e affidabile - ricrea direttamente la vista
        DispatchQueue.main.async {
            print("🏗️ Ricreando vista filtri con selectedIndex: \(self.selectedFilterIndex)")
            filtersBarHostingController.rootView = AnyView(self.createFiltersBarView())
            print("✅ Vista filtri aggiornata per selectedIndex: \(self.selectedFilterIndex)")
        }
    }
    
    private func setupFilterAIIntensityBar() {
        guard filterAIIntensityBarHostingController == nil else { return }

        let filterAIBarView = FilterAIIntensityBarView(
            intensity: Binding(
                get: { [weak self] in self?.filterAIIntensity ?? 0.0 },
                set: { [weak self] newValue in self?.filterAIIntensity = newValue }
            ),
            isVisible: .constant(true)
        ) { [weak self] newIntensity in
            self?.handleFilterAIIntensityBarChange(newIntensity)
        }

        let hostingController = UIHostingController(rootView: filterAIBarView)
        hostingController.view.backgroundColor = .clear

        filterAIIntensityBarHostingController = hostingController

        view.addSubview(hostingController.view)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true

        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingAdjustmentPanelBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingAdjustmentPanelHeight)
        ])
    }

    private func showFilterAIIntensityBar() {
        setupFilterAIIntensityBar()

        guard let hostingController = filterAIIntensityBarHostingController else { return }

        if let filtersBar = filtersBarHostingController?.view, !filtersBar.isHidden {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut]) {
                filtersBar.alpha = 0
            } completion: { _ in
                filtersBar.isHidden = true
                filtersBar.alpha = 1
            }
        }

        isFilterAIIntensityBarVisible = true
        hostingController.view.isHidden = false
        hostingController.view.alpha = 0
        view.bringSubviewToFront(hostingController.view)

        UIView.animate(withDuration: 0.25, delay: 0.1, options: [.curveEaseIn]) {
            hostingController.view.alpha = 1
        }

        updateSmartVintageButtonAppearance()
    }

    private func hideFilterAIIntensityBar(showFiltersBar: Bool = true) {
        guard let hostingController = filterAIIntensityBarHostingController else {
            if showFiltersBar {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.filtersBarHostingController?.view.isHidden = false
                    if let barView = self.filtersBarHostingController?.view {
                        self.view.bringSubviewToFront(barView)
                    }
                }
            }
            isFilterAIIntensityBarVisible = false
            updateSmartVintageButtonAppearance()
            return
        }

        isFilterAIIntensityBarVisible = false

        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
            hostingController.view.alpha = 0
        } completion: { _ in
            hostingController.view.isHidden = true
            hostingController.view.alpha = 1

            if showFiltersBar {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.filtersBarHostingController?.view.isHidden = false
                    self.filtersBarHostingController?.view.alpha = 0

                    if let barView = self.filtersBarHostingController?.view {
                        self.view.bringSubviewToFront(barView)
                    }

                    UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn]) {
                        self.filtersBarHostingController?.view.alpha = 1
                    }
                }
            }
        }

        updateSmartVintageButtonAppearance()
    }

    private func handleFilterAIIntensityBarChange(_ newIntensity: CGFloat) {
        filterAIIntensity = newIntensity > 0.5 ? 1.0 : 0.0
        smartVintageEnabled = filterAIIntensity > 0.0
        hasLoadedSmartVintageLook = false

        if smartVintageEnabled {
            filterAI(forceReanalysis: true)
        } else {
            clearSmartVintageLook()
        }

        refreshCurrentImage()
        updateSmartVintageButtonAppearance()
    }

    @objc private func filterAIButtonTapped() {
        if isFilterAIIntensityBarVisible {
            hideFilterAIIntensityBar(showFiltersBar: true)
        }

        smartVintageEnabled.toggle()
        filterAIIntensity = smartVintageEnabled ? 1.0 : 0.0
        hasLoadedSmartVintageLook = false

        if smartVintageEnabled {
            filterAI(forceReanalysis: true)
        } else {
            clearSmartVintageLook()
        }

        refreshCurrentImage()
        updateSmartVintageButtonAppearance()
        saveCurrentEdits()
    }

    @objc private func effectsToolsButtonTapped() {
        if isFilterAIIntensityBarVisible {
            hideFilterAIIntensityBar(showFiltersBar: false)
        }

        if isFilmGrainControlsVisible {
            hideFilmGrainControls(showFiltersBar: false)
        }

        if isBlurIntensityBarVisible {
            hideBlurIntensityBar(showFiltersBar: false)
        }

        if isExposureIntensityBarVisible {
            hideExposureIntensityBar(showFiltersBar: false)
        }

        if isHighlightsIntensityBarVisible {
            hideHighlightsIntensityBar(showFiltersBar: false)
        }

        if isEffectsToolsBarVisible {
            hideEffectsToolsBar(showFiltersBar: true)
        } else {
            showEffectsToolsBar()
        }

        saveCurrentEdits()
    }

    // MARK: - Grain Management
    
    @objc private func grainButtonTapped() {
        print("🎯 DEBUG: grainButtonTapped chiamato - usando nuovo sistema!")
        print("Grain button tapped - toggling new grain controls")
        
        // Toggle dei nuovi controlli Film Grain
        if isFilmGrainControlsVisible {
            // Nascondi i controlli
            hideFilmGrainControls()
            print("✅ Controlli Film Grain nascosti")
        } else {
            // IMPORTANTE: Nascondi TUTTI gli altri controlli prima di mostrare la grana
            
            // 1. Nascondi la vecchia barra dell'intensità grana se visibile
            if false {
                hideGrainIntensityBar(showFiltersBar: false)
            }
            
            // 2. Nascondi la barra del blur se visibile (PRIORITÀ MASSIMA)
            if isBlurIntensityBarVisible {
                hideBlurIntensityBar(showFiltersBar: false)
            }

            if isExposureIntensityBarVisible {
                hideExposureIntensityBar(showFiltersBar: false)
            }

            if isHighlightsIntensityBarVisible {
                hideHighlightsIntensityBar(showFiltersBar: false)
            }

            if isFilterAIIntensityBarVisible {
                hideFilterAIIntensityBar(showFiltersBar: false)
            }

            if isEffectsToolsBarVisible {
                hideEffectsToolsBar(showFiltersBar: false)
            }
            
            // 3. Disattiva la modalità blur UI (ma mantieni l'effetto applicato)
            if isShowingBlurMode {
                isShowingBlurMode = false
            }
            
            // 4. Nascondi la barra dei filtri per evitare sovrapposizioni
            filtersBarHostingController?.view.isHidden = true
            
            // 5. Mostra i controlli
            showFilmGrainControls()
            print("✅ Controlli Film Grain mostrati - tutti gli altri controlli nascosti")
        }
        
        // Aggiorna l'aspetto di entrambi i pulsanti
        updateGrainButtonAppearance()
        updateBlurButtonAppearance()
    }
    
    // MARK: - New Film Grain VSCO Controls
    
    /// Mostra i controlli Film Grain con stile MOYA elegante
    private func showFilmGrainControls() {
        guard filmGrainControlsHostingController == nil else { return }
        
        // Crea un wrapper per i binding reattivi con stile MOYA
        let filmGrainControlsView = FilmGrainControlsViewWrapper(
            initialIntensity: filmGrainIntensity,
            initialSize: filmGrainSize,
            onIntensityChanged: { [weak self] newIntensity in
                self?.updateFilmGrainIntensity(newIntensity)
            },
            onSizeChanged: { [weak self] newSize in
                self?.updateFilmGrainSize(newSize)
            },
            onClose: { [weak self] in
                self?.hideFilmGrainControls(showFiltersBar: false)
                self?.showEffectsToolsBar()
            }
        )
        
        let hostingController = UIHostingController(rootView: filmGrainControlsView)
        hostingController.view.backgroundColor = .clear
        
        // Aggiungi alla vista principale con animazione di ingresso MOYA elegante
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Layout con padding elegante stile MOYA
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.alpha = 0.0
        hostingController.view.transform = CGAffineTransform(translationX: 0, y: 40)
        
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingAdjustmentPanelBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingAdjustmentPanelHeight)
        ])
        
        // Animazione di ingresso fluida e sofisticata stile MOYA
        UIView.animate(withDuration: 0.6, delay: 0, usingSpringWithDamping: 0.75, initialSpringVelocity: 0.4, options: [.curveEaseOut], animations: {
            hostingController.view.alpha = 1.0
            hostingController.view.transform = .identity
        }, completion: nil)
        
        filmGrainControlsHostingController = hostingController
        isFilmGrainControlsVisible = true
        
        print("✅ Film Grain MOYA controls mostrati con animazione elegante e vintage")
    }
    
    /// Nascondi i controlli Film Grain MOYA con animazione fluida
    private func hideFilmGrainControls(showFiltersBar: Bool = true) {
        guard let hostingController = filmGrainControlsHostingController else { return }
        
        // Animazione di uscita elegante e sofisticata stile MOYA
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.9, initialSpringVelocity: 0.3, options: [.curveEaseIn], animations: {
            hostingController.view.alpha = 0.0
            hostingController.view.transform = CGAffineTransform(translationX: 0, y: 25)
        }) { _ in
            hostingController.view.removeFromSuperview()
            hostingController.removeFromParent()
        }
        
        filmGrainControlsHostingController = nil
        isFilmGrainControlsVisible = false
        
        // Mostra di nuovo la barra dei filtri solo se richiesto
        if showFiltersBar {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                self.filtersBarHostingController?.view.isHidden = false
            }
        }
        
        print("✅ Film Grain MOYA controls nascosti con animazione fluida e vintage - showFiltersBar: \(showFiltersBar)")
    }
    
    /// Aggiorna l'intensità del film grain con controlli MOYA eleganti
    private func updateFilmGrainIntensity(_ newIntensity: CGFloat) {
        print("🎞️ [MOYA VINTAGE] updateFilmGrainIntensity chiamato: \(newIntensity)")
        filmGrainIntensity = newIntensity
        refreshCurrentImage()
        print("🎞️ Film Grain Intensity MOYA vintage aggiornata: \(newIntensity)")
    }
    
    /// Aggiorna la dimensione del film grain con controlli MOYA eleganti
    private func updateFilmGrainSize(_ newSize: CGFloat) {
        print("🎞️ [MOYA VINTAGE] updateFilmGrainSize chiamato: \(newSize)")
        filmGrainSize = newSize
        refreshCurrentImage()
        print("🎞️ Film Grain Size MOYA vintage aggiornata: \(newSize)")
    }
    
    /// Applica l'effetto Film Grain usando il nuovo sistema
    private func applyFilmGrainEffect() {
        guard let currentCIImage = currentCIImage else { return }
        
        // Usa il nuovo sistema FilmGrainProcessor per applicare l'effetto
        let config = FilmGrainConfig(
            intensity: filmGrainIntensity,
            size: filmGrainSize,
            blendMode: .overlay
        )
        
        FilmGrainProcessor.shared.apply(
            grain: config,
            to: currentCIImage
        ) { [weak self] result in
            DispatchQueue.main.async {
                switch result {
                case .success(let processedImage):
                    self?.updateImageView(with: processedImage)
                case .failure(let error):
                    print("❌ Errore applicazione Film Grain: \(error)")
                }
            }
        }
    }
    
    /// Helper per aggiornare l'ImageView con CIImage
    private func updateImageView(with ciImage: CIImage) {
        let context = CIContext()
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else { return }
        let uiImage = UIImage(cgImage: cgImage)
        imageView.image = uiImage
        currentImage = uiImage
    }
    
    @objc private func blurButtonTapped() {
        print("🎯 DEBUG: blurButtonTapped chiamato!")
        print("Blur button tapped - toggling blur UI mode")
        
        // Se la modalità blur è attiva O la barra di intensità blur è visibile, esci solo dalla modalità UI
        if isShowingBlurMode || isBlurIntensityBarVisible {
            // Disattiva solo la modalità UI del blur (NON rimuovere l'effetto)
            isShowingBlurMode = false
            
            // Nascondi la barra del blur e mostra sempre quella dei filtri
            hideBlurIntensityBar(showFiltersBar: true)
            
            print("✅ Modalità blur UI disattivata - effetto blur mantenuto")
        } else {
            // Attiva modalità blur
            isShowingBlurMode = true
            
            // IMPORTANTE: Nascondi TUTTI i controlli della grana prima di mostrare il blur
            
            // 1. Nascondi la vecchia barra dell'intensità grana se visibile
            if false {
                hideGrainIntensityBar(showFiltersBar: false)
            }
            
            // 2. Nascondi i controlli Film Grain VSCO se visibili (PRIORITÀ MASSIMA)
            if isFilmGrainControlsVisible {
                hideFilmGrainControls(showFiltersBar: false)
                print("✅ Controlli Film Grain nascosti dal blur")
            }

            if isExposureIntensityBarVisible {
                hideExposureIntensityBar(showFiltersBar: false)
            }

            if isHighlightsIntensityBarVisible {
                hideHighlightsIntensityBar(showFiltersBar: false)
            }

            if isFilterAIIntensityBarVisible {
                hideFilterAIIntensityBar(showFiltersBar: false)
            }

            if isEffectsToolsBarVisible {
                hideEffectsToolsBar(showFiltersBar: false)
            }
            
            // 3. Blur mode activated
            
            // 4. Nascondi esplicitamente la barra dei filtri per evitare sovrapposizioni
            filtersBarHostingController?.view.isHidden = true
            
            // 5. Mostra la barra del blur dopo aver nascosto tutto il resto
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                
                // Double-check: assicurati che TUTTE le altre UI siano nascoste
                self.filtersBarHostingController?.view.isHidden = true
                
                // Rimuovi eventuali hosting controller di grana rimasti attivi
                if let grainControls = self.filmGrainControlsHostingController {
                    grainControls.view.isHidden = true
                    grainControls.view.removeFromSuperview()
                }
                
                // Ora mostra la barra del blur
                self.showBlurIntensityBar()
                
                print("✅ Modalità blur attivata - tutte le altre UI nascoste")
            }
        }
        
        // Aggiorna l'aspetto di entrambi i pulsanti
        updateGrainButtonAppearance()
        updateBlurButtonAppearance()
    }
    
    @objc private func grainIndicatorTapped(_ gesture: UITapGestureRecognizer) {
        // Grain system deprecated
    }
    
    
    private func showGrainTypeIndicator() {
        // Grain system deprecated
    }
    
    // MARK: - Grain Indicators
    
    private func showGrainIndicators() {
        // Grain system deprecated
    }
    
    private func hideGrainIndicators() {
        // Grain system deprecated
    }
    
    private func updateGrainIndicators() {
        // Grain system deprecated
    }
    
    
    // MARK: - Grain Intensity Bar
    
    /// Ricrea completamente la barra dell'intensità per forzare l'aggiornamento del binding
    private func recreateGrainIntensityBar() {
        // Grain system deprecated
    }
    
    private func setupGrainIntensityBar() {
        // Grain system deprecated
    }
    
    private func showGrainIntensityBar() {
        // Grain system deprecated
    }
    
    private func hideGrainIntensityBar(showFiltersBar: Bool = false) {
        // Grain system deprecated
    }
    
    private func handleGrainIntensityBarChange(_ newIntensity: CGFloat) {
        // Grain system deprecated
    }
    
    // MARK: - Blur Intensity Bar
    
    private func setupBlurIntensityBar() {
        // Se già esiste, non ricrearla
        guard blurIntensityBarHostingController == nil else { return }
        
        let blurBarView = BlurIntensityBarView(
            intensity: Binding(
                get: { [weak self] in self?.blurIntensity ?? 0.0 },
                set: { [weak self] newValue in self?.blurIntensity = newValue }
            ),
            isVisible: .constant(true)
        ) { [weak self] newIntensity in
            self?.handleBlurIntensityBarChange(newIntensity)
        } onEditingChanged: { [weak self] isEditing in
            self?.handleRealtimeAdjustmentEditingChanged(isEditing)
        } onBack: { [weak self] in
            self?.hideBlurIntensityBar(showFiltersBar: false)
            self?.showEffectsToolsBar()
        }
        
        let hostingController = UIHostingController(rootView: blurBarView)
        hostingController.view.backgroundColor = UIColor.clear
        
        self.blurIntensityBarHostingController = hostingController
        
        // Aggiungi alla vista principale
        view.addSubview(hostingController.view)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true
        
        // Constraint - posiziona la barra del blur in posizione fissa sopra il bottom della schermata
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingAdjustmentPanelBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingAdjustmentPanelHeight)
        ])
        
        print("✅ Barra intensità blur configurata con nuovo sistema")
    }
    
    private func showBlurIntensityBar() {
        setupBlurIntensityBar()
        
        guard let hostingController = blurIntensityBarHostingController else { return }
        
        // Transizione fluida e coordinata usando animazioni UIKit
        // Prima nascondi la filters bar se presente
        if let filtersBar = filtersBarHostingController?.view, !filtersBar.isHidden {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut]) {
                filtersBar.alpha = 0
            } completion: { _ in
                filtersBar.isHidden = true
                filtersBar.alpha = 1 // Reset per uso futuro
            }
        }
        
        // Mostra la blur bar con fade in fluido
        isBlurIntensityBarVisible = true
        hostingController.view.isHidden = false
        hostingController.view.alpha = 0
        
        // Assicurati che la blur intensity bar sia sopra tutto
        view.bringSubviewToFront(hostingController.view)
        
        UIView.animate(withDuration: 0.25, delay: 0.1, options: [.curveEaseIn]) {
            hostingController.view.alpha = 1
        }
        
        print("📊 Barra intensità blur mostrata con transizione fluida UIKit")
    }
    
    private func hideBlurIntensityBar(showFiltersBar: Bool = true) {
        guard let hostingController = blurIntensityBarHostingController else { 
            // Se non c'è blur bar da nascondere, mostra comunque la filters bar se richiesto
            if showFiltersBar {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.filtersBarHostingController?.view.isHidden = false
                    if let barView = self.filtersBarHostingController?.view {
                        self.view.bringSubviewToFront(barView)
                    }
                }
            }
            return 
        }
        
        isBlurIntensityBarVisible = false
        
        // Transizione fluida e coordinata usando animazioni UIKit
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
            // Fade out immediato della blur bar
            hostingController.view.alpha = 0
        } completion: { _ in
            // Nasconde completamente la blur bar
            hostingController.view.isHidden = true
            hostingController.view.alpha = 1 // Reset per uso futuro
            
            // Mostra sempre la filters bar quando si nasconde la blur bar (a meno che non sia esplicitamente disabilitato)
            if showFiltersBar {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.filtersBarHostingController?.view.isHidden = false
                    self.filtersBarHostingController?.view.alpha = 0
                    
                    if let barView = self.filtersBarHostingController?.view {
                        self.view.bringSubviewToFront(barView)
                    }
                    
                    // Fade in della filters bar
                    UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn]) {
                        self.filtersBarHostingController?.view.alpha = 1
                    }
                }
            }
        }
        
        print("📊 Barra intensità blur nascosta con transizione fluida UIKit - filters bar: \(showFiltersBar)")
    }
    
    private func handleBlurIntensityBarChange(_ newIntensity: CGFloat) {
        blurIntensity = newIntensity
        applyAdjustments()
        updateBlurButtonAppearance()

        print("🌫️ Blur intensity aggiornata: \(newIntensity)")
    }

    private func setupExposureIntensityBar() {
        guard exposureIntensityBarHostingController == nil else { return }

        let exposureBarView = ExposureIntensityBarView(
            intensity: Binding(
                get: { [weak self] in self?.exposure ?? 0.0 },
                set: { [weak self] newValue in self?.exposure = newValue }
            ),
            isVisible: .constant(true)
        ) { [weak self] newValue in
            self?.handleExposureIntensityBarChange(newValue)
        } onEditingChanged: { [weak self] isEditing in
            self?.handleRealtimeAdjustmentEditingChanged(isEditing)
        } onBack: { [weak self] in
            self?.hideExposureIntensityBar(showFiltersBar: false)
            self?.showEffectsToolsBar()
        }

        let hostingController = UIHostingController(rootView: exposureBarView)
        hostingController.view.backgroundColor = UIColor.clear

        exposureIntensityBarHostingController = hostingController

        view.addSubview(hostingController.view)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true

        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingAdjustmentPanelBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingAdjustmentPanelHeight)
        ])
    }

    private func showExposureIntensityBar() {
        setupExposureIntensityBar()

        guard let hostingController = exposureIntensityBarHostingController else { return }

        if let filtersBar = filtersBarHostingController?.view, !filtersBar.isHidden {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut]) {
                filtersBar.alpha = 0
            } completion: { _ in
                filtersBar.isHidden = true
                filtersBar.alpha = 1
            }
        }

        isExposureIntensityBarVisible = true
        hostingController.view.isHidden = false
        hostingController.view.alpha = 0
        view.bringSubviewToFront(hostingController.view)

        UIView.animate(withDuration: 0.25, delay: 0.1, options: [.curveEaseIn]) {
            hostingController.view.alpha = 1
        }

        updateEffectsToolsButtonAppearance()
    }

    private func hideExposureIntensityBar(showFiltersBar: Bool = true) {
        guard let hostingController = exposureIntensityBarHostingController else {
            if showFiltersBar {
                filtersBarHostingController?.view.isHidden = false
            }
            isExposureIntensityBarVisible = false
            updateEffectsToolsButtonAppearance()
            return
        }

        isExposureIntensityBarVisible = false

        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
            hostingController.view.alpha = 0
        } completion: { _ in
            hostingController.view.isHidden = true
            hostingController.view.alpha = 1

            if showFiltersBar {
                self.filtersBarHostingController?.view.isHidden = false
                self.filtersBarHostingController?.view.alpha = 0
                UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn]) {
                    self.filtersBarHostingController?.view.alpha = 1
                }
            }
        }

        updateEffectsToolsButtonAppearance()
    }

    private func handleExposureIntensityBarChange(_ newValue: CGFloat) {
        exposure = newValue
        applyAdjustments()
        updateEffectsToolsButtonAppearance()
    }

    private func setupHighlightsIntensityBar() {
        guard highlightsIntensityBarHostingController == nil else { return }

        let highlightsBarView = HighlightsIntensityBarView(
            intensity: Binding(
                get: { [weak self] in self?.highlights ?? 0.0 },
                set: { [weak self] newValue in self?.highlights = newValue }
            ),
            isVisible: .constant(true)
        ) { [weak self] newValue in
            self?.handleHighlightsIntensityBarChange(newValue)
        } onEditingChanged: { [weak self] isEditing in
            self?.handleRealtimeAdjustmentEditingChanged(isEditing)
        } onBack: { [weak self] in
            self?.hideHighlightsIntensityBar(showFiltersBar: false)
            self?.showEffectsToolsBar()
        }

        let hostingController = UIHostingController(rootView: highlightsBarView)
        hostingController.view.backgroundColor = UIColor.clear

        highlightsIntensityBarHostingController = hostingController

        view.addSubview(hostingController.view)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true

        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingAdjustmentPanelBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingAdjustmentPanelHeight)
        ])
    }

    private func showHighlightsIntensityBar() {
        setupHighlightsIntensityBar()

        guard let hostingController = highlightsIntensityBarHostingController else { return }

        if let filtersBar = filtersBarHostingController?.view, !filtersBar.isHidden {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut]) {
                filtersBar.alpha = 0
            } completion: { _ in
                filtersBar.isHidden = true
                filtersBar.alpha = 1
            }
        }

        isHighlightsIntensityBarVisible = true
        hostingController.view.isHidden = false
        hostingController.view.alpha = 0
        view.bringSubviewToFront(hostingController.view)

        UIView.animate(withDuration: 0.25, delay: 0.1, options: [.curveEaseIn]) {
            hostingController.view.alpha = 1
        }

        updateEffectsToolsButtonAppearance()
    }

    private func hideHighlightsIntensityBar(showFiltersBar: Bool = true) {
        guard let hostingController = highlightsIntensityBarHostingController else {
            if showFiltersBar {
                filtersBarHostingController?.view.isHidden = false
            }
            isHighlightsIntensityBarVisible = false
            updateEffectsToolsButtonAppearance()
            return
        }

        isHighlightsIntensityBarVisible = false

        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
            hostingController.view.alpha = 0
        } completion: { _ in
            hostingController.view.isHidden = true
            hostingController.view.alpha = 1

            if showFiltersBar {
                self.filtersBarHostingController?.view.isHidden = false
                self.filtersBarHostingController?.view.alpha = 0
                UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn]) {
                    self.filtersBarHostingController?.view.alpha = 1
                }
            }
        }

        updateEffectsToolsButtonAppearance()
    }

    private func handleHighlightsIntensityBarChange(_ newValue: CGFloat) {
        highlights = newValue
        applyAdjustments()
        updateEffectsToolsButtonAppearance()
    }

    private func handleRealtimeAdjustmentEditingChanged(_ isEditing: Bool) {
        let wasDragging = isDraggingAdjustmentSlider
        isDraggingAdjustmentSlider = isEditing

        if isEditing {
            prepareLowResImageForAdjustment()
        } else if wasDragging {
            adjustmentTimer?.invalidate()
            applyAdjustments()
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
    
    // MARK: - Premium Folders Alert
    
    private func showPremiumRequiredForFoldersAlert() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // Backdrop con blur
        let backdrop = UIView(frame: view.bounds)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        backdrop.alpha = 0
        
        // Blur effect
        let blurEffect = UIBlurEffect(style: ThemeManager.shared.isDarkMode ? .systemMaterialDark : .systemMaterial)
        let blurView = UIVisualEffectView(effect: blurEffect)
        blurView.frame = backdrop.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backdrop.addSubview(blurView)
        
        view.addSubview(backdrop)
        
        // Container del popup
        let popupContainer = UIView()
        popupContainer.backgroundColor = MOYAColors.texture
        popupContainer.layer.cornerRadius = 20
        popupContainer.layer.shadowColor = UIColor.black.cgColor
        popupContainer.layer.shadowOffset = CGSize(width: 0, height: 10)
        popupContainer.layer.shadowRadius = 20
        popupContainer.layer.shadowOpacity = 0.3
        popupContainer.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(popupContainer)
        
        // Icona premium
        let premiumIcon = UILabel()
        premiumIcon.text = "🗂️"
        premiumIcon.font = UIFont.systemFont(ofSize: 40)
        premiumIcon.textAlignment = .center
        premiumIcon.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(premiumIcon)
        
        // Titolo
        let titleLabel = UILabel()
        titleLabel.text = "Premium Richiesto".loc
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 24) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        }
        titleLabel.textColor = MOYAColors.titleText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(titleLabel)
        
        // Messaggio
        let messageLabel = UILabel()
        messageLabel.text = "Folders Description".loc
        messageLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        messageLabel.textColor = MOYAColors.uiElements
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(messageLabel)
        
        // Bottone Scopri Premium
        let premiumButton = createPremiumButton(
            title: "🌟 " + "Discover Premium".loc,
            subtitle: "Unlimited Access".loc,
            isHighlighted: true
        )
        premiumButton.tag = 1 // Tag per identificare il bottone premium
        premiumButton.addTarget(self, action: #selector(premiumFoldersButtonTapped(_:)), for: .touchUpInside)
        popupContainer.addSubview(premiumButton)
        
        // Bottone Guarda Pubblicità
        let adButton = createPremiumButton(
            title: "📱 " + "Watch Ad".loc,
            subtitle: "Unlock Premium for 3 Minutes".loc,  // New global unlock text
            isHighlighted: false
        )
        adButton.tag = 2 // Tag per identificare il bottone pubblicità
        adButton.addTarget(self, action: #selector(premiumFoldersButtonTapped(_:)), for: .touchUpInside)
        popupContainer.addSubview(adButton)
        
        // Bottone Annulla
        let cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla".loc, for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        cancelButton.setTitleColor(MOYAColors.uiElements.withAlphaComponent(0.7), for: .normal)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.addTarget(self, action: #selector(dismissPremiumFoldersPopup(_:)), for: .touchUpInside)
        popupContainer.addSubview(cancelButton)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            // Popup container
            popupContainer.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            popupContainer.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            popupContainer.widthAnchor.constraint(equalToConstant: 320),
            
            // Premium icon
            premiumIcon.topAnchor.constraint(equalTo: popupContainer.topAnchor, constant: 24),
            premiumIcon.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            
            // Title
            titleLabel.topAnchor.constraint(equalTo: premiumIcon.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Message
            messageLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            messageLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            messageLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Premium button
            premiumButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 24),
            premiumButton.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            premiumButton.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            premiumButton.heightAnchor.constraint(equalToConstant: 56),
            
            // Ad button
            adButton.topAnchor.constraint(equalTo: premiumButton.bottomAnchor, constant: 12),
            adButton.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            adButton.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            adButton.heightAnchor.constraint(equalToConstant: 56),
            
            // Cancel button
            cancelButton.topAnchor.constraint(equalTo: adButton.bottomAnchor, constant: 16),
            cancelButton.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            cancelButton.bottomAnchor.constraint(equalTo: popupContainer.bottomAnchor, constant: -20),
            cancelButton.heightAnchor.constraint(equalToConstant: 44)
        ])
        
        // Animazione di entrata
        popupContainer.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: []) {
            backdrop.alpha = 1
            popupContainer.transform = .identity
        }
        
        // Salva il riferimento per la dismissione
        backdrop.tag = 1001
        
        // Tap per chiudere
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissPremiumFoldersPopupGesture))
        backdrop.addGestureRecognizer(tapGesture)
    }
    
    // MARK: - Premium Folders Popup Support Methods
    
    private func createPremiumButton(title: String, subtitle: String?, isHighlighted: Bool) -> UIButton {
        let button = UIButton(type: .custom)
        button.backgroundColor = isHighlighted ? MOYAColors.buttons : MOYAColors.background
        button.layer.cornerRadius = 16
        button.layer.borderWidth = isHighlighted ? 0 : 1.5
        button.layer.borderColor = MOYAColors.uiElements.withAlphaComponent(0.3).cgColor
        button.translatesAutoresizingMaskIntoConstraints = false
        
        // Container principale per tutto il contenuto
        let mainContainer = UIView()
        mainContainer.isUserInteractionEnabled = false
        mainContainer.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(mainContainer)
        
        // Container per emoji e testo (orizzontale)
        let contentContainer = UIStackView()
        contentContainer.axis = .horizontal
        contentContainer.spacing = 8
        contentContainer.alignment = .center
        contentContainer.translatesAutoresizingMaskIntoConstraints = false
        mainContainer.addSubview(contentContainer)
        
        // Emoji separata (se presente nel titolo)
        if title.contains("🌟") || title.contains("📱") || title.contains("🔄") {
            let emojiLabel = UILabel()
            let emoji = title.contains("🌟") ? "🌟" : (title.contains("📱") ? "📱" : "🔄")
            emojiLabel.text = emoji
            emojiLabel.font = UIFont.systemFont(ofSize: 20)
            emojiLabel.translatesAutoresizingMaskIntoConstraints = false
            emojiLabel.widthAnchor.constraint(equalToConstant: 24).isActive = true
            contentContainer.addArrangedSubview(emojiLabel)
        }
        
        // Container per il testo (verticale)
        let textStack = UIStackView()
        textStack.axis = .vertical
        textStack.spacing = 2
        textStack.alignment = .leading
        textStack.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addArrangedSubview(textStack)
        
        // Titolo principale (senza emoji)
        let titleLabel = UILabel()
        let cleanTitle = title.replacingOccurrences(of: "🌟 ", with: "").replacingOccurrences(of: "📱 ", with: "").replacingOccurrences(of: "🔄 ", with: "")
        titleLabel.text = cleanTitle
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = isHighlighted ? .white : MOYAColors.uiElements
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        textStack.addArrangedSubview(titleLabel)
        
        // Sottotitolo se presente
        if let subtitle = subtitle {
            let subtitleLabel = UILabel()
            subtitleLabel.text = subtitle
            subtitleLabel.font = UIFont.systemFont(ofSize: 13, weight: .medium)
            subtitleLabel.textColor = isHighlighted ? UIColor.white.withAlphaComponent(0.9) : MOYAColors.buttons
            subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
            textStack.addArrangedSubview(subtitleLabel)
        }
        
        // Layout constraints
        NSLayoutConstraint.activate([
            mainContainer.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            mainContainer.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            contentContainer.topAnchor.constraint(equalTo: mainContainer.topAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: mainContainer.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: mainContainer.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: mainContainer.bottomAnchor)
        ])
        
        // Effetto di feedback al tocco
        button.addTarget(self, action: #selector(buttonTouchDown(_:)), for: .touchDown)
        button.addTarget(self, action: #selector(buttonTouchUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        
        return button
    }
    
    @objc private func buttonTouchDown(_ sender: UIButton) {
        UIView.animate(withDuration: 0.1) {
            sender.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }
    }
    
    @objc private func buttonTouchUp(_ sender: UIButton) {
        UIView.animate(withDuration: 0.1) {
            sender.transform = .identity
        }
    }
    
    @objc private func premiumFoldersButtonTapped(_ sender: UIButton) {
        dismissPremiumFoldersPopupByTag()
        
        if sender.tag == 1 {
            // Bottone Premium premuto
            showPremiumFromPhotoEdit()
        } else if sender.tag == 2 {
            // Bottone Pubblicità premuto
            showAdToUnlockFolders()
        }
    }
    
    @objc private func dismissPremiumFoldersPopup(_ sender: UIButton) {
        dismissPremiumFoldersPopupByTag()
    }
    
    @objc private func dismissPremiumFoldersPopupGesture() {
        dismissPremiumFoldersPopupByTag()
    }
    
    private func dismissPremiumFoldersPopupByTag() {
        guard let backdrop = view.subviews.first(where: { $0.tag == 1001 }) else { return }
        
        UIView.animate(withDuration: 0.25, animations: {
            backdrop.alpha = 0
            backdrop.subviews.last?.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        }) { _ in
            backdrop.removeFromSuperview()
        }
    }
    
    private func showPremiumFromPhotoEdit() {
        print("🎯 PREMIUM: Mostrando popup premium direttamente")
        
        // Crea SettingsViewController e presentalo direttamente
        let settingsVC = SettingsViewController()
        settingsVC.modalPresentationStyle = .fullScreen
        
        // Presenta SettingsViewController
        present(settingsVC, animated: true) {
            // Mostra immediatamente il popup premium dopo la presentazione
            print("✅ PREMIUM: SettingsViewController presentato, mostrando popup premium")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                settingsVC.showPremiumViewController()
            }
        }
    }
    
    private func showAdToUnlockFolders() {
        print("🎥 Mostrando pubblicità vera con AdManager")
        
        // Controlla se c'è una pubblicità pronta
        if AdManager.shared.isAdReady() {
            // Mostra la pubblicità
            AdManager.shared.showRewardedAd(from: self, onRewardEarned: { [weak self] in
                DispatchQueue.main.async {
                    print("🏆 Pubblicità completata con successo - sblocco cartelle")
                    self?.unlockPremiumFoldersTemporarily()
                }
            })
        } else {
            // Mostra loading e prova a caricare
            showAdLoadingPopup()
            
            // Prova a caricare una nuova pubblicità
            AdManager.shared.loadRewardedAd()
            
            // Aspetta un po' e controlla di nuovo
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                self.dismissAdLoadingPopup()
                
                if AdManager.shared.isAdReady() {
                    AdManager.shared.showRewardedAd(from: self, onRewardEarned: { [weak self] in
                        DispatchQueue.main.async {
                            print("🏆 Pubblicità completata con successo - sblocco cartelle")
                            self?.unlockPremiumFoldersTemporarily()
                        }
                    })
                } else {
                    self.showAdFailedAlert(message: "Impossibile caricare la pubblicità. Riprova più tardi.")
                }
            }
        }
    }
    
    private func showAdLoadingPopup() {
        let backdrop = UIView(frame: view.bounds)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        backdrop.tag = 1002 // Tag diverso per distinguerlo dagli altri popup
        view.addSubview(backdrop)
        
        let container = UIView()
        container.backgroundColor = MOYAColors.texture
        container.layer.cornerRadius = 20
        container.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(container)
        
        let loadingLabel = UILabel()
        loadingLabel.text = "📺 " + "Loading Ad".loc
        loadingLabel.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        loadingLabel.textColor = MOYAColors.titleText
        loadingLabel.textAlignment = .center
        loadingLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(loadingLabel)
        
        let activityIndicator = UIActivityIndicatorView(style: .large)
        activityIndicator.color = MOYAColors.buttons
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        activityIndicator.startAnimating()
        container.addSubview(activityIndicator)
        
        NSLayoutConstraint.activate([
            container.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            container.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            container.widthAnchor.constraint(equalToConstant: 280),
            container.heightAnchor.constraint(equalToConstant: 120),
            
            activityIndicator.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            activityIndicator.topAnchor.constraint(equalTo: container.topAnchor, constant: 20),
            
            loadingLabel.topAnchor.constraint(equalTo: activityIndicator.bottomAnchor, constant: 12),
            loadingLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            loadingLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            loadingLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -20)
        ])
        
        backdrop.alpha = 0
        UIView.animate(withDuration: 0.3) {
            backdrop.alpha = 1
        }
    }
    
    private func showAdFailedAlert(message: String) {
        let alert = UIAlertController(
            title: "⚠️ " + "Ad Error".loc,
            message: message,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Try Again".loc, style: .default) { [weak self] _ in
            // Prova di nuovo a mostrare la pubblicità
            self?.showAdToUnlockFolders()
        })
        
        alert.addAction(UIAlertAction(title: "Cancel".loc, style: .cancel, handler: nil))
        
        present(alert, animated: true)
    }
    
    private func dismissAdLoadingPopup() {
        guard let backdrop = view.subviews.first(where: { $0.tag == 1002 }) else { return }
        
        UIView.animate(withDuration: 0.3, animations: {
            backdrop.alpha = 0
        }) { _ in
            backdrop.removeFromSuperview()
        }
    }
    
    private func unlockPremiumFoldersTemporarily() {
        // Usa il sistema globale di sblocco per 3 minuti
        GlobalPremiumUnlockManager.unlockPremiumGlobally()
        
        // Sblocca per questa istanza
        self.isCurrentPhotoUnlocked = true
        
        print("🔓 Premium sbloccato GLOBALMENTE per 3 minuti per tutte le foto e video")
        
        // Mostra popup di conferma
        showUnlockSuccessPopup()
        
        // Aggiorna la UI della barra filtri per riflettere lo sblocco
        refreshFiltersBarUI()
    }
    
    // MARK: - Premium Support Methods (Using Global System)
    // Note: Premium unlock methods now use GlobalPremiumUnlockManager
    
    private func showUnlockSuccessPopup() {
        let backdrop = UIView(frame: view.bounds)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        backdrop.tag = 1004
        view.addSubview(backdrop)
        
        let container = UIView()
        container.backgroundColor = MOYAColors.texture
        container.layer.cornerRadius = 20
        container.layer.shadowColor = UIColor.black.cgColor
        container.layer.shadowOffset = CGSize(width: 0, height: 10)
        container.layer.shadowRadius = 20
        container.layer.shadowOpacity = 0.3
        container.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(container)
        
        let successIcon = UILabel()
        successIcon.text = "🎉"
        successIcon.font = UIFont.systemFont(ofSize: 40)
        successIcon.textAlignment = .center
        successIcon.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(successIcon)
        
        let titleLabel = UILabel()
        titleLabel.text = "Folders Unlocked".loc
        titleLabel.font = UIFont.systemFont(ofSize: 20, weight: .bold)
        titleLabel.textColor = MOYAColors.titleText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(titleLabel)
        
        let messageLabel = UILabel()
        messageLabel.text = "Unlock Success Message".loc
        messageLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        messageLabel.textColor = MOYAColors.uiElements
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(messageLabel)
        
        let okButton = UIButton(type: .system)
        okButton.setTitle("Perfect".loc, for: .normal)
        okButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        okButton.setTitleColor(.white, for: .normal)
        okButton.backgroundColor = MOYAColors.buttons
        okButton.layer.cornerRadius = 12
        okButton.translatesAutoresizingMaskIntoConstraints = false
        okButton.addTarget(self, action: #selector(dismissUnlockSuccessPopup), for: .touchUpInside)
        container.addSubview(okButton)
        
        NSLayoutConstraint.activate([
            container.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            container.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            container.widthAnchor.constraint(equalToConstant: 280),
            
            successIcon.topAnchor.constraint(equalTo: container.topAnchor, constant: 24),
            successIcon.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            
            titleLabel.topAnchor.constraint(equalTo: successIcon.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            
            messageLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            messageLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            messageLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            
            okButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 20),
            okButton.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            okButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            okButton.heightAnchor.constraint(equalToConstant: 44),
            okButton.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -20)
        ])
        
        // Animazione di entrata
        container.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        backdrop.alpha = 0
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: []) {
            backdrop.alpha = 1
            container.transform = .identity
        }
    }
    
    @objc private func dismissUnlockSuccessPopup() {
        guard let backdrop = view.subviews.first(where: { $0.tag == 1004 }) else { return }
        
        UIView.animate(withDuration: 0.25, animations: {
            backdrop.alpha = 0
            backdrop.subviews.last?.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        }) { _ in
            backdrop.removeFromSuperview()
        }
    }
    }
