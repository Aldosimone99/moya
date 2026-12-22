import MetalKit
import CoreImage
import UIKit

/// Preview della fotocamera: il frame (`CIImage`) viene reso direttamente nella drawable di
/// Metal, in modalità "aspect fill", senza passare da `CGImage`/`UIImage` e senza toccare
/// il main thread. `display(_:)` si chiama dalla coda dei frame.
///
/// Usa un `CAMetalLayer` e chiede una drawable nuova a ogni frame (`nextDrawable()`).
/// Non va usato `MTKView.currentDrawable` senza il ciclo di `draw()`: restituirebbe sempre
/// la stessa drawable già presentata, e su dispositivo la GPU va in errore e blocca il telefono.
final class CameraPreviewView: UIView {

    override class var layerClass: AnyClass { CAMetalLayer.self }
    /// Letto una volta sul main in `init`: `UIView.layer` non si può chiamare dalla coda dei frame.
    private var metalLayer: CAMetalLayer!

    private let commandQueue: MTLCommandQueue
    private let ciContext: CIContext
    private let outputColorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!

    /// Massimo due frame in volo: se la GPU è indietro, i frame nuovi vengono scartati.
    private let framesInFlight = DispatchSemaphore(value: 2)

    private let stateLock = NSLock()
    private var _contentSize: CGSize = .zero
    private var _drawableSize: CGSize = .zero
    private var _renderingAllowed = true
    private var _lastImage: CIImage?
    private var _hasShownFirstFrame = false
    /// Frame nuovi da mostrare prima di togliere la transizione (0 = nessuna attesa).
    private var _framesUntilTransitionEnds = 0

    /// Ultimo fotogramma sfocato mostrato durante i cambi di fotocamera o di formato.
    private var transitionView: UIImageView?
    private var transitionToken = 0

    /// Dimensione dell'ultimo frame mostrato (serve a convertire un tap in punto di fuoco).
    var contentSize: CGSize {
        stateLock.lock(); defer { stateLock.unlock() }
        return _contentSize
    }

