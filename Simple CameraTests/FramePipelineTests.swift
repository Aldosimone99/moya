import Testing
import CoreImage
import UIKit
@testable import Simple_Camera

/// Confronta la nuova `FramePipeline` con il vecchio percorso della fotocamera
/// (render → UIImage → FilterManager → blend), che è il look che gli utenti vedono oggi.
/// Il vecchio percorso passa per immagini a 8 bit a ogni passo, quindi si accetta
/// una piccola differenza di arrotondamento.
@Suite struct FramePipelineTests {

    /// Stesse opzioni del `ciContext` di CameraViewController.
    static let cameraContext = CIContext(options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.displayP3)!,
        .outputColorSpace: CGColorSpace(name: CGColorSpace.displayP3)!,
        .cacheIntermediates: false
    ])

    /// Immagine di prova: sfumature di colore e luminosità, come uscirebbe dalla camera.
    static let testInput: CIImage = {
        let size = CGRect(x: 0, y: 0, width: 240, height: 180)
        let horizontal = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: 240, y: 0),
            "inputColor0": CIColor(red: 0.9, green: 0.2, blue: 0.1),
            "inputColor1": CIColor(red: 0.1, green: 0.4, blue: 0.95)
        ])!.outputImage!.cropped(to: size)
        let vertical = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: 0, y: 180),
            "inputColor0": CIColor(red: 0, green: 0, blue: 0, alpha: 0.85),
            "inputColor1": CIColor(red: 1, green: 1, blue: 0.8, alpha: 0.6)
        ])!.outputImage!.cropped(to: size)
        let composed = vertical.composited(over: horizontal)
        // Passa da un CGImage P3 a 8 bit, come un frame reale reso dalla fotocamera
        let cg = cameraContext.createCGImage(composed, from: size, format: .RGBA8,
                                             colorSpace: CGColorSpace(name: CGColorSpace.displayP3)!)!
        return CIImage(cgImage: cg)
    }()

    // MARK: Vecchio percorso (copia di CameraViewController.applyFilterViaFilterManager)

    static func legacyFilter(named name: String, intensity: CGFloat, input: CIImage) -> CIImage? {
        let context = CIContext()
        guard let cg = context.createCGImage(input, from: input.extent),
              let filtered = FilterManager.shared.applyFilter(named: name, to: UIImage(cgImage: cg)) else { return nil }
        let result = filtered.ciImage ?? CIImage(cgImage: filtered.cgImage!)
        let mask = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: intensity)).cropped(to: input.extent)
        return result.applyingFilter("CIBlendWithAlphaMask", parameters: [
            kCIInputBackgroundImageKey: input, kCIInputMaskImageKey: mask
        ])
    }

    // MARK: Confronto pixel

    struct Difference: CustomStringConvertible {
        let mean: Double
        let max: Int
        let over8: Double   // quota di canali che differiscono di più di 8/255
        var description: String { String(format: "media %.2f, max %d, >8: %.2f%%", mean, max, over8 * 100) }
    }

    static func pixels(_ image: CIImage, extent: CGRect) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: Int(extent.width * extent.height) * 4)
        cameraContext.render(image, toBitmap: &data, rowBytes: Int(extent.width) * 4, bounds: extent,
                             format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.displayP3)!)
        return data
    }

    static func difference(_ a: CIImage, _ b: CIImage, extent: CGRect) -> Difference {
        let pa = pixels(a, extent: extent), pb = pixels(b, extent: extent)
        var total = 0, maxDiff = 0, over = 0, count = 0
        for i in stride(from: 0, to: pa.count, by: 4) {
            for c in 0..<3 {
                let d = abs(Int(pa[i + c]) - Int(pb[i + c]))
                total += d; maxDiff = max(maxDiff, d); count += 1
                if d > 8 { over += 1 }
            }
        }
        return Difference(mean: Double(total) / Double(count), max: maxDiff, over8: Double(over) / Double(count))
    }

    // MARK: Test

    @Test(arguments: CameraFilmLook.allCases, [1.0, 0.5])
    func filterMatchesLegacyLook(look: CameraFilmLook, intensity: CGFloat) throws {
        let input = Self.testInput
        let legacy = try #require(Self.legacyFilter(named: look.filterName, intensity: intensity, input: input))
        let new = FramePipeline().applyFilter(named: look.filterName, intensity: intensity, to: input)
        let diff = Self.difference(legacy, new, extent: input.extent)
        print("CONFRONTO \(look.filterName) @\(intensity): \(diff)")
        #expect(diff.mean < 1.5, "\(look.filterName) @\(intensity): \(diff)")
        #expect(diff.over8 < 0.01, "\(look.filterName) @\(intensity): \(diff)")
    }

    @Test(arguments: [0.3, 0.8])
    func liveGrainMatchesLegacyGrain(intensity: CGFloat) throws {
        let input = Self.testInput
        let config = CleanGrainConfig(intensity: intensity, size: 1.0, shadowBias: 0.35, blend: .softLight)

        // Vecchio: render → UIImage → CleanGrainProcessor.apply → CIImage
        let cg = try #require(Self.cameraContext.createCGImage(input, from: input.extent))
        let legacyUI = try #require(CleanGrainProcessor.shared.apply(to: UIImage(cgImage: cg), config: config))
        let legacy = try #require(CIImage(image: legacyUI))

        // Nuovo: grafo CIImage
        let new = CleanGrainProcessor.shared
            .grainedImage(from: input.clampedToUnitRange(), config: config)
            .clampedToUnitRange()
            .cropped(to: input.extent)

        let diff = Self.difference(legacy, new, extent: input.extent)
        print("CONFRONTO grana @\(intensity): \(diff)")
        #expect(diff.mean < 1.5, "grana @\(intensity): \(diff)")
        #expect(diff.over8 < 0.01, "grana @\(intensity): \(diff)")
    }

    @Test func unknownFilterReturnsInput() {
        let input = Self.testInput
        let output = FramePipeline().applyFilter(named: "Filtro inesistente", intensity: 1, to: input)
        #expect(output === input)
    }
}
