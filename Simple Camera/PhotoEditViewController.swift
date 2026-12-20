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
    
    /// Da dove arriva l'originale: file su disco (decodificato solo al salvataggio) o immagine in memoria
    /// Dopo il primo salvataggio diventa `original_<id>.jpg`: il file della galleria da cui
    /// si era partiti viene sovrascritto con la foto editata.
    private var source: PhotoEditSource
    /// Originale ridotta per l'editing (~3 MP, orientamento `.up`): calcolata una volta all'apertura
    private let editingBaseImage: UIImage
    private var currentImage: UIImage
    private var imageView: UIImageView!
    private var applyButton: UIButton!
    private var cancelButton: UIButton!
    private var smartVintageButton: UIButton!
    private var effectsToolsButton: UIButton!
    private var modeButtons: [UIButton] = []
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
    private let filterManager = FilterManager.shared
    
    // Callback per salvare l'immagine modificata
    /// Foto salvata: l'immagine e il suo JPEG (P3, metadati dell'originale), già codificato in
    /// background. Chi la riceve scrive i byte così come sono, senza ricomprimere.
    var onImageEdited: ((UIImage, Data) -> Void)?
    
    // Proprietà per l'identificatore univoco della foto
    private var photoIdentifier: String?
    
    // Timer di debouncing
    private var adjustmentTimer: Timer?
    
    // Sistema di cancellazione per operazioni asincrone
    
    // ID per tracciare le operazioni correnti
    
    // Queue seriali per evitare race conditions
    private let adjustmentProcessingQueue = DispatchQueue(label: "com.simplecamera.adjustmentProcessing", qos: .userInteractive)
    
    // Immagine con filtro applicato
    private var filteredImage: UIImage?
    
    // Proprietà per lo zoom
    private var scrollView: UIScrollView!
    private var minimumZoomScale: CGFloat = 1.0
    private var maximumZoomScale: CGFloat = 5.0
    
    // Proprietà per gestire il caricamento
    
    // MARK: - Old Grain System Properties (DEPRECATED) - Removed
    // The old grain system has been removed. Use filmGrainIntensity and filmGrainSize instead.
    
    // MARK: - New Film Grain System (VSCO-style)
    
    /// Nuove proprietà per il sistema Film Grain VSCO con controlli Intensità e Dimensione
    private var isFilmGrainControlsVisible = false
    private var filmGrainControlsHostingController: UIHostingController<FilmGrainControlsViewWrapper>?
    
    // Proprietà per l'effetto blur vintage
    private var isShowingBlurMode = false
    private var blurIntensityBarHostingController: UIHostingController<BlurIntensityBarView>?
    private var isBlurIntensityBarVisible = false
    /// Pannello unico delle regolazioni a slider (esposizione, luminosità, … vignetta)
    private var adjustmentPanelHostingController: UIHostingController<PhotoEditAdjustmentPanelView>?
    private let adjustmentModel = PhotoEditAdjustmentModel()
    private var isAdjustmentPanelVisible = false
    private var isEffectsToolsBarVisible = false
    
    // Pillola unificata per grana e blur
    private var effectsPillContainer: UIView!
    
    // Proprietà per gli strumenti di editing
    // Tutti i parametri modificabili vivono in `state`; le proprietà qui sotto lo inoltrano.
    private var state = PhotoEditState() {
        didSet {
            if filterSelection.selectedID != state.filterID {
                filterSelection.selectedID = state.filterID
            }
            if filterSelection.intensity != state.filterIntensity {
                filterSelection.intensity = state.filterIntensity
            }
            if state != oldValue { scheduleHistoryRecord() }
        }
    }
    /// Annulla/Ripristina (S6)
    private var history = PhotoEditHistory(initial: PhotoEditState())
    private var historyTimer: Timer?
    private var isRestoringHistory = false
    private var undoButton: UIButton!
    private var redoButton: UIButton!
    private var compareButton: UIButton!
    private var shareButton: UIButton!
    /// Filtro selezionato, osservato dalla barra filtri (niente ricostruzione a ogni tocco)
    private let filterSelection = PhotoEditFilterSelection()
    /// Stato con cui l'editor è stato aperto: serve per capire se ci sono modifiche non salvate
    private var initialState = PhotoEditState()

    /// Cambiare filtro riporta l'intensità al 100%
    private var selectedFilterID: String? {
        get { state.filterID }
        set {
            if newValue != state.filterID { state.filterIntensity = 1.0 }
            state.filterID = newValue
        }
    }
    private var brightness: CGFloat { get { state.brightness } set { state.brightness = newValue } }
    private var contrast: CGFloat { get { state.contrast } set { state.contrast = newValue } }
    private var saturation: CGFloat { get { state.saturation } set { state.saturation = newValue } }
    private var exposure: CGFloat { get { state.exposure } set { state.exposure = newValue } }
    var highlights: CGFloat { get { state.highlights } set { state.highlights = newValue } }
    var shadows: CGFloat { get { state.shadows } set { state.shadows = newValue } }
    var filterFade: CGFloat { get { state.filterFade } set { state.filterFade = newValue } }
    private var blurIntensity: CGFloat { get { state.blurIntensity } set { state.blurIntensity = newValue } }
    private var filmGrainIntensity: CGFloat { get { state.filmGrainIntensity } set { state.filmGrainIntensity = newValue } }
    private var filmGrainSize: CGFloat { get { state.filmGrainSize } set { state.filmGrainSize = newValue } }
    
    
    // Cache GPU per performance massime
    
    // MARK: - Advanced Systems Integration
    
    // Smart cache manager per apprendimento patterns
    
    // Background processor per preloading intelligente
    
    // Metal GPU manager per performance estreme
    
    // Memory manager avanzato
    
    // Performance monitoring
    
    // Proprietà per il prerendering low-res
    private var lowResImage: UIImage?
    private var isDraggingAdjustmentSlider = false
    
    // Add property for tracking low-quality preview mode
    
    // Add property to cache the base image for faster adjustments
    
    // Add property to store original image orientation
    
    // Add more properties for optimization
    
    // CRASH FIX: Aggiunti per prevenire crash su iPhone 13

    /// Tono ed effetti in un grafo CIImage unico (vedi PhotoEditRenderer). Tiene anche il
    /// numero dell'ultima richiesta: i render in background superati vengono saltati o scartati.
    private let renderer = PhotoEditRenderer()
    
    // Proprietà per il ridimensionamento intelligente
    private var isImageResizedForEditing: Bool { source.needsDownscale }

    // Smart vintage look basato su analisi on-device
    private var smartVintageEnabled: Bool { get { state.vintageEnabled } set { state.vintageEnabled = newValue } }
    private var smartVintageLook: SmartVintageLook { get { state.vintageLook } set { state.vintageLook = newValue } }
    private var hasLoadedSmartVintageLook = false
    /// Risultato dell'analisi Vintage sull'immagine base, calcolato al primo uso
    private var analyzedSmartVintageLook: SmartVintageLook?

    // Rullino automatico (pulsante Vintage)
    private var autoRollProfile: AutoRoll.SceneProfile?
    private var autoRollCandidates: [AutoRoll.Candidate] = []
    private var autoRollPosition = 0
    /// Filtro e grana di prima, ripristinati quando si spegne
    private var autoRollRestore: (filterID: String?, intensity: CGFloat, grain: CGFloat)?
    private var isAnalyzingAutoRoll = false
    private var autoRollCaption: UILabel?

    // Layout condiviso per barre flottanti e pannelli regolazione
    private let floatingSelectionBarBottomInset: CGFloat = -2
    private let floatingSelectionBarHeight: CGFloat = 168
    private let floatingAdjustmentPanelBottomInset: CGFloat = -6
    private let floatingAdjustmentPanelHeight: CGFloat = 168
    
    // Constraint di bottom dell'imageView
    
    // Proprietà per tracciare se l'immagine è stata salvata
    private var hasBeenSaved = false
    
    // Haptic feedback generators
    private let selectionFeedback = UISelectionFeedbackGenerator()

    
    // Riferimento per l'alert controller corrente
    private var currentAlertController: UIViewController?
    
    // Proprietà per il long press per vedere l'originale
    private var isShowingOriginal = false
    private var originalPreviewLabel: UILabel?

    // MARK: - Initialization

    convenience init(image: UIImage) {
        self.init(source: .memory(image), fallback: image)
    }

    private init(source: PhotoEditSource, fallback: UIImage) {
        self.source = source
        let base = source.editingBase() ?? fallback
        self.editingBaseImage = base
        self.currentImage = base
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {

        NotificationCenter.default.removeObserver(self)
        
        adjustmentTimer?.invalidate()
        
        print("🗑️ PhotoEditViewController: Cleanup completo")
    }
    
    /// Con un identificatore apre l'originale salvato su disco (`original_<id>.jpg`) se esiste,
    /// altrimenti l'immagine ricevuta.
    /// - Parameter imageFileURL: il file da cui arriva `image` (la foto della galleria interna).
    ///   Senza `original_<id>.jpg` l'editor lavora su questo file, e al primo salvataggio lo copia
    ///   byte per byte come originale (R7: prima veniva ricodificato).
    convenience init(image: UIImage, identifier: String?, imageFileURL: URL? = nil) {
        if let id = identifier, let url = Self.originalFileURL(for: id) {
            self.init(source: .file(url), fallback: image)
        } else if let fileURL = imageFileURL, FileManager.default.fileExists(atPath: fileURL.path) {
            self.init(source: .file(fileURL), fallback: image)
        } else {
            self.init(source: .memory(image), fallback: image)
        }
        self.photoIdentifier = identifier ?? UUID().uuidString
    }

    private static func originalFileURL(for identifier: String) -> URL? {
        let url = PhotoEditStore.documentsDirectory.appendingPathComponent("original_\(identifier).jpg")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    
    // MARK: - Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        debugEditedPhotos()
        
        setupUI()
        
        
        // ⚠️ IMPORTANTE: Carica le modifiche salvate DOPO aver configurato l'UI
        if let identifier = self.photoIdentifier {
            print("🔍 viewDidLoad: Caricamento modifiche per ID - \(identifier)")
            checkForSavedEdits()
        } else {
            print("⚠️ viewDidLoad: Nessun ID foto - creazione nuovo identificatore")
            self.photoIdentifier = UUID().uuidString
        }
        
        // Crea automaticamente la barra dei filtri all'avvio
        updateUIForCurrentMode()
        // Old grain system notification observers removed
    }
    
    // MARK: - Advanced Systems Initialization
    

    
    
    

    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        // Riconfigura il frame dello scrollView e dell'immagine se necessario
        if imageView != nil, scrollView != nil {
            let layout = computedImagePreviewLayout(for: editingBaseImage.size)
            
            // Aggiorna il frame dello scrollView solo se è cambiato
            if !scrollView.frame.equalTo(layout.scrollFrame) {
                // Salva il vecchio stato di zoom
                let wasAtMinimum = abs(scrollView.zoomScale - scrollView.minimumZoomScale) < 0.01

                applyImagePreviewLayout(layout, resetZoom: wasAtMinimum)

                print("📐 Layout cambiato - ScrollView aggiornato a: \(layout.scrollFrame)")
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
        print("   🎯 Current image: \(currentImage.size), orientation: \(currentImage.imageOrientation.rawValue)")
        print("   🖼️ ImageView frame: \(imageView?.frame ?? CGRect.zero)")
        print("   🎛️ ImageView image: \(imageView?.image != nil ? "✅ Presente" : "❌ Mancante")")

        // Mostra sempre l'immagine corrente (modificata se esiste, altrimenti originale)
        showEditedPreview()
        
        // FORZA aggiornamento visuale
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.showEditedPreview()
            self.imageView.setNeedsDisplay()
            self.scrollView.setNeedsLayout()
            self.view.setNeedsLayout()
            
            // IMPORTANTE: Verifica e forza l'aggiornamento della UI per foto modificate
            if self.selectedFilterID != nil {
                print("🔄 VIEWDIDAPPEAR: Filtro \(self.selectedFilterID ?? "Normale") rilevato, forzando aggiornamento UI")
                
                // Se non esiste la barra filtri, creala
                if self.filtersBarHostingController == nil {
                    print("🔧 Creando barra filtri in viewDidAppear")
                    self.setupFiltersBarWithManager()
                }
                
                self.refreshFiltersBarUI()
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
        
        // Reset zoom al minimo quando usciamo dalla vista
        if scrollView != nil && scrollView.zoomScale != scrollView.minimumZoomScale {
            scrollView.setZoomScale(scrollView.minimumZoomScale, animated: false)
            scrollView.contentOffset = .zero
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
        
        // 2. CARICA I PARAMETRI SALVATI (edit_<id>.json, o la vecchia voce in UserDefaults)
        let loaded = PhotoEditStore.load(identifier: identifier) ?? PhotoEditState()
        state = loaded
        initialState = loaded
        history = PhotoEditHistory(initial: loaded)
        historyTimer?.invalidate()
        updateHistoryButtons()
        hasLoadedSmartVintageLook = false
        let hasModifications = !loaded.isIdentity

        // 5. APPLICA IMMEDIATAMENTE LE MODIFICHE SE PRESENTI
        if hasModifications {
            if self.isFilterAIActive && !self.hasLoadedSmartVintageLook {
                self.filterAI(forceReanalysis: true)
            }
            // Render in background: l'editor si apre subito, l'immagine modificata arriva appena pronta
            refreshCurrentImageInBackground()
            
            // Old grain system initialization removed
            
            // 6. PROGRAMMA L'AGGIORNAMENTO DELL'UI DOPO CHE LA VISTA È CARICATA
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                self.updateUIAfterLoadingSavedEdits()
            }
            print("✅ Modifiche applicate e UI programmata")
        } else {
            print("ℹ️ Nessuna modifica da applicare")
        }
        
        print("🎯 selectedFilterIndex finale: \(self.selectedFilterID ?? "Normale")")
        print("🔍 ===== checkForSavedEdits FINE =====")
    }
    
    
    /// Restituisce l'immagine base pulita appropriata per l'editing (originale o ridimensionata)
    private func getCleanBaseImageForEditing() -> UIImage {
        editingBaseImage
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
        selectedFilterID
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

        // Il look del Rullino automatico dipende solo dalla foto: si calcola una volta
        // (statistiche su una miniatura, pochi ms) e si ritrova uguale riaprendo la foto
        if let analyzedSmartVintageLook {
            smartVintageLook = analyzedSmartVintageLook
        } else {
            let profile = autoRollProfile ?? AutoRoll.analyze(getCleanBaseImageForEditing(), useVision: false)
            let look = AutoRoll.look(for: profile)
            analyzedSmartVintageLook = look
            smartVintageLook = look
        }
        hasLoadedSmartVintageLook = true


        updateSmartVintageButtonAppearance()
    }

    /// Copia i parametri correnti. Da chiamare sul main thread.
    private func makeRenderParameters() -> PhotoEditRenderer.Parameters {
        PhotoEditRenderer.Parameters(
            brightness: brightness,
            contrast: contrast,
            saturation: saturation,
            exposure: exposure,
            shadows: shadows,
            highlights: highlights,
            warmth: state.warmth,
            vignette: state.vignette,
            filterFade: filterFade,
            blurIntensity: blurIntensity,
            filmGrainIntensity: filmGrainIntensity,
            filmGrainSize: filmGrainSize,
            smartLook: isFilterAIActive ? smartVintageLook : .neutral,
            filterName: currentSelectedFilterName(),
            filterIntensity: state.filterIntensity
        )
    }

    /// Pipeline completa (regolazioni → filtro → effetti) sulla base di editing.
    /// Thread-safe: usa solo i parametri copiati.
    private func renderEditedImage(from base: UIImage, parameters: PhotoEditRenderer.Parameters) -> UIImage {
        renderer.render(base: base, parameters: parameters)
    }

    /// Base su cui lavorare: durante il drag di uno slider usa l'anteprima ridotta.
    private func baseImageForCurrentRefresh() -> UIImage {
        if isDraggingAdjustmentSlider, let previewImage = lowResImage {
            return previewImage
        }
        return getCleanBaseImageForEditing()
    }

    /// Rendering sincrono sul main thread. Invalida i render in background ancora in volo.
    private func refreshCurrentImage() {
        if isFilterAIActive && !hasLoadedSmartVintageLook {
            filterAI(forceReanalysis: true)
        }

        _ = renderer.beginRequest()
        let base = baseImageForCurrentRefresh()
        let parameters = makeRenderParameters()

        // Anteprima Metal: basta il grafo, la GPU disegna solo la parte visibile.
        // Ingrandita, usa la base di dettaglio (tranne mentre si trascina uno slider).
        if let previewView {
            let previewBase = (!isDraggingAdjustmentSlider ? detailBase : nil) ?? base
            previewView.image = previewGraph(base: previewBase, parameters: parameters)
            return
        }

        let finalImage = renderEditedImage(from: base, parameters: parameters)
        self.currentImage = finalImage
        self.imageView.image = finalImage
    }

    // MARK: - Anteprima Metal (R3)

    /// Base di editing come `CIImage`, tenuta finché la base non cambia
    private var previewBaseCache: (image: UIImage, ci: CIImage)?
    /// Ultimo grafo mostrato (per tornarci dopo "prima e dopo")
    private var currentPreviewGraph: CIImage?

    private func previewCIImage(for base: UIImage) -> CIImage? {
        if let cache = previewBaseCache, cache.image === base { return cache.ci }
        guard let ci = CIImage(image: base, options: [.applyOrientationProperty: true]) else { return nil }
        // Origine in (0, 0): la trasformazione dell'anteprima lavora sull'estensione
        let normalized = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.minX, y: -ci.extent.minY))
        previewBaseCache = (base, normalized)
        return normalized
    }

    private func previewGraph(base: UIImage, parameters: PhotoEditRenderer.Parameters) -> CIImage? {
        guard let baseCI = previewCIImage(for: base) else { return nil }
        // Base di dettaglio: blur e grana scalati come nell'export, così lo zoom mostra la
        // grana del file salvato
        let effectScale = base === detailBase
            ? max(1.0, base.size.width / max(editingBaseImage.size.width, 1)) : 1.0
        let graph = renderer.graph(baseCI, parameters: parameters, effectScale: effectScale) ?? baseCI
        currentPreviewGraph = graph
        return graph
    }

    // MARK: Base di dettaglio per lo zoom

    /// Originale fino a ~12 MP, caricata quando lo zoom supera `detailZoomThreshold`
    /// e lasciata quando si torna vicino a 1×. `nil` se la base di editing è già intera.
    private var detailBase: UIImage?
    private var isLoadingDetailBase = false
    private let detailZoomThreshold: CGFloat = 1.8

    private func updateDetailBase(forZoom scale: CGFloat) {
        guard previewView != nil else { return }
        if scale < 1.2 {
            guard detailBase != nil else { return }
            detailBase = nil
            previewBaseCache = nil
            refreshCurrentImage()
            return
        }
        guard scale >= detailZoomThreshold, detailBase == nil, !isLoadingDetailBase,
              isImageResizedForEditing else { return }
        isLoadingDetailBase = true
        let source = self.source
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let detail = autoreleasepool { source.detailBase() }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isLoadingDetailBase = false
                // Nel frattempo si è tornati a 1×: non serve più
                guard let detail, self.scrollView.zoomScale >= 1.2 else { return }
                self.detailBase = detail
                if !self.isShowingOriginal { self.refreshCurrentImage() }
            }
        }
    }

    /// Mostra la foto con le modifiche correnti
    private func showEditedPreview() {
        if let previewView {
            previewView.image = currentPreviewGraph ?? previewGraph(base: detailBase ?? baseImageForCurrentRefresh(),
                                                                    parameters: makeRenderParameters())
        } else {
            imageView.image = currentImage
        }
    }

    /// Mostra la foto senza modifiche ("prima e dopo")
    private func showUneditedPreview() {
        let base = getCleanBaseImageForEditing()
        if let previewView {
            previewView.image = previewCIImage(for: detailBase ?? base)
        } else {
            imageView.image = base
        }
    }

    /// Rendering in background (usato mentre si trascina uno slider). Va chiamato dal main thread:
    /// i parametri si copiano qui, e il risultato si applica solo se nel frattempo non è partito
    /// un refresh più recente.
    private func refreshCurrentImageInBackground() {
        if isFilterAIActive && !hasLoadedSmartVintageLook {
            filterAI(forceReanalysis: true)
        }

        // Con l'anteprima Metal il grafo si costruisce in un attimo: niente coda
        if previewView != nil {
            refreshCurrentImage()
            return
        }

        let generation = renderer.beginRequest()
        let parameters = makeRenderParameters()
        let baseImage = baseImageForCurrentRefresh()

        adjustmentProcessingQueue.async { [weak self] in
            guard let self = self else { return }
            // Nel frattempo è arrivata una richiesta più recente: inutile renderizzare questa
            guard self.renderer.isLatest(generation) else { return }
            let finalImage = self.renderEditedImage(from: baseImage, parameters: parameters)

            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.renderer.isLatest(generation) else { return }
                self.currentImage = finalImage
                self.imageView.image = finalImage
            }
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
        if selectedFilterID != nil {
            // Assicurati che la barra dei filtri sia creata prima di aggiornarla
            if filtersBarHostingController == nil {
                print("🔧 Creando barra filtri perché non esiste ancora")
                setupFiltersBarWithManager()
                
                // Aspetta che la barra sia creata, poi aggiorna la selezione
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    if self.filtersBarHostingController != nil {
                        print("✅ Barra filtri creata, ora aggiornando selezione a indice \(self.selectedFilterID ?? "Normale")")
                        self.updateFiltersBarSelection()
                    }
                }
            } else {
                // La barra esiste già, aggiorna direttamente
                print("🔄 Barra filtri esiste già, aggiornando selezione a indice \(selectedFilterID ?? "Normale")")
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
        refreshFiltersBarUI()
    }
    
    // syncGrainUIWithLoadedValues method removed (old grain system)
    
    
    // MARK: - VSCO-Style Reset & Parameter Control
    
    
    
    // MARK: - Public Reset Methods (VSCO-style)
    
    
    
    
    
    
    /// Aggiorna l'aspetto del bottone grana per riflettere lo stato corrente
    private func updateGrainButtonAppearance() {
        updateEffectsToolsButtonAppearance()
    }
    
    /// Aggiorna l'aspetto del bottone blur per riflettere lo stato corrente
    private func updateBlurButtonAppearance() {
        updateEffectsToolsButtonAppearance()
    }

    private func makeEffectsPillSelectionOverlay(
        tag: Int,
        color: UIColor
    ) -> UIView {
        let overlay = UIView()
        overlay.backgroundColor = color
        overlay.layer.cornerRadius = 19
        overlay.layer.borderWidth = 1
        overlay.layer.borderColor = UIColor(red: 0.96, green: 0.83, blue: 0.64, alpha: 0.26).cgColor
        overlay.tag = tag
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.isUserInteractionEnabled = false
        return overlay
    }

    private var activeEffectsPillSegmentColor: UIColor {
        UIColor(red: 0.55, green: 0.44, blue: 0.33, alpha: 0.95)
    }

    private func styleEffectsPillButton(
        _ button: UIButton,
        title: String,
        imageName: String,
        iconWeight: UIImage.SymbolWeight = .semibold
    ) {
        button.setImage(
            UIImage(systemName: imageName)?
                .withConfiguration(UIImage.SymbolConfiguration(pointSize: 14, weight: iconWeight)),
            for: .normal
        )
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        button.tintColor = .white
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = .clear
        button.semanticContentAttribute = .forceLeftToRight
        button.contentHorizontalAlignment = .center
        button.contentVerticalAlignment = .center
        button.imageView?.contentMode = .scaleAspectFit
        button.titleEdgeInsets = UIEdgeInsets(top: 0, left: 4, bottom: 0, right: -4)
        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: -4, bottom: 0, right: 4)
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
    }

    private func updateSmartVintageButtonAppearance() {
        guard let smartVintageButton = smartVintageButton else {
            return
        }

        effectsPillContainer?.subviews.filter { $0.tag == 997 }.forEach { $0.removeFromSuperview() }

        let isButtonActive = isFilterAIActive

        if isButtonActive {
            let selectionOverlay = makeEffectsPillSelectionOverlay(
                tag: 997,
                color: activeEffectsPillSegmentColor
            )

            if let blurView = effectsPillContainer?.viewWithTag(995) {
                effectsPillContainer?.insertSubview(selectionOverlay, aboveSubview: blurView)
            } else {
                effectsPillContainer?.insertSubview(selectionOverlay, at: 0)
            }

            NSLayoutConstraint.activate([
                selectionOverlay.leadingAnchor.constraint(equalTo: smartVintageButton.leadingAnchor, constant: 3),
                selectionOverlay.topAnchor.constraint(equalTo: effectsPillContainer!.topAnchor, constant: 3),
                selectionOverlay.bottomAnchor.constraint(equalTo: effectsPillContainer!.bottomAnchor, constant: -3),
                selectionOverlay.trailingAnchor.constraint(equalTo: smartVintageButton.trailingAnchor, constant: -3)
            ])
        }

        smartVintageButton.backgroundColor = .clear
        smartVintageButton.layer.borderWidth = 0
        smartVintageButton.layer.cornerRadius = 0
        smartVintageButton.layer.maskedCorners = []
        smartVintageButton.alpha = isButtonActive ? 1.0 : 0.88
        smartVintageButton.tintColor = isButtonActive ? UIColor.white : UIColor.white.withAlphaComponent(0.9)
        smartVintageButton.setTitleColor(isButtonActive ? .white : UIColor.white.withAlphaComponent(0.9), for: .normal)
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
            isAdjustmentPanelVisible ||
            filmGrainIntensity > 0.0 ||
            blurIntensity > 0.0 ||
            PhotoEditAdjustment.allCases.contains { $0.isActive(in: state) }

        if isButtonActive {
            let selectionOverlay = makeEffectsPillSelectionOverlay(
                tag: 996,
                color: activeEffectsPillSegmentColor
            )

            if let blurView = effectsPillContainer?.viewWithTag(995) {
                effectsPillContainer?.insertSubview(selectionOverlay, aboveSubview: blurView)
            } else {
                effectsPillContainer?.insertSubview(selectionOverlay, at: 0)
            }

            NSLayoutConstraint.activate([
                selectionOverlay.leadingAnchor.constraint(equalTo: effectsToolsButton.leadingAnchor, constant: 3),
                selectionOverlay.topAnchor.constraint(equalTo: effectsPillContainer!.topAnchor, constant: 3),
                selectionOverlay.bottomAnchor.constraint(equalTo: effectsPillContainer!.bottomAnchor, constant: -3),
                selectionOverlay.trailingAnchor.constraint(equalTo: effectsToolsButton.trailingAnchor, constant: -3)
            ])
        }

        effectsToolsButton.backgroundColor = .clear
        effectsToolsButton.layer.borderWidth = 0
        effectsToolsButton.layer.cornerRadius = 0
        effectsToolsButton.layer.maskedCorners = []
        effectsToolsButton.alpha = isButtonActive ? 1.0 : 0.88
        effectsToolsButton.tintColor = isButtonActive ? UIColor.white : UIColor.white.withAlphaComponent(0.9)
        effectsToolsButton.setTitleColor(isButtonActive ? .white : UIColor.white.withAlphaComponent(0.9), for: .normal)
    }
    
    /// Configura la pillola unificata contenente Smart Vintage e strumenti
    private func setupEffectsPill() {
        effectsPillContainer = UIView()
        // Stesso marrone scuro dei pulsanti Indietro e Conferma (niente blur grigio sotto)
        effectsPillContainer.backgroundColor = UIColor(red: 0.31, green: 0.27, blue: 0.22, alpha: 0.74)
        effectsPillContainer.layer.cornerRadius = 23
        effectsPillContainer.layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        effectsPillContainer.layer.borderWidth = 1
        effectsPillContainer.layer.shadowColor = UIColor.black.cgColor
        effectsPillContainer.layer.shadowOffset = CGSize(width: 0, height: 8)
        effectsPillContainer.layer.shadowRadius = 18
        effectsPillContainer.layer.shadowOpacity = 0.22
        effectsPillContainer.clipsToBounds = false
        effectsPillContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(effectsPillContainer)

        let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
        blurView.tag = 995
        blurView.translatesAutoresizingMaskIntoConstraints = false
        blurView.clipsToBounds = true
        blurView.layer.cornerRadius = 23
        blurView.isUserInteractionEnabled = false
        blurView.isHidden = true
        effectsPillContainer.insertSubview(blurView, at: 0)
        NSLayoutConstraint.activate([
            blurView.leadingAnchor.constraint(equalTo: effectsPillContainer.leadingAnchor),
            blurView.trailingAnchor.constraint(equalTo: effectsPillContainer.trailingAnchor),
            blurView.topAnchor.constraint(equalTo: effectsPillContainer.topAnchor),
            blurView.bottomAnchor.constraint(equalTo: effectsPillContainer.bottomAnchor)
        ])
        
        smartVintageButton = UIButton(type: .system)
        styleEffectsPillButton(smartVintageButton, title: "Vintage".loc, imageName: "wand.and.stars", iconWeight: .semibold)
        smartVintageButton.addTarget(self, action: #selector(filterAIButtonTapped), for: .touchUpInside)
        smartVintageButton.translatesAutoresizingMaskIntoConstraints = false
        effectsPillContainer.addSubview(smartVintageButton)

        let firstSeparatorView = UIView()
        firstSeparatorView.backgroundColor = UIColor.white.withAlphaComponent(0.10)
        firstSeparatorView.translatesAutoresizingMaskIntoConstraints = false
        effectsPillContainer.addSubview(firstSeparatorView)

        effectsToolsButton = UIButton(type: .system)
        styleEffectsPillButton(effectsToolsButton, title: "Strumenti".loc, imageName: "slider.horizontal.3", iconWeight: .medium)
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
            firstSeparatorView.heightAnchor.constraint(equalToConstant: 18),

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

        // Anteprima Metal sotto lo scroll view: lo scroll view tiene solo i gesti e lo zoom
        if let preview = PhotoEditPreviewView(frame: scrollView.frame) {
            preview.fillColor = scrollView.backgroundColor ?? .black
            preview.zoomContentView = imageView
            view.insertSubview(preview, belowSubview: scrollView)
            previewView = preview
            scrollView.backgroundColor = .clear
            imageView.image = nil
            previewView?.image = previewCIImage(for: currentImage)
        }
        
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

    private func currentBottomOverlayReservedHeight() -> CGFloat {
        var reservedHeight: CGFloat = 0

        if let filtersBarView = filtersBarHostingController?.view, !filtersBarView.isHidden {
            reservedHeight = max(reservedHeight, floatingSelectionBarHeight)
        }

        if let effectsToolsView = effectsToolsBarHostingController?.view, !effectsToolsView.isHidden {
            reservedHeight = max(reservedHeight, floatingSelectionBarHeight)
        }

        if isFilmGrainControlsVisible || isBlurIntensityBarVisible || isAdjustmentPanelVisible {
            reservedHeight = max(reservedHeight, floatingAdjustmentPanelHeight)
        }

        return reservedHeight
    }

    private func computedImagePreviewLayout(for imageSize: CGSize) -> (
        scrollFrame: CGRect,
        imageViewFrame: CGRect,
        minimumZoomScale: CGFloat,
        maximumZoomScale: CGFloat,
        contentSize: CGSize
    ) {
        // Geometria pura in `PhotoEditLayout` (testata sulle misure degli iPhone)
        let optimizedScrollFrame = PhotoEditLayout.previewFrame(
            viewSize: view.bounds.size,
            safeTop: view.safeAreaInsets.top,
            safeBottom: view.safeAreaInsets.bottom,
            bottomOverlayHeight: currentBottomOverlayReservedHeight(),
            imageAspect: imageSize.width / max(imageSize.height, 1.0)
        )

        // La vista dell'immagine è grande quanto l'anteprima (aspect fit) e lo zoom va da 1× a 5×:
        // niente dipende dai pixel della foto, così l'anteprima ridotta usata durante il
        // trascinamento di uno slider (720 px) non sposta né ingrandisce la foto.
        let optimizedImageViewFrame = CGRect(origin: .zero, size: optimizedScrollFrame.size)
        let optimizedMinScale: CGFloat = 1.0
        let maximumZoomScale: CGFloat = 5.0
        let contentSize = optimizedScrollFrame.size

        return (
            scrollFrame: optimizedScrollFrame,
            imageViewFrame: optimizedImageViewFrame,
            minimumZoomScale: optimizedMinScale,
            maximumZoomScale: maximumZoomScale,
            contentSize: contentSize
        )
    }

    private func applyImagePreviewLayout(
        _ layout: (
            scrollFrame: CGRect,
            imageViewFrame: CGRect,
            minimumZoomScale: CGFloat,
            maximumZoomScale: CGFloat,
            contentSize: CGSize
        ),
        resetZoom: Bool
    ) {
        scrollView.frame = layout.scrollFrame
        previewView?.frame = layout.scrollFrame
        scrollView.minimumZoomScale = layout.minimumZoomScale
        scrollView.maximumZoomScale = layout.maximumZoomScale
        minimumZoomScale = layout.minimumZoomScale
        maximumZoomScale = layout.maximumZoomScale

        // La cornice si imposta a zoom 1 (con uno zoom attivo `frame` include la scala).
        // Se l'utente sta guardando la foto ingrandita e non si chiede il reset, la si lascia.
        guard resetZoom || abs(scrollView.zoomScale - 1.0) < 0.001 else { return }
        scrollView.zoomScale = 1.0
        imageView.transform = .identity
        imageView.frame = layout.imageViewFrame
        imageView.contentMode = .scaleAspectFit
        scrollView.contentOffset = .zero
        scrollView.contentSize = layout.contentSize
        scrollView.contentInset = .zero
        scrollView.scrollIndicatorInsets = .zero
    }
    
    private func setupInitialImageFrame() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self = self, self.imageView != nil else { return }

            let layout = self.computedImagePreviewLayout(for: self.editingBaseImage.size)
            self.applyImagePreviewLayout(layout, resetZoom: true)

            print("🎯 ScrollView frame ottimizzato: \(layout.scrollFrame)")
            print("📐 ImageView frame ottimizzato: \(layout.imageViewFrame)")
            print("🔍 Zoom scales ottimizzati - Min: \(layout.minimumZoomScale), Max: \(layout.maximumZoomScale)")
        }
    }
    
    
    private func updateImageViewFrame() {
        print("ℹ️ updateImageViewFrame chiamato - mantengo dimensioni esistenti")
    }

    private func styleTopFloatingButton(_ button: UIButton) {
        button.tintColor = .white
        button.backgroundColor = UIColor(red: 0.31, green: 0.27, blue: 0.22, alpha: 0.74)
        button.layer.cornerRadius = 23
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        button.layer.borderWidth = 1
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOffset = CGSize(width: 0, height: 6)
        button.layer.shadowRadius = 14
        button.layer.shadowOpacity = 0.18
    }
    
    private func setupButtons() {
        cancelButton = UIButton(type: .system)
        cancelButton.setImage(UIImage(systemName: "chevron.left")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        styleTopFloatingButton(cancelButton)
        cancelButton.addTarget(self, action: #selector(cancelButtonTapped), for: .touchUpInside)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cancelButton)
        
        applyButton = UIButton(type: .system)
        // Stile uguale agli altri bottoni, icona checkmark per conferma
        applyButton.setImage(UIImage(systemName: "checkmark")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .bold)), for: .normal)
        styleTopFloatingButton(applyButton)
        applyButton.translatesAutoresizingMaskIntoConstraints = false
        applyButton.addTarget(self, action: #selector(saveButtonTapped), for: .touchUpInside)
        view.addSubview(applyButton)
        
        // Pillola unificata per Grana e Blur
        setupEffectsPill()
        setupSecondaryButtons()
        
        NSLayoutConstraint.activate([
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            cancelButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            cancelButton.widthAnchor.constraint(equalToConstant: 46),
            cancelButton.heightAnchor.constraint(equalToConstant: 46),
            
            // Pillola effetti centrata
            effectsPillContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            effectsPillContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            effectsPillContainer.heightAnchor.constraint(equalToConstant: 46),
            
            applyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            applyButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 4),
            applyButton.widthAnchor.constraint(equalToConstant: 46),
            applyButton.heightAnchor.constraint(equalToConstant: 46)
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
        if hasBeenSaved { return false }
        return state.hasChanges(from: initialState)
    }
    
    private func showSaveChangesAlert() {
        let alertView = SaveChangesAlertView(
            onSave: { [weak self] in
                self?.saveInApp(showSuccessPopup: false) {
                    self?.dismissCurrentAlert {
                        self?.dismiss(animated: true)
                    }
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
    
    /// Salva la foto: parametri subito, immagine a piena risoluzione in background
    /// (decodifica dell'originale, render, JPEG dell'originale), poi `onImageEdited` sul main thread.
    private func saveInApp(showSuccessPopup: Bool = true, completion: (() -> Void)? = nil) {
        guard !isExporting else { return }
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)

        // Il look Vintage va calcolato prima di copiare i parametri
        if isFilterAIActive && !hasLoadedSmartVintageLook {
            filterAI(forceReanalysis: true)
        }
        saveCurrentEdits()

        let source = self.source
        let render = makeExportRender()
        let originalURLToWrite: URL? = {
            guard let id = photoIdentifier else { return nil }
            let url = PhotoEditStore.documentsDirectory.appendingPathComponent("original_\(id).jpg")
            if case .file(let current) = source, current == url { return nil }
            return FileManager.default.fileExists(atPath: url.path) ? nil : url
        }()

        isExporting = true
        showExportOverlay()

        DispatchQueue.global(qos: .userInitiated).async { [self] in
            // Originale intatta, scritta una sola volta e prima che la Home sovrascriva la foto:
            // il file sorgente si copia così com'è, un'immagine in memoria si codifica una volta
            if let url = originalURLToWrite {
                autoreleasepool { Self.writeOriginal(of: source, to: url) }
            }

            let result: (image: UIImage, data: Data)? = autoreleasepool {
                let image = render()
                guard let data = PhotoEditExporter.jpegData(from: image, metadata: source.metadata()) else { return nil }
                return (image, data)
            }

            DispatchQueue.main.async { [self] in
                isExporting = false
                hideExportOverlay()
                if let url = originalURLToWrite, FileManager.default.fileExists(atPath: url.path) {
                    self.source = .file(url)
                }
                guard let result else {
                    camLog("❌ Salvataggio della foto non riuscito: JPEG non creato")
                    completion?()
                    return
                }
                onImageEdited?(result.image, result.data)
                hasBeenSaved = true
                if showSuccessPopup {
                    self.showSuccessPopup(completion: completion)
                } else {
                    completion?()
                }
            }
        }
    }

    /// `original_<id>.jpg`: copia del file sorgente, o JPEG dell'immagine in memoria.
    private static func writeOriginal(of source: PhotoEditSource, to url: URL) {
        switch source {
        case .file(let sourceURL):
            try? FileManager.default.copyItem(at: sourceURL, to: url)
        case .memory(let image):
            if let data = PhotoEditExporter.jpegData(from: image, metadata: nil) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    /// Il render a piena risoluzione dei parametri correnti, da eseguire in background
    /// (salvataggio e condivisione). I valori si copiano qui, sul main thread.
    private func makeExportRender() -> () -> UIImage {
        let source = self.source
        let renderer = self.renderer
        let parameters = makeRenderParameters()
        // Base di editing, non `currentImage`: un render in background potrebbe essere ancora in corso
        let editingBase = editingBaseImage
        let needsFullResolution = isImageResizedForEditing
        return {
            guard needsFullResolution, let original = source.fullResolution() else {
                return renderer.render(base: editingBase, parameters: parameters)
            }
            // Blur e grana mantengono la dimensione relativa dell'anteprima
            let effectScale = max(1.0, min(original.size.width / editingBase.size.width,
                                           original.size.height / editingBase.size.height))
            return renderer.render(base: original, parameters: parameters, effectScale: effectScale)
        }
    }

    // MARK: - Indicatore di salvataggio

    private var isExporting = false
    private var exportOverlay: UIView?
    /// Anteprima Metal (nil se Metal non è disponibile: si usa `imageView`)
    private var previewView: PhotoEditPreviewView?

    private func showExportOverlay() {
        let overlay = UIView(frame: view.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.25)
        let spinner = UIActivityIndicatorView(style: .large)
        spinner.color = .white
        spinner.center = CGPoint(x: overlay.bounds.midX, y: overlay.bounds.midY)
        spinner.autoresizingMask = [.flexibleTopMargin, .flexibleBottomMargin, .flexibleLeftMargin, .flexibleRightMargin]
        spinner.startAnimating()
        overlay.addSubview(spinner)
        overlay.alpha = 0
        view.addSubview(overlay)
        exportOverlay = overlay
        UIView.animate(withDuration: 0.15) { overlay.alpha = 1 }
    }

    private func hideExportOverlay() {
        guard let overlay = exportOverlay else { return }
        exportOverlay = nil
        UIView.animate(withDuration: 0.15, animations: { overlay.alpha = 0 }) { _ in overlay.removeFromSuperview() }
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
    



    
    // MARK: - Original Image Preview
    
    private func showOriginalImage() {
        guard !isShowingOriginal else { return }
        
        // Controlla se ci sono modifiche da mostrare (inclusa la grana)
        let hasModifications = selectedFilterID != nil || hasAnyAdjustments()
        
        if !hasModifications {
            // Se non ci sono modifiche, mostra un feedback breve che è già l'originale
            showNoModificationsLabel()
            return
        }
        
        isShowingOriginal = true
        
        // Usa l'immagine base pulita appropriata per l'editing (stesse dimensioni dell'immagine corrente)
        showUneditedPreview()
        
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
        showEditedPreview()
        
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
        var withoutFilter = state
        withoutFilter.filterID = nil
        return !withoutFilter.isIdentity || isFilterAIActive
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
    
    
    private func updateUIForCurrentMode() {
        print("🔄 updateUIForCurrentMode chiamato - modalità: \(currentEditMode)")
        
        // Cancella tutte le operazioni in corso quando si cambia modalità
        
        filtersBarHostingController?.view.isHidden = true
        toolsBarHostingController?.view.isHidden = true
        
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
            // Gli strumenti stanno nel pannello "Strumenti" della pillola (T1)
            showEffectsToolsBar()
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
        print("🎯 Filtro attualmente selezionato: \(selectedFilterID ?? "Normale")")
    }

    private func createEffectsToolsBarView() -> PhotoEditEffectsToolsBarView {
        var active = Set<PhotoEditEffectsToolsBarView.Tool>()
        if isFilmGrainControlsVisible || filmGrainIntensity > 0.0 { active.insert(.grain) }
        if isBlurIntensityBarVisible || blurIntensity > 0.0 { active.insert(.blur) }
        for adjustment in PhotoEditAdjustment.allCases where adjustment.isActive(in: state) {
            active.insert(.adjustment(adjustment))
        }
        return PhotoEditEffectsToolsBarView(activeTools: active) { [weak self] tool in
            self?.handleEffectsToolSelection(tool)
        } onClose: { [weak self] in
            self?.hideEffectsToolsBar(showFiltersBar: true)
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
        case .adjustment(let adjustment):
            if isFilmGrainControlsVisible {
                hideFilmGrainControls(showFiltersBar: false)
            }
            if isBlurIntensityBarVisible {
                hideBlurIntensityBar(showFiltersBar: false)
            }
            showAdjustmentPanel(adjustment)
        }
    }

    private func prepareLowResImageForAdjustment() {
        guard lowResImage == nil else { return }
        let base = getCleanBaseImageForEditing()
        let targetSize = CGSize(width: 720, height: 720 * base.size.height / base.size.width)
        if let resized = base.resized(to: targetSize) {
            self.lowResImage = resized
        }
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
    
    
    // MARK: - Filter Application
    
    
    
    
    
    /// CRASH FIX: Nuova implementazione completamente thread-safe per iPhone 13
    /// Tap su un filtro: selezione subito, render in background. Con tap rapidi le richieste
    /// superate vengono saltate dal renderer, e l'immagine mostra sempre l'ultimo filtro.
    private func applyFilterThreadSafe(id: String?) {
        selectedFilterID = id
        filterAI()
        refreshCurrentImageInBackground()
    }

    private func applyAdjustments() {
        // Cancella il timer precedente se esiste
        adjustmentTimer?.invalidate()
        
        // Debounce per evitare troppi aggiornamenti
        let debounce: TimeInterval = isDraggingAdjustmentSlider ? 0.05 : 0.08
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: debounce, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            if self.isDraggingAdjustmentSlider {
                self.refreshCurrentImageInBackground()
            } else {
                self.refreshCurrentImage()
            }
        }
    }
    
    private func saveCurrentEdits() {
        guard let identifier = photoIdentifier else {
            print("⚠️ Nessun identificatore foto disponibile per salvare le modifiche")
            return
        }
        
        // Salva tutti i parametri di editing per permettere la modifica successiva
        PhotoEditStore.save(
            state,
            includeVintageLook: hasLoadedSmartVintageLook,
            identifier: identifier
        )
    }
    
    // MARK: - Tools Bar Visibility

// MARK: - Zoom & Chrome helpers
}
extension PhotoEditViewController {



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
        updateDetailBase(forZoom: scale)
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
        guard imageView != nil else { return }

        let layout = computedImagePreviewLayout(for: editingBaseImage.size)
        applyImagePreviewLayout(layout, resetZoom: true)

        print("🔄 Reset: ScrollView mantenuta a: \(layout.scrollFrame)")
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
    private func createFiltersBarView() -> AnyView {
        filterSelection.selectedID = selectedFilterID
        filterSelection.intensity = state.filterIntensity
        filterSelection.useThumbnailSource(editingBaseImage)
        return AnyView(ObservedPhotoEditFiltersBar(
            selection: filterSelection,
            onFilterSelected: { [weak self] id in
                guard let self = self else { return }
                self.selectionFeedback.selectionChanged()
                self.applyFilterThreadSafe(id: id)
            },
            onIntensityChanged: { [weak self] value, ended in
                guard let self = self else { return }
                self.state.filterIntensity = min(max(value, 0), 1)
                if ended {
                    self.refreshCurrentImage()
                } else {
                    self.refreshCurrentImageInBackground()
                }
            }
        ))
    }
    
    /// La barra osserva `filterSelection`: basta allinearla allo stato.
    private func refreshFiltersBarUI() {
        filterSelection.selectedID = selectedFilterID
    }
    
    private func updateFiltersBarSelection() {
        filterSelection.selectedID = selectedFilterID
    }






    /// Pulsante Vintage = Rullino automatico. Primo tocco: analizza la foto e applica il filtro
    /// più adatto con una correzione di base; tocchi successivi: le alternative; dopo l'ultima
    /// si spegne e torna il filtro e la grana di prima.
    @objc private func filterAIButtonTapped() {
        guard !isAnalyzingAutoRoll else { return }

        if !smartVintageEnabled {
            autoRollRestore = (selectedFilterID, state.filterIntensity, filmGrainIntensity)
            if autoRollCandidates.isEmpty {
                startAutoRollAnalysis()
            } else {
                applyAutoRollCandidate(at: 0)
            }
            return
        }

        let next = autoRollPosition + 1
        if next < autoRollCandidates.count {
            applyAutoRollCandidate(at: next)
        } else {
            turnOffAutoRoll()
        }
    }

    // MARK: - Rullino automatico

    private func startAutoRollAnalysis() {
        isAnalyzingAutoRoll = true
        smartVintageButton?.isEnabled = false
        let base = getCleanBaseImageForEditing()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let profile = AutoRoll.analyze(base)
            let thumb = AutoRoll.thumbnail(base, side: 160)
            let candidates = AutoRoll.recommend(for: profile, thumbnail: thumb)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isAnalyzingAutoRoll = false
                self.smartVintageButton?.isEnabled = true
                self.autoRollProfile = profile
                self.autoRollCandidates = candidates
                if candidates.isEmpty {
                    self.turnOffAutoRoll()
                } else {
                    self.applyAutoRollCandidate(at: 0)
                }
            }
        }
    }

    private func applyAutoRollCandidate(at position: Int) {
        guard position < autoRollCandidates.count, let profile = autoRollProfile else { return }
        let candidate = autoRollCandidates[position]
        autoRollPosition = position

        smartVintageEnabled = true
        let look = analyzedSmartVintageLook ?? AutoRoll.look(for: profile)
        analyzedSmartVintageLook = look
        smartVintageLook = look
        hasLoadedSmartVintageLook = true

        selectedFilterID = candidate.filterID
        let traits = FilmCatalog.traits(for: candidate.filterID)
        let userGrain = autoRollRestore?.grain ?? 0
        filmGrainIntensity = userGrain > 0 ? userGrain : AutoRoll.grain(for: profile, traits: traits)

        selectionFeedback.selectionChanged()
        refreshCurrentImageInBackground()
        updateSmartVintageButtonAppearance()

        let name = FilterCatalog.displayName(for: candidate.filterID)
        let reasons = AutoRoll.reasonKeys(for: profile).map { $0.loc }
        let counter = autoRollCandidates.count > 1 ? "  \(position + 1)/\(autoRollCandidates.count)" : ""
        showAutoRollCaption(([name] + reasons).joined(separator: " · ") + counter)
    }

    private func turnOffAutoRoll() {
        smartVintageEnabled = false
        clearSmartVintageLook()
        if let restore = autoRollRestore {
            selectedFilterID = restore.filterID
            state.filterIntensity = restore.intensity
            filmGrainIntensity = restore.grain
        }
        autoRollRestore = nil
        autoRollPosition = 0
        refreshCurrentImageInBackground()
        updateSmartVintageButtonAppearance()
        showAutoRollCaption("auto_spento".loc)
    }

    private func showAutoRollCaption(_ text: String) {
        autoRollCaption?.removeFromSuperview()
        let label = PaddedLabel()
        label.text = text
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        label.layer.cornerRadius = 15
        label.layer.masksToBounds = true
        label.textAlignment = .center
        label.numberOfLines = 1
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.8
        label.accessibilityTraits = .staticText
        label.translatesAutoresizingMaskIntoConstraints = false
        label.alpha = 0
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 64),
            label.heightAnchor.constraint(equalToConstant: 30),
            label.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -40)
        ])
        autoRollCaption = label
        UIAccessibility.post(notification: .announcement, argument: text)
        UIView.animate(withDuration: 0.2) { label.alpha = 1 }
        UIView.animate(withDuration: 0.3, delay: 2.2, options: [.allowUserInteraction]) {
            label.alpha = 0
        } completion: { _ in
            if self.autoRollCaption === label { label.removeFromSuperview() }
        }
    }

    @objc private func effectsToolsButtonTapped() {

        if isFilmGrainControlsVisible {
            hideFilmGrainControls(showFiltersBar: false)
        }

        if isBlurIntensityBarVisible {
            hideBlurIntensityBar(showFiltersBar: false)
        }

        if isAdjustmentPanelVisible {

            hideAdjustmentPanel(showFiltersBar: false)

        }

        if isEffectsToolsBarVisible {
            hideEffectsToolsBar(showFiltersBar: true)
        } else {
            showEffectsToolsBar()
        }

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
            
            
            // 2. Nascondi la barra del blur se visibile (PRIORITÀ MASSIMA)
            if isBlurIntensityBarVisible {
                hideBlurIntensityBar(showFiltersBar: false)
            }

            if isAdjustmentPanelVisible {

                hideAdjustmentPanel(showFiltersBar: false)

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
            },
            onEditingChanged: { [weak self] isEditing in
                self?.handleRealtimeAdjustmentEditingChanged(isEditing)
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
        filmGrainIntensity = newIntensity
        applyAdjustments()
    }
    
    /// Aggiorna la dimensione del film grain con controlli MOYA eleganti
    private func updateFilmGrainSize(_ newSize: CGFloat) {
        filmGrainSize = newSize
        applyAdjustments()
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
            
            
            // 2. Nascondi i controlli Film Grain VSCO se visibili (PRIORITÀ MASSIMA)
            if isFilmGrainControlsVisible {
                hideFilmGrainControls(showFiltersBar: false)
                print("✅ Controlli Film Grain nascosti dal blur")
            }

            if isAdjustmentPanelVisible {

                hideAdjustmentPanel(showFiltersBar: false)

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
    
    
    
    
    // MARK: - Grain Indicators
    
    
    
    
    
    // MARK: - Grain Intensity Bar
    
    
    
    

    
    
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
    }

    // MARK: - Pannello regolazioni (T1)

    private func setupAdjustmentPanel() {
        guard adjustmentPanelHostingController == nil else { return }

        let panel = PhotoEditAdjustmentPanelView(
            model: adjustmentModel,
            onChange: { [weak self] value, ended in
                guard let self = self else { return }
                let adjustment = self.adjustmentModel.adjustment
                self.state[keyPath: adjustment.keyPath] = min(max(value, adjustment.range.lowerBound),
                                                               adjustment.range.upperBound)
                self.applyAdjustments()
                if ended { self.updateEffectsToolsButtonAppearance() }
            },
            onEditingChanged: { [weak self] isEditing in
                self?.handleRealtimeAdjustmentEditingChanged(isEditing)
            },
            onBack: { [weak self] in
                self?.hideAdjustmentPanel(showFiltersBar: false)
                self?.showEffectsToolsBar()
            }
        )

        let hostingController = UIHostingController(rootView: panel)
        hostingController.view.backgroundColor = UIColor.clear
        adjustmentPanelHostingController = hostingController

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

    private func showAdjustmentPanel(_ adjustment: PhotoEditAdjustment) {
        setupAdjustmentPanel()
        guard let hostingController = adjustmentPanelHostingController else { return }

        adjustmentModel.adjustment = adjustment
        adjustmentModel.value = adjustment.value(in: state)

        if let filtersBar = filtersBarHostingController?.view, !filtersBar.isHidden {
            UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut]) {
                filtersBar.alpha = 0
            } completion: { _ in
                filtersBar.isHidden = true
                filtersBar.alpha = 1
            }
        }

        isAdjustmentPanelVisible = true
        hostingController.view.isHidden = false
        hostingController.view.alpha = 0
        view.bringSubviewToFront(hostingController.view)

        UIView.animate(withDuration: 0.25, delay: 0.1, options: [.curveEaseIn]) {
            hostingController.view.alpha = 1
        }

        updateEffectsToolsButtonAppearance()
    }

    private func hideAdjustmentPanel(showFiltersBar: Bool = true) {
        isAdjustmentPanelVisible = false
        guard let hostingController = adjustmentPanelHostingController else {
            if showFiltersBar {
                filtersBarHostingController?.view.isHidden = false
            }
            updateEffectsToolsButtonAppearance()
            return
        }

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

    private func handleRealtimeAdjustmentEditingChanged(_ isEditing: Bool) {
        let wasDragging = isDraggingAdjustmentSlider
        isDraggingAdjustmentSlider = isEditing

        if isEditing {
            prepareLowResImageForAdjustment()
        } else if wasDragging {
            adjustmentTimer?.invalidate()
            applyAdjustments()
            updateEffectsToolsButtonAppearance()
        }
    }
}

/// Etichetta con margini interni (didascalia del Rullino automatico)
private final class PaddedLabel: UILabel {
    private let insets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + insets.left + insets.right, height: size.height)
    }
}

// MARK: - Annulla/Ripristina, prima e dopo, condividi (fase 9)

extension PhotoEditViewController {

    private func makeSecondaryButton(_ systemName: String, label: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: systemName)?
            .withConfiguration(UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)), for: .normal)
        button.tintColor = .white
        button.backgroundColor = UIColor(red: 0.31, green: 0.27, blue: 0.22, alpha: 0.6)
        button.layer.cornerRadius = 19
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.14).cgColor
        button.layer.borderWidth = 1
        button.accessibilityLabel = label
        button.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(button)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 38),
            button.heightAnchor.constraint(equalToConstant: 38)
        ])
        return button
    }

    /// Sotto la barra in alto: annulla/ripeti a sinistra, prima e dopo e condividi a destra
    private func setupSecondaryButtons() {
        undoButton = makeSecondaryButton("arrow.uturn.backward", label: "Annulla modifica".loc)
        undoButton.addTarget(self, action: #selector(undoTapped), for: .touchUpInside)
        redoButton = makeSecondaryButton("arrow.uturn.forward", label: "Ripeti modifica".loc)
        redoButton.addTarget(self, action: #selector(redoTapped), for: .touchUpInside)

        // Prima e dopo: tenendo premuto si vede l'originale (prima solo con una pressione
        // lunga sulla foto, poco scopribile: U4)
        compareButton = makeSecondaryButton("square.split.2x1", label: "Prima e dopo".loc)
        compareButton.addTarget(self, action: #selector(compareDown), for: .touchDown)
        compareButton.addTarget(self, action: #selector(compareUp),
                                for: [.touchUpInside, .touchUpOutside, .touchCancel])
        shareButton = makeSecondaryButton("square.and.arrow.up", label: "Condividi".loc)
        shareButton.addTarget(self, action: #selector(shareTapped), for: .touchUpInside)

        let top = view.safeAreaLayoutGuide.topAnchor
        NSLayoutConstraint.activate([
            undoButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            undoButton.topAnchor.constraint(equalTo: top, constant: 62),
            redoButton.leadingAnchor.constraint(equalTo: undoButton.trailingAnchor, constant: 8),
            redoButton.topAnchor.constraint(equalTo: undoButton.topAnchor),
            shareButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            shareButton.topAnchor.constraint(equalTo: undoButton.topAnchor),
            compareButton.trailingAnchor.constraint(equalTo: shareButton.leadingAnchor, constant: -8),
            compareButton.topAnchor.constraint(equalTo: undoButton.topAnchor)
        ])
        updateHistoryButtons()
    }

    // MARK: Cronologia

    /// Registra lo stato quando la modifica si ferma (uno slider trascinato è un solo passo)
    private func scheduleHistoryRecord() {
        guard !isRestoringHistory else { return }
        historyTimer?.invalidate()
        historyTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            if self.isDraggingAdjustmentSlider {
                self.scheduleHistoryRecord()
                return
            }
            self.recordHistoryNow()
        }
    }

    private func recordHistoryNow() {
        historyTimer?.invalidate()
        historyTimer = nil
        history.record(state)
        updateHistoryButtons()
    }

    private func updateHistoryButtons() {
        undoButton?.isEnabled = history.canUndo
        redoButton?.isEnabled = history.canRedo
        undoButton?.alpha = history.canUndo ? 1 : 0.4
        redoButton?.alpha = history.canRedo ? 1 : 0.4
    }

    @objc private func undoTapped() {
        if historyTimer != nil { recordHistoryNow() }
        guard let previous = history.undo() else { return }
        restore(previous)
    }

    @objc private func redoTapped() {
        if historyTimer != nil { recordHistoryNow() }
        guard let next = history.redo() else { return }
        restore(next)
    }

    private func restore(_ restored: PhotoEditState) {
        selectionFeedback.selectionChanged()
        isRestoringHistory = true
        state = restored
        isRestoringHistory = false
        hasLoadedSmartVintageLook = restored.vintageEnabled && hasLoadedSmartVintageLook

        // I pannelli aperti mostrano il valore ripristinato
        if isAdjustmentPanelVisible {
            adjustmentModel.value = adjustmentModel.adjustment.value(in: state)
        }
        if isFilmGrainControlsVisible { hideFilmGrainControls(showFiltersBar: true) }
        if isBlurIntensityBarVisible { hideBlurIntensityBar(showFiltersBar: true) }

        refreshCurrentImageInBackground()
        updateSmartVintageButtonAppearance()
        updateEffectsToolsButtonAppearance()
        updateHistoryButtons()
    }

    // MARK: Prima e dopo

    @objc private func compareDown() {
        showOriginalImage()
    }

    @objc private func compareUp() {
        hideOriginalImage()
    }

    // MARK: Condividi / Salva nel rullino (S5)

    /// Rende la foto a piena risoluzione (come il salvataggio) e apre il foglio di condivisione,
    /// da cui si può anche salvare nel rullino o in File.
    @objc private func shareTapped() {
        guard !isExporting else { return }
        if isFilterAIActive && !hasLoadedSmartVintageLook {
            filterAI(forceReanalysis: true)
        }
        let render = makeExportRender()
        let source = self.source
        isExporting = true
        showExportOverlay()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let url: URL? = autoreleasepool {
                let image = render()
                // Come il salvataggio, ma senza posizione GPS: la foto esce dall'app
                guard let data = PhotoEditExporter.jpegData(from: image, metadata: source.metadata(),
                                                            removeLocation: true) else { return nil }
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyyMMdd-HHmmss"
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("moya-\(formatter.string(from: Date())).jpg")
                do {
                    try data.write(to: url, options: .atomic)
                    return url
                } catch {
                    return nil
                }
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isExporting = false
                self.hideExportOverlay()
                guard let url else { return }
                let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
                sheet.popoverPresentationController?.sourceView = self.shareButton
                sheet.completionWithItemsHandler = { _, _, _, _ in
                    try? FileManager.default.removeItem(at: url)
                }
                self.present(sheet, animated: true)
            }
        }
    }
}
