import UIKit

/// Una foto o un video della galleria. È solo un modello: i file li scrive e li cancella `GalleryStore`.
/// Si salva così com'è nell'indice (`GalleryIndex`), quindi i nomi dei campi non vanno cambiati.
struct GalleryItem: Codable, Equatable {
    enum MediaType: String, Codable { case image, video }

    /// Nome del JPEG in `Documents`: la foto, oppure la miniatura del video.
    var imagePath: String
    /// Larghezza / altezza.
    var aspectRatio: Double
    /// Identificatore con cui gli editor salvano l'originale (solo se la voce è stata modificata).
    var originalIdentifier: String?
    var mediaType: MediaType
    var videoPath: String?
    var duration: Double?
    var isModified: Bool

    var isVideo: Bool { mediaType == .video }

    /// Identifica la voce anche se cambia posizione nella griglia. I video modificati cambiano
    /// file ma tengono l'identificatore originale; le foto modificate riscrivono lo stesso file.
    var stableID: String {
        isVideo ? (originalIdentifier ?? imagePath) : imagePath
    }

    /// Identificatore da passare all'editor foto.
    var photoEditIdentifier: String {
        originalIdentifier ?? (imagePath as NSString).deletingPathExtension
    }

    /// Sempre un numero valido: con 0/0 il salvataggio dell'intero indice fallirebbe.
    static func aspectRatio(of size: CGSize) -> Double {
        size.width > 0 && size.height > 0 ? Double(size.width / size.height) : 1
    }

    // MARK: - File

    func imageURL(in documentsURL: URL = GalleryStorage.documentsURL) -> URL {
        documentsURL.appendingPathComponent(imagePath)
    }

    /// Il file del video (in `Videos` o in `Documents`), o `nil` per le foto e se il file non c'è più.
    func videoURL(in documentsURL: URL = GalleryStorage.documentsURL) -> URL? {
        guard let videoPath = videoPath else { return nil }
        return GalleryStorage.videoCandidates(for: videoPath, documentsURL: documentsURL)
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Foto a piena risoluzione (miniatura per i video).
    func loadImage() -> UIImage? {
        UIImage(contentsOfFile: imageURL().path)
    }
}

extension GalleryItem {
    /// Negli indici delle prime versioni ci sono solo percorso e proporzioni.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            imagePath: try values.decode(String.self, forKey: .imagePath),
            aspectRatio: try values.decode(Double.self, forKey: .aspectRatio),
            originalIdentifier: try values.decodeIfPresent(String.self, forKey: .originalIdentifier),
            mediaType: try values.decodeIfPresent(MediaType.self, forKey: .mediaType) ?? .image,
            videoPath: try values.decodeIfPresent(String.self, forKey: .videoPath),
            duration: try values.decodeIfPresent(Double.self, forKey: .duration),
            isModified: try values.decodeIfPresent(Bool.self, forKey: .isModified) ?? false
        )
    }
}
