import CoreImage
import UIKit

/// La foto nell'editor: anteprima Metal sotto uno scroll view che tiene gesti e zoom.
/// Basta cambiare `parameters`: il grafo si ricostruisce subito e la GPU disegna solo la parte visibile.
final class PhotoEditCanvasView: UIView {
    var parameters = PhotoEditRenderer.Parameters() {
        didSet { if !showsOriginal { refresh() } }
    }
    /// "Prima e dopo": la foto senza modifiche
    var showsOriginal = false {
        didSet { if showsOriginal != oldValue { refresh() } }
    }
    /// Pressione lunga sulla foto: `true` quando inizia
    var onLongPress: ((Bool) -> Void)?

    private let editingBase: UIImage
    private let source: PhotoEditSource
    private let renderer: PhotoEditRenderer

    private let scrollView = UIScrollView()
    /// Vista zoomata: vuota con Metal, che ne segue la posizione; mostra la foto solo se Metal non c'è
    private let contentView = UIImageView()
    private let previewView = PhotoEditPreviewView(frame: .zero)

    private lazy var editingBaseCI = Self.ciImage(editingBase)
    /// Originale fino a ~12 MP, caricata quando si ingrandisce e lasciata tornando vicino a 1×
    private var detail: (image: CIImage, effectScale: CGFloat)?
    private var isLoadingDetail = false

    init(editingBase: UIImage, source: PhotoEditSource, renderer: PhotoEditRenderer) {
        self.editingBase = editingBase
        self.source = source
        self.renderer = renderer
        super.init(frame: .zero)
        setup()
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    private func setup() {
        scrollView.delegate = self
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 5
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.decelerationRate = .fast

        contentView.contentMode = .scaleAspectFit
        contentView.isUserInteractionEnabled = true
        scrollView.addSubview(contentView)

        if let previewView {
            previewView.zoomContentView = contentView
            addSubview(previewView)
        }
        addSubview(scrollView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap))
        doubleTap.numberOfTapsRequired = 2
        contentView.addGestureRecognizer(doubleTap)
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress))
        longPress.minimumPressDuration = 0.3
        contentView.addGestureRecognizer(longPress)
    }

    // MARK: - Disegno

    private func refresh() {
        guard let previewView else {
            contentView.image = showsOriginal ? editingBase : renderer.render(base: editingBase, parameters: parameters)
            return
        }
        // Blur e grana scalati come nell'export: ingrandendo si vede la grana del file salvato
        guard let (image, effectScale) = detail ?? editingBaseCI.map({ ($0, 1) }) else { return }
        previewView.image = showsOriginal
            ? image
            : renderer.graph(image, parameters: parameters, effectScale: effectScale) ?? image
    }

    /// Origine in (0, 0): la trasformazione dell'anteprima lavora sull'estensione
    private static func ciImage(_ image: UIImage) -> CIImage? {
        guard let ci = CIImage(image: image, options: [.applyOrientationProperty: true]) else { return nil }
        return ci.transformed(by: CGAffineTransform(translationX: -ci.extent.minX, y: -ci.extent.minY))
    }

    private func updateDetail(forZoom scale: CGFloat) {
        guard previewView != nil else { return }
        if scale < 1.2 {
            guard detail != nil else { return }
            detail = nil
            refresh()
            return
        }
        guard scale >= 1.8, detail == nil, !isLoadingDetail else { return }
        isLoadingDetail = true
        let source = self.source
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let image = autoreleasepool { source.detailBase() }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isLoadingDetail = false
                // Nel frattempo si può essere tornati a 1×
                guard let image, let ci = Self.ciImage(image), self.scrollView.zoomScale >= 1.2 else { return }
                self.detail = (ci, max(1, image.size.width / max(self.editingBase.size.width, 1)))
                self.refresh()
            }
        }
    }

    // MARK: - Layout e zoom

    override func layoutSubviews() {
        super.layoutSubviews()
        guard scrollView.frame != bounds else { return }
        let wasZoomed = scrollView.zoomScale > 1.01
        previewView?.frame = bounds
        scrollView.frame = bounds
        // Ingrandita si lascia dov'è: la cornice si imposta a zoom 1
        if !wasZoomed { resetZoomedContent() }
    }

    private func resetZoomedContent() {
        scrollView.zoomScale = 1
        scrollView.contentInset = .zero
        contentView.frame = CGRect(origin: .zero, size: scrollView.bounds.size)
        scrollView.contentSize = scrollView.bounds.size
        scrollView.contentOffset = .zero
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        guard scrollView.zoomScale <= 1.01 else {
            scrollView.setZoomScale(1, animated: true)
            return
        }
        let center = gesture.location(in: contentView)
        let size = CGSize(width: scrollView.bounds.width / 2.5, height: scrollView.bounds.height / 2.5)
        scrollView.zoom(to: CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                                   width: size.width, height: size.height), animated: true)
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began: onLongPress?(true)
        case .ended, .cancelled, .failed: onLongPress?(false)
        default: break
        }
    }
}

extension PhotoEditCanvasView: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { contentView }

    /// Rimpicciolita sotto 1× (rimbalzo) la foto resta al centro
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let size = contentView.frame.size
        let horizontal = max(0, (scrollView.bounds.width - size.width) / 2)
        let vertical = max(0, (scrollView.bounds.height - size.height) / 2)
        scrollView.contentInset = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        updateDetail(forZoom: scale)
        if scale <= 1.01 { resetZoomedContent() }
    }
}
