import AVFoundation
import UIKit

/// Anteprima ingrandita della pressione lunga, usata dalla Home e dall'import.
/// La foto o il video parte dalla cella e cresce fino al centro; un tocco o uno swipe in basso chiude.
final class MediaPreviewOverlay: UIView {
    enum Style {
        /// Sfondo sfocato per le foto, chiusura in dissolvenza.
        case home
        /// Sfondo scuro, chiusura immediata.
        case importer
    }

    private let style: Style
    private var player: AVPlayer?
    private var isClosed = false

    static func showPhoto(_ image: UIImage, from originFrame: CGRect, in view: UIView, style: Style) -> MediaPreviewOverlay {
        let overlay = MediaPreviewOverlay(frame: view.bounds, style: style, blurred: style == .home)
        view.addSubview(overlay)
        overlay.showPhoto(image, from: originFrame)
        return overlay
    }

    /// `load` consegna il video quando è pronto, da qualunque thread (`nil` = non disponibile).
    static func showVideo(from originFrame: CGRect, in view: UIView, style: Style,
                          load: (@escaping (AVAsset?) -> Void) -> Void) -> MediaPreviewOverlay {
        let overlay = MediaPreviewOverlay(frame: view.bounds, style: style, blurred: false)
        view.addSubview(overlay)

        let container = UIView(frame: originFrame)
        container.backgroundColor = .black
        container.layer.cornerRadius = 18
        container.clipsToBounds = true
        overlay.addSubview(container)

        load { [weak overlay] asset in
            Task { @MainActor in
                guard let asset = asset else { overlay?.close(); return }
                let aspectRatio = await aspectRatio(of: asset)
                overlay?.play(asset, aspectRatio: aspectRatio, in: container)
            }
        }
        return overlay
    }

    private init(frame: CGRect, style: Style, blurred: Bool) {
        self.style = style
        super.init(frame: frame)

        if blurred {
            let blurView = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterialDark))
            let dimView = UIView()
            dimView.backgroundColor = UIColor.black.withAlphaComponent(0.18)
            for background in [blurView, dimView] {
                background.frame = bounds
                background.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                addSubview(background)
            }
        } else {
            backgroundColor = UIColor.black.withAlphaComponent(0.8)
        }

        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(close)))
        let swipe = UISwipeGestureRecognizer(target: self, action: #selector(close))
        swipe.direction = .down
        addGestureRecognizer(swipe)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    @objc func close() {
        guard !isClosed else { return }
        isClosed = true
        player?.pause()
        guard style == .home else { return removeFromSuperview() }
        UIView.animate(withDuration: 0.22, animations: { self.alpha = 0 }) { _ in self.removeFromSuperview() }
    }

    // MARK: - Foto

    private func showPhoto(_ image: UIImage, from originFrame: CGRect) {
        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.layer.cornerRadius = 18
        imageView.clipsToBounds = true
        imageView.frame = originFrame
        addSubview(imageView)

        let width = bounds.width * 0.85
        let target = centered(CGSize(width: width, height: width * image.size.height / image.size.width))
        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0) {
            imageView.frame = target
        }
    }

    // MARK: - Video

    private func play(_ asset: AVAsset, aspectRatio: CGFloat, in container: UIView) {
        // Il dito può essersi alzato mentre il video si caricava
        guard !isClosed else { return }
        let maxSize = CGSize(width: bounds.width * 0.85, height: bounds.height * 0.7)
        let width = min(maxSize.width, maxSize.height * aspectRatio)
        let target = centered(CGSize(width: width, height: width / aspectRatio))

        let player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
        self.player = player
        // Il livello ha subito la misura finale: si anima solo il contenitore, senza scatti
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspect
        layer.frame = CGRect(origin: .zero, size: target.size)
        container.layer.addSublayer(layer)

        UIView.animate(withDuration: 0.4, delay: 0, usingSpringWithDamping: 0.75, initialSpringVelocity: 0.3,
                       options: .curveEaseOut, animations: { container.frame = target }) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                guard let self = self, !self.isClosed else { return }
                player.play()
            }
        }
    }

    private func centered(_ size: CGSize) -> CGRect {
        CGRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2, width: size.width, height: size.height)
    }

    /// Larghezza / altezza con la rotazione applicata; 16:9 se il video non si legge.
    private static func aspectRatio(of asset: AVAsset) async -> CGFloat {
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let (size, transform) = try? await track.load(.naturalSize, .preferredTransform) else { return 16.0 / 9.0 }
        let shown = CGRect(origin: .zero, size: size).applying(transform).size
        return shown.width > 0 && shown.height > 0 ? shown.width / shown.height : 16.0 / 9.0
    }
}
