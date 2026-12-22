import AVFoundation
import SwiftUI
import UIKit

/// Editor video: filtri in basso, strumenti (esposizione, alte luci, grana, blur) dalla pillola in alto.
/// Un solo pannello alla volta, cambiato da `show(_:)`.
final class VideoEditViewController: UIViewController {
    private enum Panel: Equatable {
        case filters, tools, grain, blur
        case adjustment(PhotoEditAdjustment)
    }

    /// `true` se il video in galleria è stato sostituito.
    var onVideoEdited: ((URL, UIImage) -> Bool)?

    private let asset: AVAsset
    private let videoIdentifier: String?
    private var parameters = VideoEditParameters()

    private lazy var playerView = VideoEditPlayerView(asset: asset)
    private let toolsButton = UIButton(type: .system)
    private var refreshTimer: Timer?

    private var panel = Panel.filters
    private var panelHost: EditorPanelHost?
    private var filtersBarController: UIHostingController<PhotoEditFiltersBarView>?
    /// Miniature dei filtri, da un fotogramma del video
    private let filterThumbnails = FilterThumbnailRenderer()
    private var thumbnailGenerator: AVAssetImageGenerator?

    /// Se il video era già stato modificato si riparte dall'originale conservato.
    init(videoAsset: AVAsset, identifier: String?) {
        asset = VideoEditSaver.storedOriginal(for: identifier) ?? videoAsset
        videoIdentifier = identifier
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    // MARK: - Ciclo di vita

    override func viewDidLoad() {
        super.viewDidLoad()
        parameters = videoIdentifier.flatMap(VideoEditSettings.load) ?? VideoEditParameters()
        view.backgroundColor = PhotoEditPalette.background
        setupUI()
        setupFiltersBar()
        loadFilterThumbnails()
        updateToolsButton()
        playerView.apply(parameters)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !asset.tracks(withMediaType: .video).isEmpty else {
            showUnreadableVideoAlert()
            return
        }
        playerView.play()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        playerView.pause()
        refreshTimer?.invalidate()
    }

    private func showUnreadableVideoAlert() {
        let alert = UIAlertController(title: "Errore Video".loc, message: "Errore nel caricamento del video".loc,
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default) { [weak self] _ in
            self?.dismiss(animated: true)
        })
        present(alert, animated: true)
    }

    // MARK: - Interfaccia

