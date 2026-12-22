import Testing
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import Simple_Camera

/// JPEG della foto editata (`PhotoEditExporter`): colore Display P3 (R5), metadati
/// dell'originale (R6), orientamento, GPS tolto in condivisione.
struct PhotoEditExporterTests {

    static let p3 = CGColorSpace(name: CGColorSpace.displayP3)!

    // MARK: - Colore

    /// Un rosso P3 puro (fuori da sRGB) deve restare tale dopo renderer ed export.
    /// Con l'uscita sRGB di prima diventava circa (234, 51, 35) letto in P3.
    @Test func displayP3RedSurvivesRenderAndExport() throws {
        let base = try Self.solidImage(red: 1, green: 0, blue: 0, colorSpace: Self.p3)
        var parameters = PhotoEditRenderer.Parameters()
        parameters.exposure = 0.001  // forza un render senza cambiare il colore
        let rendered = PhotoEditRenderer().render(base: base, parameters: parameters)

        let data = try #require(PhotoEditExporter.jpegData(from: rendered, metadata: nil))
        let decoded = try Self.decode(data)
        #expect(decoded.colorSpace?.name == CGColorSpace.displayP3)
        let pixel = try Self.centerPixel(of: decoded, in: Self.p3)
        #expect(pixel.r > 240, "rosso \(pixel)")
        #expect(pixel.g < 25 && pixel.b < 25, "rosso \(pixel)")
    }

    /// Con un filtro (che lavora dentro sRGB) l'uscita P3 si vede uguale a quella sRGB di prima:
    /// il passaggio a P3 non cambia i look.
    @Test(arguments: ["Kodak Ektar", "Film 3", "Expired BW", "Cinematic 7", "Ilford HP5", "Sicilian Mood 4"])
    func filtersLookTheSameInP3(filter: String) throws {
        let base = PhotoEditRendererTests.testImage()
        var p = PhotoEditRenderer.Parameters()
        p.filterName = filter
        let inP3 = PhotoEditRenderer().render(base: base, parameters: p)
        let inSRGB = PhotoEditRenderer(outputColorSpace: PhotoEditRendererTests.sRGB).render(base: base, parameters: p)
        let diff = try #require(PhotoEditRendererTests.difference(inP3, inSRGB))
        #expect(diff.mean < 0.6, "\(filter): media \(diff.mean)")
        // Il massimo è su pixel isolati della grana (due arrotondamenti a 8 bit: P3, poi sRGB)
        #expect(diff.max <= 10, "\(filter): massimo \(diff.max)")
    }

    // MARK: - Metadati

