import Testing
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import Simple_Camera

struct GalleryThumbnailStoreTests {

    private let scale: CGFloat = 2
    private var sidePixels: Int { Int(GalleryThumbnailStore.thumbnailSide * scale) }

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

    @Test func landscapePhotoIsCroppedToCenteredSquare() {
        let dirs = makeDirectories()
        writeJPEG(to: dirs.docs.appendingPathComponent("a.jpg"), size: CGSize(width: 1200, height: 600), left: .red, right: .blue)
        let store = GalleryThumbnailStore(documentsURL: dirs.docs, directoryURL: dirs.thumbs, scale: scale)

        let thumb = store.thumbnail(for: "a.jpg")!
        #expect(thumb.size == CGSize(width: 300, height: 300))
        #expect(thumb.cgImage!.width == sidePixels && thumb.cgImage!.height == sidePixels)
        // Quadrato centrale: metà sinistra rossa, metà destra blu.
        #expect(isRed(pixel(thumb, x: sidePixels / 4, y: sidePixels / 2)))
        #expect(isBlue(pixel(thumb, x: sidePixels * 3 / 4, y: sidePixels / 2)))
    }

    @Test func matchesOldFullResolutionThumbnail() {
        let dirs = makeDirectories()
        let url = dirs.docs.appendingPathComponent("b.jpg")
        writeJPEG(to: url, size: CGSize(width: 900, height: 1600), left: .red, right: .blue)
        let store = GalleryThumbnailStore(documentsURL: dirs.docs, directoryURL: dirs.thumbs, scale: scale)
        let thumb = store.thumbnail(for: "b.jpg")!

        // Vecchio percorso (createVSCOThumbnail): foto intera disegnata in aspect fill.
        let full = UIImage(contentsOfFile: url.path)!
        let format = UIGraphicsImageRendererFormat(); format.scale = scale
        let legacy = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 300), format: format).image { ctx in
            let aspect = full.size.width / full.size.height
            let h = 300 / aspect
            ctx.cgContext.clip(to: CGRect(x: 0, y: 0, width: 300, height: 300))
            full.draw(in: CGRect(x: 0, y: (300 - h) / 2, width: 300, height: h))
        }

        for x in stride(from: 20, to: sidePixels, by: 70) {
            let a = pixel(thumb, x: x, y: sidePixels / 2)
            let b = pixel(legacy, x: x, y: sidePixels / 2)
            // Il bordo rosso/blu cade nello stesso punto: stessi colori a parte il rumore JPEG.
            #expect(isRed(a) == isRed(b) && isBlue(a) == isBlue(b), "x=\(x): \(a) vs \(b)")
        }
    }

    @Test func appliesExifOrientation() {
        let dirs = makeDirectories()
        // Orientamento 6: a schermo l'immagine è ruotata di 90° in senso orario,
        // quindi la metà sinistra (rossa) finisce in alto.
        writeJPEG(to: dirs.docs.appendingPathComponent("c.jpg"), size: CGSize(width: 800, height: 400),
                  left: .red, right: .blue, orientation: 6)
        let store = GalleryThumbnailStore(documentsURL: dirs.docs, directoryURL: dirs.thumbs, scale: scale)
        let thumb = store.thumbnail(for: "c.jpg")!
        #expect(isRed(pixel(thumb, x: sidePixels / 2, y: sidePixels / 4)))
        #expect(isBlue(pixel(thumb, x: sidePixels / 2, y: sidePixels * 3 / 4)))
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
        #expect(thumb.cgImage!.width == sidePixels)
        #expect(isRed(pixel(thumb, x: sidePixels / 4, y: sidePixels / 2)))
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
        #expect(isGreen(pixel(thumb, x: sidePixels / 2, y: sidePixels / 2)))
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
