import Testing
import CoreImage
import UIKit
@testable import Simple_Camera

/// Test dei bug P0 dell'editor foto (grana in esportazione, alte luci, dimensione grana).
struct PhotoEditFixesTests {

    private let context = CIContext(options: [.useSoftwareRenderer: false])
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    // MARK: - Utilità

    private func solid(_ value: CGFloat, size: Int = 64) -> CIImage {
        CIImage(color: CIColor(red: value, green: value, blue: value, alpha: 1))
            .cropped(to: CGRect(x: 0, y: 0, width: size, height: size))
    }

    /// Valori RGBA8 dell'immagine.
    private func pixels(_ image: CIImage) -> (bytes: [UInt8], width: Int, height: Int) {
        let width = Int(image.extent.width)
        let height = Int(image.extent.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        context.render(image, toBitmap: &bytes, rowBytes: width * 4,
                       bounds: image.extent, format: .RGBA8, colorSpace: colorSpace)
        return (bytes, width, height)
    }

    private func centerLuma(_ image: CIImage) -> Double {
        let p = pixels(image)
        let index = ((p.height / 2) * p.width + p.width / 2) * 4
        return Double(p.bytes[index]) / 255.0
    }

    /// Differenza media tra pixel affiancati: più è bassa, più la grana è "grossa".
    private func neighbourDifference(_ image: CIImage) -> Double {
        let p = pixels(image)
        var total = 0.0
        var count = 0.0
        for y in 0..<p.height {
            for x in 0..<(p.width - 1) {
                let i = (y * p.width + x) * 4
                total += abs(Double(p.bytes[i]) - Double(p.bytes[i + 4]))
                count += 1
            }
        }
        return total / count / 255.0
    }

    // MARK: - B7: dimensione grana

    @Test func defaultGrainSizeIsInsideSliderRange() {
        #expect((0.38...0.75).contains(CleanGrainConfig.defaultSize))
    }

    @Test func legacyDefaultSizeResolvesToTheNewDefault() {
        // Il vecchio default (1.0) veniva limitato a 0.75: il nuovo default deve dare lo stesso risultato.
        #expect(CleanGrainConfig(size: 1.0).size == CleanGrainConfig.defaultSize)
    }

    // MARK: - B1: grana in esportazione

    @Test func pixelScaleIsNotClampedLikeSize() {
        let preview = CleanGrainConfig(intensity: 0.5, size: 0.5, pixelScale: 1)
        let export = CleanGrainConfig(intensity: 0.5, size: 0.5, pixelScale: 4)
        #expect(preview.size == 0.5)
        #expect(export.size == 0.5)
        #expect(preview.noiseScale == 2.0)
        #expect(export.noiseScale == 8.0)
    }

    @Test func pixelScaleNeverShrinksGrain() {
        #expect(CleanGrainConfig(size: 0.5, pixelScale: 0.2).pixelScale == 1.0)
    }

    @Test func exportGrainIsCoarserInPixelsThanPreviewGrain() {
        let image = solid(0.5, size: 256)
        let preview = CleanGrainConfig(intensity: 1.0, size: 0.6, shadowBias: 0, blend: .softLight, pixelScale: 1)
        let export = CleanGrainConfig(intensity: 1.0, size: 0.6, shadowBias: 0, blend: .softLight, pixelScale: 4)

        let previewGrain = CleanGrainProcessor.shared.grainedImage(from: image, config: preview)
        let exportGrain = CleanGrainProcessor.shared.grainedImage(from: image, config: export)

        // Con 4× i pixel per lato la grana deve essere ingrandita: pixel vicini più simili
        #expect(neighbourDifference(exportGrain) < neighbourDifference(previewGrain))
    }

    // MARK: - B2: alte luci

    @Test func highlightAmountIsInvertedForCoreImage() {
        let none = PhotoEditToneAdjustments.highlightShadowAmounts(highlights: 0, shadows: 0.3)
        #expect(none.highlight == 1.0)
        #expect(none.shadow == 0.3)

        let full = PhotoEditToneAdjustments.highlightShadowAmounts(highlights: 1, shadows: 0)
        #expect(full.highlight == 0.0)

        let outOfRange = PhotoEditToneAdjustments.highlightShadowAmounts(highlights: 3, shadows: 5)
        #expect(outOfRange.highlight == 0.0)
        #expect(outOfRange.shadow == 1.0)
    }

    @Test func shadowsAloneDoNotTouchHighlights() {
        // Prima del fix: ombre ≠ 0 con alte luci a 0 abbassavano le alte luci al massimo.
        let bright = solid(0.9)
        let result = PhotoEditToneAdjustments.applyHighlightsAndShadows(to: bright, highlights: 0, shadows: 0.5)
        #expect(abs(centerLuma(result) - centerLuma(bright)) < 0.02)
    }

    @Test func highlightsSliderDarkensBrightAreas() {
        let bright = solid(0.9)
        let result = PhotoEditToneAdjustments.applyHighlightsAndShadows(to: bright, highlights: 1, shadows: 0)
        #expect(centerLuma(result) < centerLuma(bright) - 0.02)
    }

    @Test func neutralValuesReturnTheSameImage() {
        let image = solid(0.4)
        let result = PhotoEditToneAdjustments.applyHighlightsAndShadows(to: image, highlights: 0, shadows: 0)
        #expect(centerLuma(result) == centerLuma(image))
    }
}
