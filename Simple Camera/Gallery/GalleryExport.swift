import ImageIO
import Photos

/// Uscita dalla galleria: salvataggio nel rullino e condivisione, sempre dal file e mai ricodificando.
enum GalleryExport {

    struct SaveResult {
        var savedIDs = Set<String>()
        var isDenied = false
    }

    /// Salva nel rullino un elemento alla volta. Restituisce solo ciò che ci è arrivato davvero.
    static func saveToPhotoLibrary(_ items: [GalleryItem]) async -> SaveResult {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return SaveResult(isDenied: true) }

        var result = SaveResult()
        for item in items {
            guard let url = item.isVideo ? item.videoURL() : item.imageURL(),
                  FileManager.default.fileExists(atPath: url.path) else { continue }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetCreationRequest.forAsset().addResource(with: item.isVideo ? .video : .photo, fileURL: url, options: nil)
                }
                result.savedIDs.insert(item.stableID)
            } catch {
                camLog("❌ Non salvato nel rullino: \(error)")
            }
        }
        return result
    }

    /// Il file da condividere: la foto senza la posizione (come fa l'editor), con gli stessi pixel.
    /// `nil` se il file manca o la posizione non si può togliere.
    static func shareableURL(for item: GalleryItem, documentsURL: URL = GalleryStorage.documentsURL) -> URL? {
        if item.isVideo { return item.videoURL(in: documentsURL) }
        let url = item.imageURL(in: documentsURL)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let type = CGImageSourceGetType(source) else { return nil }
        guard properties[kCGImagePropertyGPSDictionary] != nil else { return url }

        let copy = FileManager.default.temporaryDirectory.appendingPathComponent(item.imagePath)
        try? FileManager.default.removeItem(at: copy)
        // I metadati vanno passati: senza, si perdono anche l'orientamento e la data
        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil),
              let destination = CGImageDestinationCreateWithURL(copy as CFURL, type, 1, nil),
              CGImageDestinationCopyImageSource(destination, source, [
                kCGImageDestinationMetadata: metadata,
                kCGImageMetadataShouldExcludeGPS: true
              ] as CFDictionary, nil)
        else { return nil }
        return copy
    }
}
