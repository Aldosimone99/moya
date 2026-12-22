import CoreImage

/// Ciò che si applica a ogni frame: lo stesso per anteprima, video e foto.
struct CameraFrameEffects {
    /// Frontale: l'immagine si vede (e si salva) allo specchio.
    var isMirrored = false
    var filterID: String?
    var grainIntensity: CGFloat = 0
    var grainSize = FilmGrain.defaultSize

    /// `nil` se la grana è spenta.
    var grain: FilmGrain? {
        grainIntensity > 0.01 ? FilmGrain(intensity: grainIntensity, toolSize: grainSize) : nil
    }

    func filtered(_ image: CIImage, seed: Int = 0, pipeline: FramePipeline = .shared) -> CIImage {
        guard let filterID else { return image }
        return pipeline.applyFilter(named: filterID, intensity: 1, to: image, grain: FilmGrainOptions(seed: seed))
    }

    /// Il frame dell'anteprima: un solo grafo `CIImage`, nessun render intermedio.
    /// - Parameter seed: disegno della grana, diverso a ogni fotogramma (`FilmGrain.seed(at:)`).
    func apply(to frame: CIImage, seed: Int = 0) -> CIImage {
        var image = frame
        if isMirrored {
            image = image.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -image.extent.width, y: 0))
        }
        image = filtered(image, seed: seed)
        guard var grain else { return image }
        grain.seed = seed
        return image.cropped(to: frame.extent).addingFilmGrain(grain)
    }
}

/// Un valore scritto dal main e letto dalla coda dei frame.
final class Locked<Value> {
    private let lock = NSLock()
    private var stored: Value

    init(_ value: Value) { stored = value }

    var value: Value {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}
