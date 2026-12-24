import AVFoundation

/// I dati della traccia video che servono a comporre e a mostrare un video, letti una volta sola.
struct VideoTrackInfo {
    let trackID: CMPersistentTrackID
    let naturalSize: CGSize
    let transform: CGAffineTransform
    let frameRate: Float
    /// Durata dell'intero file
    let duration: CMTime

    /// Dimensioni del video dritto
    var uprightSize: CGSize {
        let size = naturalSize.applying(transform)
        return CGSize(width: abs(size.width), height: abs(size.height))
    }

    /// `nil` se il file non si legge o non ha una traccia video.
    static func load(from asset: AVAsset) async -> VideoTrackInfo? {
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let (size, transform, frameRate) = try? await track.load(.naturalSize, .preferredTransform, .nominalFrameRate),
              let duration = try? await asset.load(.duration) else { return nil }
        return VideoTrackInfo(trackID: track.trackID, naturalSize: size, transform: transform,
                              frameRate: frameRate, duration: duration)
    }
}
