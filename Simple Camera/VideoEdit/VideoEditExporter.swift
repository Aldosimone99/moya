import AVFoundation
import UIKit

/// Esporta il video modificato. In background iOS non lascia usare GPU e codificatore: se l'app
/// esce a metà, l'esportazione si ferma e riparte da capo quando torna attiva.
/// Va usato dal main thread; resta in vita da solo fino alla fine.
final class VideoEditExporter {
    enum ExportError: Error { case cannotCreateSession, failed }

    private let asset: AVAsset
    private let parameters: VideoEditParameters
    private let outputURL: URL
    private let center: NotificationCenter
    private let completion: (Result<URL, Error>) -> Void

    private var track: VideoTrackInfo?
    /// Il file è stato letto: prima non si può esportare.
    private var isReady = false
    private var session: AVAssetExportSession?
    private var observers: [NSObjectProtocol] = []
    private var isInBackground = false
    /// L'app è uscita durante il tentativo in corso: il suo esito non conta, va rifatto.
    private var wasInterrupted = false

    /// `completion` arriva una volta sola, sul main thread. Se fallisce non resta nessun file.
    static func export(_ asset: AVAsset, parameters: VideoEditParameters, to outputURL: URL,
                       center: NotificationCenter = .default,
                       completion: @escaping (Result<URL, Error>) -> Void) {
        VideoEditExporter(asset: asset, parameters: parameters, outputURL: outputURL,
                          center: center, completion: completion).begin()
    }

    private init(asset: AVAsset, parameters: VideoEditParameters, outputURL: URL,
                 center: NotificationCenter, completion: @escaping (Result<URL, Error>) -> Void) {
        self.asset = asset
        self.parameters = parameters
        self.outputURL = outputURL
        self.center = center
        self.completion = completion
    }

    private func begin() {
        // Le closure tengono in vita l'oggetto finché `finish` non toglie gli osservatori
        observers = [
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
                self.isInBackground = true
                guard let session = self.session else { return }
                self.wasInterrupted = true
                session.cancelExport()
            },
            center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
                self.isInBackground = false
                if self.isReady, self.session == nil { self.start() }
            }
        ]
        Task { @MainActor in
            track = await VideoTrackInfo.load(from: asset)
            isReady = true
            // Se nel frattempo l'app è uscita si parte al rientro
            if !isInBackground { start() }
        }
    }

    private func start() {
        wasInterrupted = false
        try? FileManager.default.removeItem(at: outputURL)

        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            finish(.failure(ExportError.cannotCreateSession))
            return
        }
        if !parameters.isNeutral {
            // Senza composizione uscirebbe il video originale spacciato per modificato
            guard let track, let composition = VideoEditComposition.make(for: track, parameters: parameters) else {
                finish(.failure(ExportError.cannotCreateSession))
                return
            }
            session.videoComposition = composition
        }
        session.outputFileType = .mp4
        session.outputURL = outputURL
        session.canPerformMultiplePassesOverSourceMediaData = true
        self.session = session

        session.exportAsynchronously {
            DispatchQueue.main.async { self.sessionEnded(session) }
        }
    }

    private func sessionEnded(_ session: AVAssetExportSession) {
        self.session = nil
        if wasInterrupted {
            // Se l'app è già tornata si riparte subito, altrimenti al rientro
            if !isInBackground { start() }
            return
        }
        if session.status == .completed {
            finish(.success(outputURL))
        } else {
            finish(.failure(session.error ?? ExportError.failed))
        }
    }

    private func finish(_ result: Result<URL, Error>) {
        observers.forEach(center.removeObserver)
        observers = []
        if case .failure = result { try? FileManager.default.removeItem(at: outputURL) }
        completion(result)
    }
}