    @Test func exifAndLocationAreCopied() throws {
        let url = try Self.writeSourceJPEG()
        let metadata = try #require(PhotoEditExporter.metadata(of: url))
        let image = try Self.solidImage(red: 0.5, green: 0.5, blue: 0.5, colorSpace: Self.p3, width: 64, height: 48)

        let data = try #require(PhotoEditExporter.jpegData(from: image, metadata: metadata))
        let props = try Self.properties(of: data)
        let exif = try #require(props[kCGImagePropertyExifDictionary] as? [CFString: Any])
        #expect(exif[kCGImagePropertyExifDateTimeOriginal] as? String == "2026:07:14 18:30:00")
        #expect(exif[kCGImagePropertyExifLensModel] as? String == "Test Lens 26mm")
        // Le dimensioni sono quelle della foto nuova, non dell'originale
        #expect(exif[kCGImagePropertyExifPixelXDimension] as? Int == 64)
        #expect(exif[kCGImagePropertyExifPixelYDimension] as? Int == 48)
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 64)
        let gps = try #require(props[kCGImagePropertyGPSDictionary] as? [CFString: Any])
        #expect(abs((gps[kCGImagePropertyGPSLatitude] as? Double ?? 0) - 37.5) < 0.001)
        #expect(props[kCGImagePropertyOrientation] as? Int == 1)
    }

    @Test func shareRemovesLocationButKeepsExif() throws {
        let url = try Self.writeSourceJPEG()
        let metadata = PhotoEditExporter.metadata(of: url)
        let image = try Self.solidImage(red: 0.5, green: 0.5, blue: 0.5, colorSpace: Self.p3, width: 64, height: 48)

        let data = try #require(PhotoEditExporter.jpegData(from: image, metadata: metadata, removeLocation: true))
        let props = try Self.properties(of: data)
        #expect(props[kCGImagePropertyGPSDictionary] == nil)
        let exif = try #require(props[kCGImagePropertyExifDictionary] as? [CFString: Any])
        #expect(exif[kCGImagePropertyExifLensModel] as? String == "Test Lens 26mm")
    }

    @Test func sourceMetadataComesOnlyFromFiles() throws {
        let url = try Self.writeSourceJPEG()
        #expect(PhotoEditSource.file(url).metadata()?[kCGImagePropertyExifDictionary] != nil)
        let image = try Self.solidImage(red: 0, green: 0, blue: 0, colorSpace: Self.p3)
        #expect(PhotoEditSource.memory(image).metadata() == nil)
    }

    // MARK: - Orientamento

    /// L'immagine non ruotata con orientamento `.right` (es. export a piena risoluzione da un
    /// file EXIF 6): i pixel restano come sono e il tag diventa 6, quindi la foto si vede dritta.
    @Test func orientationIsWrittenInTheTag() throws {
        let landscape = try Self.solidImage(red: 0.2, green: 0.4, blue: 0.6, colorSpace: Self.p3, width: 80, height: 40)
        let rotated = UIImage(cgImage: try #require(landscape.cgImage), scale: 1, orientation: .right)

        let data = try #require(PhotoEditExporter.jpegData(from: rotated, metadata: nil))
        let props = try Self.properties(of: data)
        #expect(props[kCGImagePropertyOrientation] as? Int == 6)
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 80)
        let shown = try #require(UIImage(data: data))
        #expect(shown.size == CGSize(width: 40, height: 80))
    }

    @Test func orientationMapsToExifValues() {
        #expect(CGImagePropertyOrientation(UIImage.Orientation.up) == .up)
        #expect(CGImagePropertyOrientation(UIImage.Orientation.right).rawValue == 6)
        #expect(CGImagePropertyOrientation(UIImage.Orientation.left).rawValue == 8)
        #expect(CGImagePropertyOrientation(UIImage.Orientation.down).rawValue == 3)
        #expect(CGImagePropertyOrientation(UIImage.Orientation.leftMirrored).rawValue == 5)
    }

    // MARK: - Helper

    static func solidImage(red: CGFloat, green: CGFloat, blue: CGFloat, colorSpace: CGColorSpace,
                           width: Int = 32, height: Int = 32) throws -> UIImage {
        let ctx = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                         bytesPerRow: 0, space: colorSpace,
                                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.setFillColor(CGColor(colorSpace: colorSpace, components: [red, green, blue, 1])!)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return UIImage(cgImage: try #require(ctx.makeImage()), scale: 1, orientation: .up)
    }

    /// JPEG con EXIF (data, obiettivo) e GPS, come una foto del rullino
    static func writeSourceJPEG() throws -> URL {
        let image = try solidImage(red: 0.3, green: 0.3, blue: 0.3, colorSpace: p3, width: 120, height: 90)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("exporter-\(UUID().uuidString).jpg")
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        let props: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:07:14 18:30:00",
                kCGImagePropertyExifLensModel: "Test Lens 26mm"
            ],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 37.5,
                kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 15.08,
                kCGImagePropertyGPSLongitudeRef: "E"
            ]
        ]
        CGImageDestinationAddImage(dest, try #require(image.cgImage), props as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return url
    }

    static func properties(of data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    static func decode(_ data: Data) throws -> CGImage {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    static func centerPixel(of image: CGImage, in space: CGColorSpace) throws -> (r: Int, g: Int, b: Int) {
        var bytes = [UInt8](repeating: 0, count: 4)
        let ctx = try #require(CGContext(data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                         space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.draw(image, in: CGRect(x: -image.width / 2, y: -image.height / 2, width: image.width, height: image.height))
        return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]))
    }
}
