import Testing
import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
@testable import Simple_Camera

/// Il nuovo renderer (grafo CIImage unico) deve dare lo stesso risultato della pipeline
/// precedente (un render per effetto). `LegacyPhotoEditPipeline` è la copia del vecchio codice.
struct PhotoEditRendererTests {

    /// Uscita sRGB come la vecchia pipeline: i confronti misurano solo il grafo, non il passaggio a P3
    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    // MARK: - Confronto con la pipeline vecchia

    @Test(arguments: Self.cases)
    func matchesLegacyPipeline(_ testCase: RenderCase) throws {
        let base = Self.testImage()
        let new = PhotoEditRenderer(outputColorSpace: Self.sRGB).render(base: base, parameters: testCase.parameters, effectScale: testCase.scale)
        let old = LegacyPhotoEditPipeline().render(base: base, parameters: testCase.parameters, effectScale: testCase.scale)

        let diff = try #require(Self.difference(new, old))
        // Restano solo arrotondamenti (prima ogni passo quantizzava a 8 bit). Il massimo
        // arriva a 7/255 su singoli pixel della grana (rumore ad alta frequenza).
        #expect(diff.mean < 0.6, "\(testCase.name): differenza media \(diff.mean)")
        #expect(diff.max <= 8, "\(testCase.name): differenza massima \(diff.max)")
    }

    /// Il filtro ora è nel grafo: deve dare lo stesso risultato del vecchio percorso in più
    /// render (tono → UIImage → filtro → UIImage → effetti).
    @Test(arguments: ["Kodak Ektar", "Film 3", "Expired BW", "Cinematic 7", "Ilford HP5"])
    func filterInGraphMatchesTwoStepPath(filter: String) throws {
        let base = Self.testImage()
        var tone = PhotoEditRenderer.Parameters()
        tone.exposure = 0.3
        tone.contrast = 1.1
        var effects = PhotoEditRenderer.Parameters()
        effects.filterFade = 0.4
        effects.blurIntensity = 0.1

        var all = tone
        all.filterFade = effects.filterFade
        all.blurIntensity = effects.blurIntensity
        all.filterName = filter

        let renderer = PhotoEditRenderer(outputColorSpace: Self.sRGB)
        let toned = renderer.render(base: base, parameters: tone)
        let filtered = try #require(FilterManager.shared.applyFilter(named: filter, to: toned))
        let old = renderer.render(base: filtered, parameters: effects)
        let new = renderer.render(base: base, parameters: all)

        let diff = try #require(Self.difference(new, old))
        #expect(diff.mean < 0.8, "\(filter): media \(diff.mean)")
        #expect(diff.max <= 8, "\(filter): massimo \(diff.max)")
    }

    @Test func unknownFilterIsIgnored() {
        let base = Self.testImage()
        var p = PhotoEditRenderer.Parameters()
        p.filterName = "Filtro inesistente"
        #expect(PhotoEditRenderer(outputColorSpace: Self.sRGB).render(base: base, parameters: p) === base)
    }

    // MARK: - Intensità del filtro (F1)

    @Test func zeroIntensityIsLikeNoFilter() {
        let base = Self.testImage()
        var p = PhotoEditRenderer.Parameters()
        p.filterName = "Film 3"
        p.filterIntensity = 0
        #expect(PhotoEditRenderer(outputColorSpace: Self.sRGB).render(base: base, parameters: p) === base)
    }

    @Test func halfIntensitySitsBetweenOriginalAndFilter() throws {
        let base = Self.testImage()
        let renderer = PhotoEditRenderer(outputColorSpace: Self.sRGB)
        var p = PhotoEditRenderer.Parameters()
        p.filterName = "Cinematic 7"
        let full = renderer.render(base: base, parameters: p)
        p.filterIntensity = 0.5
        let half = renderer.render(base: base, parameters: p)

        let fullDiff = try #require(Self.difference(full, base)).mean
        let halfDiff = try #require(Self.difference(half, base)).mean
        #expect(halfDiff > fullDiff * 0.3 && halfDiff < fullDiff * 0.7, "pieno \(fullDiff), metà \(halfDiff)")
    }

    @Test func neutralParametersReturnTheBaseImage() {
        let base = Self.testImage()
        let out = PhotoEditRenderer(outputColorSpace: Self.sRGB).render(base: base, parameters: .init())
        #expect(out === base)
    }

    @Test func keepsOrientationAndScale() {
        let cg = Self.testImage().cgImage!
        let base = UIImage(cgImage: cg, scale: 3, orientation: .right)
        var p = PhotoEditRenderer.Parameters()
        p.filterFade = 0.5
        let out = PhotoEditRenderer(outputColorSpace: Self.sRGB).render(base: base, parameters: p)
        #expect(out.imageOrientation == .right)
        #expect(out.scale == 3)
    }

