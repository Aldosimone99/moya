import AVFoundation
import SwiftUI
import UIKit

/// Riceve le foto scattate (i video arrivano con la notifica "VideoSavedToApp").
protocol CameraViewControllerDelegate: AnyObject {
    func didCapture(_ result: CaptureResult)
}

/// La schermata della fotocamera. Qui ci sono lo stato, i controlli e i pannelli; il resto è in:
/// - `+Session`: avvio, cambio lato, zoom, fuoco, interruzioni
/// - `+Capture`: scatto, registrazione, revisione
/// - `Controls/`: le singole viste
final class CameraViewController: UIViewController {
    weak var delegate: CameraViewControllerDelegate?

    /// Un solo pannello alla volta sopra i comandi.
    enum Panel { case none, filters, grain, menu }

    enum Format: Int { case threeFour = 0, nineSixteen = 1 }

    // MARK: - Servizi

    /// Sessione, input/output e dispositivo.
    let cameraService = CameraService()
    #if targetEnvironment(simulator)
    /// Nel simulatore non c'è una fotocamera: i frame arrivano da un servizio di prova.
    let simulatorService = SimulatorCameraService()
    let lastSimulatorFrame = Locked<CVPixelBuffer?>(nil)
    #endif

    // Letti dalla coda dei frame
    let previewTarget = Locked<CameraPreviewView?>(nil)
    let recorder = Locked<VideoRecorder?>(nil)
    let frameEffects = Locked(CameraFrameEffects(isMirrored: false, filterID: nil,
                                                 grainIntensity: CGFloat(CameraSettings.grainIntensity),
                                                 grainSize: CGFloat(CameraSettings.grainSize)))

    // MARK: - Stato

    var lenses = CameraLenses()
    var zoomLevels = ZoomLevels(groups: [[1]])
    /// Zoom scelto, in unità mostrate.
    var zoom: CGFloat = 1
    var pinchStartZoom: CGFloat = 1
    var lastPinchTime: TimeInterval = 0
    var exposureBias: Float = 0
    var exposureStartBias: Float = 0
    /// Dopo un tocco per la messa a fuoco si può trascinare per l'esposizione, per qualche secondo.
    var exposureEnabledUntil = Date.distantPast

    var isCapturingPhoto = false
    var isRecording: Bool { recorder.value != nil }

    private(set) var mode: CameraMode = .photo
    var panel: Panel = .none
    var interruptionView: UIView?
    var processingSpinner: UIActivityIndicatorView?

    var flashMode = CameraSettings.flashMode {
        didSet { CameraSettings.flashMode = flashMode; settingsChanged() }
    }
    private var isGridEnabled = CameraSettings.isGridEnabled {
        didSet { CameraSettings.isGridEnabled = isGridEnabled; settingsChanged() }
    }
    private var photoFormat = Format(rawValue: CameraSettings.resolutionIndex) ?? .threeFour
    private var videoFormat = Format.nineSixteen
    /// Foto e video hanno ognuno il suo formato; si ricorda solo quello delle foto.
    private(set) var format: Format {
        get { mode == .photo ? photoFormat : videoFormat }
        set {
            if mode == .photo {
                photoFormat = newValue
                CameraSettings.resolutionIndex = newValue.rawValue
            } else {
                videoFormat = newValue
            }
            settingsChanged()
        }
    }
    var megapixelOptions = ["12MP"]
    var megapixelIndex = 0 { didSet { settingsChanged() } }
    var megapixel: String { megapixelOptions.indices.contains(megapixelIndex) ? megapixelOptions[megapixelIndex] : "12MP" }

    /// Le miniature della barra filtri, prese dall'inquadratura.
    let filterThumbnails = CameraFilterThumbnails()

    // MARK: - Viste

    var preview: CameraPreviewView?
    private let topScrim = GradientScrimView(fromTop: true)
    private let bottomScrim = GradientScrimView(fromTop: false)
    private let gridView = GridOverlayView()
    let focusView = FocusExposureView()
    private let statusChip = CameraStatusChip()
    let modeToggle = CameraModeToggle()
    let recordingTime = RecordingTimeView()
    private lazy var layout = makeLayout()
    private(set) lazy var shutter = ShutterButton(layout: layout)
    private(set) lazy var zoomPill = ZoomPillView(layout: layout)
    private lazy var menuView = CameraMenuView(frame: view.bounds)

