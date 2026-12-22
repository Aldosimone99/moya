import SwiftUI
import UIKit

/// Editor foto: filtri in basso, strumenti e Vintage dalla pillola in alto.
///
/// Tutto ciò che l'utente può cambiare è in `state`: assegnarlo aggiorna foto, barre e cronologia.
/// Un solo pannello alla volta, cambiato da `show(_:)`.
final class PhotoEditViewController: UIViewController {
    private enum Panel: Equatable {
        case filters, tools, grain, blur
        case adjustment(PhotoEditAdjustment)
    }

    /// Foto salvata: immagine e JPEG già codificato. `false` se la galleria non è riuscita a
    /// scriverla (l'errore lo mostra lei): l'editor resta aperto con le modifiche.
    var onImageEdited: ((UIImage, Data) -> Bool)?

    var state = PhotoEditState() {
        didSet { if state != oldValue { stateChanged() } }
    }
    var autoRoll = AutoRollSession()
    /// Originale ridotta per l'editing (~3 MP, orientamento `.up`)
    let editingBase: UIImage
    let feedback = PhotoEditFeedbackView(captionTop: 110)

    private let source: PhotoEditSource
    private let photoIdentifier: String
    private let renderer = PhotoEditRenderer()
    /// Stato all'apertura: serve per capire se ci sono modifiche non salvate
    private var savedState = PhotoEditState()

    private lazy var canvas = PhotoEditCanvasView(editingBase: editingBase, source: source, renderer: renderer)
    private let topBar = PhotoEditTopBar()
    private var panel = Panel.filters
    private var panelHost: EditorPanelHost?
    /// Filtro selezionato, osservato dalla barra dei filtri
    private let filterSelection = PhotoEditFilterSelection()

    private var history = PhotoEditHistory(initial: PhotoEditState())
    private var historyTimer: Timer?
    private var isDraggingSlider = false

    // MARK: - Apertura

    /// Riparte dall'originale conservata (`original_<id>.jpg`) se la foto era già stata modificata.
    /// - Parameter imageFileURL: il file da cui arriva `image` (la foto della galleria interna).
    init(image: UIImage, identifier: String?, imageFileURL: URL? = nil) {
        photoIdentifier = identifier ?? UUID().uuidString
        let file = [Self.originalURL(for: photoIdentifier), imageFileURL].compactMap { $0 }
            .first { FileManager.default.fileExists(atPath: $0.path) }
        source = file.map(PhotoEditSource.file) ?? .memory(image)
        editingBase = source.editingBase() ?? image
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    private static func originalURL(for identifier: String) -> URL {
        PhotoEditStore.documentsDirectory.appendingPathComponent("original_\(identifier).jpg")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = PhotoEditPalette.background
        setupUI()

        savedState = withVintageLook(PhotoEditStore.load(identifier: photoIdentifier) ?? PhotoEditState())
        history = PhotoEditHistory(initial: savedState)
        state = savedState
        updateControls()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        canvas.frame = PhotoEditLayout.previewFrame(
            viewSize: view.bounds.size,
            safeTop: view.safeAreaInsets.top,
            safeBottom: view.safeAreaInsets.bottom,
            bottomOverlayHeight: PhotoEditLayout.bottomBarHeight,
            imageAspect: editingBase.size.width / max(editingBase.size.height, 1)
        )
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        historyTimer?.invalidate()
    }

    // MARK: - Interfaccia

    private func setupUI() {
        view.addSubview(canvas)
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)
        panelHost = EditorPanelHost(parent: self, filtersBar: UIHostingController(rootView: makeFiltersBar()),
                                    height: PhotoEditLayout.bottomBarHeight, bottom: -PhotoEditLayout.selectionBarBottomInset)
        feedback.frame = view.bounds
        feedback.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(feedback)
        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        onTap(topBar.backButton) { $0.goBack() }
        onTap(topBar.saveButton) { $0.save() }
        onTap(topBar.vintageButton) { $0.advanceAutoRoll() }
        onTap(topBar.toolsButton) { $0.show($0.panel == .tools ? .filters : .tools) }
        onTap(topBar.undoButton) { $0.stepHistory { $0.undo() } }
        onTap(topBar.redoButton) { $0.stepHistory { $0.redo() } }
        onTap(topBar.shareButton) { $0.share() }
        // Prima e dopo: tenendo premuto il pulsante o la foto si vede l'originale
        topBar.compareButton.addAction(UIAction { [weak self] _ in self?.compare(true) }, for: .touchDown)
        topBar.compareButton.addAction(UIAction { [weak self] _ in self?.compare(false) },
                                       for: [.touchUpInside, .touchUpOutside, .touchCancel])
        canvas.onLongPress = { [weak self] in self?.compare($0) }
    }