    /// La vignetta del Vintage su foto strette (9:19,5, 9:16) non lascia archi neri negli angoli:
    /// `CIVignette` è nero pieno oltre il raggio, che prima era calcolato sul solo lato corto.
    @Test(arguments: [CGSize(width: 390, height: 844), CGSize(width: 1080, height: 1920),
                      CGSize(width: 1920, height: 1080), CGSize(width: 300, height: 400)])
    func vintageVignetteHasNoBlackCorners(size: CGSize) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let gray = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(white: 0.6, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
        var p = PhotoEditRenderer.Parameters()
        p.smartLook = SmartVintageLook(
            brightness: 0, contrast: 1, saturation: 1, exposure: 0, shadows: 0, fade: 0,
            blackLift: 0, coolTint: 0, vignetteIntensity: 0.25, blurIntensity: 0,
            filmGrainIntensity: 0, filmGrainSize: 0.6)
        let out = PhotoEditRenderer(outputColorSpace: Self.sRGB).render(base: gray, parameters: p, effectScale: 1)
        let px = try #require(Self.pixels(out))
        let w = Int(size.width), h = Int(size.height)
        func luma(_ x: Int, _ y: Int) -> Int { Int(px[(y * w + x) * 4 + 1]) }
        let center = luma(w / 2, h / 2)
        for (x, y) in [(1, 1), (w - 2, 1), (1, h - 2), (w - 2, h - 2), (w / 2, 1), (1, h / 2)] {
            #expect(luma(x, y) > center / 2, "\(size): (\(x), \(y)) = \(luma(x, y)), centro \(center)")
        }
    }

    /// Mono HP5 ha una vignetta propria: in un video 9:16 gli angoli non devono essere neri
    @Test func hp5HasNoBlackCornersInTallFrames() throws {
        let size = CGSize(width: 1080, height: 1920)
        let gray = CIImage(color: CIColor(red: 0.6, green: 0.6, blue: 0.6)).cropped(to: CGRect(origin: .zero, size: size))
        let look = try #require(FilmLook.named("Ilford HP5"))
        let out = FramePipeline.shared.filtered(gray, look: look, grain: .averaged)
        let cg = try #require(FramePipeline.sharedContext.createCGImage(out, from: gray.extent, format: .RGBA8, colorSpace: Self.sRGB))
        let px = try #require(Self.pixels(UIImage(cgImage: cg)))
        let w = Int(size.width), h = Int(size.height)
        let center = Int(px[(h / 2 * w + w / 2) * 4])
        for (x, y) in [(1, 1), (w - 2, h - 2), (w / 2, 1)] {
            #expect(Int(px[(y * w + x) * 4]) > center / 2, "(\(x), \(y)), centro \(center)")
        }
    }

    @Test func onlyTheLatestRequestIsCurrent() {
        let renderer = PhotoEditRenderer(outputColorSpace: Self.sRGB)
        let first = renderer.beginRequest()
        #expect(renderer.isLatest(first))
        let second = renderer.beginRequest()
        #expect(!renderer.isLatest(first))
        #expect(renderer.isLatest(second))
    }

    // MARK: - Casi

    struct RenderCase: CustomTestStringConvertible, Sendable {
        let name: String
        let parameters: PhotoEditRenderer.Parameters
        var scale: CGFloat = 1.0
        var testDescription: String { name }
    }

    static let vintageLook = SmartVintageLook(
        brightness: 0.03, contrast: 1.08, saturation: 0.95, exposure: 0.1, shadows: 0.15,
        fade: 0.3, blackLift: 0.4, coolTint: 0.02, vignetteIntensity: 0.5,
        blurIntensity: 0.05, filmGrainIntensity: 0.0, filmGrainSize: 0.6)

    static var cases: [RenderCase] {
        func make(_ name: String, scale: CGFloat = 1.0, _ edit: (inout PhotoEditRenderer.Parameters) -> Void) -> RenderCase {
            var p = PhotoEditRenderer.Parameters()
            edit(&p)
            return RenderCase(name: name, parameters: p, scale: scale)
        }
        return [
            make("tono") { $0.brightness = 0.1; $0.contrast = 1.2; $0.saturation = 1.3 },
            make("esposizione forte") { $0.exposure = 1.2 },
            make("alte luci e ombre") { $0.highlights = 0.7; $0.shadows = 0.4 },
            make("fade") { $0.filterFade = 0.6 },
            make("blur") { $0.blurIntensity = 0.4 },
            make("grana") { $0.filmGrainIntensity = 0.6; $0.filmGrainSize = 0.5 },
            make("grana export", scale: 2.5) { $0.filmGrainIntensity = 0.5 },
            make("vintage completo") { $0.smartLook = vintageLook; $0.exposure = 0.3 },
            make("tutto") {
                $0.smartLook = vintageLook; $0.exposure = 0.8; $0.highlights = 0.5
                $0.filterFade = 0.2; $0.blurIntensity = 0.2; $0.filmGrainIntensity = 0.4
            },
        ]
    }

