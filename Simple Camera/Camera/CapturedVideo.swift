import AVFoundation
import Photos
import UIKit

/// Un video appena registrato, ancora nella cartella temporanea.
struct CapturedVideo {
    enum Destination { case photoLibrary, app }

    enum SaveError: Error { case denied, failed }

    let url: URL
    let size: CGSize
    let duration: TimeInterval

    init?(url: URL) {
        let asset = AVAsset(url: url)
        guard let track = asset.tracks(withMediaType: .video).first else { return nil }
        self.url = url
        let size = track.naturalSize.applying(track.preferredTransform)
        self.size = CGSize(width: abs(size.width), height: abs(size.height))
        duration = CMTimeGetSeconds(asset.duration)
    }

    static func newTemporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("video_\(UUID().uuidString).mov")
    }

    func discard() { try? FileManager.default.removeItem(at: url) }

    /// Salva e, se è andata bene, toglie il file temporaneo. Risponde sul main.
    func save(to destination: Destination, completion: @escaping (Result<Void, SaveError>) -> Void) {
        switch destination {
        case .photoLibrary: saveToPhotoLibrary(completion: completion)
        case .app: saveToApp(completion: completion)
        }
    }

    private func saveToPhotoLibrary(completion: @escaping (Result<Void, SaveError>) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                return DispatchQueue.main.async { completion(.failure(.denied)) }
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }, completionHandler: { success, error in
                if let error { camLog("❌ Video non salvato nel rullino: \(error)") }
                if success { discard() }
                DispatchQueue.main.async { completion(success ? .success(()) : .failure(.failed)) }
            })
        }
    }

    /// Sposta il file tra i video dell'app e avvisa la Home, che lo aggiunge alla galleria.
    private func saveToApp(completion: @escaping (Result<Void, SaveError>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let folder = GalleryStorage.documentsURL.appendingPathComponent("Videos")
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let destination = folder.appendingPathComponent("SimpleCameraVideo_\(UUID().uuidString).mov")

                let asset = AVAsset(url: url)
                let generator = AVAssetImageGenerator(asset: asset)
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 600, height: 600)
                let thumbnail = UIImage(cgImage: try generator.copyCGImage(at: asset.representativeTime, actualTime: nil))
                try FileManager.default.moveItem(at: url, to: destination)

                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .init("VideoSavedToApp"), object: nil,
                                                    userInfo: ["videoURL": destination, "thumbnail": thumbnail])
                    completion(.success(()))
                }
            } catch {
                camLog("❌ Video non salvato nell'app: \(error)")
                DispatchQueue.main.async { completion(.failure(.failed)) }
            }
        }
    }
}
