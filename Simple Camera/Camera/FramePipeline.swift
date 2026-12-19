import CoreImage

/// Applica i look dei filtri della fotocamera restando in `CIImage`: nessun render
/// intermedio, nessun `UIImage`, nessun `CIContext` creato per frame. Lo stesso grafo
/// serve per la preview, la foto e il video, così il risultato è identico.
///
/// È sicura da usare da più code: non ha stato mutabile oltre alla cache delle LUT,
/// che è thread-safe.
final class FramePipeline {

    private let luts: LUTFilterCache
    private let filterColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    init(luts: LUTFilterCache = .shared) {
        self.luts = luts
    }

    /// Indica se esiste un look per questo nome filtro.
    func supportsFilter(named filterName: String) -> Bool {
        CameraFilmLook(filterName: filterName) != nil
    }

    /// Applica il filtro con l'intensità data (0…1) e restituisce l'immagine nel working
    /// space del contesto che la renderà. Se il filtro non esiste restituisce l'input.
    func applyFilter(named filterName: String, intensity: CGFloat, to image: CIImage) -> CIImage {
        guard let look = CameraFilmLook(filterName: filterName) else { return image }

        // I filtri originali lavoravano su un'immagine sRGB a 8 bit: converti nello stesso
        // spazio, limita a [0, 1], applica il look e riporta nel working space.
        let extent = image.extent
        let filtered = look
            .apply(to: image.matchedFromWorkingSpace(to: filterColorSpace)?.clampedToUnitRange()
                    ?? image.clampedToUnitRange(),
                   luts: luts)
            .clampedToUnitRange()
            .matchedToWorkingSpace(from: filterColorSpace)?
            .cropped(to: extent)
            ?? image

        return blend(original: image, filtered: filtered, intensity: intensity)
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
