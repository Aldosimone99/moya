import AVFoundation
import UIKit

/// L'anteprima dell'editor video: riproduce in ciclo, tocco = play/pausa, pressione lunga = originale.
final class VideoEditPlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    var onPlaybackChange: ((Bool) -> Void)?
    private let asset: AVAsset
    private let trackLoading: Task<VideoTrackInfo?, Never>
    private var track: VideoTrackInfo?
    private let player = AVPlayer()
    private var parameters = VideoEditParameters()
    private var isShowingOriginal = false
    private var statusObservation: NSKeyValueObservation?
    private var hasRecoveredFromFailure = false

    init(asset: AVAsset) {
        self.asset = asset
        trackLoading = Task { await VideoTrackInfo.load(from: asset) }
        super.init(frame: .zero)
        backgroundColor = PhotoEditPalette.background
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspect
        Task { [weak self, trackLoading] in
            let track = await trackLoading.value
            guard let self else { return }
            self.track = track
            self.loadItem()
        }

        NotificationCenter.default.addObserver(self, selector: #selector(playerDidReachEnd(_:)),
                                               name: .AVPlayerItemDidPlayToEndTime, object: nil)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:)))
        longPress.minimumPressDuration = 0.1
        addGestureRecognizer(longPress)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    /// Aspetta che il file sia letto; `false` se non contiene un video.
    func isPlayable() async -> Bool { await trackLoading.value != nil }

    func play() {
        player.play()
        onPlaybackChange?(true)
    }

    func pause() {
        player.pause()
        onPlaybackChange?(false)
    }

    func apply(_ newParameters: VideoEditParameters) {
        parameters = newParameters
        hasRecoveredFromFailure = false
        updateComposition()
    }

    // MARK: - Player

    private func loadItem() {
        let item = AVPlayerItem(asset: asset)
        statusObservation = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            DispatchQueue.main.async { self?.recover(from: item) }
        }
        // Prima di mostrarlo, o si vedrebbe per un attimo senza filtro
        item.videoComposition = composition
        player.replaceCurrentItem(with: item)
    }

    /// Un `AVPlayerItem` fallito non riparte: se ne crea uno nuovo, una volta sola per modifica.
    private func recover(from item: AVPlayerItem) {
        camLog("❌ Anteprima del video fallita: \(String(describing: item.error))")
        guard item === player.currentItem, !hasRecoveredFromFailure else { return }
        hasRecoveredFromFailure = true
        loadItem()
        player.play()
    }

    private var composition: AVVideoComposition? {
        guard !isShowingOriginal, let track else { return nil }
        return VideoEditComposition.make(for: track, parameters: parameters)
    }

    private func updateComposition() {
        guard let item = player.currentItem else { return }
        item.videoComposition = composition
        // In pausa il fotogramma va ridisegnato; in riproduzione ci pensa il successivo
        if player.rate == 0 {
            let tolerance = CMTime(seconds: 0.1, preferredTimescale: 600)
            player.seek(to: player.currentTime(), toleranceBefore: tolerance, toleranceAfter: tolerance)
        }
    }

    @objc private func playerDidReachEnd(_ notification: Notification) {
        guard notification.object as? AVPlayerItem === player.currentItem else { return }
        player.seek(to: .zero) { [weak self] finished in
            if finished { self?.player.play() }
        }
    }

    // MARK: - Gesti

    @objc private func tapped() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        player.rate == 0 ? play() : pause()
    }

    @objc private func longPressed(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            guard !parameters.isNeutral else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            isShowingOriginal = true
            updateComposition()
        case .ended, .cancelled, .failed:
            guard isShowingOriginal else { return }
            isShowingOriginal = false
            updateComposition()
        default:
            break
        }
    }
}
