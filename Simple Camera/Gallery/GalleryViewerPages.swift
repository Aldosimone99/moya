import AVFoundation
import ImageIO
import UIKit

/// Una pagina della vista a schermo intero: una foto con zoom o un video.
class GalleryViewerPage: UIViewController {
    let item: GalleryItem
    /// Quando il file è stato scritto l'ultima volta: una foto modificata di nuovo ha la stessa voce.
    private let fileDate: Date?

    let imageView = UIImageView()
    private let missingIcon = UIImageView(image: UIImage(systemName: "exclamationmark.triangle"))
    private var loading: Task<Void, Never>?
    private var loadedPixels: CGFloat = 0

    /// Lo spazio libero tra le barre (tutto lo schermo quando sono nascoste).
    var availableRect: CGRect = .zero {
        didSet { if availableRect != oldValue { layoutContent() } }
    }
    var isZoomed: Bool { false }

    static func page(for item: GalleryItem, thumbnail: UIImage?) -> GalleryViewerPage {
        item.isVideo ? GalleryVideoPage(item: item, thumbnail: thumbnail) : GalleryPhotoPage(item: item, thumbnail: thumbnail)
    }

    init(item: GalleryItem, thumbnail: UIImage?) {
        self.item = item
        fileDate = Self.modificationDate(of: item)
        super.init(nibName: nil, bundle: nil)
        imageView.image = thumbnail
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    deinit { loading?.cancel() }

    override func viewDidLoad() {
        super.viewDidLoad()
        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = true
        imageView.accessibilityTraits = .image
        imageView.accessibilityLabel = ImageCell.mediaDescription(isVideo: item.isVideo, duration: item.duration, isModified: item.isModified)
        loadImage(maxPixels: view.bounds.height * traitCollection.displayScale)
    }

    /// Falso se la voce o il suo file sono cambiati (per esempio dopo una modifica).
    func isShowing(_ other: GalleryItem) -> Bool {
        item == other && fileDate == Self.modificationDate(of: other)
    }

    func layoutContent() {}

    var aspectRatio: CGFloat {
        guard let size = imageView.image?.size, size.height > 0 else { return CGFloat(item.aspectRatio) }
        return size.width / size.height
    }

    /// Dove si trova il contenuto, per le animazioni di apertura e chiusura.
    var contentFrame: CGRect { GalleryViewerLayout.fittedFrame(aspectRatio: aspectRatio, in: availableRect) }

    // MARK: - Immagine

    /// Decodifica in background e mai oltre `maxPixels` di lato: una foto da 48 MP intera occupa circa 190 MB.
    func loadImage(maxPixels: CGFloat) {
        guard maxPixels > loadedPixels else { return }
        loadedPixels = maxPixels
        loading?.cancel()
        let url = item.imageURL()
        loading = Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { Self.decode(url, maxPixels: maxPixels) }.value
            guard !Task.isCancelled, let self = self else { return }
            if let image = image {
                self.imageView.image = image
                self.layoutContent()
            } else if self.imageView.image == nil {
                self.showMissingFile()
            }
        }
    }

    nonisolated static func decode(_ url: URL, maxPixels: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }

    func showMissingFile() {
        missingIcon.tintColor = MOYAColors.uiElements
        missingIcon.preferredSymbolConfiguration = .init(pointSize: 44, weight: .light)
        missingIcon.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(missingIcon)
        NSLayoutConstraint.activate([
            missingIcon.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            missingIcon.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private static func modificationDate(of item: GalleryItem) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: item.imageURL().path))?[.modificationDate] as? Date
    }
}

// MARK: - Foto

final class GalleryPhotoPage: GalleryViewerPage, UIScrollViewDelegate {
    /// Lato massimo decodificato quando si ingrandisce.
    private static let zoomedPixels: CGFloat = 6144

    private let scrollView = UIScrollView()
    private var fittedSize: CGSize = .zero
    var onZoomStart: (() -> Void)?

    override var isZoomed: Bool { scrollView.zoomScale > 1.01 }

    override func viewDidLoad() {
        scrollView.delegate = self
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.isScrollEnabled = false // a dimensione intera lo scorrimento è della pagina e della chiusura
        scrollView.frame = view.bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(scrollView)
        scrollView.addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        view.addGestureRecognizer(doubleTap)
        super.viewDidLoad()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutContent()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        // Tornando su questa pagina la si ritrova intera
        guard isZoomed, presentedViewController == nil else { return }
        scrollView.setZoomScale(1, animated: false)
        scrollView.isScrollEnabled = false
        layoutContent()
    }

