import AVFoundation
import UIKit

/// Un video pronto per la galleria: ciò che va letto dal file (con attesa) è già stato letto,
/// così `GalleryStore` cambia elenco e indice in un colpo solo.
struct GalleryVideo {
    var url: URL
    let thumbnail: UIImage
    /// `nil` se non è un numero: farebbe fallire il salvataggio dell'intero indice.
    let duration: TimeInterval?

    static func load(from url: URL, thumbnailAt time: CMTime? = nil, maximumSize: CGSize = .zero) async throws -> GalleryVideo {
        let asset = AVURLAsset(url: url)
        let thumbnail = try await asset.frame(at: time, maximumSize: maximumSize)
        let seconds = try? await asset.load(.duration).seconds
        return GalleryVideo(url: url, thumbnail: thumbnail, duration: seconds.flatMap { $0.isFinite ? $0 : nil })
    }
}

extension AVAsset {
    /// Un fotogramma dritto. Senza `time` è quello delle miniature: dopo un secondo, o a metà dei video più corti.
    func frame(at time: CMTime? = nil, maximumSize: CGSize = .zero) async throws -> UIImage {
        let generator = AVAssetImageGenerator(asset: self)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = maximumSize
        var frameTime = time ?? .zero
        if time == nil, let seconds = try? await load(.duration).seconds, seconds.isFinite {
            frameTime = CMTime(seconds: min(1, seconds / 2), preferredTimescale: 600)
        }
        return UIImage(cgImage: try await generator.image(at: frameTime).image)
    }
}
