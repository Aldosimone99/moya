import Foundation
import ImageIO
import UniformTypeIdentifiers

/// I file della galleria in `Documents`: l'unica pulizia, usata sia dalla Home sia dalle Impostazioni.
enum GalleryStorage {

    static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// Un file senza voce si cancella solo dopo un giorno: può essere uno scatto o un'esportazione
    /// appena scritti e non ancora aggiunti all'indice.
    static let orphanMinimumAge: TimeInterval = 24 * 60 * 60

    // MARK: - Video

    /// Il video sta già in `Documents` o in `Documents/Videos`: si usa quel file, senza copie.
    static func isStored(_ url: URL, documentsURL: URL = documentsURL) -> Bool {
        let folder = url.resolvingSymlinksInPath().deletingLastPathComponent().path
        let documents = documentsURL.resolvingSymlinksInPath()
        return folder == documents.path || folder == documents.appendingPathComponent("Videos").path
    }

    /// Dove può stare il file di un video: quelli girati con moya in `Videos`, gli altri in `Documents`.
    static func videoCandidates(for videoPath: String, documentsURL: URL = documentsURL) -> [URL] {
        [documentsURL.appendingPathComponent("Videos").appendingPathComponent(videoPath),
         documentsURL.appendingPathComponent(videoPath)]
    }

    // MARK: - Eliminazione

    /// Cancella tutti i file di una voce eliminata dall'utente.
    static func deleteFiles(of entry: GalleryIndexEntry, documentsURL: URL = documentsURL) {
        var urls = [documentsURL.appendingPathComponent(entry.imagePath)]
        if entry.isVideo {
            if let videoPath = entry.videoPath { urls += videoCandidates(for: videoPath, documentsURL: documentsURL) }
            let id = entry.originalIdentifier ?? entry.imagePath
            urls.append(documentsURL.appendingPathComponent("original_video_\(id).mp4"))
        } else {
            let id = entry.originalIdentifier ?? (entry.imagePath as NSString).deletingPathExtension
            urls.append(documentsURL.appendingPathComponent("original_\(id).jpg"))
        }
        for url in urls { try? FileManager.default.removeItem(at: url) }
    }

    /// Cancella foto e video che nessuna voce usa. Restituisce i byte liberati.
    /// Non tocca nulla se l'indice manca o non è leggibile per intero.
    @discardableResult
    static func removeOrphans(indexData: Data?, documentsURL: URL = documentsURL, now: Date = Date()) -> Int64 {
        guard let entries = GalleryIndex.completeEntries(from: indexData) else { return 0 }
        let references = GalleryReferences(entries: entries)

        // Se manca il file di un video in galleria, una delle copie potrebbe essere la sua: non si toccano
        let allVideosPresent = entries.allSatisfy { entry in
            guard let videoPath = entry.videoPath else { return true }
            return videoCandidates(for: videoPath, documentsURL: documentsURL)
                .contains { FileManager.default.fileExists(atPath: $0.path) }
        }
        let extensions: Set<String> = allVideosPresent ? ["jpg", "mp4", "mov"] : ["jpg"]

        // La data degli attributi cambia anche quando il file è copiato, le altre restano quelle dell'originale
        let keys: Set<URLResourceKey> = [.fileSizeKey, .attributeModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: documentsURL, includingPropertiesForKeys: Array(keys))) ?? []
        var freed: Int64 = 0
        for url in files where extensions.contains(url.pathExtension.lowercased()) {
            guard !references.contains(fileName: url.lastPathComponent),
                  let values = try? url.resourceValues(forKeys: keys),
                  let date = values.attributeModificationDate,
                  now.timeIntervalSince(date) > orphanMinimumAge,
                  (try? FileManager.default.removeItem(at: url)) != nil else { continue }
            freed += Int64(values.fileSize ?? 0)
        }
        return freed
    }

    // MARK: - Ricompressione

    /// Ricomprime le foto della galleria tenendo risoluzione, metadati e profilo colore.
    /// Gli originali delle foto modificate non si toccano. Restituisce i byte liberati.
    static func recompressPhotos(indexData: Data?, quality: Double = 0.6, documentsURL: URL = documentsURL) -> Int64 {
        guard let entries = GalleryIndex.completeEntries(from: indexData) else { return 0 }
        var freed: Int64 = 0
        for entry in entries where !entry.isVideo {
            autoreleasepool {
                let url = documentsURL.appendingPathComponent(entry.imagePath)
                guard let old = try? Data(contentsOf: url),
                      let new = recompressed(old, quality: quality), new.count < old.count,
                      (try? new.write(to: url, options: .atomic)) != nil else { return }
                freed += Int64(old.count - new.count)
            }
        }
        return freed
    }

    private static func recompressed(_ data: Data, quality: Double) -> Data? {
        let output = NSMutableData()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImageFromSource(destination, source, 0,
                                             [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}
