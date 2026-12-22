import UIKit
import AVFoundation

/// Helper extension per semplificare l'integrazione del VideoEditViewController
extension UIViewController {
    
    /// Presenta il VideoEditViewController per editare un video
    /// - Parameters:
    ///   - videoAsset: L'asset video da editare
    ///   - identifier: Identificatore opzionale per salvare/caricare modifiche
    ///   - completion: Callback chiamato quando l'editing è completato
    func presentVideoEditor(
        with videoAsset: AVAsset,
        identifier: String? = nil,
        completion: ((URL, UIImage) -> Bool)? = nil
    ) {
        let videoEditVC = VideoEditViewController(videoAsset: videoAsset, identifier: identifier)
        
        // Configura callback
        videoEditVC.onVideoEdited = completion
        
        // Presenta in modalità full screen per migliore esperienza
        videoEditVC.modalPresentationStyle = .fullScreen
        videoEditVC.modalTransitionStyle = .crossDissolve
        
        present(videoEditVC, animated: true)
    }
    
    /// Presenta il VideoEditViewController per editare un video da URL
    /// - Parameters:
    ///   - videoURL: URL del video da editare
    ///   - identifier: Identificatore opzionale per salvare/caricare modifiche
    ///   - completion: Callback chiamato quando l'editing è completato
    func presentVideoEditor(
        with videoURL: URL,
        identifier: String? = nil,
        completion: ((URL, UIImage) -> Bool)? = nil
    ) {
        let videoAsset = AVAsset(url: videoURL)
        presentVideoEditor(with: videoAsset, identifier: identifier, completion: completion)
    }
}

/// Helper per gestire i video editati
class VideoEditingHelper {
    
    /// Salva un video editato nella directory documenti
    /// - Parameters:
    ///   - sourceURL: URL del video editato
    ///   - identifier: Identificatore per il nome file
    /// - Returns: URL del video salvato
    static func saveEditedVideo(from sourceURL: URL, with identifier: String) -> URL? {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let destinationURL = documentsPath.appendingPathComponent("edited_\(identifier).mp4")
        
        do {
            // Rimuovi file esistente se presente
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            
            // Copia il nuovo file
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            print("✅ Video salvato in: \(destinationURL)")
            return destinationURL
        } catch {
            print("❌ Errore salvando video: \(error)")
            return nil
        }
    }
    
    /// Pulisce i video temporanei dalla directory documenti
    static func cleanupTemporaryVideos() {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        
        do {
            let files = try FileManager.default.contentsOfDirectory(at: documentsPath, includingPropertiesForKeys: nil)
            
            for file in files {
                if file.pathExtension == "mp4" && file.lastPathComponent.contains("edited_video_") {
                    try FileManager.default.removeItem(at: file)
                    print("🗑️ Rimosso video temporaneo: \(file.lastPathComponent)")
                }
            }
        } catch {
            print("❌ Errore durante pulizia video temporanei: \(error)")
        }
    }
    
    /// Converte un video asset in thumbnail per preview
    /// - Parameters:
    ///   - asset: Asset video
    ///   - time: Tempo da cui estrarre il thumbnail (default: 1 secondo)
    /// - Returns: UIImage thumbnail o nil se fallisce
    static func generateThumbnail(from asset: AVAsset, at time: CMTime = CMTime(seconds: 1, preferredTimescale: 600)) -> UIImage? {
        let imageGenerator = AVAssetImageGenerator(asset: asset)
        imageGenerator.appliesPreferredTrackTransform = true
        imageGenerator.apertureMode = .encodedPixels
        
        do {
            let cgImage = try imageGenerator.copyCGImage(at: time, actualTime: nil)
            return UIImage(cgImage: cgImage)
        } catch {
            print("❌ Errore generando thumbnail: \(error)")
            return nil
        }
    }
    
    /// Verifica se un asset è un video supportato
    /// - Parameter asset: Asset da verificare
    /// - Returns: true se è un video supportato
    static func isVideoAssetSupported(_ asset: AVAsset) -> Bool {
        guard let track = asset.tracks(withMediaType: .video).first else {
            return false
        }
        
        // Verifica durata minima (almeno 0.1 secondi)
        let duration = asset.duration
        guard duration.isValid && CMTimeGetSeconds(duration) >= 0.1 else {
            return false
        }
        
        // Verifica risoluzione minima (almeno 100x100)
        let naturalSize = track.naturalSize
        guard naturalSize.width >= 100 && naturalSize.height >= 100 else {
            return false
        }
        
        return true
    }
}

/// Extension per AVAsset con helper per video editing
extension AVAsset {
    
    /// Durata del video in secondi
    var durationInSeconds: Double {
        return duration.isValid ? CMTimeGetSeconds(duration) : 0.0
    }
    
    /// Risoluzione del video
    var videoSize: CGSize {
        guard let track = tracks(withMediaType: .video).first else {
            return .zero
        }
        
        let naturalSize = track.naturalSize
        let transform = track.preferredTransform
        
        // Applica transform per ottenere la dimensione corretta
        let videoSize = naturalSize.applying(transform)
        return CGSize(width: abs(videoSize.width), height: abs(videoSize.height))
    }
    
    /// Frame rate del video
    var frameRate: Float {
        guard let track = tracks(withMediaType: .video).first else {
            return 0.0
        }
        
        return track.nominalFrameRate
    }
    
    /// Verifica se il video è in orientamento portrait
    var isPortrait: Bool {
        let size = videoSize
        return size.height > size.width
    }
}

/// Helper per debug e logging del video editing
class VideoEditingLogger {
    
    static func logVideoInfo(_ asset: AVAsset, title: String = "Video Info") {
        print("📹 \(title):")
        print("   Duration: \(String(format: "%.2f", asset.durationInSeconds))s")
        print("   Size: \(asset.videoSize)")
        print("   Frame Rate: \(asset.frameRate) fps")
        print("   Portrait: \(asset.isPortrait)")
        print("   Tracks: \(asset.tracks.count)")
        
        for track in asset.tracks {
            print("   - Track: \(track.mediaType.rawValue)")
        }
    }
    
    static func logExportProgress(_ progress: Float) {
        let percentage = Int(progress * 100)
        let progressBar = String(repeating: "█", count: percentage / 5) + String(repeating: "░", count: 20 - percentage / 5)
        print("📤 Export: [\(progressBar)] \(percentage)%")
    }
}