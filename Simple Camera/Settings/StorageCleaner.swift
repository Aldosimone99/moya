import Foundation

/// La pulizia di "Ottimizza Spazio". Lavora sui file: va chiamata fuori dal main thread.
struct StorageCleaner {
    enum Mode {
        /// Solo file che si possono rigenerare o che nessuno usa.
        case standard
        /// In più ricomprime le foto (perdono qualità) e svuota tutta la cartella Caches.
        case aggressive
    }

    struct Report {
        struct Entry: Equatable {
            /// Chiave di localizzazione con un `%@` per lo spazio liberato
            let key: String
            let bytes: Int64
        }

        let mode: Mode
        var entries: [Entry] = []

        var totalBytes: Int64 { entries.reduce(0) { $0 + $1.bytes } }

        var title: String {
            mode == .standard ? "Pulizia Standard Completata".loc : "Pulizia Aggressiva Completata".loc
        }

        var message: String {
            var text = String(format: "Spazio liberato: %@\n\n".loc, Self.format(totalBytes)) + "Operazioni eseguite:\n".loc
            text += entries.map { "• " + String(format: $0.key.loc, Self.format($0.bytes)) }.joined(separator: "\n")
            if mode == .aggressive {
                text += "\n\n⚠️ La qualità delle foto è stata ridotta per massimizzare il risparmio di spazio.".loc
            }
            return text
        }

        private static func format(_ bytes: Int64) -> String {
            ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        }
    }

    /// Tra i temporanei può esserci un'esportazione in corso: si toccano solo i file fermi da un'ora.
    static let temporaryMinimumAge: TimeInterval = 60 * 60

    var temporaryURL = FileManager.default.temporaryDirectory
    var cachesURL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    var documentsURL = GalleryStorage.documentsURL
    var indexData = UserDefaults.standard.data(forKey: GalleryIndex.userDefaultsKey)
    var now = Date()

    func clean(_ mode: Mode) -> Report {
        var report = Report(mode: mode)
        func add(_ key: String, _ bytes: Int64) { report.entries.append(.init(key: key, bytes: bytes)) }

        add("File temporanei: %@", removeContents(of: temporaryURL, olderThan: Self.temporaryMinimumAge))
        // Le miniature si rigenerano da sole quando servono
        add("Cache thumbnail: %@", removeContents(of: cachesURL.appendingPathComponent(GalleryThumbnailStore.directoryName)))
        add("File orfani: %@", GalleryStorage.removeOrphans(indexData: indexData, documentsURL: documentsURL, now: now))
        if mode == .aggressive {
            add("Ricompressione foto: %@", GalleryStorage.recompressPhotos(indexData: indexData, documentsURL: documentsURL))
            // La cartella delle miniature resta (già svuotata): GalleryThumbnailStore la crea solo all'avvio
            add("Cache sistema: %@", removeContents(of: cachesURL, keeping: [GalleryThumbnailStore.directoryName]))
        }
        return report
    }

    /// Cancella il contenuto della cartella e restituisce i byte dei file davvero cancellati.
    private func removeContents(of folder: URL, olderThan age: TimeInterval = 0, keeping names: Set<String> = []) -> Int64 {
        let fileManager = FileManager.default
        let keys: Set<URLResourceKey> = [.contentModificationDateKey]
        let items = (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        var freed: Int64 = 0
        for item in items where !names.contains(item.lastPathComponent) {
            if age > 0 {
                guard let date = try? item.resourceValues(forKeys: keys).contentModificationDate,
                      now.timeIntervalSince(date) > age else { continue }
            }
            let bytes = Self.size(of: item)
            if (try? fileManager.removeItem(at: item)) != nil { freed += bytes }
        }
        return freed
    }

    private static func size(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey]
        let values = try? url.resourceValues(forKeys: keys)
        guard values?.isDirectory == true else { return Int64(values?.fileSize ?? 0) }
        let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys))
        var total: Int64 = 0
        while let file = files?.nextObject() as? URL {
            total += Int64((try? file.resourceValues(forKeys: keys).fileSize) ?? 0)
        }
        return total
    }
}
