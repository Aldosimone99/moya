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

    init?(url: URL) async {
        guard let track = await VideoTrackInfo.load(from: AVURLAsset(url: url)) else { return nil }
        self.url = url
        size = track.uprightSize
        duration = track.duration.seconds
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
        Task.detached(priority: .userInitiated) {
            do {
                let folder = GalleryStorage.documentsURL.appendingPathComponent("Videos")
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let destination = folder.appendingPathComponent("SimpleCameraVideo_\(UUID().uuidString).mov")

                var video = try await GalleryVideo.load(from: url, maximumSize: CGSize(width: 600, height: 600))
                try FileManager.default.moveItem(at: url, to: destination)
                video.url = destination

                DispatchQueue.main.async { [video] in
                    NotificationCenter.default.post(name: .init("VideoSavedToApp"), object: nil, userInfo: ["video": video])
                    completion(.success(()))
                }
            } catch {
                camLog("❌ Video non salvato nell'app: \(error)")
                DispatchQueue.main.async { completion(.failure(.failed)) }
            }
        }
    }
}
