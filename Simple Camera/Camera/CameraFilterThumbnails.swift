import CoreImage
import UIKit

/// Le miniature della barra filtri: l'inquadratura di adesso, con ogni filtro.
///
/// Finché la barra è aperta prende un fotogramma al secondo, lo riduce e calcola solo i filtri
/// visibili. Il fotogramma dopo si chiede a calcolo finito, quindi non si accumula mai lavoro.
/// Tutto sul main thread tranne `offer`, che si chiama dalla coda dei frame.
final class CameraFilterThumbnails: ObservableObject {
    /// Pixel di un fotogramma della striscia (`FiltersBarView.frameSize` a 3x)
    static let pixelSize = CGSize(width: 192, height: 228)
    private static let interval: TimeInterval = 1

    /// L'inquadratura senza filtro
    @Published private(set) var original: UIImage?
    @Published private(set) var images: [String: UIImage] = [:]

    private var source: CIImage?
    private var visible = Set<String>()
    private var isActive = false
    /// Cambia a ogni apertura e chiusura: scarta i risultati arrivati tardi.
    private var session = 0
    private let wantsFrame = Locked(false)
    private let renderer = FilterThumbnailRenderer()
    private let queue = DispatchQueue(label: "moya.camera.filterThumbnails", qos: .utility)

    func start() {
        guard !isActive else { return }
        isActive = true
        session += 1
        wantsFrame.value = true
    }

    func stop() {
        guard isActive else { return }
        isActive = false
        session += 1
        wantsFrame.value = false
        // Alla prossima apertura l'inquadratura è un'altra
        source = nil
        original = nil
        images = [:]
    }

    /// Dalla coda dei frame: quasi sempre non fa nulla. Il frame si copia subito in piccolo, perché
    /// trattenerlo bloccherebbe la fotocamera.
    func offer(_ frame: CIImage, isMirrored: Bool) {
        guard wantsFrame.value else { return }
        wantsFrame.value = false
        let small = CameraFrameEffects(isMirrored: isMirrored).apply(to: Self.thumbnail(of: frame))
        guard let cgImage = FramePipeline.sharedContext.createCGImage(small, from: CGRect(origin: .zero, size: Self.pixelSize),
                                                                      format: .RGBA8, colorSpace: FilmLook.sRGB) else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isActive else { return }
            self.source = CIImage(cgImage: cgImage)
            self.original = UIImage(cgImage: cgImage)
            self.render(self.visible) { [weak self] in self?.scheduleNextFrame() }
        }
    }

    func appeared(_ id: String) {
        visible.insert(id)
        if images[id] == nil { render([id]) }
    }

    func disappeared(_ id: String) { visible.remove(id) }

    private func scheduleNextFrame() {
        let current = session
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.interval) { [weak self] in
            guard let self, self.session == current else { return }
            self.wantsFrame.value = true
        }
    }

    private func render(_ ids: Set<String>, completion: (() -> Void)? = nil) {
        guard let source else { return }
        let current = session
        queue.async { [weak self, renderer] in
            var rendered: [String: UIImage] = [:]
            for id in ids {
                if let look = FilmLook.named(id) { rendered[id] = renderer.render(source, look: look) }
            }
            DispatchQueue.main.async {
                guard let self, self.session == current else { return }
                self.images.merge(rendered) { $1 }
                completion?()
            }
        }
    }

    /// Riempie la miniatura e ritaglia al centro, come l'anteprima.
    static func thumbnail(of frame: CIImage) -> CIImage {
        let extent = frame.extent, size = pixelSize
        let scale = max(size.width / extent.width, size.height / extent.height)
        let scaled = frame.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let origin = CGPoint(x: scaled.extent.midX - size.width / 2, y: scaled.extent.midY - size.height / 2)
        return scaled
            .transformed(by: CGAffineTransform(translationX: -origin.x, y: -origin.y))
            .cropped(to: CGRect(origin: .zero, size: size))
    }
}
