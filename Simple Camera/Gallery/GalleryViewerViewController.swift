import AVFoundation
import SwiftUI
import UIKit

/// Vista a schermo intero: si scorre tra foto e video, si ingrandisce, si trascina in basso per chiudere.
/// Le azioni le esegue la Home, le stesse della selezione.
final class GalleryViewerViewController: UIViewController {
    struct Actions {
        var edit: (GalleryItem) -> Void
        var share: (GalleryItem) -> Void
        var save: (GalleryItem) -> Void
        var delete: (GalleryItem) -> Void
    }

    private static let topBarHeight: CGFloat = 52
    private static let actionBarHeight: CGFloat = 100 // come nella Home
    private static let scrubberHeight: CGFloat = 44

    private var items: [GalleryItem]
    private var currentIndex: Int
    private let actions: Actions
    /// La cella della voce, nelle coordinate dello schermo. Con `reveal` la griglia la porta prima in vista.
    private let cellFrame: (_ id: String, _ reveal: Bool) -> CGRect?

    private let pager = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal,
                                             options: [.interPageSpacing: 24])
    private let topBar = UIView()
    private let positionLabel = UILabel()
    private let processingSpinner = UIActivityIndicatorView(style: .medium)
    private let scrubber = VideoScrubberView()
    private var actionBar: UIView!
    private var isChromeHidden = false
    /// Il video in esportazione: finché non è pronto si vede ancora quello di prima, e lo si dice.
    var processingID: String? { didSet { updateProcessing() } }

    init(items: [GalleryItem], currentID: String, actions: Actions, cellFrame: @escaping (String, Bool) -> CGRect?) {
        self.items = items
        currentIndex = items.firstIndex { $0.stableID == currentID } ?? 0
        self.actions = actions
        self.cellFrame = cellFrame
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen // trascinando in basso si vede la griglia
        modalPresentationCapturesStatusBarAppearance = true
        transitioningDelegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var prefersStatusBarHidden: Bool { isChromeHidden }
    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .fade }

    private var currentPage: GalleryViewerPage? { pager.viewControllers?.first as? GalleryViewerPage }

    // MARK: - Ciclo di vita

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MOYAColors.background

        addChild(pager)
        pager.view.frame = view.bounds
        pager.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(pager.view)
        pager.didMove(toParent: self)
        pager.dataSource = self
        pager.delegate = self

        setupTopBar()
        setupBottomBar()
        setupGestures()
        if items.indices.contains(currentIndex) { show(currentIndex, direction: nil) }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        currentPage?.availableRect = availableRect(for: currentPage)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard isBeingDismissed else { return }
        // La musica di altre app può riprendere
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        try? AVAudioSession.sharedInstance().setCategory(.soloAmbient, mode: .default)
    }

    private func setupTopBar() {
        let closeButton = UIButton(type: .system)
        closeButton.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .semibold)), for: .normal)
        closeButton.tintColor = MOYAColors.uiElements
        closeButton.accessibilityLabel = "Chiudi".loc
        closeButton.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
        positionLabel.font = .monospacedDigitSystemFont(ofSize: 15, weight: .semibold)
        positionLabel.textColor = MOYAColors.titleText

        view.addSubview(topBar)
        processingSpinner.color = MOYAColors.uiElements
        processingSpinner.accessibilityLabel = "Esportazione in corso".loc
        topBar.addSubview(processingSpinner)
        for subview in [topBar, closeButton, positionLabel, processingSpinner] { subview.translatesAutoresizingMaskIntoConstraints = false }
        topBar.addSubview(closeButton)
        topBar.addSubview(positionLabel)
        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: Self.topBarHeight),
            closeButton.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 12),
            closeButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 44),
            closeButton.heightAnchor.constraint(equalToConstant: 44),
            positionLabel.centerXAnchor.constraint(equalTo: topBar.centerXAnchor),
            positionLabel.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            processingSpinner.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -24),
            processingSpinner.centerYAnchor.constraint(equalTo: topBar.centerYAnchor)
        ])
    }

    private func setupBottomBar() {
        let bar = GalleryActionBarView(
            selectedCount: 1,
            onEdit: { [weak self] in self?.perform(\.edit) },
            onShare: { [weak self] in self?.perform(\.share) },
            onDelete: { [weak self] in self?.perform(\.delete) },
            onSave: { [weak self] in self?.perform(\.save) },
            onCancel: nil
        )
        let hostingController = UIHostingController(rootView: bar)
        hostingController.view.backgroundColor = .clear
        actionBar = hostingController.view
        addChild(hostingController)
        view.addSubview(actionBar)
        hostingController.didMove(toParent: self)
        view.addSubview(scrubber)
        actionBar.translatesAutoresizingMaskIntoConstraints = false
        scrubber.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            actionBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            actionBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            actionBar.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            actionBar.heightAnchor.constraint(equalToConstant: Self.actionBarHeight),
            scrubber.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            scrubber.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            scrubber.bottomAnchor.constraint(equalTo: actionBar.topAnchor, constant: -4),
            scrubber.heightAnchor.constraint(equalToConstant: Self.scrubberHeight)
        ])
    }

    private func perform(_ action: KeyPath<Actions, (GalleryItem) -> Void>) {
        guard items.indices.contains(currentIndex) else { return }
        (currentPage as? GalleryVideoPage)?.pause()
        actions[keyPath: action](items[currentIndex])
    }

    // MARK: - Pagine

    private func availableRect(for page: GalleryViewerPage?) -> CGRect {
        guard !isChromeHidden else { return view.bounds }
        var insets = view.safeAreaInsets
        insets.top += Self.topBarHeight
        insets.bottom += Self.actionBarHeight + 8
        if page is GalleryVideoPage { insets.bottom += Self.scrubberHeight }
        return view.bounds.inset(by: insets)
    }

    private func makePage(at index: Int) -> GalleryViewerPage {
        let item = items[index]
        let page = GalleryViewerPage.page(for: item, thumbnail: GalleryThumbnailStore.shared.cachedThumbnail(for: item.imagePath))
        page.availableRect = availableRect(for: page)
        (page as? GalleryPhotoPage)?.onZoomStart = { [weak self] in self?.setChromeHidden(true) }
        return page
    }

    private func show(_ index: Int, direction: UIPageViewController.NavigationDirection?) {
        currentIndex = index
        pager.setViewControllers([makePage(at: index)], direction: direction ?? .forward, animated: direction != nil)
        currentPageChanged()
    }

    private func currentPageChanged() {
        positionLabel.text = "\(currentIndex + 1) / \(items.count)"
        scrubber.page = currentPage as? GalleryVideoPage
        updateProcessing()
    }

    private func updateProcessing() {
        let isProcessing = processingID != nil && items.indices.contains(currentIndex) && items[currentIndex].stableID == processingID
        isProcessing ? processingSpinner.startAnimating() : processingSpinner.stopAnimating()
    }

    /// La galleria è cambiata (modifica, eliminazione, video esportato): resta sulla stessa voce, o passa alla vicina.
    func update(items newItems: [GalleryItem]) {
        guard isViewLoaded, !isBeingDismissed, items.indices.contains(currentIndex) else { return }
        let currentID = items[currentIndex].stableID
        let oldIndex = currentIndex
        items = newItems
        guard let index = GalleryViewerLayout.indexAfterChange(currentID: currentID, oldIndex: oldIndex,
                                                               newIDs: newItems.map(\.stableID)) else { return close() }
        let isSame = newItems[index].stableID == currentID
        if isSame, currentPage?.isShowing(newItems[index]) == true {
            currentIndex = index
            // Le pagine vicine già pronte possono essere cambiate: rimettere la fonte le fa richiedere
            pager.dataSource = nil
            pager.dataSource = self
            currentPageChanged()
        } else {
            show(index, direction: isSame ? nil : (index < oldIndex ? .reverse : .forward))
        }
    }

    // MARK: - Barre

    @objc private func toggleChrome() { setChromeHidden(!isChromeHidden) }

    private func setChromeHidden(_ hidden: Bool) {
        guard hidden != isChromeHidden else { return }
        isChromeHidden = hidden
        UIView.animate(withDuration: 0.25) {
            for bar in [self.topBar, self.actionBar, self.scrubber] { bar?.alpha = hidden ? 0 : 1 }
            self.view.backgroundColor = hidden ? .black : MOYAColors.background
            self.currentPage?.availableRect = self.availableRect(for: self.currentPage)
            self.setNeedsStatusBarAppearanceUpdate()
        }
    }

    // MARK: - Gesti

    private func setupGestures() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(toggleChrome))
        tap.delegate = self
        pager.view.addGestureRecognizer(tap)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleDismissPan(_:)))
        pan.delegate = self
        pan.maximumNumberOfTouches = 1
        pager.view.addGestureRecognizer(pan)
    }

    @objc private func handleDismissPan(_ gesture: UIPanGestureRecognizer) {
        let translation = gesture.translation(in: view)
        switch gesture.state {
        case .changed:
            let progress = min(1, max(0, translation.y / view.bounds.height))
            let scale = 1 - progress * 0.4
            pager.view.transform = CGAffineTransform(translationX: translation.x, y: max(0, translation.y)).scaledBy(x: scale, y: scale)
            view.backgroundColor = (isChromeHidden ? .black : MOYAColors.background).withAlphaComponent(1 - progress * 1.5)
            if !isChromeHidden {
                for bar in [topBar, actionBar, scrubber] { bar?.alpha = max(0, 1 - progress * 5) }
            }
        case .ended where GalleryViewerLayout.shouldDismiss(translation: translation.y, velocity: gesture.velocity(in: view).y):
            close()
        case .ended, .cancelled, .failed:
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) {
                self.pager.view.transform = .identity
                self.view.backgroundColor = self.isChromeHidden ? .black : MOYAColors.background
                if !self.isChromeHidden {
                    for bar in [self.topBar, self.actionBar, self.scrubber] { bar?.alpha = 1 }
                }
            }
        default:
            break
        }
    }

    private func close() {
        guard !isBeingDismissed else { return }
        dismiss(animated: true)
    }

    override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }
}

