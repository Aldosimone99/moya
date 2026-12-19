import MetalKit
import CoreImage
import UIKit

/// Preview della fotocamera: il frame (`CIImage`) viene reso direttamente nella drawable di
/// Metal, in modalità "aspect fill", senza passare da `CGImage`/`UIImage` e senza toccare
/// il main thread. `display(_:)` si chiama dalla coda dei frame.
final class CameraPreviewView: MTKView {

    private let commandQueue: MTLCommandQueue
    private let ciContext: CIContext
    private let outputColorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!

    /// Massimo due frame in volo: se la GPU è indietro, i frame nuovi vengono scartati.
    private let framesInFlight = DispatchSemaphore(value: 2)

    private let stateLock = NSLock()
    private var _contentSize: CGSize = .zero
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
        ciContext = CIContext(mtlDevice: device, options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!,
            .cacheIntermediates: false
        ])
        super.init(frame: frame, device: device)

        framebufferOnly = false          // CIContext scrive nella texture
        isPaused = true                  // niente display link: si disegna a ogni frame
        enableSetNeedsDisplay = false
        colorPixelFormat = .bgra8Unorm
        isOpaque = true
        backgroundColor = .black
        autoResizeDrawable = true
        contentScaleFactor = UIScreen.main.scale
        (layer as? CAMetalLayer)?.colorspace = outputColorSpace   // la drawable è scritta in questo spazio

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

    @objc private func appWillResignActive() { setRenderingAllowed(false) }
    @objc private func appDidBecomeActive() { setRenderingAllowed(true) }

    private func setRenderingAllowed(_ allowed: Bool) {
        stateLock.lock(); _renderingAllowed = allowed; stateLock.unlock()
    }

    /// Mostra `image` riempiendo la vista (aspect fill, centrata). Thread-safe.
    func display(_ image: CIImage) {
        stateLock.lock()
        let allowed = _renderingAllowed
        _contentSize = image.extent.size
        stateLock.unlock()
        guard allowed else { return }

        let size = drawableSize
        let extent = image.extent
        guard size.width > 0, size.height > 0, extent.width > 0, extent.height > 0 else { return }
        guard framesInFlight.wait(timeout: .now()) == .success else { return } // GPU in ritardo: scarta

        guard let drawable = currentDrawable, let commandBuffer = commandQueue.makeCommandBuffer() else {
            framesInFlight.signal()
            return
        }

        // Aspect fill centrato; l'asse y di Core Image è invertito rispetto alla texture
        let scale = max(size.width / extent.width, size.height / extent.height)
        let scaledWidth = extent.width * scale
        let scaledHeight = extent.height * scale
        let fitted = image
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(by: CGAffineTransform(translationX: (size.width - scaledWidth) / 2,
                                               y: (size.height - scaledHeight) / 2))

        ciContext.render(fitted,
                         to: drawable.texture,
                         commandBuffer: commandBuffer,
                         bounds: CGRect(origin: .zero, size: size),
                         colorSpace: outputColorSpace)

        commandBuffer.addCompletedHandler { [framesInFlight] _ in framesInFlight.signal() }
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}
