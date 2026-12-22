import Foundation
import ImageIO

/// Una voce dell'indice della galleria (`selectedImagesData` in `UserDefaults`), così com'è salvata.
/// Stessi campi e stesse regole di `HomeViewController.ImageItem`.
struct GalleryIndexEntry: Codable, Equatable {
    enum MediaType: String, Codable { case image, video }

    var imagePath: String
    var aspectRatio: Double
    var originalIdentifier: String?
    var mediaType: MediaType?
    var videoPath: String?
    var duration: Double?
    var isModified: Bool?

    var isVideo: Bool { mediaType == .video }
}

/// Lettura dell'indice che non perde foto: una voce rovinata non fa più buttare via le altre.
enum GalleryIndex {
    static let userDefaultsKey = "selectedImagesData"

    struct LoadResult {
        var entries: [GalleryIndexEntry]
        /// `true` se qualcosa non era leggibile e le voci sono state ricostruite: vanno risalvate.
        var wasDamaged: Bool
        /// Video in `Documents` che nessuna voce cita (solo con indice rovinato): vanno riaggiunti.
        var recoveredVideos: [URL]
    }

    /// Tutte le voci, o `nil` se anche una sola non è leggibile. È la condizione per poter
    /// cancellare file: senza un indice completo non si sa cosa è davvero orfano.
    static func completeEntries(from data: Data?) -> [GalleryIndexEntry]? {
        guard let data = data else { return nil }
        return try? JSONDecoder().decode([GalleryIndexEntry].self, from: data)
    }

    static func load(from data: Data?, documentsURL: URL) -> LoadResult {
        if let entries = completeEntries(from: data) {
            return LoadResult(entries: entries, wasDamaged: false, recoveredVideos: [])
        }

        // Voce per voce: quelle buone restano, delle altre si salva quello che si legge
        let objects = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [Any] } ?? []
        var entries = objects.compactMap { entry(from: $0, documentsURL: documentsURL) }

        // Le foto su disco che nessuna voce cita tornano in galleria
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: documentsURL.path)) ?? []).sorted()
        let references = GalleryReferences(entries: entries)
        for name in files where isGalleryPhoto(name) && !references.contains(fileName: name) {
            if let entry = photoEntry(for: name, documentsURL: documentsURL) { entries.append(entry) }
        }
        let videos = files
            .filter { isGalleryVideo($0) && !references.contains(fileName: $0) }
            .map { documentsURL.appendingPathComponent($0) }

        // Primo avvio: niente indice e niente file non è un danno
        let wasDamaged = data != nil || !entries.isEmpty || !videos.isEmpty
        return LoadResult(entries: entries, wasDamaged: wasDamaged, recoveredVideos: videos)
    }

    // MARK: - Recupero

    private static func entry(from object: Any, documentsURL: URL) -> GalleryIndexEntry? {
        guard let json = object as? [String: Any] else { return nil }
        if let data = try? JSONSerialization.data(withJSONObject: json),
           let entry = try? JSONDecoder().decode(GalleryIndexEntry.self, from: data) {
            return entry
        }
        guard let path = json["imagePath"] as? String,
              FileManager.default.fileExists(atPath: documentsURL.appendingPathComponent(path).path)
        else { return nil }
        let original = json["originalIdentifier"] as? String
        let videoPath = json["videoPath"] as? String
        return GalleryIndexEntry(
            imagePath: path,
            aspectRatio: aspectRatio(of: documentsURL.appendingPathComponent(path)) ?? 1,
            originalIdentifier: original,
            mediaType: videoPath == nil ? .image : .video,
            videoPath: videoPath,
            duration: json["duration"] as? Double,
            isModified: original != nil
        )
    }

    private static func photoEntry(for name: String, documentsURL: URL) -> GalleryIndexEntry? {
        guard let ratio = aspectRatio(of: documentsURL.appendingPathComponent(name)) else { return nil }
        // L'editor usa il nome senza estensione come identificatore dell'originale
        let id = (name as NSString).deletingPathExtension
        let wasEdited = ["original_\(id).jpg", "edit_\(id).json"].contains {
            FileManager.default.fileExists(atPath: documentsURL.appendingPathComponent($0).path)
        }
        return GalleryIndexEntry(imagePath: name, aspectRatio: ratio, originalIdentifier: wasEdited ? id : nil,
                                 mediaType: .image, videoPath: nil, duration: nil, isModified: wasEdited)
    }

    private static func isGalleryPhoto(_ name: String) -> Bool {
        name.lowercased().hasSuffix(".jpg") && !name.hasPrefix("original_") && !name.hasSuffix("_thumb.jpg")
    }

    /// I video della galleria. Fuori gli originali dell'editor e le copie `<UUID>.mp4` che le
    /// versioni precedenti creavano accanto a ogni video: sarebbero doppioni.
    private static func isGalleryVideo(_ name: String) -> Bool {
        let file = name as NSString
        guard ["mp4", "mov"].contains(file.pathExtension.lowercased()) else { return false }
        return !name.hasPrefix("original_video_") && !name.hasPrefix("temp_")
            && UUID(uuidString: file.deletingPathExtension) == nil
    }

    /// Larghezza / altezza come si vede la foto (orientamento EXIF applicato).
    private static func aspectRatio(of url: URL) -> Double? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width > 0, height > 0 else { return nil }
        let orientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        return orientation >= 5 ? height / width : width / height
    }
}

/// I file che la galleria sta usando.
struct GalleryReferences {
    private(set) var files = Set<String>()
    private var identifiers = Set<String>()

    init(entries: [GalleryIndexEntry]) {
        for entry in entries {
            files.insert(entry.imagePath)
            if let video = entry.videoPath { files.insert(video) }
            // Identificatori con cui gli editor salvano l'originale
            identifiers.insert(entry.imagePath)
            identifiers.insert((entry.imagePath as NSString).deletingPathExtension)
            if let original = entry.originalIdentifier { identifiers.insert(original) }
        }
    }

    func contains(fileName name: String) -> Bool {
        if files.contains(name) { return true }
        // `original_<id>.jpg` e `original_video_<id>.mp4` servono finché c'è la foto o il video
        let base = (name as NSString).deletingPathExtension
        for prefix in ["original_video_", "original_"] where base.hasPrefix(prefix) {
            return identifiers.contains(String(base.dropFirst(prefix.count)))
        }
        return false
    }
}
