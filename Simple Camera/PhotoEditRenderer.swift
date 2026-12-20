import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

/// Rendering dell'editor foto: regolazioni → filtro → effetti.
///
/// Prima ogni passo (tono, lift, fade, blur, vignetta, grana) faceva il suo render su CGImage:
/// fino a 7 render per refresh. Qui tono ed effetti sono un grafo `CIImage` unico con un solo
/// `CIContext`, filtro compreso (ricetta `FilmLook`, la stessa di fotocamera e video):
/// un solo render per refresh.
///
/// Per tenere l'aspetto identico al vecchio percorso:
/// - dove prima c'era un render a 8 bit si inserisce un clamp 0…1 (`CIColorClamp`);
/// - la grana lavora in Display P3 non lineare, come il contesto di `CleanGrainProcessor`.
final class PhotoEditRenderer {

    /// Parametri di un render, copiati sul main thread.
    struct Parameters {
        var brightness: CGFloat = 0.0
        var contrast: CGFloat = 1.0
        var saturation: CGFloat = 1.0
        var exposure: CGFloat = 0.0
        var shadows: CGFloat = 0.0
        var highlights: CGFloat = 0.0
        var warmth: CGFloat = 0.0
        var vignette: CGFloat = 0.0
        var filterFade: CGFloat = 0.0
        var blurIntensity: CGFloat = 0.0
        var filmGrainIntensity: CGFloat = 0.0
        var filmGrainSize: CGFloat = CleanGrainConfig.defaultSize
        var smartLook: SmartVintageLook = .neutral
        var filterName: String?
        var filterIntensity: CGFloat = 1.0
    }

    /// Stesse opzioni del contesto che usava l'editor.
    let context = CIContext(options: [
        .useSoftwareRenderer: false,
        .priorityRequestLow: false,
        .cacheIntermediates: true,
        .allowLowPower: false
    ])

    /// Working space di default di Core Image (quello di `context`)
    private let workingSpace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
    private let displayP3 = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!

    /// Spazio dei pixel in uscita: Display P3 nell'app (R5). I test che confrontano con la
    /// vecchia pipeline (uscita sRGB) passano sRGB.
    let outputColorSpace: CGColorSpace

    init(outputColorSpace: CGColorSpace? = nil) {
        self.outputColorSpace = outputColorSpace
            ?? CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!
    }

    /// I filtri come ricette `CIImage` (le stesse di fotocamera e video)
    private let pipeline = FramePipeline.shared

    /// Un render alla volta: limita la memoria quando l'export a piena risoluzione e
    /// l'anteprima si sovrappongono.
    private let renderLock = NSLock()

    // MARK: - Richieste (per scartare i render superati)

    private let generationLock = NSLock()
    private var latestGeneration: UInt64 = 0

    /// Registra una nuova richiesta di render e ne restituisce il numero.
    func beginRequest() -> UInt64 {
        generationLock.lock(); defer { generationLock.unlock() }
        latestGeneration &+= 1
        return latestGeneration
    }

    /// `true` se nessuna richiesta più recente è stata registrata. Thread-safe.
    func isLatest(_ generation: UInt64) -> Bool {
        generationLock.lock(); defer { generationLock.unlock() }
        return generation == latestGeneration
    }

    // MARK: - Render

    /// - Parameters:
    ///   - effectScale: rapporto tra l'immagine renderizzata e l'anteprima (1 in anteprima):
    ///     blur e grana mantengono la stessa dimensione relativa all'export.
    func render(
        base: UIImage,
        parameters p: Parameters,
        effectScale: CGFloat = 1.0
    ) -> UIImage {
        renderLock.lock()
        defer { renderLock.unlock() }

        return autoreleasepool {
            guard let baseCI = CIImage(image: base),
                  let edited = graph(baseCI, parameters: p, effectScale: effectScale) else { return base }
            return makeUIImage(edited, like: base) ?? base
        }
    }