    private func onTap(_ button: UIButton, _ action: @escaping (PhotoEditViewController) -> Void) {
        button.addAction(UIAction { [weak self] _ in self.map(action) }, for: .touchUpInside)
    }

    private func makeFiltersBar() -> ObservedPhotoEditFiltersBar {
        filterSelection.useThumbnailSource(editingBase)
        return ObservedPhotoEditFiltersBar(
            selection: filterSelection,
            onFilterSelected: { [weak self] id in
                guard let self, id != self.state.filterID else { return }
                UISelectionFeedbackGenerator().selectionChanged()
                var new = self.state
                new.filterID = id
                new.filterIntensity = 1
                self.state = new
            },
            onIntensityChanged: { [weak self] value, ended in
                self?.isDraggingSlider = !ended
                self?.state.filterIntensity = min(max(value, 0), 1)
            }
        )
    }

    // MARK: - Pannelli

    private func show(_ newPanel: Panel, animated: Bool = true) {
        panel = newPanel
        isDraggingSlider = false
        panelHost?.show(makePanel(newPanel), animated: animated)
        updateControls()
    }

    private func makePanel(_ panel: Panel) -> UIViewController? {
        let onEditing: (Bool) -> Void = { [weak self] in self?.isDraggingSlider = $0 }
        let onBack: () -> Void = { [weak self] in self?.show(.tools) }

        switch panel {
        case .filters:
            return nil
        case .tools:
            return UIHostingController(rootView: PhotoEditEffectsToolsBarView(
                activeTools: activeTools,
                onToolSelected: { [weak self] tool in
                    switch tool {
                    case .grain: self?.show(.grain)
                    case .blur: self?.show(.blur)
                    case .adjustment(let adjustment): self?.show(.adjustment(adjustment))
                    }
                },
                onClose: { [weak self] in self?.show(.filters) }
            ))
        case .grain:
            return UIHostingController(rootView: FilmGrainControlsView(
                intensity: state.filmGrainIntensity,
                size: state.filmGrainSize,
                onIntensityChanged: { [weak self] in self?.state.filmGrainIntensity = $0 },
                onSizeChanged: { [weak self] in self?.state.filmGrainSize = $0 },
                onEditingChanged: onEditing,
                onBack: onBack
            ))
        case .blur:
            return UIHostingController(rootView: BlurIntensityBarView(
                intensity: state.blurIntensity,
                onIntensityChanged: { [weak self] in self?.state.blurIntensity = $0 },
                onEditingChanged: onEditing,
                onBack: onBack
            ))
        case .adjustment(let adjustment):
            let model = PhotoEditAdjustmentModel()
            model.adjustment = adjustment
            model.value = adjustment.value(in: state)
            return UIHostingController(rootView: PhotoEditAdjustmentPanelView(
                model: model,
                onChange: { [weak self] value, _ in
                    self?.state[keyPath: adjustment.keyPath] = min(max(value, adjustment.range.lowerBound),
                                                                   adjustment.range.upperBound)
                },
                onEditingChanged: onEditing,
                onBack: onBack
            ))
        }
    }

    private var activeTools: Set<PhotoEditEffectsToolsBarView.Tool> {
        var active = Set(PhotoEditAdjustment.allCases.filter { $0.isActive(in: state) }
            .map(PhotoEditEffectsToolsBarView.Tool.adjustment))
        if state.filmGrainIntensity > 0 { active.insert(.grain) }
        if state.blurIntensity > 0 { active.insert(.blur) }
        return active
    }

    // MARK: - Stato

