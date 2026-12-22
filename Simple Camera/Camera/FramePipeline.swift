import CoreImage
import UIKit

/// Applica i look dei filtri della fotocamera restando in `CIImage`: nessun render
/// intermedio, nessun `UIImage`, nessun `CIContext` creato per frame. Lo stesso grafo
/// serve per la preview, la foto e il video, così il risultato è identico.
///
/// È sicura da usare da più code: non ha stato mutabile oltre alla cache delle LUT,
/// che è thread-safe.
final class FramePipeline {

    private let luts: LUTFilterCache

    init(luts: LUTFilterCache = .shared) {
        self.luts = luts
    }

    /// Indica se esiste un look per questo nome filtro.
    func supportsFilter(named filterName: String) -> Bool {
        FilmLook.named(filterName) != nil
    }

    /// Applica il filtro con l'intensità data (0…1) e restituisce l'immagine nel working
    /// space del contesto che la renderà. Se il filtro non esiste restituisce l'input.
    func applyFilter(named filterName: String, intensity: CGFloat, to image: CIImage,
                     grain: FilmGrainOptions = .standard) -> CIImage {
        guard let look = FilmLook.named(filterName) else { return image }
        return filtered(image, look: look, intensity: intensity, grain: grain)
    }

    /// Il filtro con l'intensità data (0…1): miscela uniforme tra l'immagine e il filtro.
    func filtered(_ image: CIImage, look: FilmLook, intensity: CGFloat, grain: FilmGrainOptions = .standard) -> CIImage {
        guard intensity > 0 else { return image }
        return blend(original: image, filtered: filtered(image, look: look, grain: grain), intensity: intensity)
    }

    /// Il filtro a piena intensità.
    func filtered(_ image: CIImage, look: FilmLook, grain: FilmGrainOptions = .standard) -> CIImage {
        // I filtri originali lavoravano su un'immagine a 8 bit (sRGB, o sRGB lineare per
        // Expired BW/Sepia): converti nello stesso spazio, limita a [0, 1], applica il look
        // e riporta nel working space.
        let extent = image.extent
        let space = look.colorSpace
        let input = image.matchedFromWorkingSpace(to: space)?.clampedToUnitRange() ?? image.clampedToUnitRange()
        return look
            .apply(to: input, luts: luts, grain: grain)
            .clampedToUnitRange()
            .matchedToWorkingSpace(from: space)?
            .cropped(to: extent)
            ?? image
    }

    /// Stesso blend di prima (`createBlendedImage` in CameraViewController):
    /// maschera uniforme con alpha = intensità.
    private func blend(original: CIImage, filtered: CIImage, intensity: CGFloat) -> CIImage {
        let clamped = max(0, min(1, intensity))
        if clamped >= 1 { return filtered }
        if clamped <= 0 { return original }

        let mask = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: clamped))
            .cropped(to: original.extent)
        return filtered.applyingFilter("CIBlendWithAlphaMask", parameters: [
            kCIInputBackgroundImageKey: original,
            kCIInputMaskImageKey: mask
        ])
    }
}

// MARK: - Percorso UIImage (miniature, Rullino automatico, vecchi chiamanti)

extension FramePipeline {

    static let shared = FramePipeline()

    /// Un solo contesto per tutti i filtri (prima ogni classe ne creava uno a ogni chiamata).
    /// `CIContext` è thread-safe.
    static let sharedContext = CIContext(options: [.cacheIntermediates: false])

    /// Applica il filtro a una `UIImage` e restituisce un'immagine sRGB a 8 bit con la stessa
    /// scala e orientamento (come facevano le vecchie classi). `nil` se il filtro non esiste.
    func apply(named filterName: String, to image: UIImage) -> UIImage? {
        guard let look = FilmLook.named(filterName), let input = CIImage(image: image) else { return nil }
        return autoreleasepool {
            let output = filtered(input, look: look)
            guard let cg = Self.sharedContext.createCGImage(output, from: input.extent, format: .RGBA8,
                                                            colorSpace: FilmLook.sRGB) else { return nil }
            return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
        }
    }
}