    /// Il grafo completo (regolazioni → filtro → effetti) senza renderizzarlo: lo usa
    /// l'anteprima Metal, che disegna solo la parte visibile. `nil` se non cambia nulla.
    func graph(_ baseCI: CIImage, parameters p: Parameters, effectScale: CGFloat = 1.0) -> CIImage? {
        let toned = toneGraph(baseCI, p)
        var afterTone = toned.map(clampUnit) ?? baseCI

        // Filtro: ricetta nel grafo, con la sua intensità. La grana del filtro scala come
        // gli altri effetti, così l'export ha la grana vista in anteprima (FC5).
        if let filterName = p.filterName, let look = FilmLook.named(filterName), p.filterIntensity > 0 {
            afterTone = pipeline.filtered(afterTone, look: look, intensity: p.filterIntensity,
                                          grain: FilmGrainOptions(scale: effectScale))
            return effectsGraph(afterTone, p, effectScale: effectScale) ?? afterTone
        }

        // Senza filtro: tono ed effetti
        return effectsGraph(afterTone, p, effectScale: effectScale) ?? toned
    }

    // MARK: - Valori effettivi (parametri utente + look Vintage)

    private func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        Swift.max(lo, Swift.min(hi, v))
    }

    /// Regolazioni prima del filtro. `nil` se non c'è nulla da fare.
    private func toneGraph(_ input: CIImage, _ p: Parameters) -> CIImage? {
        let look = p.smartLook
        let brightness = clamp(p.brightness + look.brightness, -0.3, 0.3)
        let contrast = clamp(p.contrast * look.contrast, 0.7, 1.6)
        let saturation = clamp(p.saturation, 0.0, 2.0)
        let exposure = clamp(p.exposure + look.exposure, -1.5, 1.5)
        let shadows = clamp(p.shadows + look.shadows, 0.0, 1.0)
        let highlights = clamp(p.highlights, 0.0, 1.0)
        let warmth = clamp(p.warmth, -1.0, 1.0)

        guard brightness != 0.0 || contrast != 1.0 || saturation != 1.0 ||
              exposure != 0.0 || shadows != 0.0 || highlights != 0.0 || warmth != 0.0 else { return nil }

        var image = input
        if brightness != 0.0 || contrast != 1.0 || saturation != 1.0 {
            let f = CIFilter.colorControls()
            f.inputImage = image
            f.brightness = Float(brightness)
            f.contrast = Float(contrast)
            f.saturation = Float(saturation)
            image = f.outputImage ?? image
        }
        if exposure != 0.0 {
            let f = CIFilter.exposureAdjust()
            f.inputImage = image
            f.ev = Float(exposure)
            image = f.outputImage ?? image
        }
        image = PhotoEditToneAdjustments.applyHighlightsAndShadows(to: image, highlights: highlights, shadows: shadows)
        if warmth != 0.0 {
            // Bilanciamento del bianco: neutro più basso = più caldo (come le pellicole base)
            image = image.temperature(targetNeutral: 6500 - Double(warmth) * 2000)
        }
        return image.cropped(to: input.extent)
    }

    /// Effetti dopo il filtro: lift, fade, blur, vignetta, grana. `nil` se non c'è nulla da fare.
    private func effectsGraph(_ input: CIImage, _ p: Parameters, effectScale: CGFloat) -> CIImage? {
        let look = p.smartLook
        let protection = clamp(look.smoothAreaProtection, 0.0, 1.0)
        let fade = clamp(p.filterFade + look.fade * (1.0 - 0.40 * protection), 0.0, 1.0)
        let blackLift = clamp(look.blackLift * (1.0 - 0.34 * protection), 0.0, 1.0)
        let vignette = clamp(look.vignetteIntensity * (1.0 - 0.20 * protection), 0.0, 1.0)
        let userVignette = clamp(p.vignette, 0.0, 1.0)
        let blur = clamp(p.blurIntensity + look.blurIntensity, 0.0, 1.0)
        let grain = clamp(p.filmGrainIntensity, 0.0, 1.0)
        let grainSize = clamp(p.filmGrainSize, 0.38, 0.75)

        let extent = input.extent
        var image = input
        var changed = false

        if blackLift > 0.0 {
            image = liftCurve(clampUnit(image), intensity: blackLift)
            changed = true
        }
        if fade > 0.0 {
            image = fadeMatrix(clampUnit(image), intensity: fade)
            changed = true
        }
        if blur > 0.0 {
            let radius = blur * 15.0 * effectScale
            image = clampUnit(image).clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius])
                .cropped(to: extent)
            changed = true
        }
        if vignette > 0.0, let v = vignetteEffect(clampUnit(image), intensity: vignette) {
            image = v
            changed = true
        }
        if userVignette > 0.0 {
            // Vignetta dello strumento: uguale su ogni formato (quella del Vintage si attenua
            // sulle foto molto larghe), raggio relativo alla foto così l'export coincide
            image = clampUnit(image).applyingFilter("CIVignetteEffect", parameters: [
                kCIInputCenterKey: CIVector(x: extent.midX, y: extent.midY),
                kCIInputRadiusKey: hypot(extent.width, extent.height) * 0.42,
                kCIInputIntensityKey: userVignette,
                "inputFalloff": 0.65
            ]).cropped(to: extent)
            changed = true
        }
        if grain > 0.0 {
            let config = CleanGrainConfig(
                intensity: grain,
                size: grainSize,
                shadowBias: 0.38,
                blend: .softLight,
                pixelScale: effectScale
            )
            // La grana è tarata in Display P3 non lineare (il contesto di CleanGrainProcessor)
            let unit = clampUnit(image)
            let p3 = unit.matchedFromWorkingSpace(to: displayP3) ?? unit
            let grained = CleanGrainProcessor.shared.grainedImage(from: p3, config: config, colorSpace: workingSpace)
            image = (grained.matchedToWorkingSpace(from: displayP3) ?? grained).cropped(to: extent)
            changed = true
        }
        return changed ? image : nil
    }

    private func clampUnit(_ image: CIImage) -> CIImage {
        image.applyingFilter("CIColorClamp")
    }

    private func liftCurve(_ image: CIImage, intensity: CGFloat) -> CIImage {
        let lift = clamp(intensity, 0.0, 1.0)
        let f = CIFilter.toneCurve()
        f.inputImage = image
        f.point0 = CGPoint(x: 0.0, y: 0.018 + 0.11 * lift)
        f.point1 = CGPoint(x: 0.22, y: 0.19 + 0.08 * lift)
        f.point2 = CGPoint(x: 0.5, y: 0.49 - 0.03 * lift)
        f.point3 = CGPoint(x: 0.76, y: 0.77 - 0.05 * lift)
        f.point4 = CGPoint(x: 1.0, y: 0.98 - 0.08 * lift)
        return f.outputImage ?? image
    }

    private func fadeMatrix(_ image: CIImage, intensity: CGFloat) -> CIImage {
        let fade = clamp(intensity, 0.0, 1.0) * 0.22
        let f = CIFilter.colorMatrix()
        f.inputImage = image
        f.rVector = CIVector(x: 1.0 + fade * 0.08, y: fade * 0.015, z: 0.0, w: 0.0)
        f.gVector = CIVector(x: fade * 0.01, y: 1.0, z: fade * 0.012, w: 0.0)
        f.bVector = CIVector(x: 0.0, y: fade * 0.02, z: 1.0 - fade * 0.08, w: 0.0)
        f.biasVector = CIVector(x: fade * 0.06, y: fade * 0.04, z: fade * 0.02, w: 0.0)
        return f.outputImage ?? image
    }

    private func vignetteEffect(_ image: CIImage, intensity: CGFloat) -> CIImage? {
        let e = image.extent
        let aspect = max(e.width, e.height) / max(min(e.width, e.height), 1.0)
        let aspectPenalty = clamp((aspect - 1.45) / 0.4, 0.0, 1.0)
        let vignette = clamp(intensity, 0.0, 1.0) * (1.0 - 0.9 * aspectPenalty)
        guard vignette > 0.01 else { return nil }
        let f = CIFilter.vignette()
        f.inputImage = image
        f.intensity = Float(vignette * 1.1)
        f.radius = Float(min(e.width, e.height) * (0.88 + (1.0 - vignette) * 0.08))
        return f.outputImage?.cropped(to: e)
    }

    /// In Display P3 (R5): prima l'uscita era sRGB e le foto iPhone perdevano i rossi e i verdi
    /// fuori gamut. Sullo schermo i colori dentro sRGB restano identici.
    private func makeUIImage(_ image: CIImage, like reference: UIImage) -> UIImage? {
        guard let cg = context.createCGImage(image, from: image.extent, format: .RGBA8,
                                             colorSpace: outputColorSpace) else { return nil }
        return UIImage(cgImage: cg, scale: reference.scale, orientation: reference.imageOrientation)
    }
}