    // MARK: - Helper

    static func testImage() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        let size = CGSize(width: 240, height: 160)
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let colors = [UIColor.red, .orange, .yellow, .green, .cyan, .blue, .purple, .black, .white]
            let w = size.width / CGFloat(colors.count)
            for (i, color) in colors.enumerated() {
                let cg = ctx.cgContext
                let gradient = CGGradient(
                    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                    colors: [color.cgColor, UIColor.black.cgColor, UIColor.white.cgColor] as CFArray,
                    locations: [0, 0.5, 1])!
                cg.saveGState()
                cg.clip(to: CGRect(x: CGFloat(i) * w, y: 0, width: w, height: size.height))
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
                cg.restoreGState()
            }
        }
    }

    /// Differenza per canale (0–255) tra due immagini disegnate in sRGB a 8 bit.
    static func difference(_ a: UIImage, _ b: UIImage) -> (mean: Double, max: Int)? {
        guard let pa = pixels(a), let pb = pixels(b), pa.count == pb.count else { return nil }
        var total = 0, maxDiff = 0, count = 0
        for i in 0..<pa.count where i % 4 != 3 {
            let d = abs(Int(pa[i]) - Int(pb[i]))
            total += d; maxDiff = max(maxDiff, d); count += 1
        }
        return (Double(total) / Double(count), maxDiff)
    }

    static func pixels(_ image: UIImage) -> [UInt8]? {
        guard let cg = image.cgImage else { return nil }
        let w = cg.width, h = cg.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return data
    }
}

/// Copia della pipeline dell'editor prima di `PhotoEditRenderer` (un render per passo).
/// Serve solo come riferimento nei test.
private final class LegacyPhotoEditPipeline {
    let ciContext = CIContext(options: [
        .useSoftwareRenderer: false,
        .priorityRequestLow: false,
        .cacheIntermediates: true,
        .allowLowPower: false
    ])

    func clamp(_ v: CGFloat, min lo: CGFloat, max hi: CGFloat) -> CGFloat { Swift.max(lo, Swift.min(hi, v)) }

    func render(base: UIImage, parameters s: PhotoEditRenderer.Parameters, effectScale: CGFloat) -> UIImage {
        let look = s.smartLook
        var working = applyToneAdjustments(
            to: base,
            brightness: clamp(s.brightness + look.brightness, min: -0.3, max: 0.3),
            contrast: clamp(s.contrast * look.contrast, min: 0.7, max: 1.6),
            saturation: clamp(s.saturation, min: 0.0, max: 2.0),
            exposure: clamp(s.exposure + look.exposure, min: -1.5, max: 1.5),
            shadows: clamp(s.shadows + look.shadows, min: 0.0, max: 1.0),
            highlights: clamp(s.highlights, min: 0.0, max: 1.0))

        let protection = clamp(look.smoothAreaProtection, min: 0.0, max: 1.0)
        let fade = clamp(s.filterFade + (look.fade * (1.0 - (0.40 * protection))), min: 0.0, max: 1.0)
        let lift = clamp(look.blackLift * (1.0 - (0.34 * protection)), min: 0.0, max: 1.0)
        let vignette = clamp(look.vignetteIntensity * (1.0 - (0.20 * protection)), min: 0.0, max: 1.0)
        let blur = clamp(s.blurIntensity + look.blurIntensity, min: 0.0, max: 1.0)
        let grain = clamp(s.filmGrainIntensity, min: 0.0, max: 1.0)
        let grainSize = clamp(s.filmGrainSize, min: 0.38, max: 0.75)

        if lift > 0.0 { working = applyVintageLiftCurve(to: working, intensity: lift) ?? working }
        if fade > 0.0 { working = applyVintageFadeEffect(to: working, intensity: fade) ?? working }
        if blur > 0.0 { working = applyVintageBlurEffect(to: working, intensity: blur, scaleFactor: effectScale) ?? working }
        if vignette > 0.0 { working = applyVintageVignetteEffect(to: working, intensity: vignette) ?? working }
        if grain > 0.0 {
            let config = CleanGrainConfig(intensity: grain, size: grainSize, shadowBias: 0.38,
                                          blend: .softLight, pixelScale: effectScale)
            working = CleanGrainProcessor.shared.apply(to: working, config: config) ?? working
        }
        return working
    }