    private let closeButton = CameraRoundButton(symbol: "xmark", pointSize: 17, diameter: 50, accessibilityLabel: "Chiudi".loc)
    private let menuButton = CameraRoundButton(symbol: "ellipsis.circle", pointSize: 17, diameter: 50, accessibilityLabel: "Menu".loc)
    private lazy var filtersButton = CameraRoundButton(symbol: "camera.filters", pointSize: 24, diameter: layout.sideButtonSize,
                                                       accessibilityLabel: "Filtri".loc)
    private lazy var switchButton = CameraRoundButton(symbol: "arrow.triangle.2.circlepath.camera", pointSize: layout.scaled(16, large: 20),
                                                      diameter: layout.sideButtonSize, accessibilityLabel: "Cambia fotocamera".loc)
    private let grainButton = CameraRoundButton(symbol: "sparkles", pointSize: 20, diameter: 50, accessibilityLabel: "Effetti".loc)

    private lazy var filtersBar = UIHostingController(rootView: FiltersBarView(
        thumbnails: filterThumbnails,
        onSelect: { [weak self] id in self?.selectFilter(id) }))
    private lazy var grainPanel = UIHostingController(rootView: FilmGrainControlsView(
        intensity: frameEffects.value.grainIntensity,
        size: frameEffects.value.grainSize,
        onIntensityChanged: { [weak self] in self?.setGrain(intensity: $0) },
        onSizeChanged: { [weak self] in self?.setGrain(size: $0) },
        onBack: { [weak self] in self?.show(.none) }))

    /// I comandi che lasciano il posto ai pannelli.
    private var bottomControls: [UIView] { [shutter, switchButton, filtersButton, grainButton] }

    // MARK: - Ciclo di vita

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = .black
        buildInterface()
        settingsChanged()

        cameraService.delegate = self
        // In background il file video va chiuso, altrimenti resta incompleto
        NotificationCenter.default.addObserver(self, selector: #selector(appDidEnterBackground),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
        startCamera()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(self, selector: #selector(deviceOrientationDidChange),
                                               name: UIDevice.orientationDidChangeNotification, object: nil)
        deviceOrientationDidChange()

        view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { error in
            camLog("⚠️ Orientamento verticale non applicato: \(error)")
        }
        resumeSession()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        NotificationCenter.default.removeObserver(self, name: UIDevice.orientationDidChangeNotification, object: nil)
        UIDevice.current.endGeneratingDeviceOrientationNotifications()
        pauseSession()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let current = makeLayout()
        guard current != layout || preview == nil else { return }
        layout = current
        applyLayout()
    }

    // MARK: - Layout

    /// Tutte le posizioni arrivano da `CameraLayout`.
    private func makeLayout() -> CameraLayout {
        CameraLayout(size: view.bounds.size, safeInsets: view.safeAreaInsets)
    }

