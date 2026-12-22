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