    private func stateChanged() {
        if filterSelection.selectedID != state.filterID { filterSelection.selectedID = state.filterID }
        if filterSelection.intensity != state.filterIntensity { filterSelection.intensity = state.filterIntensity }
        canvas.parameters = PhotoEditRenderer.Parameters(state)
        updateControls()
        if state != history.current { scheduleHistoryRecord() }
    }

    private func updateControls() {
        topBar.setActive(vintage: state.vintageEnabled, tools: panel != .filters || !activeTools.isEmpty)
        topBar.setHistory(canUndo: history.canUndo, canRedo: history.canRedo)
    }

    /// Registra lo stato quando la modifica si ferma: uno slider trascinato è un solo passo
    private func scheduleHistoryRecord() {
        historyTimer?.invalidate()
        historyTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            guard let self else { return }
            if self.isDraggingSlider { self.scheduleHistoryRecord() } else { self.recordHistory() }
        }
    }

    private func recordHistory() {
        historyTimer?.invalidate()
        historyTimer = nil
        history.record(state)
        updateControls()
    }

    private func stepHistory(_ step: (inout PhotoEditHistory) -> PhotoEditState?) {
        if historyTimer != nil { recordHistory() }
        guard let restored = step(&history) else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        state = restored
        // Il pannello aperto riparte dai valori ripristinati
        if panel != .filters { show(panel, animated: false) } else { updateControls() }
    }

    private func compare(_ showOriginal: Bool) {
        guard showOriginal else {
            guard canvas.showsOriginal else { return }
            canvas.showsOriginal = false
            feedback.hideCaption()
            return
        }
        guard !state.isIdentity else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            feedback.showCaption("Nessuna modifica applicata".loc)
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        canvas.showsOriginal = true
        feedback.showCaption("Originale".loc, for: nil)
    }

    // MARK: - Uscita, salvataggio, condivisione

    private func goBack() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        // Con un pannello aperto si torna alla barra dei filtri
        if panel != .filters {
            show(.filters)
        } else if state.hasChanges(from: savedState) {
            askToSaveChanges()
        } else {
            dismiss(animated: true)
        }
    }

    private func askToSaveChanges() {
        let closeAlert: (@escaping (PhotoEditViewController) -> Void) -> Void = { [weak self] next in
            self?.presentedViewController?.dismiss(animated: false) { self.map(next) }
        }
        let alert = UIHostingController(rootView: SaveChangesAlertView(
            onSave: { closeAlert { $0.save() } },
            onDiscard: { closeAlert { $0.dismiss(animated: true) } },
            onCancel: { closeAlert { _ in } }
        ))
        alert.modalPresentationStyle = .overFullScreen
        alert.view.backgroundColor = .clear
        present(alert, animated: false)
    }

    private var exportJob: PhotoEditExportJob {
        PhotoEditExportJob(source: source, editingBase: editingBase, renderer: renderer,
                           parameters: PhotoEditRenderer.Parameters(state))
    }

    /// Foto a piena risoluzione in background; le impostazioni si salvano solo se la foto è stata scritta.
    private func save() {
        guard !feedback.isBusy else { return }
        feedback.isBusy = true
        let state = self.state
        exportJob.save(keepingOriginalAt: Self.originalURL(for: photoIdentifier)) { [self] output in
            feedback.isBusy = false
            guard let output else {
                showError("Non è stato possibile salvare l'immagine modificata.".loc)
                return
            }
            guard onImageEdited?(output.image, output.data) ?? true else { return }
            PhotoEditStore.save(state, includeVintageLook: true, identifier: photoIdentifier)
            savedState = state
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            feedback.showSuccess { self.dismiss(animated: true) }
        }
    }

    private func share() {
        guard !feedback.isBusy else { return }
        feedback.isBusy = true
        exportJob.makeShareableFile { [weak self] url in
            guard let self else { return }
            self.feedback.isBusy = false
            guard let url else {
                self.showError("Non è stato possibile condividere la foto.".loc)
                return
            }
            let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = self.topBar.shareButton
            sheet.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: url) }
            self.present(sheet, animated: true)
        }
    }

    private func showError(_ message: String) {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        let alert = UIAlertController(title: "Errore".loc, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        present(alert, animated: true)
    }
}