    private func buildInterface() {
        for subview in [topScrim, bottomScrim, focusView, statusChip] { view.addSubview(subview) }
        focusView.frame = view.bounds
        focusView.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        for controller in [filtersBar, grainPanel] as [UIViewController] {
            addChild(controller)
            controller.view.backgroundColor = .clear
            controller.view.isHidden = true
        }
        menuView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        let controls: [UIView] = [zoomPill, grainButton, filtersButton, switchButton, shutter,
                                  modeToggle, recordingTime, filtersBar.view, grainPanel.view, menuView, closeButton, menuButton]
        controls.forEach(view.addSubview)
        [filtersBar, grainPanel].forEach { ($0 as UIViewController).didMove(toParent: self) }

        let guide = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            closeButton.topAnchor.constraint(equalTo: guide.topAnchor, constant: 12),
            closeButton.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 20),
            menuButton.topAnchor.constraint(equalTo: closeButton.topAnchor),
            menuButton.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -20),
            modeToggle.topAnchor.constraint(equalTo: closeButton.topAnchor),
            modeToggle.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            recordingTime.topAnchor.constraint(equalTo: modeToggle.bottomAnchor, constant: 12),
            recordingTime.centerXAnchor.constraint(equalTo: view.centerXAnchor)
        ])
        for button in [filtersButton, switchButton, grainButton] { button.translatesAutoresizingMaskIntoConstraints = true }

        closeButton.addTarget(self, action: #selector(dismissCamera), for: .touchUpInside)
        menuButton.addTarget(self, action: #selector(menuTapped), for: .touchUpInside)
        filtersButton.addTarget(self, action: #selector(filtersTapped), for: .touchUpInside)
        grainButton.addTarget(self, action: #selector(grainTapped), for: .touchUpInside)
        switchButton.addTarget(self, action: #selector(switchCameraTapped), for: .touchUpInside)
        shutter.addTarget(self, action: #selector(shutterTapped), for: .touchUpInside)
        modeToggle.onSelect = { [weak self] in self?.setMode($0) }
        zoomPill.onSelect = { [weak self] in self?.switchZoom(to: $0) }
        menuView.onSelect = { [weak self] in self?.menuItemTapped($0) }
        menuView.onClose = { [weak self] in self?.show(.none) }
    }

    private func applyLayout() {
        func place(_ button: UIView, centerX: CGFloat) {
            button.center = CGPoint(x: centerX, y: layout.shutterFrame.midY)
        }
        shutter.center = CGPoint(x: layout.shutterFrame.midX, y: layout.shutterFrame.midY)
        let side = layout.sideGap + layout.sideButtonSize / 2
        place(filtersButton, centerX: layout.shutterFrame.minX - side)
        place(switchButton, centerX: layout.shutterFrame.maxX + side)
        place(grainButton, centerX: layout.leftmostControlEdge + layout.effectsButtonSize / 2)
        zoomPill.center = CGPoint(x: view.bounds.midX, y: layout.zoomPillY + layout.zoomPillHeight / 2)
        setPanelFrame(filtersBar.view, layout.filtersBarFrame)
        setPanelFrame(grainPanel.view, layout.grainPanelFrame)
        menuView.setMenuFrame(layout.menuFrame)
        layoutPreview(animated: false)
    }

    /// Un pannello può essere a metà animazione: `frame` non vale con una trasformazione attiva.
    private func setPanelFrame(_ panel: UIView, _ frame: CGRect) {
        panel.bounds.size = frame.size
        panel.center = CGPoint(x: frame.midX, y: frame.midY)
    }

    /// Crea l'anteprima al primo layout e la porta nel riquadro del formato scelto.
    private func layoutPreview(animated: Bool) {
        guard view.bounds.width > 0 else { return }
        let frame = layout.previewFrame(for: format == .nineSixteen ? .nineSixteen : .threeFour)
        if preview == nil {
            guard let created = CameraPreviewView(previewFrame: frame) else {
                return camLog("❌ Metal non disponibile: preview non creata")
            }
            created.layer.masksToBounds = true
            created.layer.borderWidth = 2
            created.layer.borderColor = UIColor.white.withAlphaComponent(0.1).cgColor
            created.layer.cornerRadius = 12
            view.insertSubview(created, at: 0)
            gridView.frame = created.bounds
            gridView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            created.addSubview(gridView)
            addGestures(to: created)
            preview = created
            previewTarget.value = created
        }
        guard let preview else { return }

        let isFullScreen = format == .nineSixteen
        topScrim.isHidden = !isFullScreen
        bottomScrim.isHidden = !isFullScreen
        topScrim.frame = CGRect(x: 0, y: frame.minY, width: view.bounds.width, height: max(0, layout.topBarBottom + 24 - frame.minY))
        let bottomTop = min(layout.zoomPillY - 24, frame.maxY)
        bottomScrim.frame = CGRect(x: 0, y: bottomTop, width: view.bounds.width, height: frame.maxY - bottomTop)

        let update = {
            preview.bounds.size = frame.size
            preview.center = CGPoint(x: frame.midX, y: frame.midY)
            preview.layoutIfNeeded()
        }
        animated ? UIView.animate(withDuration: 0.3, animations: update) : update()
        layoutStatusChip(previewTop: frame.minY)
    }

    /// Sotto la barra superiore, centrato, dentro l'anteprima.
    private func layoutStatusChip(previewTop: CGFloat? = nil) {
        let size = statusChip.systemLayoutSizeFitting(CGSize(width: view.bounds.width - 32, height: 40),
                                                      withHorizontalFittingPriority: .fittingSizeLevel,
                                                      verticalFittingPriority: .fittingSizeLevel)
        let top = previewTop ?? layout.previewFrame(for: format == .nineSixteen ? .nineSixteen : .threeFour).minY
        statusChip.frame = CGRect(x: (view.bounds.width - size.width) / 2, y: max(top + 8, view.safeAreaInsets.top + 70),
                                  width: size.width, height: size.height)
    }

    func layoutZoomPill() {
        zoomPill.show(zoomLevels, zoom: zoom, centerX: view.bounds.midX)
        zoomPill.isHidden = !zoomPill.isUseful || panel != .none
        deviceOrientationDidChange()
    }

    @objc func deviceOrientationDidChange() {
        let angle: CGFloat
        switch UIDevice.current.orientation {
        case .portrait: angle = 0
        case .portraitUpsideDown: angle = .pi
        case .landscapeLeft: angle = .pi / 2
        case .landscapeRight: angle = -.pi / 2
        default: return
        }
        let views: [UIView] = [closeButton, menuButton, filtersButton, switchButton, grainButton] + zoomPill.buttons
        UIView.animate(withDuration: 0.25) {
            views.forEach { $0.transform = CGAffineTransform(rotationAngle: angle) }
        }
    }

    // MARK: - Pannelli

    @objc private func menuTapped() { togglePanel(.menu) }
    @objc private func filtersTapped() { togglePanel(.filters) }
    @objc private func grainTapped() { togglePanel(.grain) }

    private func togglePanel(_ target: Panel) {
        guard !isRecording else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        show(panel == target ? .none : target)
    }

    func show(_ newPanel: Panel) {
        guard newPanel != panel else { return }
        panel = newPanel
        if newPanel == .menu { updateMenu() }
        updateFiltersButton()
        newPanel == .filters ? filterThumbnails.start() : filterThumbnails.stop()

        setVisible(menuView, newPanel == .menu)
        setVisible(filtersBar.view, newPanel == .filters)
        setVisible(grainPanel.view, newPanel == .grain)
        // Menu e filtri coprono solo lo zoom (si può scattare mentre si sceglie); la grana prende il posto dei comandi
        setVisible(zoomPill, newPanel == .none && zoomPill.isUseful)
        bottomControls.forEach { setVisible($0, newPanel != .grain) }
    }

    /// A barra aperta il pulsante la chiude; a barra chiusa è acceso se c'è un filtro.
    private func updateFiltersButton() {
        let isOpen = panel == .filters
        filtersButton.setSymbol(isOpen ? "xmark" : "camera.filters", pointSize: isOpen ? 20 : 24)
        filtersButton.accessibilityLabel = isOpen ? "Chiudi".loc : "Filtri".loc
        filtersButton.accessibilityValue = frameEffects.value.filterID.map(FilterCatalog.displayName(for:))
        filtersButton.setAppearance(isOpen ? .open : (frameEffects.value.filterID != nil ? .highlighted : .normal))
    }

    /// `isHidden` si decide alla fine guardando di nuovo lo stato: due pannelli aperti e chiusi in
    /// fretta non lasciano una vista sparita o di troppo.
    private func setVisible(_ target: UIView, _ visible: Bool) {
        guard visible == (target.isHidden || target.alpha < 1) else { return }
        if visible, target.isHidden {
            target.alpha = 0
            target.isHidden = false
        }
        UIView.animate(withDuration: visible ? 0.35 : 0.2, delay: 0,
                       options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut], animations: {
            target.alpha = visible ? 1 : 0
        }, completion: { _ in
            if target.alpha == 0 { target.isHidden = true }
        })
    }

    /// Mentre si registra filtri, grana, zoom e cambio lato sono fermi.
    func setRecordingAppearance(_ isRecording: Bool) {
        shutter.setMode(isRecording ? .recording : (mode == .video ? .video : .photo))
        for button in [filtersButton, grainButton, switchButton, menuButton] {
            button.isEnabled = !isRecording
            button.setAppearance(isRecording ? .dimmed : .normal)
        }
        zoomPill.isUserInteractionEnabled = !isRecording
        UIView.animate(withDuration: 0.3) { self.zoomPill.alpha = isRecording ? 0.3 : 1 }
        isRecording ? recordingTime.start() : recordingTime.stop()
        settingsChanged()
    }

    // MARK: - Filtro e grana

    private func selectFilter(_ id: String?) {
        frameEffects.value.filterID = id
        settingsChanged()
    }

    private func setGrain(intensity: CGFloat? = nil, size: CGFloat? = nil) {
        if let intensity {
            frameEffects.value.grainIntensity = intensity
            CameraSettings.grainIntensity = Double(intensity)
        }
        if let size {
            frameEffects.value.grainSize = size
            CameraSettings.grainSize = Double(size)
        }
        settingsChanged()
    }

    // MARK: - Impostazioni

    /// Unico punto che riporta le impostazioni nell'interfaccia.
    private func settingsChanged() {
        guard isViewLoaded else { return }
        gridView.isHidden = !isGridEnabled

        var parts: [String] = []
        switch flashMode {
        case .on: parts.append("⚡︎ " + "Flash".loc)
        case .auto: parts.append("⚡︎ " + "Flash".loc + " " + "Auto".loc)
        default: break
        }
        if isGridEnabled { parts.append("Griglia".loc) }
        if mode == .photo {
            if format == .nineSixteen { parts.append("9:16") }
            if megapixelIndex > 0 { parts.append(megapixel) }
        }
        if let id = frameEffects.value.filterID { parts.append(FilterCatalog.displayName(for: id)) }
        // Mentre si registra lì c'è il tempo
        statusChip.show(isRecording ? [] : parts)
        layoutStatusChip()

        if !isRecording {
            menuButton.setAppearance(flashMode != .off || isGridEnabled ? .highlighted : .normal)
            grainButton.setAppearance(frameEffects.value.grain != nil ? .highlighted : .normal)
            updateFiltersButton()
        }
        shutter.accessibilityLabel = mode == .photo ? "Scatta foto".loc
            : (isRecording ? "Ferma registrazione".loc : "Registra video".loc)
        updateMenu()
    }

    private func updateMenu() {
        menuView.update { item in
            switch item {
            case .flash:
                switch flashMode {
                case .off: return .init(symbol: "bolt.slash.fill", value: "Off".loc, isActive: false)
                case .auto: return .init(symbol: "bolt.badge.a.fill", value: "Auto".loc, isActive: true)
                default: return .init(symbol: "bolt.fill", value: "On".loc, isActive: true)
                }
            case .grid:
                return .init(symbol: isGridEnabled ? "grid.circle.fill" : "grid",
                             value: isGridEnabled ? "On".loc : "Off".loc, isActive: isGridEnabled)
            case .format:
                return .init(symbol: "rectangle.portrait.and.arrow.right", value: format == .nineSixteen ? "9:16" : "3:4", isActive: false)
            case .megapixel:
                return .init(symbol: "circle.hexagongrid.fill", value: megapixel, isActive: megapixelIndex > 0, isEnabled: megapixelOptions.count > 1)
            }
        }
    }

    private func menuItemTapped(_ item: CameraMenuView.Item) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        switch item {
        case .flash:
            flashMode = flashMode == .off ? .auto : (flashMode == .auto ? .on : .off)
        case .grid:
            isGridEnabled.toggle()
        case .format:
            format = format == .threeFour ? .nineSixteen : .threeFour
            applyFormat()
        case .megapixel:
            megapixelIndex = (megapixelIndex + 1) % megapixelOptions.count
            CameraSettings.megapixel = megapixel
            cameraService.setPhotoDimensions(megapixel: megapixel)
        }
    }

    /// Preset della sessione e riquadro dell'anteprima per il formato scelto.
    private func applyFormat() {
        cameraService.setSessionPreset(sessionPreset)
        cameraService.afterPendingConfiguration { [weak self] in self?.updateMegapixelOptions() }
        layoutPreview(animated: true)
    }

    /// Le foto usano sempre il sensore intero (il 9:16 si ritaglia allo scatto): solo così ci sono i 48 MP.
    var sessionPreset: AVCaptureSession.Preset { mode == .video && format == .nineSixteen ? .hd1920x1080 : .photo }

    // MARK: - Foto / Video

    private func setMode(_ newMode: CameraMode) {
        guard newMode != mode else { return }
        if isRecording { stopRecording() }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()

        // Il cambio di formato riconfigura la sessione: l'anteprima resta coperta dall'ultimo frame
        preview?.beginTransition()
        mode = newMode
        videoFormat = .nineSixteen
        modeToggle.setMode(newMode)
        shutter.setMode(newMode == .video ? .video : .photo)
        // Il microfono sta nella sessione solo in modalità Video, così in Foto l'indicatore non compare
        cameraService.setAudioEnabled(newMode == .video)
        applyFormat()
        settingsChanged()
        cameraService.afterPendingConfiguration { [weak self] in
            self?.preview?.endTransitionAfterNewFrames()
        }
    }

    @objc func dismissCamera() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        dismiss(animated: true)
    }
}
