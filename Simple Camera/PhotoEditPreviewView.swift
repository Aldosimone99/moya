import UIKit
import Metal
import CoreImage

/// Anteprima dell'editor foto (R3): la `CIImage` del grafo di editing viene resa direttamente
/// in una drawable Metal, alla risoluzione dello schermo e solo per la parte visibile.
///
/// Prima ogni modifica faceva un render completo in `CGImage` (lettura dalla GPU), poi
/// `UIImageView` lo ricaricava sulla GPU, e lo zoom ingrandiva una bitmap fissa. Qui:
/// - niente `CGImage`: cambiare uno slider costa solo la costruzione del grafo;
/// - lo zoom ridisegna la parte visibile a piena risoluzione dello schermo (nitida finché la
///   base ha pixel sufficienti, vedi `PhotoEditViewController` per la base di dettaglio).
///
/// La vista sta sotto lo scroll view dello zoom, con la stessa cornice. Lo scroll view
/// contiene una vista trasparente (`zoomContentView`) che riceve i gesti: un `CADisplayLink`
/// legge la sua posizione (anche durante le animazioni, dal presentation layer) e ridisegna
/// solo se qualcosa è cambiato.
final class PhotoEditPreviewView: UIView {

    override class var layerClass: AnyClass { CAMetalLayer.self }
    private var metalLayer: CAMetalLayer { layer as! CAMetalLayer }

    private let commandQueue: MTLCommandQueue
    /// Stesso working space del renderer di export (extended linear sRGB di default):
    /// il grafo dà gli stessi colori del file salvato.
    private let context: CIContext
    private let outputColorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!
    private let framesInFlight = DispatchSemaphore(value: 2)

    /// Immagine da mostrare (il grafo, non ancora renderizzato)
    var image: CIImage? {
        didSet { needsRender = true }
    }

    /// Vista dello scroll view che si zooma: la sua posizione decide cosa disegnare.
    weak var zoomContentView: UIView?

    /// Sfondo attorno alla foto (#141416)
    var fillColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0) {
        didSet { needsRender = true }
    }

    private var needsRender = true
    private var lastContentRect: CGRect = .null
    private var lastDrawableSize: CGSize = .zero
    private var displayLink: CADisplayLink?

    /// Rettangolo della vista zoomata nell'ultimo disegno (in punti di questa vista)
    private(set) var currentContentRect: CGRect = .null

    init?(frame: CGRect, device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        guard let device, let queue = device.makeCommandQueue() else { return nil }
        commandQueue = queue
        context = CIContext(mtlCommandQueue: queue, options: [
            .cacheIntermediates: true,
            .priorityRequestLow: false
        ])
        super.init(frame: frame)
        metalLayer.device = device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.colorspace = outputColorSpace
        metalLayer.framebufferOnly = false
        metalLayer.isOpaque = true
        isOpaque = true
        isUserInteractionEnabled = false
        backgroundColor = fillColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Ciclo di disegno

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            let link = CADisplayLink(target: DisplayLinkProxy(self), selector: #selector(DisplayLinkProxy.tick))
            link.add(to: .main, forMode: .common)
            displayLink = link
            metalLayer.contentsScale = window?.screen.scale ?? UIScreen.main.scale
            needsRender = true
        } else {
            displayLink?.invalidate()
            displayLink = nil
        }
    }

    deinit {
        displayLink?.invalidate()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        if size != metalLayer.drawableSize, size.width > 0, size.height > 0 {
            metalLayer.drawableSize = size
            needsRender = true
        }
    }

    /// Ridisegna subito (es. dopo un cambio di immagine durante uno slider)
    func setNeedsRender() {
        needsRender = true
    }

    fileprivate func tick() {
        let contentRect = currentZoomContentRect()
        if contentRect != lastContentRect || metalLayer.drawableSize != lastDrawableSize {
            needsRender = true
        }
        guard needsRender else { return }
        if render(contentRect: contentRect) {
            needsRender = false
            lastContentRect = contentRect
            lastDrawableSize = metalLayer.drawableSize
        }
    }

    /// Dove sta la vista zoomata, in punti di questa vista. Usa i presentation layer, così
    /// le animazioni di zoom (doppio tocco, rimbalzo) vengono seguite fotogramma per fotogramma.
    private func currentZoomContentRect() -> CGRect {
        guard let content = zoomContentView, let scrollView = content.superview else { return bounds }
        let contentLayer = content.layer.presentation() ?? content.layer
        let scrollLayer = scrollView.layer.presentation() ?? scrollView.layer
        // Cornice del contenuto nello scroll view, meno lo scorrimento (bounds.origin)
        let frameInScroll = contentLayer.frame
        let origin = scrollLayer.bounds.origin
        let scrollFrame = scrollLayer.frame
        let inSuperview = frameInScroll.offsetBy(dx: scrollFrame.minX - origin.x, dy: scrollFrame.minY - origin.y)
        // Dal superview dello scroll view a questa vista (stessa gerarchia)
        guard let common = scrollView.superview else { return inSuperview }
        return common.convert(inSuperview, to: self)
    }

    /// `false` se non c'era una drawable o la GPU era ancora occupata (si riprova al prossimo tick)
    @discardableResult
    private func render(contentRect: CGRect) -> Bool {
        let drawableSize = metalLayer.drawableSize
        guard drawableSize.width > 0, drawableSize.height > 0, bounds.height > 0 else { return false }
        guard framesInFlight.wait(timeout: .now()) == .success else { return false }
        guard let drawable = metalLayer.nextDrawable(),
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            framesInFlight.signal()
            return false
        }

        let pixelScale = drawableSize.width / bounds.width
        let target = CGRect(origin: .zero, size: drawableSize)
        let background = CIImage(color: CIColor(color: fillColor)).cropped(to: target)
        var output = background
        if let image, !image.extent.isInfinite, image.extent.width > 0 {
            let transform = PhotoEditLayout.drawableTransform(imageExtent: image.extent, contentRect: contentRect,
                                                              viewHeight: bounds.height, pixelScale: pixelScale)
            output = image.transformed(by: transform, highQualityDownsample: true)
                .cropped(to: target)
                .composited(over: background)
        }
        currentContentRect = contentRect

        let destination = CIRenderDestination(mtlTexture: drawable.texture, commandBuffer: commandBuffer)
        destination.colorSpace = outputColorSpace
        do {
            try context.startTask(toRender: output, from: target, to: destination, at: .zero)
        } catch {
            framesInFlight.signal()
            return false
        }
        let semaphore = framesInFlight
        commandBuffer.addCompletedHandler { _ in semaphore.signal() }
        commandBuffer.present(drawable)
        commandBuffer.commit()
        return true
    }
}

/// Il display link trattiene il suo target: il proxy evita il ciclo con la vista.
private final class DisplayLinkProxy: NSObject {
    weak var view: PhotoEditPreviewView?
    init(_ view: PhotoEditPreviewView) { self.view = view }
    @objc func tick() { view?.tick() }
}