// MARK: - Scorrimento

extension GalleryViewerViewController: UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    private func neighbour(of page: UIViewController, offset: Int) -> UIViewController? {
        guard let page = page as? GalleryViewerPage,
              let index = items.firstIndex(where: { $0.stableID == page.item.stableID }),
              items.indices.contains(index + offset) else { return nil }
        return makePage(at: index + offset)
    }

    func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
        neighbour(of: viewController, offset: -1)
    }

    func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
        neighbour(of: viewController, offset: 1)
    }

    func pageViewController(_ pageViewController: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]) {
        // Finché la pagina non si ferma non è chiaro su quale voce agirebbero i pulsanti
        actionBar.isUserInteractionEnabled = false
        scrubber.isUserInteractionEnabled = false
        // Le barre possono essere cambiate da quando la pagina è stata preparata
        for case let page as GalleryViewerPage in pendingViewControllers { page.availableRect = availableRect(for: page) }
    }

    func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool,
                            previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
        actionBar.isUserInteractionEnabled = true
        scrubber.isUserInteractionEnabled = true
        guard completed, let page = currentPage,
              let index = items.firstIndex(where: { $0.stableID == page.item.stableID }) else { return }
        currentIndex = index
        page.availableRect = availableRect(for: page)
        currentPageChanged()
    }
}

