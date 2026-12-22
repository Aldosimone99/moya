import AVFoundation
import ImageIO
import UIKit

/// L'unico proprietario dell'elenco della galleria e dei suoi file: chi mostra la galleria legge
/// `items` e chiede qui ogni modifica. Va usato dal main thread (tranne `removeOrphans`,
/// `recompressPhotos` e `photosSize`, che lavorano sull'indice salvato e non su `items`).
///
/// Ordine delle scritture: prima il file nuovo, poi l'indice, e solo alla fine si cancella il file
/// vecchio. Se l'app si chiude a metà resta al più un file orfano, mai una voce senza foto.
final class GalleryStore {

    private(set) var items: [GalleryItem] = []

    private let defaults: UserDefaults
    private let documentsURL: URL
    private let thumbnails: GalleryThumbnailStore
    /// Video trovati su disco mentre si riparava un indice rovinato.
    private var recoveredVideos: [URL] = []

    init(defaults: UserDefaults = .standard, documentsURL: URL = GalleryStorage.documentsURL,
         thumbnails: GalleryThumbnailStore = .shared) {
        self.defaults = defaults
        self.documentsURL = documentsURL
        self.thumbnails = thumbnails
        load()
    }

    func index(of id: String) -> Int? { items.firstIndex { $0.stableID == id } }

    // MARK: - Indice

    private func load() {
        let data = defaults.data(forKey: GalleryIndex.userDefaultsKey)
        let result = GalleryIndex.load(from: data, documentsURL: documentsURL)
        items = result.entries
        guard result.wasDamaged else { return }

        // Si tiene da parte l'indice rovinato e si salva quello ricostruito dai file
        camLog("⚠️ Indice della galleria rovinato: recuperate \(result.entries.count) voci")
        try? data?.write(to: documentsURL.appendingPathComponent("gallery_index_damaged.json"), options: .atomic)
        recoveredVideos = result.recoveredVideos
        try? commit(items)
    }

    /// `items` cambia solo se l'elenco nuovo è stato salvato.
    private func commit(_ newItems: [GalleryItem]) throws {
        defaults.set(try JSONEncoder().encode(newItems), forKey: GalleryIndex.userDefaultsKey)
        items = newItems
    }

    // MARK: - Foto

    /// Aggiunge una foto in cima. `jpegData` va su disco così com'è (metadati e profilo colore inclusi).
    func addPhoto(_ image: UIImage, jpegData: Data? = nil) throws {
        let item = try writePhoto(image, jpegData: jpegData, to: UUID().uuidString + ".jpg", originalIdentifier: nil)
        try commit([item] + items)
    }

    /// Aggiunge in cima una copia di un JPEG già pronto, senza ricodificarlo.
    func addPhoto(fileURL: URL) throws {
        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Double,
              let height = properties[kCGImagePropertyPixelHeight] as? Double else { throw CocoaError(.fileReadCorruptFile) }
        // Orientamenti EXIF 5–8: a schermo la foto è ruotata di 90°
        let isRotated = (properties[kCGImagePropertyOrientation] as? Int ?? 1) > 4
        let size = isRotated ? CGSize(width: height, height: width) : CGSize(width: width, height: height)

        let path = UUID().uuidString + ".jpg"
        try FileManager.default.copyItem(at: fileURL, to: documentsURL.appendingPathComponent(path))
        try commit([GalleryItem(imagePath: path, aspectRatio: GalleryItem.aspectRatio(of: size), originalIdentifier: nil,
                                mediaType: .image, videoPath: nil, duration: nil, isModified: false)] + items)
    }

    /// Riscrive una foto modificata nello stesso file. Restituisce la sua posizione, o `nil` se
    /// nel frattempo è stata eliminata.
    func replacePhoto(id: String, with image: UIImage, jpegData: Data) throws -> Int? {
        guard let index = index(of: id) else { return nil }
        let old = items[index]
        var newItems = items
        newItems[index] = try writePhoto(image, jpegData: jpegData, to: old.imagePath,
                                         originalIdentifier: old.photoEditIdentifier)
        thumbnails.invalidate(path: old.imagePath)
        try commit(newItems)
        return index
    }

