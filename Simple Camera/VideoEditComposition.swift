import AVFoundation
import CoreGraphics

/// Filtro e regolazioni scelti nell'editor video. `filterName == nil` = "Normale".
struct VideoEditParameters: Equatable {
    var filterName: String?
    var filterIndex = 0
    var brightness: CGFloat = 0
    var contrast: CGFloat = 1
    var saturation: CGFloat = 1
    var blurIntensity: CGFloat = 0
    var exposure: CGFloat = 0
    var shadows: CGFloat = 0
    var highlights: CGFloat = 0
    var temperature: CGFloat = 0
    var tint: CGFloat = 0
    var filmGrainIntensity: CGFloat = 0
    var filmGrainSize: CGFloat = 1

    /// Nessun filtro e nessuna regolazione: il video resta quello originale.
    var isNeutral: Bool {
        filterName == nil && brightness == 0 && contrast == 1 && saturation == 1 && blurIntensity <= 0 &&
            exposure == 0 && shadows == 0 && highlights == 0 && temperature == 0 && tint == 0 &&
            filmGrainIntensity <= 0
    }
}

/// L'unica composizione dell'editor video: la usano sia l'anteprima sia l'esportazione,
/// così il file salvato è quello che si vede.
enum VideoEditComposition {

    /// `nil` se non c'è nulla da applicare o se il file non ha una traccia video.
    static func make(for asset: AVAsset, parameters: VideoEditParameters) -> AVMutableVideoComposition? {
        guard !parameters.isNeutral, let track = asset.tracks(withMediaType: .video).first else { return nil }

        let composition = AVMutableVideoComposition()
        composition.renderSize = renderSize(naturalSize: track.naturalSize, transform: track.preferredTransform)
        // I tempi dei fotogrammi sono quelli del file, anche se variabili come nei video dell'iPhone
        composition.sourceTrackIDForFrameTiming = track.trackID
        composition.frameDuration = frameDuration(fps: track.nominalFrameRate)
        composition.customVideoCompositorClass = VideoFilterCompositor.self
        composition.instructions = [VideoFilterInstruction(
            timeRange: CMTimeRange(start: .zero, duration: asset.duration),
            sourceTrackID: track.trackID,
            videoTransform: track.preferredTransform,
            filterName: parameters.filterName,
            filterIndex: parameters.filterIndex,
            brightness: parameters.brightness,
            contrast: parameters.contrast,
            saturation: parameters.saturation,
            blurIntensity: parameters.blurIntensity,
            exposure: parameters.exposure,
            shadows: parameters.shadows,
            highlights: parameters.highlights,
            temperature: parameters.temperature,
            tint: parameters.tint,
            filmGrainIntensity: parameters.filmGrainIntensity,
            filmGrainSize: parameters.filmGrainSize
        )]
        return composition
    }

    /// Dimensioni del video dritto, con i lati pari richiesti dal codificatore.
    static func renderSize(naturalSize: CGSize, transform: CGAffineTransform) -> CGSize {
        let upright = CGRect(origin: .zero, size: naturalSize).applying(transform)
        func even(_ side: CGFloat) -> CGFloat { max(2, (side.rounded() / 2).rounded(.up) * 2) }
        return CGSize(width: even(upright.width), height: even(upright.height))
    }

    /// Durata di un fotogramma. Il timescale alto serve ai valori non interi: con 1/600 un
    /// video a 30,02 fps diventava a 31,6 e uno a 240 diventava a 300.
    static func frameDuration(fps: Float) -> CMTime {
        let timescale: CMTimeScale = 600_000
        let rate = fps.isFinite && fps > 0 ? Double(fps) : 30
        return CMTime(value: CMTimeValue((Double(timescale) / rate).rounded()), timescale: timescale)
    }
}
