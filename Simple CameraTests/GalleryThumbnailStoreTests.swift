import Testing
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import Simple_Camera

struct GalleryThumbnailStoreTests {

    private let scale: CGFloat = 2

    // MARK: - Supporto

    /// Cartelle temporanee per Documents e miniature.
    private func makeDirectories() -> (docs: URL, thumbs: URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let docs = root.appendingPathComponent("Documents")
        let thumbs = root.appendingPathComponent("Thumbs")
        try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        return (docs, thumbs)
    }

    /// JPEG con metà sinistra `left` e metà destra `right`, con tag di orientamento EXIF.
    private func writeJPEG(to url: URL, size: CGSize, left: UIColor, right: UIColor, orientation: Int = 1) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            left.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: size.width / 2, height: size.height))
            right.setFill(); ctx.fill(CGRect(x: size.width / 2, y: 0, width: size.width / 2, height: size.height))
        }
        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image.cgImage!, [
            kCGImagePropertyOrientation: orientation,
            kCGImageDestinationLossyCompressionQuality: 0.95
        ] as CFDictionary)
        CGImageDestinationFinalize(dest)
        try! (data as Data).write(to: url)
    }

    /// Colore RGBA (0–255) del pixel (x, y) contando dall'alto.
    private func pixel(_ image: UIImage, x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
        let cg = image.cgImage!
        var buffer = [UInt8](repeating: 0, count: 4)
        let ctx = CGContext(data: &buffer, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: -x, y: y - cg.height + 1, width: cg.width, height: cg.height))
        return (Int(buffer[0]), Int(buffer[1]), Int(buffer[2]))
    }

    private func isRed(_ p: (r: Int, g: Int, b: Int)) -> Bool { p.r > 200 && p.g < 60 && p.b < 60 }
    private func isBlue(_ p: (r: Int, g: Int, b: Int)) -> Bool { p.b > 200 && p.r < 60 && p.g < 60 }
    private func isGreen(_ p: (r: Int, g: Int, b: Int)) -> Bool { p.g > 150 && p.r < 60 && p.b < 60 }

    // MARK: - Test

    @Test func thumbnailKeepsProportionsAndCoversItsCell() {
        let dirs = makeDirectories()
        let store = GalleryThumbnailStore(documentsURL: dirs.docs, directoryURL: dirs.thumbs, scale: scale)
        for (name, size) in [("4x3.jpg", CGSize(width: 1600, height: 1200)), ("3x4.jpg", CGSize(width: 1200, height: 1600)),
                             ("16x9.jpg", CGSize(width: 1920, height: 1080)), ("alta.jpg", CGSize(width: 900, height: 2000))] {
            writeJPEG(to: dirs.docs.appendingPathComponent(name), size: size, left: .red, right: .blue)
            let thumb = store.thumbnail(for: name)!
            let cell = GalleryThumbnailStore.cellSize(isLandscape: size.width > size.height)
            #expect(abs(thumb.size.width / thumb.size.height - size.width / size.height) < 0.01)
            #expect(thumb.size.width >= cell.width - 1 && thumb.size.height >= cell.height - 1)
            // Non più grande del necessario: un lato combacia con la cella
            #expect(thumb.size.width <= cell.width + 1 || thumb.size.height <= cell.height + 1)
            // Si vedono anche i bordi, prima tagliati
            let width = thumb.cgImage!.width, height = thumb.cgImage!.height
            #expect(isRed(pixel(thumb, x: 4, y: height / 2)) && isBlue(pixel(thumb, x: width - 5, y: height / 2)))
        }
    }

    @Test func smallAndVeryWidePhotosStayWithinLimits() {
        let dirs = makeDirectories()
        let store = GalleryThumbnailStore(documentsURL: dirs.docs, directoryURL: dirs.thumbs, scale: scale)
        writeJPEG(to: dirs.docs.appendingPathComponent("piccola.jpg"), size: CGSize(width: 100, height: 80), left: .red, right: .blue)
        #expect(store.thumbnail(for: "piccola.jpg")!.cgImage!.width == 100)
        writeJPEG(to: dirs.docs.appendingPathComponent("panorama.jpg"), size: CGSize(width: 6000, height: 600), left: .red, right: .blue)
        #expect(store.thumbnail(for: "panorama.jpg")!.cgImage!.width == Int(GalleryThumbnailStore.maximumPixels))
    }

    @Test func appliesExifOrientation() {
        let dirs = makeDirectories()
        // Orientamento 6: a schermo l'immagine è ruotata di 90° in senso orario,
        // quindi la metà sinistra (rossa) finisce in alto.
        writeJPEG(to: dirs.docs.appendingPathComponent("c.jpg"), size: CGSize(width: 800, height: 400),
                  left: .red, right: .blue, orientation: 6)
        let store = GalleryThumbnailStore(documentsURL: dirs.docs, directoryURL: dirs.thumbs, scale: scale)
        let thumb = store.thumbnail(for: "c.jpg")!
        let cg = thumb.cgImage!
        #expect(cg.width < cg.height)
        #expect(isRed(pixel(thumb, x: cg.width / 2, y: cg.height / 4)))
        #expect(isBlue(pixel(thumb, x: cg.width / 2, y: cg.height * 3 / 4)))
    }

    @Test func secondLaunchReadsThumbnailFromDisk() throws {
        let dirs = makeDirectories()
        writeJPEG(to: dirs.docs.appendingPathComponent("d.jpg"), size: CGSize(width: 1000, height: 1000), left: .red, right: .blue)
        let first = GalleryThumbnailStore(documentsURL: dirs.docs, directoryURL: dirs.thumbs, scale: scale)
        _ = first.thumbnail(for: "d.jpg")
        let thumbURL = first.thumbnailURL(for: "d.jpg")
        #expect(FileManager.default.fileExists(atPath: thumbURL.path))
        let writtenAt = try FileManager.default.attributesOfItem(atPath: thumbURL.path)[.modificationDate] as! Date

        // Nuova istanza = memoria vuota, come al prossimo avvio. Togliamo la foto:
        // se la miniatura arriva lo stesso, è stata letta dal disco.
        try FileManager.default.removeItem(at: dirs.docs.appendingPathComponent("d.jpg"))
        let second = GalleryThumbnailStore(documentsURL: dirs.docs, directoryURL: dirs.thumbs, scale: scale)
        #expect(second.cachedThumbnail(for: "d.jpg") == nil)
        let thumb = try #require(second.thumbnail(for: "d.jpg"))
        #expect(isRed(pixel(thumb, x: 20, y: thumb.cgImage!.height / 2)))
        let readAt = try FileManager.default.attributesOfItem(atPath: thumbURL.path)[.modificationDate] as! Date
        #expect(readAt == writtenAt)
    }

    @Test func editedPhotoRegeneratesThumbnail() throws {
        let dirs = makeDirectories()
        let url = dirs.docs.appendingPathComponent("e.jpg")
        writeJPEG(to: url, size: CGSize(width: 1000, height: 1000), left: .red, right: .red)
        let store = GalleryThumbnailStore(documentsURL: dirs.docs, directoryURL: dirs.thumbs, scale: scale)
        _ = store.thumbnail(for: "e.jpg")

        // La foto modificata riscrive lo stesso file, più recente della miniatura.
        writeJPEG(to: url, size: CGSize(width: 1000, height: 1000), left: .green, right: .green)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(60)], ofItemAtPath: url.path)

        let fresh = GalleryThumbnailStore(documentsURL: dirs.docs, directoryURL: dirs.thumbs, scale: scale)
        let thumb = try #require(fresh.thumbnail(for: "e.jpg"))
        #expect(isGreen(pixel(thumb, x: 100, y: 100)))
    }

    @Test func invalidateAndOrphansRemoveFiles() {
        let dirs = makeDirectories()
        for name in ["f.jpg", "g.jpg"] {
            writeJPEG(to: dirs.docs.appendingPathComponent(name), size: CGSize(width: 400, height: 400), left: .red, right: .blue)
        }
        let store = GalleryThumbnailStore(documentsURL: dirs.docs, directoryURL: dirs.thumbs, scale: scale)
        _ = store.thumbnail(for: "f.jpg")
        _ = store.thumbnail(for: "g.jpg")

        store.invalidate(path: "f.jpg")
        #expect(store.cachedThumbnail(for: "f.jpg") == nil)
        #expect(!FileManager.default.fileExists(atPath: store.thumbnailURL(for: "f.jpg").path))

        _ = store.thumbnail(for: "f.jpg")
        store.removeOrphans(keeping: ["g.jpg"])
        #expect(!FileManager.default.fileExists(atPath: store.thumbnailURL(for: "f.jpg").path))
        #expect(FileManager.default.fileExists(atPath: store.thumbnailURL(for: "g.jpg").path))
    }
}
