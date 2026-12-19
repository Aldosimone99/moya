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
    private var metalLayer: CAMetalLayer { layer as! CAMetalLayer }

    private let commandQueue: MTLCommandQueue
    private let ciContext: CIContext
    private let outputColorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!

    /// Massimo due frame in volo: se la GPU è indietro, i frame nuovi vengono scartati.
    private let framesInFlight = DispatchSemaphore(value: 2)

    private let stateLock = NSLock()
    private var _contentSize: CGSize = .zero
    private var _drawableSize: CGSize = .zero
    private var _renderingAllowed = true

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

        backgroundColor = .black
        isOpaque = true
        let layer = metalLayer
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
        stateLock.unlock()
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
}
