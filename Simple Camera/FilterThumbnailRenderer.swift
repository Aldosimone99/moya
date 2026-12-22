import UIKit
import CoreImage

/// Miniature della barra filtri generate dalla foto (o dal fotogramma del video) che si sta
/// modificando (F2), al posto delle immagini fisse degli asset.
///
/// La sorgente si riduce una volta a misura di card; ogni miniatura si calcola solo quando la
/// card compare, in background, con la stessa ricetta `FilmLook` dell'anteprima ma senza
/// puntini di grana (a questa misura sarebbero enormi). Restano in memoria finché la
/// sorgente non cambia.
final class FilterThumbnailRenderer: ObservableObject {

    /// Pixel della card (90×74 pt a 3x)
    static let pixelSize = CGSize(width: 270, height: 222)

    /// La sorgente ridotta e ritagliata, senza filtro (`nil` finché non è pronta)
    @Published private(set) var source: UIImage?
    @Published private(set) var images: [String: UIImage] = [:]

    private var sourceCI: CIImage?
    private var pending = Set<String>()
    private var generation = 0
    private let queue = DispatchQueue(label: "moya.filterThumbnails", qos: .userInitiated)
    private let pipeline: FramePipeline

    init(pipeline: FramePipeline = .shared) {
        self.pipeline = pipeline
    }

    /// Imposta l'immagine da cui generare le miniature. Da chiamare sul main thread.
    func setSource(_ image: UIImage?) {
        dispatchPrecondition(condition: .onQueue(.main))
        generation += 1
        let current = generation
        images = [:]
        pending = []
        sourceCI = nil
        source = nil
        guard let image else { return }

        queue.async { [weak self] in
            let small = Self.aspectFill(image, to: Self.pixelSize)
            let ci = small.cgImage.map { CIImage(cgImage: $0) }
            DispatchQueue.main.async {
                guard let self, self.generation == current else { return }
                self.sourceCI = ci
                self.source = small
            }
        }
    }

    /// Chiede la miniatura di un filtro (se non c'è già o non è in calcolo). Main thread.
    func request(_ id: String) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard let sourceCI, images[id] == nil, !pending.contains(id),
              let look = FilmLook.named(id) else { return }
        pending.insert(id)
        let current = generation
        queue.async { [weak self] in
            guard let self else { return }
            let image = self.render(sourceCI, look: look)
            DispatchQueue.main.async {
                guard self.generation == current else { return }
                self.pending.remove(id)
                self.images[id] = image
            }
        }
    }

    /// Miniatura col filtro, sincrona (usata dai test e da `request`)
    func render(_ input: CIImage, look: FilmLook) -> UIImage? {
        autoreleasepool {
            let output = pipeline.filtered(input, look: look, grain: .averaged)
            guard let cg = FramePipeline.sharedContext.createCGImage(output, from: input.extent, format: .RGBA8,
                                                                     colorSpace: FilmLook.sRGB) else { return nil }
            return UIImage(cgImage: cg)
        }
    }

    /// Ridimensiona e ritaglia al centro (orientamento applicato), sRGB, scala 1.
    static func aspectFill(_ image: UIImage, to size: CGSize) -> UIImage {
        let w = image.size.width, h = image.size.height
        guard w > 0, h > 0 else { return image }
        let scale = max(size.width / w, size.height / h)
        let drawn = CGSize(width: w * scale, height: h * scale)
        let origin = CGPoint(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: origin, size: drawn))
        }
    }
}
