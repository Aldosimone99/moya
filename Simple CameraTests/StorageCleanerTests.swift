import Testing
import Foundation
@testable import Simple_Camera

/// "Ottimizza Spazio": cosa si cancella e cosa no. Lavora su cartelle di prova.
struct StorageCleanerTests {
    private let root: URL
    private var temporary: URL { root.appendingPathComponent("tmp") }
    private var caches: URL { root.appendingPathComponent("Caches") }
    private var documents: URL { root.appendingPathComponent("Documents") }
    private var thumbnails: URL { caches.appendingPathComponent(GalleryThumbnailStore.directoryName) }

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("pulizia-\(UUID().uuidString)")
        for name in ["tmp", "Caches/\(GalleryThumbnailStore.directoryName)", "Caches/altro", "Documents"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(name), withIntermediateDirectories: true)
        }
    }

    private func write(_ url: URL, bytes: Int, hoursAgo: Double = 0) throws {
        try Data(count: bytes).write(to: url)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -hoursAgo * 3600)], ofItemAtPath: url.path)
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    private func bytes(_ key: String, in report: StorageCleaner.Report) -> Int64? {
        report.entries.first { $0.key == key }?.bytes
    }

    private var cleaner: StorageCleaner {
        // Senza indice leggibile gli orfani e le foto non si toccano
        StorageCleaner(temporaryURL: temporary, cachesURL: caches, documentsURL: documents, indexData: nil)
    }

    @Test func standardRemovesOnlyWhatCanBeRecreated() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let old = temporary.appendingPathComponent("vecchio.mov"), recent = temporary.appendingPathComponent("esportazione.mp4")
        let photo = documents.appendingPathComponent("foto.jpg"), cache = caches.appendingPathComponent("altro/rete")
        try write(old, bytes: 1000, hoursAgo: 2)
        try write(recent, bytes: 500)
        try write(thumbnails.appendingPathComponent("a.jpg"), bytes: 300)
        try write(photo, bytes: 700, hoursAgo: 48)
        try write(cache, bytes: 200)

        let report = cleaner.clean(.standard)

        #expect(!exists(old))
        #expect(exists(recent), "potrebbe essere un'esportazione in corso")
        #expect(exists(photo) && exists(cache))
        #expect(exists(thumbnails), "la cartella serve ancora")
        #expect(bytes("File temporanei: %@", in: report) == 1000)
        #expect(bytes("Cache thumbnail: %@", in: report) == 300)
        #expect(report.totalBytes == 1300)
    }

    @Test func aggressiveAlsoEmptiesTheCaches() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let photo = documents.appendingPathComponent("foto.jpg")
        try write(photo, bytes: 700, hoursAgo: 48)
        try write(caches.appendingPathComponent("altro/rete"), bytes: 200)
        try write(thumbnails.appendingPathComponent("a.jpg"), bytes: 300)

        let report = cleaner.clean(.aggressive)

        #expect(!exists(caches.appendingPathComponent("altro")))
        #expect(exists(thumbnails) && exists(photo))
        #expect(bytes("Cache sistema: %@", in: report) == 200)
        #expect(report.totalBytes == 500)
    }

    @Test func messageListsEveryStep() {
        let report = StorageCleaner.Report(mode: .aggressive, entries: [
            .init(key: "File temporanei: %@", bytes: 1000), .init(key: "Cache sistema: %@", bytes: 2000)])
        #expect(report.message.components(separatedBy: "• ").count == 3)
        #expect(!report.message.contains("%@"))
    }
}