    override func layoutContent() {
        guard isViewLoaded, !availableRect.isEmpty else { return }
        if !isZoomed {
            let size = GalleryViewerLayout.fittedFrame(aspectRatio: aspectRatio, in: availableRect).size
            if size != fittedSize {
                fittedSize = size
                scrollView.zoomScale = 1
                imageView.frame = CGRect(origin: .zero, size: size)
                scrollView.contentSize = size
                let pixels = CGFloat(imageView.image?.cgImage?.width ?? 0)
                scrollView.maximumZoomScale = min(10, max(4, 2 * pixels / max(1, size.width * traitCollection.displayScale)))
            }
        }
        center()
        if !isZoomed {
            scrollView.contentOffset = CGPoint(x: -scrollView.contentInset.left, y: -scrollView.contentInset.top)
        }
    }

    private func center() {
        // `frame` e non `bounds`: l'origine di `bounds` è lo scorrimento
        scrollView.contentInset = GalleryViewerLayout.insets(contentSize: imageView.frame.size, available: availableRect,
                                                             bounds: scrollView.frame)
    }

    override var contentFrame: CGRect {
        isViewLoaded && isZoomed ? scrollView.convert(imageView.frame, to: view) : super.contentFrame
    }

    // MARK: Zoom

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard !isZoomed else { return scrollView.setZoomScale(1, animated: true) }
        prepareForZoom()
        let scale = min(2.5, scrollView.maximumZoomScale)
        let point = gesture.location(in: imageView)
        let size = CGSize(width: scrollView.bounds.width / scale, height: scrollView.bounds.height / scale)
        scrollView.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                   width: size.width, height: size.height), animated: true)
    }

    private func prepareForZoom() {
        onZoomStart?()
        loadImage(maxPixels: Self.zoomedPixels)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        if !isZoomed { prepareForZoom() }
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { center() }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        scrollView.isScrollEnabled = isZoomed
        if !isZoomed { layoutContent() }
    }
}

// MARK: - Video

final class GalleryVideoPage: GalleryViewerPage {
    private let playerLayer = AVPlayerLayer()
    private let playButton = UIButton(type: .system)
    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var statusObserver: NSKeyValueObservation?
    /// Tempo, durata o riproduzione cambiati.
    var onUpdate: (() -> Void)?

    var isPlaying: Bool { player.map { $0.timeControlStatus != .paused } ?? false }
    var duration: Double {
        if let seconds = player?.currentItem?.duration.seconds, seconds.isFinite, seconds > 0 { return seconds }
        return item.duration ?? 0
    }
    var currentTime: Double {
        let seconds = player?.currentTime().seconds ?? 0
        return seconds.isFinite ? seconds : 0
    }

    override func viewDidLoad() {
        view.addSubview(imageView)
        view.layer.addSublayer(playerLayer)

        var configuration = UIButton.Configuration.filled()
        configuration.image = UIImage(systemName: "play.fill")
        configuration.preferredSymbolConfigurationForImage = .init(pointSize: 26, weight: .semibold)
        configuration.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45)
        configuration.baseForegroundColor = .white
        configuration.cornerStyle = .capsule
        playButton.configuration = configuration
        playButton.bounds.size = CGSize(width: 72, height: 72)
        playButton.accessibilityLabel = "Riproduci".loc
        playButton.addAction(UIAction { [weak self] _ in self?.togglePlayback() }, for: .touchUpInside)
        view.addSubview(playButton)
        super.viewDidLoad()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        pause()
    }

    deinit {
        if let timeObserver = timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver = endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }

    override func layoutContent() {
        guard isViewLoaded else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageView.frame = contentFrame
        playerLayer.frame = contentFrame
        CATransaction.commit()
        playButton.center = CGPoint(x: availableRect.midX, y: availableRect.midY)
    }

    // MARK: Riproduzione

    func togglePlayback() { isPlaying ? pause() : play() }

    private func play() {
        guard let player = preparedPlayer() else { return }
        // Il video si sente anche con l'iPhone in silenzioso, come in Foto
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        if duration > 0, currentTime >= duration - 0.05 { player.seek(to: .zero) }
        player.play()
        update()
    }

    func pause() {
        guard let player = player, isPlaying else { return }
        player.pause()
        update()
    }

    func seek(to seconds: Double) {
        preparedPlayer()?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// Il lettore nasce alla prima riproduzione: le pagine vicine non aprono il file.
    @discardableResult
    private func preparedPlayer() -> AVPlayer? {
        if let player = player { return player }
        guard let url = item.videoURL() else {
            view.showToast(message: "Video non trovato".loc)
            return nil
        }
        let player = AVPlayer(url: url)
        player.actionAtItemEnd = .pause
        self.player = player
        playerLayer.player = player
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .main) { [weak self] _ in
            self?.onUpdate?()
        }
        statusObserver = player.observe(\.timeControlStatus) { [weak self] _, _ in
            DispatchQueue.main.async { self?.update() }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: player.currentItem,
                                                             queue: .main) { [weak self] _ in
            self?.player?.seek(to: .zero)
            self?.update()
        }
        return player
    }

    private func update() {
        playButton.isHidden = isPlaying
        onUpdate?()
    }
}
