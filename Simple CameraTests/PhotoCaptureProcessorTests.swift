import Testing
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import Simple_Camera

struct PhotoCaptureProcessorTests {

    /// JPEG 400×300: metà sinistra rossa, metà destra blu, con tag di orientamento EXIF.
    private func makeJPEG(orientation: Int) -> Data {
        let size = CGSize(width: 400, height: 300)
        let image = UIGraphicsImageRenderer(size: size, format: {
            let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true; return f
        }()).image { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 300))
            UIColor.blue.setFill(); ctx.fill(CGRect(x: 200, y: 0, width: 200, height: 300))
        }
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image.cgImage!, [
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifLensModel: "TestLens 1.0"],
            kCGImageDestinationLossyCompressionQuality: 1.0
        ] as CFDictionary)
        CGImageDestinationFinalize(dest)
        return data as Data
    }

    private func run(_ r: PhotoCaptureRequest) throws -> UIImage {
        try PhotoCaptureProcessor.shared.processSynchronously(r).image
    }

    private func pixel(_ image: UIImage, x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
        let cg = image.cgImage!
        var px = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: -x, y: -(cg.height - 1 - y), width: cg.width, height: cg.height))
        return (Int(px[0]), Int(px[1]), Int(px[2]))
    }

    private func request(_ data: Data, mirror: Bool = false, aspect: CGFloat,
                         filter: ((CIImage) -> CIImage)? = nil,
                         grain: CleanGrainConfig? = nil) -> PhotoCaptureRequest {
        PhotoCaptureRequest(data: data, mirror: mirror, targetAspect: aspect, filter: filter, grain: grain)
    }

    @Test func centeredCropKeepsFullResolution() {
        // 4000×3000 è 4:3 → per 3:4 non serve crop sul rapporto già giusto dopo la rotazione
        #expect(PhotoCaptureProcessor.centeredCrop(of: CGSize(width: 3000, height: 4000), aspect: 0.75)
                == CGRect(x: 0, y: 0, width: 3000, height: 4000))
        // 9:16 da 3:4: tolta la larghezza in eccesso, altezza intera
        let r = PhotoCaptureProcessor.centeredCrop(of: CGSize(width: 3000, height: 4000), aspect: 9.0 / 16.0)
        #expect(r.height == 4000 && r.width == 2250 && r.minX == 375 && r.minY == 0)
        // Immagine più alta del formato: si tolgono sopra e sotto
        let t = PhotoCaptureProcessor.centeredCrop(of: CGSize(width: 1000, height: 2000), aspect: 0.75)
        #expect(t.width == 1000 && t.height == 1333 && t.minX == 0)
    }

    @Test func exifOrientationIsApplied() throws {
        // Orientamento 6 = ruotata di 90° → 400×300 diventa 300×400
        let image = try run(
            request(makeJPEG(orientation: 6), aspect: 0.75))
        #expect(Int(image.size.width) == 300 && Int(image.size.height) == 400)
        #expect(image.imageOrientation == .up)
    }

    @Test func cropToNineSixteen() throws {
        let image = try run(
            request(makeJPEG(orientation: 6), aspect: 9.0 / 16.0))
        #expect(Int(image.size.height) == 400 && Int(image.size.width) == 225)
    }

    @Test func mirrorSwapsLeftAndRight() throws {
        let data = makeJPEG(orientation: 1)
        let normal = try run(request(data, aspect: 4.0 / 3.0))
        let mirrored = try run(request(data, mirror: true, aspect: 4.0 / 3.0))
        let n = pixel(normal, x: 20, y: 150), m = pixel(mirrored, x: 20, y: 150)
        #expect(n.r > 200 && n.b < 60)   // a sinistra: rosso
        #expect(m.b > 200 && m.r < 60)   // specchiata: blu
    }

    @Test func filterAndGrainAreApplied() throws {
        let data = makeJPEG(orientation: 1)
        let plain = try run(request(data, aspect: 4.0 / 3.0))
        let inverted = try run(
            request(data, aspect: 4.0 / 3.0, filter: { $0.applyingFilter("CIColorInvert") }))
        let p = pixel(plain, x: 20, y: 150), i = pixel(inverted, x: 20, y: 150)
        #expect(p.r > 200 && i.r < 60)

        let grained = try run(
            request(data, aspect: 4.0 / 3.0, grain: CleanGrainConfig(intensity: 1, size: 0.5)))
        #expect(grained.size == plain.size)
        let g1 = pixel(grained, x: 20, y: 150), g2 = pixel(grained, x: 21, y: 151)
        #expect(g1 != g2 || g1.r != p.r) // la grana cambia i pixel
    }

    @Test func invalidDataFails() {
        #expect(throws: PhotoCaptureError.self) {
            try PhotoCaptureProcessor.shared.processSynchronously(request(Data([1, 2, 3]), aspect: 0.75))
        }
    }

    @Test func jpegKeepsMetadataAndResetsOrientation() throws {
        let result = try PhotoCaptureProcessor.shared.processSynchronously(
            request(makeJPEG(orientation: 6), aspect: 0.75))
        let source = try #require(CGImageSourceCreateWithData(result.jpegData as CFData, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let exif = try #require(props[kCGImagePropertyExifDictionary] as? [CFString: Any])
        #expect(exif[kCGImagePropertyExifLensModel] as? String == "TestLens 1.0")
        #expect(props[kCGImagePropertyOrientation] as? Int == 1)
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 300)
        #expect(props[kCGImagePropertyPixelHeight] as? Int == 400)
    }
}