extension GalleryViewerViewController: UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let velocity = pan.velocity(in: view)
        return currentPage?.isZoomed == false && velocity.y > 0 && velocity.y > abs(velocity.x) * 1.2
    }

    /// Il tocco singolo aspetta di non essere un doppio tocco (zoom).
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
        gestureRecognizer is UITapGestureRecognizer && (other as? UITapGestureRecognizer)?.numberOfTapsRequired == 2
    }
}

// MARK: - Apertura e chiusura

/// La foto cresce dalla sua cella e ci ritorna. Con "Riduci movimento", o se la cella non c'è, è una dissolvenza.
extension GalleryViewerViewController: UIViewControllerTransitioningDelegate, UIViewControllerAnimatedTransitioning {
    func animationController(forPresented presented: UIViewController, presenting: UIViewController,
                             source: UIViewController) -> UIViewControllerAnimatedTransitioning? { self }
    func animationController(forDismissed dismissed: UIViewController) -> UIViewControllerAnimatedTransitioning? { self }

    func transitionDuration(using transitionContext: UIViewControllerContextTransitioning?) -> TimeInterval { 0.32 }

    func animateTransition(using context: UIViewControllerContextTransitioning) {
        let isOpening = isBeingPresented
        let container = context.containerView
        if isOpening {
            view.frame = container.bounds
            container.addSubview(view)
            view.layoutIfNeeded()
        }

        let page = currentPage
        let cell = items.indices.contains(currentIndex) ? cellFrame(items[currentIndex].stableID, !isOpening) : nil
        var flying: UIImageView?
        var target = CGRect.zero
        if !UIAccessibility.isReduceMotionEnabled, let page = page, let image = page.imageView.image, let cell = cell {
            let content = page.view.convert(page.contentFrame, to: container)
            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            imageView.frame = isOpening ? cell : content
            imageView.layer.cornerRadius = isOpening ? 10 : 0
            target = isOpening ? content : cell
            container.addSubview(imageView)
            pager.view.isHidden = true
            flying = imageView
        }

        if isOpening { view.alpha = 0 }
        UIView.animate(withDuration: transitionDuration(using: context), delay: 0, usingSpringWithDamping: 0.9,
                       initialSpringVelocity: 0, options: .curveEaseOut, animations: {
            self.view.alpha = isOpening ? 1 : 0
            flying?.frame = target
            flying?.layer.cornerRadius = isOpening ? 0 : 10
        }, completion: { _ in
            self.pager.view.isHidden = false
            flying?.removeFromSuperview()
            if !isOpening { self.view.removeFromSuperview() }
            context.completeTransition(!context.transitionWasCancelled)
        })
    }
}