    private func writePhoto(_ image: UIImage, jpegData: Data?, to path: String,
                            originalIdentifier: String?) throws -> GalleryItem {
        guard let data = jpegData ?? image.jpegData(compressionQuality: 0.98) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: documentsURL.appendingPathComponent(path), options: .atomic)
        return GalleryItem(imagePath: path, aspectRatio: GalleryItem.aspectRatio(of: image.size),
                           originalIdentifier: originalIdentifier, mediaType: .image,
                           videoPath: nil, duration: nil, isModified: originalIdentifier != nil)
    }

    // MARK: - Video

    /// Aggiunge un video in cima.
    func addVideo(at url: URL, thumbnail: UIImage) throws {
        try commit([try makeVideoItem(url: url, thumbnail: thumbnail, originalIdentifier: nil)] + items)
    }

    /// Aggiunge in cima un elemento importato dal rullino.
    func add(_ file: GalleryImporter.File) throws {
        switch file {
        case .photo(let url): try addPhoto(fileURL: url)
        case .video(let url, let thumbnail): try addVideo(at: url, thumbnail: thumbnail)
        }
    }

    /// Mette il video esportato dall'editor al posto di quello di prima. Restituisce la posizione,
    /// o `nil` se nel frattempo è stato eliminato: in quel caso il risultato si butta.
    func replaceVideo(id: String, with url: URL, thumbnail: UIImage) throws -> Int? {
        guard let index = index(of: id) else {
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        let oldURL = items[index].videoURL(in: documentsURL)
        var newItems = items
        newItems[index] = try makeVideoItem(url: url, thumbnail: thumbnail, originalIdentifier: id)
        try commit(newItems)

        if let oldURL = oldURL, oldURL.lastPathComponent != newItems[index].videoPath {
            try? FileManager.default.removeItem(at: oldURL)
        }
        return index
    }

    private func makeVideoItem(url: URL, thumbnail: UIImage, originalIdentifier: String?) throws -> GalleryItem {
        // Il file già nell'app si usa così com'è; solo quelli esterni vanno copiati
        var videoPath = url.lastPathComponent
        if !GalleryStorage.isStored(url, documentsURL: documentsURL) {
            videoPath = "video_\(UUID().uuidString).\(url.pathExtension.isEmpty ? "mp4" : url.pathExtension)"
            try FileManager.default.copyItem(at: url, to: documentsURL.appendingPathComponent(videoPath))
        }
        let thumbnailPath = UUID().uuidString + "_thumb.jpg"
        guard let data = thumbnail.jpegData(compressionQuality: 0.8) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: documentsURL.appendingPathComponent(thumbnailPath), options: .atomic)

        // Una durata non numerica farebbe fallire il salvataggio dell'intero indice
        let seconds = CMTimeGetSeconds(AVAsset(url: url).duration)
        return GalleryItem(imagePath: thumbnailPath, aspectRatio: GalleryItem.aspectRatio(of: thumbnail.size),
                           originalIdentifier: originalIdentifier, mediaType: .video, videoPath: videoPath,
                           duration: seconds.isFinite ? seconds : nil, isModified: originalIdentifier != nil)
    }

    /// Riaggiunge i video girati con moya, o recuperati da un indice rovinato, che non sono in elenco.
    /// `onAdded` arriva sul main thread dopo ogni video aggiunto.
    func addMissingVideos(onAdded: @escaping () -> Void) {
        let folder = documentsURL.appendingPathComponent("Videos")
        let shot = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey],
                                                                 options: .skipsHiddenFiles)) ?? []
        for url in shot + recoveredVideos where !containsVideo(named: url.lastPathComponent) {
            let generator = AVAssetImageGenerator(asset: AVAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 300, height: 300)
            let time = NSValue(time: CMTime(seconds: 1, preferredTimescale: 60))
            generator.generateCGImagesAsynchronously(forTimes: [time]) { [weak self] _, image, _, _, _ in
                // Il generatore va tenuto in vita fino alla risposta
                _ = generator
                guard let image = image else { return }
                DispatchQueue.main.async {
                    guard let self = self, !self.containsVideo(named: url.lastPathComponent) else { return }
                    do {
                        try self.insertMissingVideo(at: url, thumbnail: UIImage(cgImage: image))
                        onAdded()
                    } catch {
                        camLog("❌ Video non riaggiunto alla galleria: \(error)")
                    }
                }
            }
        }
    }

    private func containsVideo(named name: String) -> Bool {
        items.contains { $0.videoPath == name }
    }

    /// Tra i video l'ordine è dal più recente: va prima del primo video più vecchio, altrimenti in fondo.
    private func insertMissingVideo(at url: URL, thumbnail: UIImage) throws {
        let date = Self.creationDate(of: url)
        let position = items.firstIndex { item in
            guard let other = item.videoURL(in: documentsURL) else { return false }
            return Self.creationDate(of: other) < date
        } ?? items.endIndex
        var newItems = items
        newItems.insert(try makeVideoItem(url: url, thumbnail: thumbnail, originalIdentifier: nil), at: position)
        try commit(newItems)
    }

    private static func creationDate(of url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
    }

    // MARK: - Eliminazione e spazio

    /// Toglie le voci dalla galleria e cancella tutti i loro file.
    func delete(ids: Set<String>) throws {
        let removed = items.filter { ids.contains($0.stableID) }
        try commit(items.filter { !ids.contains($0.stableID) })
        for item in removed {
            GalleryStorage.deleteFiles(of: item, documentsURL: documentsURL)
            thumbnails.invalidate(path: item.imagePath)
            // Anche le modifiche salvate (edit_<id>.json e la vecchia voce in UserDefaults)
            if let id = item.originalIdentifier { PhotoEditStore.delete(identifier: id, directory: documentsURL) }
        }
    }

    /// Cancella foto, video e miniature che nessuna voce usa. Restituisce i byte liberati.
    @discardableResult
    func removeOrphans() -> Int64 {
        let data = defaults.data(forKey: GalleryIndex.userDefaultsKey)
        guard let entries = GalleryIndex.completeEntries(from: data) else { return 0 }
        thumbnails.removeOrphans(keeping: Set(entries.map(\.imagePath)))
        return GalleryStorage.removeOrphans(indexData: data, documentsURL: documentsURL)
    }

    /// Ricomprime le foto. Restituisce i byte liberati.
    func recompressPhotos() -> Int64 {
        GalleryStorage.recompressPhotos(indexData: defaults.data(forKey: GalleryIndex.userDefaultsKey),
                                        documentsURL: documentsURL)
    }

    /// Byte occupati dalle foto in `Documents`.
    func photosSize() -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: documentsURL, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.filter { $0.pathExtension.lowercased() == "jpg" }
            .reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
    }
}