    func applyToneAdjustments(to image: UIImage, brightness: CGFloat, contrast: CGFloat, saturation: CGFloat,
                              exposure: CGFloat, shadows: CGFloat, highlights: CGFloat) -> UIImage {
        let has = brightness != 0.0 || contrast != 1.0 || saturation != 1.0 || exposure != 0.0 || shadows != 0.0 || highlights != 0.0
        guard has, let ciImage = CIImage(image: image) else { return image }
        var processed = ciImage
        if brightness != 0.0 || contrast != 1.0 || saturation != 1.0, let f = CIFilter(name: "CIColorControls") {
            f.setValue(processed, forKey: kCIInputImageKey)
            f.setValue(brightness, forKey: kCIInputBrightnessKey)
            f.setValue(contrast, forKey: kCIInputContrastKey)
            f.setValue(saturation, forKey: kCIInputSaturationKey)
            if let o = f.outputImage { processed = o }
        }
        if exposure != 0.0, let f = CIFilter(name: "CIExposureAdjust") {
            f.setValue(processed, forKey: kCIInputImageKey)
            f.setValue(exposure, forKey: kCIInputEVKey)
            if let o = f.outputImage { processed = o }
        }
        processed = PhotoEditToneAdjustments.applyHighlightsAndShadows(to: processed, highlights: highlights, shadows: shadows)
        guard let cg = ciContext.createCGImage(processed, from: processed.extent) else { return image }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }

    func applyVintageFadeEffect(to image: UIImage, intensity: CGFloat) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return image }
        let fade = clamp(intensity, min: 0.0, max: 1.0) * 0.22
        let f = CIFilter.colorMatrix()
        f.inputImage = ciImage
        f.rVector = CIVector(x: 1.0 + fade * 0.08, y: fade * 0.015, z: 0.0, w: 0.0)
        f.gVector = CIVector(x: fade * 0.01, y: 1.0, z: fade * 0.012, w: 0.0)
        f.bVector = CIVector(x: 0.0, y: fade * 0.02, z: 1.0 - fade * 0.08, w: 0.0)
        f.biasVector = CIVector(x: fade * 0.06, y: fade * 0.04, z: fade * 0.02, w: 0.0)
        guard let o = f.outputImage, let cg = ciContext.createCGImage(o, from: o.extent) else { return image }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }

    func applyVintageLiftCurve(to image: UIImage, intensity: CGFloat) -> UIImage? {
        guard let ciImage = CIImage(image: image), let t = CIFilter(name: "CIToneCurve") else { return image }
        let lift = clamp(intensity, min: 0.0, max: 1.0)
        t.setValue(ciImage, forKey: kCIInputImageKey)
        t.setValue(CIVector(x: 0.0, y: 0.018 + (0.11 * lift)), forKey: "inputPoint0")
        t.setValue(CIVector(x: 0.22, y: 0.19 + (0.08 * lift)), forKey: "inputPoint1")
        t.setValue(CIVector(x: 0.5, y: 0.49 - (0.03 * lift)), forKey: "inputPoint2")
        t.setValue(CIVector(x: 0.76, y: 0.77 - (0.05 * lift)), forKey: "inputPoint3")
        t.setValue(CIVector(x: 1.0, y: 0.98 - (0.08 * lift)), forKey: "inputPoint4")
        guard let o = t.outputImage, let cg = ciContext.createCGImage(o, from: o.extent) else { return image }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }

    func applyVintageVignetteEffect(to image: UIImage, intensity: CGFloat) -> UIImage? {
        guard let ciImage = CIImage(image: image), let v = CIFilter(name: "CIVignette") else { return image }
        let aspect = max(ciImage.extent.width, ciImage.extent.height) / max(min(ciImage.extent.width, ciImage.extent.height), 1.0)
        let penalty = clamp((aspect - 1.45) / 0.4, min: 0.0, max: 1.0)
        let vignette = clamp(intensity, min: 0.0, max: 1.0) * (1.0 - (0.9 * penalty))
        guard vignette > 0.01 else { return image }
        let minSide = min(ciImage.extent.width, ciImage.extent.height)
        v.setValue(ciImage, forKey: kCIInputImageKey)
        v.setValue(vignette * 1.1, forKey: kCIInputIntensityKey)
        v.setValue(minSide * (0.88 + ((1.0 - vignette) * 0.08)), forKey: kCIInputRadiusKey)
        guard let o = v.outputImage, let cg = ciContext.createCGImage(o, from: o.extent) else { return image }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }

    func applyVintageBlurEffect(to image: UIImage, intensity: CGFloat, scaleFactor: CGFloat) -> UIImage? {
        guard let ciImage = CIImage(image: image), let b = CIFilter(name: "CIGaussianBlur") else { return image }
        b.setValue(ciImage.clampedToExtent(), forKey: kCIInputImageKey)
        b.setValue(intensity * 15.0 * scaleFactor, forKey: kCIInputRadiusKey)
        guard let o = b.outputImage else { return image }
        guard let cg = ciContext.createCGImage(o.cropped(to: ciImage.extent), from: ciImage.extent) else { return image }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }
}