    private func setupUI() {
        let cancelButton = makeRoundButton(symbol: "xmark", label: "Annulla".loc) { [weak self] in
            self?.dismiss(animated: true)
        }
        let saveButton = makeRoundButton(symbol: "checkmark", label: "Salva".loc) { [weak self] in self?.save() }
        setupToolsButton()

        for subview in [playerView, cancelButton, toolsButton, saveButton] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(subview)
        }
        let safeArea = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            playerView.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 80),
            playerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            playerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            playerView.bottomAnchor.constraint(equalTo: safeArea.bottomAnchor, constant: -180),

            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            cancelButton.widthAnchor.constraint(equalToConstant: 50),
            toolsButton.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toolsButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 148),
            saveButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            saveButton.widthAnchor.constraint(equalToConstant: 50)
        ] + [cancelButton, toolsButton, saveButton].flatMap {
            [$0.topAnchor.constraint(equalTo: safeArea.topAnchor, constant: 16),
             $0.heightAnchor.constraint(equalToConstant: 50)]
        })
    }

    private func makeRoundButton(symbol: String, label: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .bold)),
                        for: .normal)
        button.tintColor = .white
        button.accessibilityLabel = label
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        styleFloating(button)
        return button
    }

    private func styleFloating(_ button: UIButton) {
        button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        button.layer.cornerRadius = 25
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        button.layer.borderWidth = 1
    }

    private func setupToolsButton() {
        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: "slider.horizontal.3",
                                      withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium))
        configuration.imagePadding = 12
        configuration.baseForegroundColor = .white
        configuration.background.backgroundColor = .clear
        configuration.attributedTitle = AttributedString("Strumenti".loc, attributes: AttributeContainer([
            .font: UIFont.systemFont(ofSize: 13, weight: .semibold)
        ]))
        toolsButton.configuration = configuration
        styleFloating(toolsButton)
        toolsButton.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.show(self.panel == .tools ? .filters : .tools)
        }, for: .touchUpInside)
    }

    // MARK: - Pannelli

    private func show(_ newPanel: Panel) {
        panel = newPanel
        panelHost?.show(makePanelController(newPanel))
        updateToolsButton()
    }

    private func makePanelController(_ panel: Panel) -> UIViewController? {
        switch panel {
        case .filters:
            return nil
        case .tools:
            return UIHostingController(rootView: PhotoEditEffectsToolsBarView(
                tools: [.adjustment(.exposure), .adjustment(.highlights), .grain, .blur],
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
                intensity: parameters.filmGrainIntensity,
                size: parameters.filmGrainSize,
                onIntensityChanged: { [weak self] in self?.change(\.filmGrainIntensity, to: $0) },
                onSizeChanged: { [weak self] in self?.change(\.filmGrainSize, to: $0) },
                onBack: { [weak self] in self?.show(.tools) }
            ))
        case .blur:
            return UIHostingController(rootView: BlurIntensityBarView(
                intensity: parameters.blurIntensity,
                onIntensityChanged: { [weak self] in self?.change(\.blurIntensity, to: $0) },
                onBack: { [weak self] in self?.show(.tools) }
            ))
        case .adjustment(let adjustment):
            let keyPath = Self.keyPath(for: adjustment)
            let model = PhotoEditAdjustmentModel()
            model.adjustment = adjustment
            model.value = parameters[keyPath: keyPath]
            return UIHostingController(rootView: PhotoEditAdjustmentPanelView(
                model: model,
                onChange: { [weak self] value, _ in self?.change(keyPath, to: value) },
                onEditingChanged: { _ in },
                onBack: { [weak self] in self?.show(.tools) }
            ))
        }
    }

    private static func keyPath(for adjustment: PhotoEditAdjustment) -> WritableKeyPath<VideoEditParameters, CGFloat> {
        adjustment == .highlights ? \.highlights : \.exposure
    }

    private var activeTools: Set<PhotoEditEffectsToolsBarView.Tool> {
        var active = Set<PhotoEditEffectsToolsBarView.Tool>()
        if parameters.exposure != 0 { active.insert(.adjustment(.exposure)) }
        if parameters.highlights != 0 { active.insert(.adjustment(.highlights)) }
        if parameters.filmGrainIntensity > 0 { active.insert(.grain) }
        if parameters.blurIntensity > 0 { active.insert(.blur) }
        return active
    }

    private func updateToolsButton() {
        let isActive = panel != .filters || !activeTools.isEmpty
        toolsButton.alpha = isActive ? 1 : 0.92
        toolsButton.configuration?.background.backgroundColor = isActive ? UIColor.white.withAlphaComponent(0.14) : .clear
        toolsButton.configuration?.background.cornerRadius = 25
        toolsButton.accessibilityTraits = isActive ? [.button, .selected] : .button
    }

    // MARK: - Modifiche

    private func change(_ keyPath: WritableKeyPath<VideoEditParameters, CGFloat>, to value: CGFloat) {
        parameters[keyPath: keyPath] = value
        updateToolsButton()
        scheduleRefresh()
    }

    /// Aspetta che il dito si fermi un attimo: ogni cambio di composizione ha un costo.
    private func scheduleRefresh() {
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.playerView.apply(self.parameters)
        }
    }

    private func save() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        VideoEditSaver(asset: asset, identifier: videoIdentifier, parameters: parameters, replace: onVideoEdited).start()
        dismiss(animated: true)
    }

    // MARK: - Filtri

    private func setupFiltersBar() {
        let controller = UIHostingController(rootView: makeFiltersBar())
        filtersBarController = controller
        panelHost = EditorPanelHost(parent: self, filtersBar: controller, height: 100, bottom: 10)
    }

    private func makeFiltersBar() -> PhotoEditFiltersBarView {
        PhotoEditFiltersBarView(
            // La selezione passa da onFilterSelected
            selectedID: Binding(get: { [weak self] in self?.parameters.filterName }, set: { _ in }),
            intensity: nil,
            thumbnails: filterThumbnails,
            onFilterSelected: { [weak self] in self?.selectFilter($0) }
        )
    }

    private func selectFilter(_ id: String?) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        parameters.filterName = id
        // La barra legge la selezione dal binding: va ricreata per vederla
        filtersBarController?.rootView = makeFiltersBar()

        guard let id else {
            scheduleRefresh()
            return
        }
        LUTFilterCache.shared.preload(filterNamed: id) { [weak self] _ in
            // Nel frattempo può essere stato scelto un altro filtro
            guard self?.parameters.filterName == id else { return }
            self?.scheduleRefresh()
        }
    }

    private func loadFilterThumbnails() {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 600, height: 600)
        thumbnailGenerator = generator
        generator.generateCGImageAsynchronously(for: asset.representativeTime) { [weak self] cgImage, _, _ in
            guard let cgImage else { return }
            DispatchQueue.main.async { self?.filterThumbnails.setSource(UIImage(cgImage: cgImage)) }
        }
    }
}
