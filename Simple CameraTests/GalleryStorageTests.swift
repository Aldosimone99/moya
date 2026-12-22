import Testing
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import Simple_Camera

/// Sicurezza dei dati della galleria: nessuna pulizia o indice rovinato deve far perdere foto.
struct GalleryStorageTests {

    private let docs: URL
    /// Dopo il periodo in cui un file senza voce è protetto.
    private let later = Date().addingTimeInterval(GalleryStorage.orphanMinimumAge + 60)

    init() throws {
        docs = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: docs.appendingPathComponent("Videos"), withIntermediateDirectories: true)
    }

    // MARK: - Supporto

    private func touch(_ names: String...) throws {
        for name in names { try Data("x".utf8).write(to: docs.appendingPathComponent(name)) }
    }

    private func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: docs.appendingPathComponent(name).path)
    }

    private func writePhoto(_ name: String, size: CGSize = CGSize(width: 40, height: 30), properties: [CFString: Any] = [:]) throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            for x in stride(from: 0, to: size.width, by: 4) {
                UIColor(hue: x / size.width, saturation: 1, brightness: 1, alpha: 1).setFill()
                ctx.fill(CGRect(x: x, y: 0, width: 4, height: size.height))
            }
        }
        let url = docs.appendingPathComponent(name) as CFURL
        let destination = try #require(CGImageDestinationCreateWithURL(url, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(image.cgImage),
                                   properties.merging([kCGImageDestinationLossyCompressionQuality: 1.0]) { a, _ in a } as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
    }

    private func photo(_ path: String, original: String? = nil) -> GalleryIndexEntry {
        GalleryIndexEntry(imagePath: path, aspectRatio: 1, originalIdentifier: original, mediaType: .image,
                          videoPath: nil, duration: nil, isModified: original != nil)
    }

    private func video(_ path: String, file: String, original: String? = nil) -> GalleryIndexEntry {
        GalleryIndexEntry(imagePath: path, aspectRatio: 1, originalIdentifier: original, mediaType: .video,
                          videoPath: file, duration: 2, isModified: original != nil)
    }

    private func encode(_ entries: [GalleryIndexEntry]) throws -> Data { try JSONEncoder().encode(entries) }

    // MARK: - Indice

    @Test func aBrokenEntryDoesNotLoseAnyPhoto() throws {
        try writePhoto("A.jpg"); try writePhoto("B.jpg"); try writePhoto("C.jpg")
        let data = Data("""
        [{"imagePath":"A.jpg","aspectRatio":1.5,"mediaType":"image","isModified":false},
         {"imagePath":"B.jpg","aspectRatio":0.75,"mediaType":"live","isModified":false}]
        """.utf8)

        #expect(GalleryStorage.removeOrphans(indexData: data, documentsURL: docs, now: later) == 0)
        #expect(exists("A.jpg") && exists("B.jpg") && exists("C.jpg"))

        let result = GalleryIndex.load(from: data, documentsURL: docs)
        #expect(result.wasDamaged)
        #expect(result.entries.map(\.imagePath) == ["A.jpg", "B.jpg", "C.jpg"])
        #expect(result.entries[0].aspectRatio == 1.5)
    }

    @Test func unreadableIndexIsRebuiltFromFiles() throws {
        try writePhoto("A.jpg"); try writePhoto("original_A.jpg")
        try writePhoto("V_thumb.jpg")
        try touch("video_1.mov", "original_video_V_thumb.jpg.mp4", "\(UUID().uuidString).mp4")

        let result = GalleryIndex.load(from: Data("rotto".utf8), documentsURL: docs)
        #expect(result.wasDamaged)
        #expect(result.entries.map(\.imagePath) == ["A.jpg"])
        #expect(result.entries.first?.originalIdentifier == "A")
        #expect(result.recoveredVideos.map(\.lastPathComponent) == ["video_1.mov"])
    }

    @Test func firstLaunchIsNotDamage() {
        let result = GalleryIndex.load(from: nil, documentsURL: docs)
        #expect(!result.wasDamaged && result.entries.isEmpty)
    }

    @Test func readableIndexIsReturnedAsIs() throws {
        try writePhoto("nonCitata.jpg")
        let entries = [photo("A.jpg", original: "A"), video("V_thumb.jpg", file: "v.mov")]
        let result = GalleryIndex.load(from: try encode(entries), documentsURL: docs)
        #expect(!result.wasDamaged && result.entries == entries)
    }

    /// Indici delle prime versioni: solo percorso e proporzioni.
    @Test func oldIndexFormatIsComplete() {
        let data = Data(#"[{"imagePath":"A.jpg","aspectRatio":1}]"#.utf8)
        #expect(GalleryIndex.completeEntries(from: data)?.count == 1)
    }

    // MARK: - Pulizia

    @Test func cleanupKeepsOriginalsAndRemovesRealOrphans() throws {
        try touch("A.jpg", "original_A.jpg", "B.jpg", "original_B.jpg", "orfana.jpg", "original_orfana.jpg",
                  "V_thumb.jpg", "original_video_V0_thumb.jpg.mp4", "Videos/v.mov", "copia.mp4", "edit_A.json")
        // B: l'editor ha già scritto l'originale ma la voce non è ancora aggiornata
        let index = try encode([photo("A.jpg", original: "A"), photo("B.jpg"),
                                video("V_thumb.jpg", file: "v.mov", original: "V0_thumb.jpg")])

        #expect(GalleryStorage.removeOrphans(indexData: index, documentsURL: docs, now: later) == 3)
        for name in ["A.jpg", "original_A.jpg", "B.jpg", "original_B.jpg", "V_thumb.jpg",
                     "original_video_V0_thumb.jpg.mp4", "Videos/v.mov", "edit_A.json"] {
            #expect(exists(name), "\(name)")
        }
        for name in ["orfana.jpg", "original_orfana.jpg", "copia.mp4"] { #expect(!exists(name), "\(name)") }
    }

    @Test func recentOrphansAreKept() throws {
        try touch("appenaScattata.jpg")
        #expect(GalleryStorage.removeOrphans(indexData: try encode([]), documentsURL: docs) == 0)
        #expect(exists("appenaScattata.jpg"))
    }

    @Test func withoutIndexNothingIsDeleted() throws {
        try touch("A.jpg")
        #expect(GalleryStorage.removeOrphans(indexData: nil, documentsURL: docs, now: later) == 0)
        #expect(exists("A.jpg"))
    }

    @Test func missingVideoFileProtectsVideoCopies() throws {
        try touch("V_thumb.jpg", "copia.mp4")
        let index = try encode([video("V_thumb.jpg", file: "IMG_1.MOV")])
        GalleryStorage.removeOrphans(indexData: index, documentsURL: docs, now: later)
        #expect(exists("copia.mp4"))
    }

    // MARK: - Eliminazione

    @Test func deletingAVideoRemovesItFromVideosFolder() throws {
        try touch("V_thumb.jpg", "Videos/v.mov", "original_video_V_thumb.jpg.mp4", "altro.jpg")
        GalleryStorage.deleteFiles(of: video("V_thumb.jpg", file: "v.mov"), documentsURL: docs)
        #expect(!exists("V_thumb.jpg") && !exists("Videos/v.mov") && !exists("original_video_V_thumb.jpg.mp4"))
        #expect(exists("altro.jpg"))
    }

    @Test func storedVideosAreRecognized() {
        #expect(GalleryStorage.isStored(docs.appendingPathComponent("a.mov"), documentsURL: docs))
        #expect(GalleryStorage.isStored(docs.appendingPathComponent("Videos/a.mov"), documentsURL: docs))
        #expect(!GalleryStorage.isStored(docs.deletingLastPathComponent().appendingPathComponent("a.mov"), documentsURL: docs))
    }

    // MARK: - Ricompressione

    @Test func recompressionKeepsSizeMetadataAndOriginals() throws {
        let exif = [kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:12:22 10:00:00"]]
        try writePhoto("A.jpg", size: CGSize(width: 3000, height: 2000), properties: exif)
        try writePhoto("original_A.jpg", size: CGSize(width: 3000, height: 2000), properties: exif)
        let originalBefore = try Data(contentsOf: docs.appendingPathComponent("original_A.jpg"))

        #expect(GalleryStorage.recompressPhotos(indexData: try encode([photo("A.jpg", original: "A")]), documentsURL: docs) > 0)

        let source = try #require(CGImageSourceCreateWithURL(docs.appendingPathComponent("A.jpg") as CFURL, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 3000)
        let savedExif = try #require(props[kCGImagePropertyExifDictionary] as? [CFString: Any])
        #expect(savedExif[kCGImagePropertyExifDateTimeOriginal] as? String == "2026:12:22 10:00:00")
        #expect(try Data(contentsOf: docs.appendingPathComponent("original_A.jpg")) == originalBefore)
    }
}
