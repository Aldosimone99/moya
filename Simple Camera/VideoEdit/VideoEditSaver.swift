import AVFoundation
import UIKit

/// Salva il video modificato dopo la chiusura dell'editor. Avanzamento ed esito li mostra la Home,
/// avvisata con `VideoSaveStarted` e `VideoSaveCompleted`.
struct VideoEditSaver {
    let asset: AVAsset
    let identifier: String?
    let parameters: VideoEditParameters
    /// Sostituisce il video in galleria; `true` se la voce c'era ancora.
    let replace: ((URL, UIImage) -> Bool)?

    private static var documentsURL: URL { GalleryStorage.documentsURL }

    /// Il video di partenza: si modifica sempre quello, mai un file già filtrato.
    private static func originalURL(for identifier: String) -> URL {
        documentsURL.appendingPathComponent("original_video_\(identifier).mp4")
    }

    static func storedOriginal(for identifier: String?) -> AVAsset? {
        guard let identifier else { return nil }
        let url = originalURL(for: identifier)
        return FileManager.default.fileExists(atPath: url.path) ? AVURLAsset(url: url) : nil
    }

    func start() {
        let sourceURL = (asset as? AVURLAsset)?.url
        notify("VideoSaveStarted")

        if parameters.isNeutral, let sourceURL {
            // Nessuna modifica: torna il file originale, senza ricodificarlo
            let fileExtension = sourceURL.pathExtension.isEmpty ? "mov" : sourceURL.pathExtension
            let outputURL = Self.documentsURL.appendingPathComponent("elegant_original_\(UUID().uuidString).\(fileExtension)")
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result {
                    try keepOriginal(sourceURL)
                    try FileManager.default.copyItem(at: sourceURL, to: outputURL)
                    return outputURL
                }
                DispatchQueue.main.async { finish(result) }
            }
            return
        }

        do {
            if let sourceURL { try keepOriginal(sourceURL) }
        } catch {
            // Senza originale il video di partenza andrebbe perso alla sostituzione: meglio non toccarlo
            finish(.failure(error))
            return
        }
        // In galleria arriva solo il file completo: se l'app viene chiusa a metà, i pezzi restano tra i temporanei
        let name = "elegant_filtered_\(UUID().uuidString).mp4"
        let temporaryURL = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        VideoEditExporter.export(asset, parameters: parameters, to: temporaryURL) { result in
            finish(result.flatMap { url in
                Result {
                    let outputURL = Self.documentsURL.appendingPathComponent(name)
                    try FileManager.default.moveItem(at: url, to: outputURL)
                    return outputURL
                }
            })
        }
    }

    private func keepOriginal(_ sourceURL: URL) throws {
        guard let identifier else { return }
        let url = Self.originalURL(for: identifier)
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.copyItem(at: sourceURL, to: url)
    }

    /// Le impostazioni si salvano solo a video sostituito: annullando, o se l'esportazione fallisce,
    /// restano quelle che corrispondono al file in galleria.
    private func finish(_ result: Result<URL, Error>) {
        var success = false
        switch result {
        case .success(let url):
            if let thumbnail = Self.thumbnail(of: url) {
                success = true
                if replace?(url, thumbnail) == true, let identifier {
                    VideoEditSettings.save(parameters, for: identifier)
                }
            } else {
                try? FileManager.default.removeItem(at: url)
            }
        case .failure(let error):
            camLog("❌ Video non salvato: \(error)")
        }
        notify("VideoSaveCompleted", ["success": success])
    }

    private func notify(_ name: String, _ info: [String: Any] = [:]) {
        var userInfo = info
        userInfo["identifier"] = identifier
        NotificationCenter.default.post(name: .init(name), object: nil, userInfo: userInfo)
    }

    private static func thumbnail(of url: URL) -> UIImage? {
        let asset = AVAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        return (try? generator.copyCGImage(at: asset.representativeTime, actualTime: nil)).map { UIImage(cgImage: $0) }
    }
}

extension AVAsset {
    /// Un fotogramma per le miniature: dopo un secondo, o a metà dei video più corti.
    var representativeTime: CMTime {
        let seconds = CMTimeGetSeconds(duration)
        return CMTime(seconds: seconds.isFinite ? min(1, seconds / 2) : 0, preferredTimescale: 600)
    }
}
