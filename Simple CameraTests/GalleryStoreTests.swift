import AVFoundation
import Testing
import UIKit
@testable import Simple_Camera

/// `GalleryStore`: elenco, file e indice salvato restano sempre d'accordo.
@MainActor
struct GalleryStoreTests {

    private let docs: URL
    private let defaults: UserDefaults
    private let thumbnails: GalleryThumbnailStore

    init() throws {
        let name = UUID().uuidString
        docs = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: docs.appendingPathComponent("Videos"), withIntermediateDirectories: true)
        defaults = try #require(UserDefaults(suiteName: name))
        thumbnails = GalleryThumbnailStore(documentsURL: docs, directoryURL: docs.appendingPathComponent("thumbs"), scale: 1)
    }

    // MARK: - Supporto

    /// Uno store nuovo sugli stessi dati: quello che si vede riaprendo l'app.
    private func openStore() -> GalleryStore {
        GalleryStore(defaults: defaults, documentsURL: docs, thumbnails: thumbnails)
    }

    private func exists(_ name: String?) -> Bool {
        name.map { FileManager.default.fileExists(atPath: docs.appendingPathComponent($0).path) } ?? false
    }

    private func image(_ color: UIColor = .red, width: CGFloat = 40, height: CGFloat = 20) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: width, height: height)).image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    private func makeVideo(_ path: String, created: Date? = nil) async throws -> URL {
        let url = docs.appendingPathComponent(path)
        let writer = try AVAssetWriter(url: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<4 {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32BGRA, nil, &buffer)
            while !input.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000) }
            #expect(adaptor.append(try #require(buffer), withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 2)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        #expect(writer.status == .completed)
        if let created = created {
            try FileManager.default.setAttributes([.creationDate: created], ofItemAtPath: url.path)
        }
        return url
    }

    // MARK: - Foto

    @Test func addedPhotosSurviveReopeningNewestFirst() throws {
        let store = openStore()
        let jpeg = try #require(image().jpegData(compressionQuality: 0.5))
        try store.addPhoto(image(), jpegData: jpeg)
        try store.addPhoto(image(width: 20, height: 40))

        #expect(store.items.map(\.aspectRatio) == [0.5, 2])
        #expect(openStore().items == store.items)
        // Il JPEG dello scatto è sul disco byte per byte
        #expect(try Data(contentsOf: store.items[1].imageURL(in: docs)) == jpeg)
    }

    @Test func editedPhotoKeepsItsPlaceIDAndOriginal() throws {
        let store = openStore()
        try store.addPhoto(image())
        try store.addPhoto(image())
        let id = store.items[1].stableID
        let jpeg = try #require(image(.blue).jpegData(compressionQuality: 0.9))

        for _ in 0..<2 {
            #expect(try store.replacePhoto(id: id, with: image(.blue), jpegData: jpeg) == 1)
        }
        let item = openStore().items[1]
        #expect(item.stableID == id && item.isModified)
        #expect(item.originalIdentifier == (id as NSString).deletingPathExtension)
        #expect(try Data(contentsOf: item.imageURL(in: docs)) == jpeg)
    }

    @Test func editingADeletedPhotoDoesNotBringItBack() throws {
        let store = openStore()
        try store.addPhoto(image())
        let id = store.items[0].stableID
        try store.delete(ids: [id])
        #expect(try store.replacePhoto(id: id, with: image(), jpegData: Data("x".utf8)) == nil)
        #expect(!exists(id) && openStore().items.isEmpty)
    }

    /// Prima l'errore era ignorato: restava in galleria una cella senza foto.
    @Test func aFailedWriteAddsNothing() throws {
        let store = openStore()
        try store.addPhoto(image())
        let before = store.items
        try FileManager.default.removeItem(at: docs)
        #expect(throws: (any Error).self) { try store.addPhoto(image()) }
        #expect(throws: (any Error).self) { try store.replacePhoto(id: before[0].stableID, with: image(), jpegData: Data()) }
        #expect(store.items == before)
    }

    @Test func deleteRemovesOnlyTheChosenItems() throws {
        let store = openStore()
        try store.addPhoto(image())
        try store.addPhoto(image())
        let (kept, removed) = (store.items[0], store.items[1])
        try store.delete(ids: [removed.stableID])
        #expect(openStore().items == [kept])
        #expect(exists(kept.imagePath) && !exists(removed.imagePath))
    }

    // MARK: - Video

    @Test func editedVideoReplacesTheOldFileAndKeepsItsID() async throws {
        let store = openStore()
        try store.addVideo(at: try await makeVideo("Videos/a.mp4"), thumbnail: image())
        let id = store.items[0].stableID

        for name in ["b.mp4", "c.mp4"] {
            #expect(try store.replaceVideo(id: id, with: try await makeVideo(name), thumbnail: image()) == 0)
        }
        #expect(store.items.map(\.videoPath) == ["c.mp4"])
        #expect(store.items[0].stableID == id && store.items[0].isModified)
        #expect(!exists("Videos/a.mp4") && !exists("b.mp4") && exists("c.mp4"))
        #expect(openStore().items == store.items)
    }

    @Test func videoDeletedDuringExportStaysDeleted() async throws {
        let store = openStore()
        try store.addVideo(at: try await makeVideo("a.mp4"), thumbnail: image())
        let id = store.items[0].stableID
        try store.delete(ids: [id])
        #expect(try store.replaceVideo(id: id, with: try await makeVideo("b.mp4"), thumbnail: image()) == nil)
        #expect(!exists("b.mp4") && store.items.isEmpty)
    }

    @Test func videosInsideTheAppAreNotCopied() async throws {
        let store = openStore()
        try store.addVideo(at: try await makeVideo("a.mp4"), thumbnail: image())
        #expect(store.items[0].videoPath == "a.mp4")
        #expect(abs((store.items[0].duration ?? 0) - 2) < 0.6)

        // Uno esterno invece va copiato: l'originale non è nostro
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        try FileManager.default.copyItem(at: docs.appendingPathComponent("a.mp4"), to: outside)
        try store.add(.video(outside, thumbnail: image()))
        #expect(store.items[0].videoPath != outside.lastPathComponent && exists(store.items[0].videoPath))
        #expect(FileManager.default.fileExists(atPath: outside.path))
    }

    @Test func missingVideosComeBackInDateOrderWithoutMovingPhotos() async throws {
        let store = openStore()
        let now = Date()
        try store.addVideo(at: try await makeVideo("Videos/vecchio.mp4", created: now.addingTimeInterval(-300)), thumbnail: image())
        try store.addPhoto(image())
        try store.addVideo(at: try await makeVideo("Videos/nuovo.mp4", created: now), thumbnail: image())
        _ = try await makeVideo("Videos/medio.mp4", created: now.addingTimeInterval(-100))
        _ = try await makeVideo("Videos/antico.mp4", created: now.addingTimeInterval(-900))

        store.addMissingVideos {}
        for _ in 0..<200 where store.items.count < 5 { try await Task.sleep(nanoseconds: 20_000_000) }

        #expect(store.items.map(\.videoPath) == ["nuovo.mp4", nil, "medio.mp4", "vecchio.mp4", "antico.mp4"])
        #expect(openStore().items == store.items)
    }

    // MARK: - Indice

    /// L'indice scritto dalla versione precedente dell'app si apre identico.
    @Test func previousVersionIndexIsReadAsIs() throws {
        let json = """
        [{"imagePath":"A.jpg","aspectRatio":0.75,"mediaType":"image","isModified":false},
         {"imagePath":"V_thumb.jpg","aspectRatio":1.5,"originalIdentifier":"V0_thumb.jpg","mediaType":"video",
          "videoPath":"v.mp4","duration":2.5,"isModified":true}]
        """
        defaults.set(Data(json.utf8), forKey: "selectedImagesData")
        let items = openStore().items
        #expect(items.map(\.stableID) == ["A.jpg", "V0_thumb.jpg"])
        #expect(items[1].duration == 2.5 && items[1].isModified && items[1].videoPath == "v.mp4")
        #expect(defaults.data(forKey: "selectedImagesData") == Data(json.utf8))
    }

    @Test func damagedIndexIsRepairedAndSetAside() throws {
        let store = openStore()
        try store.addPhoto(image())
        defaults.set(Data("rotto".utf8), forKey: "selectedImagesData")

        #expect(openStore().items.map(\.imagePath) == store.items.map(\.imagePath))
        #expect(exists("gallery_index_damaged.json"))
        #expect(GalleryIndex.completeEntries(from: defaults.data(forKey: "selectedImagesData"))?.count == 1)
    }
}
