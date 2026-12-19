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
    private let source: PhotoEditSource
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
    private var filters: [String] { filterManager.filters }
    
    // Callback per salvare l'immagine modificata
    var onImageEdited: ((UIImage) -> Void)?
    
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
    private var exposureIntensityBarHostingController: UIHostingController<ExposureIntensityBarView>?
    private var isExposureIntensityBarVisible = false
    private var highlightsIntensityBarHostingController: UIHostingController<HighlightsIntensityBarView>?
    private var isHighlightsIntensityBarVisible = false
    private var isEffectsToolsBarVisible = false
    
    // Pillola unificata per grana e blur
    private var effectsPillContainer: UIView!
    
    // Proprietà per gli strumenti di editing
    // Tutti i parametri modificabili vivono in `state`; le proprietà qui sotto lo inoltrano.
    private var state = PhotoEditState() {
        didSet {
            if filterSelection.selectedIndex != state.filterIndex {
                filterSelection.selectedIndex = state.filterIndex
            }
        }
    }
    /// Filtro selezionato, osservato dalla barra filtri (niente ricostruzione a ogni tocco)
    private let filterSelection = PhotoEditFilterSelection()
    /// Stato con cui l'editor è stato aperto: serve per capire se ci sono modifiche non salvate
    private var initialState = PhotoEditState()

    private var selectedFilterIndex: Int { get { state.filterIndex } set { state.filterIndex = newValue } }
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
    private var autoRollRestore: (filterIndex: Int, grain: CGFloat)?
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
    convenience init(image: UIImage, identifier: String?) {
        if let id = identifier, let url = Self.originalFileURL(for: id) {
            self.init(source: .file(url), fallback: image)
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
        if let image = imageView?.image, scrollView != nil {
            let layout = computedImagePreviewLayout(for: image.size)
            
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
        
        print("🎯 selectedFilterIndex finale: \(self.selectedFilterIndex)")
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
            filterFade: filterFade,
            blurIntensity: blurIntensity,
            filmGrainIntensity: filmGrainIntensity,
            filmGrainSize: filmGrainSize,
            smartLook: isFilterAIActive ? smartVintageLook : .neutral,
            filterName: currentSelectedFilterName()
        )
    }

    /// Pipeline completa (regolazioni → filtro → effetti) sulla base di editing.
    /// Thread-safe: usa solo i parametri copiati.
    private func renderEditedImage(from base: UIImage, parameters: PhotoEditRenderer.Parameters) -> UIImage {
        let filterManager = self.filterManager
        return renderer.render(
            base: base,
            parameters: parameters,
            applyFilter: { name, image in filterManager.applyFilter(named: name, to: image) }
        )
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
        let finalImage = renderEditedImage(
            from: baseImageForCurrentRefresh(),
            parameters: makeRenderParameters()
        )

        self.currentImage = finalImage
        self.imageView.image = finalImage
    }

    /// Rendering in background (usato mentre si trascina uno slider). Va chiamato dal main thread:
    /// i parametri si copiano qui, e il risultato si applica solo se nel frattempo non è partito
    /// un refresh più recente.
    private func refreshCurrentImageInBackground() {
        if isFilterAIActive && !hasLoadedSmartVintageLook {
            filterAI(forceReanalysis: true)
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
            isExposureIntensityBarVisible ||
            isHighlightsIntensityBarVisible ||
            filmGrainIntensity > 0.0 ||
            blurIntensity > 0.0 ||
            exposure != 0.0 ||
            highlights != 0.0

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
        effectsPillContainer.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.12)
        effectsPillContainer.layer.cornerRadius = 23
        effectsPillContainer.layer.borderColor = UIColor.white.withAlphaComponent(0.14).cgColor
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

        if isFilmGrainControlsVisible || isBlurIntensityBarVisible || isExposureIntensityBarVisible || isHighlightsIntensityBarVisible {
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
        let aspect = imageSize.width / max(imageSize.height, 1.0)
        let safeTop = view.safeAreaInsets.top
        let safeBottom = view.safeAreaInsets.bottom

        let topReserved: CGFloat = safeTop + 4 + 46 + 10
        let bottomReserved: CGFloat = safeBottom + 10 + currentBottomOverlayReservedHeight()

        let availableH = max(0, view.bounds.height - topReserved - bottomReserved)
        let availableW = max(0, view.bounds.width - 24)

        var previewWidth: CGFloat
        var previewHeight: CGFloat
        if availableW / aspect <= availableH {
            previewWidth = availableW
            previewHeight = availableW / aspect
        } else {
            previewHeight = availableH
            previewWidth = availableH * aspect
        }

        let previewX = (view.bounds.width - previewWidth) / 2
        let previewY = topReserved + (availableH - previewHeight) / 2

        let baseScrollFrame = CGRect(x: previewX, y: previewY, width: previewWidth, height: previewHeight)
        let baseImageViewFrame = CGRect(x: 0, y: 0, width: previewWidth, height: previewHeight)

        let widthScale = previewWidth / max(imageSize.width, 1.0)
        let heightScale = previewHeight / max(imageSize.height, 1.0)
        let originalMinScale = min(widthScale, heightScale)

        var optimizedScrollFrame = baseScrollFrame
        var optimizedImageViewFrame = baseImageViewFrame
        var optimizedMinScale = originalMinScale

        let isLandscape = aspect > 1.0
        let isWideScreen = aspect > 1.4

        if isLandscape {
            let targetAspect: CGFloat = isWideScreen ? 4.0 / 3.0 : 3.0 / 2.0
            let simulatedWidth = availableH * targetAspect
            let simulatedHeight = availableH

            if simulatedWidth <= availableW {
                let newPreviewWidth = simulatedWidth
                let newPreviewHeight = simulatedHeight
                let newPreviewX = (view.bounds.width - newPreviewWidth) / 2
                let newPreviewY = topReserved + (availableH - newPreviewHeight) / 2

                optimizedScrollFrame = CGRect(
                    x: newPreviewX,
                    y: newPreviewY,
                    width: newPreviewWidth,
                    height: newPreviewHeight
                )

                let maxZoomScale: CGFloat = 5.0
                let scaleToFillHeight = newPreviewHeight / max(imageSize.height, 1.0)
                let maxImageWidth = imageSize.width * maxZoomScale * scaleToFillHeight
                let maxImageHeight = imageSize.height * maxZoomScale * scaleToFillHeight

                optimizedImageViewFrame = CGRect(
                    x: (newPreviewWidth - maxImageWidth) / 2,
                    y: (newPreviewHeight - maxImageHeight) / 2,
                    width: maxImageWidth,
                    height: maxImageHeight
                )
                optimizedMinScale = scaleToFillHeight
            }
        }

        let maximumZoomScale = max(5.0, optimizedMinScale * 5.0)
        let contentSize = CGSize(width: optimizedImageViewFrame.width, height: optimizedImageViewFrame.height)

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
        imageView.frame = layout.imageViewFrame
        imageView.contentMode = .scaleAspectFit

        scrollView.minimumZoomScale = layout.minimumZoomScale
        scrollView.maximumZoomScale = layout.maximumZoomScale
        minimumZoomScale = layout.minimumZoomScale
        maximumZoomScale = layout.maximumZoomScale

        if resetZoom {
            scrollView.zoomScale = layout.minimumZoomScale
            scrollView.contentOffset = .zero
        }

        scrollView.contentSize = layout.contentSize
        scrollView.contentInset = .zero
        scrollView.scrollIndicatorInsets = .zero
    }
    
    private func setupInitialImageFrame() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            guard let self = self, let currentImg = self.imageView.image else { return }

            let layout = self.computedImagePreviewLayout(for: currentImg.size)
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
        let renderer = self.renderer
        let filterManager = self.filterManager
        let parameters = makeRenderParameters()
        // Base di editing, non `currentImage`: un render in background potrebbe essere ancora in corso
        let editingBase = editingBaseImage
        let needsFullResolution = isImageResizedForEditing
        let originalURLToWrite: URL? = {
            guard case .memory = source, let id = photoIdentifier else { return nil }
            let url = PhotoEditStore.documentsDirectory.appendingPathComponent("original_\(id).jpg")
            return FileManager.default.fileExists(atPath: url.path) ? nil : url
        }()

        isExporting = true
        showExportOverlay()

        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let imageToSave: UIImage = autoreleasepool {
                guard needsFullResolution, let original = source.fullResolution() else {
                    return renderer.render(
                        base: editingBase,
                        parameters: parameters,
                        applyFilter: { name, image in filterManager.applyFilter(named: name, to: image) }
                    ).optimizedForSaving()
                }
                // Blur e grana mantengono la dimensione relativa dell'anteprima
                let effectScale = max(1.0, min(original.size.width / editingBase.size.width,
                                               original.size.height / editingBase.size.height))
                let rendered = renderer.render(
                    base: original,
                    parameters: parameters,
                    effectScale: effectScale,
                    applyFilter: { name, image in filterManager.applyFilter(named: name, to: image) }
                )
                return rendered.optimizedForSaving()
            }

            // Originale intatta, scritta una sola volta (solo se arrivava dalla memoria)
            if let url = originalURLToWrite, let original = source.fullResolution() {
                autoreleasepool {
                    if let data = original.optimizedForSaving().jpegData(compressionQuality: 0.95) {
                        try? data.write(to: url, options: .atomic)
                    }
                }
            }

            DispatchQueue.main.async { [self] in
                isExporting = false
                hideExportOverlay()
                onImageEdited?(imageToSave)
                hasBeenSaved = true
                if showSuccessPopup {
                    self.showSuccessPopup(completion: completion)
                } else {
                    completion?()
                }
            }
        }
    }

    // MARK: - Indicatore di salvataggio

    private var isExporting = false
    private var exportOverlay: UIView?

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
    private func applyFilterThreadSafe(at index: Int) {
        selectedFilterIndex = index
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
        let filterName = selectedFilterIndex > 0 ? filterManager.filterName(at: selectedFilterIndex) : nil
        PhotoEditStore.save(
            state,
            includeVintageLook: hasLoadedSmartVintageLook,
            filterName: filterName,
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

        let layout = computedImagePreviewLayout(for: currentImg.size)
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
    private func createFiltersBarView() -> AnyView {
        filterSelection.selectedIndex = selectedFilterIndex
        return AnyView(ObservedPhotoEditFiltersBar(selection: filterSelection) { [weak self] index in
            guard let self = self, index >= 0, index < self.filters.count else { return }
            self.selectionFeedback.selectionChanged()
            self.applyFilterThreadSafe(at: index)
        })
    }
    
    /// La barra osserva `filterSelection`: basta allinearla allo stato.
    private func refreshFiltersBarUI() {
        filterSelection.selectedIndex = selectedFilterIndex
    }
    
    private func updateFiltersBarSelection() {
        filterSelection.selectedIndex = selectedFilterIndex
    }






    /// Pulsante Vintage = Rullino automatico. Primo tocco: analizza la foto e applica il filtro
    /// più adatto con una correzione di base; tocchi successivi: le alternative; dopo l'ultima
    /// si spegne e torna il filtro e la grana di prima.
    @objc private func filterAIButtonTapped() {
        guard !isAnalyzingAutoRoll else { return }

        if !smartVintageEnabled {
            autoRollRestore = (selectedFilterIndex, filmGrainIntensity)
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
        let renderer = self.renderer

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let profile = AutoRoll.analyze(base)
            let thumb = AutoRoll.thumbnail(base, side: 160)
            // Le classi filtro non sono thread-safe: si provano sotto il lock dei render
            let candidates = renderer.withFilterLock {
                AutoRoll.recommend(for: profile, thumbnail: thumb)
            }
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

        selectedFilterIndex = candidate.filterIndex
        let traits = FilmCatalog.entries.first { $0.index == candidate.filterIndex }?.traits
        let userGrain = autoRollRestore?.grain ?? 0
        filmGrainIntensity = userGrain > 0 ? userGrain : AutoRoll.grain(for: profile, traits: traits)

        selectionFeedback.selectionChanged()
        refreshCurrentImageInBackground()
        updateSmartVintageButtonAppearance()

        let name = AutoRoll.displayName(filters[candidate.filterIndex])
        let reasons = AutoRoll.reasonKeys(for: profile).map { $0.loc }
        let counter = autoRollCandidates.count > 1 ? "  \(position + 1)/\(autoRollCandidates.count)" : ""
        showAutoRollCaption(([name] + reasons).joined(separator: " · ") + counter)
    }

    private func turnOffAutoRoll() {
        smartVintageEnabled = false
        clearSmartVintageLook()
        if let restore = autoRollRestore {
            selectedFilterIndex = restore.filterIndex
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

            if isExposureIntensityBarVisible {
                hideExposureIntensityBar(showFiltersBar: false)
            }

            if isHighlightsIntensityBarVisible {
                hideHighlightsIntensityBar(showFiltersBar: false)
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

            if isExposureIntensityBarVisible {
                hideExposureIntensityBar(showFiltersBar: false)
            }

            if isHighlightsIntensityBarVisible {
                hideHighlightsIntensityBar(showFiltersBar: false)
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
