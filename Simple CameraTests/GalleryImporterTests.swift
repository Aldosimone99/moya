import ImageIO
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Simple_Camera

/// `GalleryImporter`: un elemento alla volta, annullabile, senza perdere qualità né metadati.
@MainActor
struct GalleryImporterTests {

    private struct Unavailable: Error {}

    // MARK: - Supporto

    private func makeFile() throws -> GalleryImporter.File {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        try Data([1]).write(to: url)
        return .photo(url)
    }

    /// Foto 60×40 in Display P3 con data, posizione e orientamento 6 (girata di 90°).
    private func encodedPhoto(_ type: UTType) throws -> Data {
        let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let context = try #require(CGContext(data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(CGColor(colorSpace: space, components: [1, 0, 0, 1])!)
        context.fill(CGRect(x: 0, y: 0, width: 60, height: 40))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, context.makeImage()!, [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:05:01 10:20:30"],
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 45.5, kCGImagePropertyGPSLatitudeRef: "N"]
        ] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    // MARK: - Sequenza

    @Test func importsInOrderAndSkipsUnavailableItems() async throws {
        var added = 0
        var progress: [GalleryImporter.Progress] = []
        var files: [URL] = []
        let outcome = await GalleryImporter.run([1, 2, 3], load: { number, report in
            #expect(added == (number == 3 ? 1 : number - 1)) // il precedente è già in galleria
            if number == 2 { throw Unavailable() }
            report(0.5)
            let file = try makeFile()
            files.append(file.url)
            return file
        }, add: { _ in added += 1 }, onProgress: { progress.append($0) })

        #expect(outcome.imported == [1, 3] && added == 2)
        #expect(!outcome.wasCancelled && outcome.saveError == nil)
        #expect(progress.map(\.current) == [1, 1, 2, 3, 3])
        #expect(abs(progress[1].overall - 0.5 / 3) < 0.001)
        // I file temporanei non restano in giro
        #expect(files.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
    }

    @Test func cancellingStopsAndKeepsWhatIsAlreadyImported() async throws {
        var added = 0
        let (started, signal) = AsyncStream<Void>.makeStream()
        let task = Task {
            await GalleryImporter.run([1, 2, 3], load: { number, _ in
                if number == 2 {
                    signal.yield()
                    try await Task.sleep(nanoseconds: 60_000_000_000)
                }
                return try makeFile()
            }, add: { _ in added += 1 }, onProgress: { _ in })
        }
        for await _ in started { break }
        task.cancel()
        let outcome = await task.value
        #expect(outcome.wasCancelled && outcome.imported == [1] && added == 1)
    }

    @Test func stopsWhenTheGalleryCannotSave() async throws {
        var loaded = 0
        let outcome = await GalleryImporter.run([1, 2], load: { _, _ in
            loaded += 1
            return try makeFile()
        }, add: { _ in throw CocoaError(.fileWriteOutOfSpace) }, onProgress: { _ in })
        #expect(outcome.saveError != nil && outcome.imported.isEmpty && loaded == 1)
    }

    // MARK: - File

    @Test func jpegIsImportedByteByByte() throws {
        let data = try encodedPhoto(.jpeg)
        #expect(GalleryImporter.jpegData(from: data) == data)
    }

    @Test(arguments: [UTType.heic, .png, .tiff])
    func otherFormatsKeepMetadataAndColor(_ type: UTType) throws {
        let jpeg = try #require(GalleryImporter.jpegData(from: try encodedPhoto(type)))
        let source = try #require(CGImageSourceCreateWithData(jpeg as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == UTType.jpeg.identifier)
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let exif = try #require(properties[kCGImagePropertyExifDictionary] as? [CFString: Any])
        let gps = try #require(properties[kCGImagePropertyGPSDictionary] as? [CFString: Any])
        #expect(exif[kCGImagePropertyExifDateTimeOriginal] as? String == "2026:05:01 10:20:30")
        #expect(gps[kCGImagePropertyGPSLatitude] as? Double == 45.5)
        #expect((properties[kCGImagePropertyProfileName] as? String)?.contains("P3") == true)
        // Comunque sia scritto l'orientamento, a schermo la foto è verticale
        #expect(try #require(UIImage(data: jpeg)).size == CGSize(width: 40, height: 60))
    }

    @Test func sharedPhotoHasNoLocationButSamePixels() throws {
        let docs = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        let item = GalleryItem(imagePath: UUID().uuidString + ".jpg", aspectRatio: 1, originalIdentifier: nil,
                               mediaType: .image, videoPath: nil, duration: nil, isModified: false)
        let data = try encodedPhoto(.jpeg)
        try data.write(to: item.imageURL(in: docs))

        let shared = try #require(GalleryExport.shareableURL(for: item, documentsURL: docs))
        let source = try #require(CGImageSourceCreateWithURL(shared as CFURL, nil))
        let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        #expect((properties[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifDateTimeOriginal] != nil)
        #expect(UIImage(contentsOfFile: shared.path)?.size == CGSize(width: 40, height: 60))
        // La foto in galleria non cambia
        #expect(try Data(contentsOf: item.imageURL(in: docs)) == data)
    }

    @Test func rotatedPhotoIsPortraitInTheGallery() throws {
        let name = UUID().uuidString
        let docs = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        let store = GalleryStore(defaults: try #require(UserDefaults(suiteName: name)), documentsURL: docs,
                                 thumbnails: GalleryThumbnailStore(documentsURL: docs, directoryURL: docs.appendingPathComponent("t"), scale: 1))
        let data = try encodedPhoto(.jpeg)
        let url = docs.appendingPathComponent("origine")
        try data.write(to: url)
        try store.add(.photo(url))
        #expect(abs(store.items[0].aspectRatio - 40.0 / 60) < 0.001)
        #expect(try Data(contentsOf: store.items[0].imageURL(in: docs)) == data)
    }
}