    init?(previewFrame frame: CGRect) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else { return nil }
        commandQueue = queue
        ciContext = CIContext(mtlCommandQueue: queue, options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!,
            .cacheIntermediates: false
        ])
        super.init(frame: frame)
        metalLayer = (layer as! CAMetalLayer)

        backgroundColor = .black
        isOpaque = true
        // Invisibile finché non arriva il primo frame: poi entra in dissolvenza (niente nero a scatti)
        metalLayer.opacity = 0
        let layer = metalLayer!
        layer.device = device
        layer.pixelFormat = .bgra8Unorm
        layer.framebufferOnly = false          // CIContext scrive nella texture
        layer.isOpaque = true
        layer.colorspace = outputColorSpace    // la drawable è scritta in questo spazio
        layer.maximumDrawableCount = 3
        layer.presentsWithTransaction = false
        updateDrawableSize()

        // La GPU non può lavorare in background: niente render tra "resign" e "active"
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(appWillResignActive),
                           name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(appDidBecomeActive),
                           name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) non supportato") }

    deinit { NotificationCenter.default.removeObserver(self) }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateDrawableSize()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateDrawableSize()
    }

    /// Dimensione della drawable = punti × scala dello schermo (main thread).
    private func updateDrawableSize() {
        let scale = window?.screen.scale ?? traitCollection.displayScale
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = size
        stateLock.lock(); _drawableSize = size; stateLock.unlock()
    }

    @objc private func appWillResignActive() { setRenderingAllowed(false) }
    @objc private func appDidBecomeActive() { setRenderingAllowed(true) }

    private func setRenderingAllowed(_ allowed: Bool) {
        stateLock.lock(); _renderingAllowed = allowed; stateLock.unlock()
    }

    /// Mostra `image` riempiendo la vista (aspect fill, centrata). Thread-safe.
    func display(_ image: CIImage) {
        stateLock.lock()
        let allowed = _renderingAllowed
        let size = _drawableSize
        _contentSize = image.extent.size
        _lastImage = image
        let isFirstFrame = !_hasShownFirstFrame
        _hasShownFirstFrame = true
        var transitionEnds = false
        if _framesUntilTransitionEnds > 0 {
            _framesUntilTransitionEnds -= 1
            transitionEnds = _framesUntilTransitionEnds == 0
        }
        stateLock.unlock()
        if isFirstFrame {
            DispatchQueue.main.async { [weak self] in self?.fadeInFirstFrame() }
        }
        if transitionEnds {
            DispatchQueue.main.async { [weak self] in self?.finishTransition() }
        }
        guard allowed else { return }

        let extent = image.extent
        guard size.width > 0, size.height > 0, extent.width > 0, extent.height > 0 else { return }
        guard framesInFlight.wait(timeout: .now()) == .success else { return } // GPU in ritardo: scarta

        // Una drawable nuova a ogni frame; `nextDrawable()` è utilizzabile da qualsiasi thread
        guard let drawable = metalLayer.nextDrawable(), let commandBuffer = commandQueue.makeCommandBuffer() else {
            framesInFlight.signal()
            return
        }
        // La dimensione può essere cambiata tra la lettura e la richiesta della drawable
        let target = CGSize(width: drawable.texture.width, height: drawable.texture.height)

        // Aspect fill centrato; l'asse y di Core Image è invertito rispetto alla texture
        let scale = max(target.width / extent.width, target.height / extent.height)
        let scaledWidth = extent.width * scale
        let scaledHeight = extent.height * scale
        let fitted = image
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(by: CGAffineTransform(translationX: (target.width - scaledWidth) / 2,
                                               y: (target.height - scaledHeight) / 2))

        ciContext.render(fitted,
                         to: drawable.texture,
                         commandBuffer: commandBuffer,
                         bounds: CGRect(origin: .zero, size: target),
                         colorSpace: outputColorSpace)

        commandBuffer.addCompletedHandler { [framesInFlight] _ in framesInFlight.signal() }
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    // MARK: Transizioni (main thread)

    private func fadeInFirstFrame() {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = 0.25
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        metalLayer.opacity = 1
        metalLayer.add(fade, forKey: "firstFrame")
    }

    /// Copre la preview con l'ultimo fotogramma sfocato. Va chiamata prima di riconfigurare
    /// la sessione; poi `endTransitionAfterNewFrames()` quando la nuova configurazione è attiva.
    func beginTransition() {
        transitionToken += 1
        stateLock.lock()
        _framesUntilTransitionEnds = 0   // aspetta la chiamata di fine
        let last = _lastImage
        stateLock.unlock()

        if transitionView == nil {
            guard let snapshot = last.flatMap(blurredSnapshot(of:)) else { return }
            let imageView = UIImageView(image: snapshot)
            imageView.frame = bounds
            imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            imageView.alpha = 0
            addSubview(imageView)
            transitionView = imageView
        }
        transitionView?.layer.removeAllAnimations()
        UIView.animate(withDuration: 0.12, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
            self.transitionView?.alpha = 1
        }
        // Sicurezza: se i frame nuovi non arrivano, la copertura sparisce comunque
        let token = transitionToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, self.transitionToken == token else { return }
            self.finishTransition()
        }
    }

    /// Toglie la copertura dopo `frames` frame della nuova configurazione.
    func endTransitionAfterNewFrames(_ frames: Int = 3) {
        guard transitionView != nil else { return }
        stateLock.lock(); _framesUntilTransitionEnds = max(frames, 1); stateLock.unlock()
    }

    private func finishTransition() {
        guard let view = transitionView else { return }
        stateLock.lock(); _framesUntilTransitionEnds = 0; stateLock.unlock()
        transitionToken += 1
        transitionView = nil
        UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut], animations: {
            view.alpha = 0
        }, completion: { _ in view.removeFromSuperview() })
    }

    /// Ultimo frame ridotto e sfocato, come immagine per la copertura (main thread, ~1 ms).
    private func blurredSnapshot(of image: CIImage) -> UIImage? {
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return nil }
        let scale = min(1, 360 / max(extent.width, extent.height))
        let small = image
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rect = CGRect(x: 0, y: 0, width: (extent.width * scale).rounded(), height: (extent.height * scale).rounded())
        let blurred = small.clampedToExtent()
            .applyingGaussianBlur(sigma: 10)
            .cropped(to: rect)
        guard let cgImage = ciContext.createCGImage(blurred, from: rect, format: .RGBA8, colorSpace: outputColorSpace) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
