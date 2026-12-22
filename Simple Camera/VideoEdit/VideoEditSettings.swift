import Foundation

/// Le modifiche salvate di un video, per riaprirlo com'era. I nomi dei campi sono quelli del JSON già
/// scritto dalle versioni precedenti: non vanno cambiati.
struct VideoEditSettings: Codable {
    private let filterIndex: Int
    /// Id del filtro: l'indice cambia se si aggiungono o riordinano filtri (assente nei salvataggi vecchi)
    private let filterName: String?
    private let brightness: CGFloat
    private let contrast: CGFloat
    private let saturation: CGFloat
    private let exposure: CGFloat
    private let highlights: CGFloat
    private let shadows: CGFloat
    private let temperature: CGFloat
    private let tint: CGFloat
    private let blurIntensity: CGFloat?
    private let filmGrainIntensity: CGFloat
    private let filmGrainSize: CGFloat
    // Non più usati, ma le versioni precedenti li pretendono per leggere il JSON
    private let gamma: CGFloat
    private let filterFade: CGFloat
    private let grainType: String
    private let grainIntensity: CGFloat

    init(_ parameters: VideoEditParameters) {
        filterIndex = parameters.filterName.flatMap { FilterManager.shared.filterIndex(for: $0) } ?? 0
        filterName = parameters.filterName
        brightness = parameters.brightness
        contrast = parameters.contrast
        saturation = parameters.saturation
        exposure = parameters.exposure
        highlights = parameters.highlights
        shadows = parameters.shadows
        temperature = parameters.temperature
        tint = parameters.tint
        blurIntensity = parameters.blurIntensity
        filmGrainIntensity = parameters.filmGrainIntensity
        filmGrainSize = parameters.filmGrainSize
        gamma = 1
        filterFade = 0
        grainType = "none"
        grainIntensity = 0
    }

    var parameters: VideoEditParameters {
        let manager = FilterManager.shared
        // `filterIndex(for:)` porta i filtri tolti dal catalogo a quello che li sostituisce
        let index = filterName.flatMap { manager.filterIndex(for: $0) } ?? filterIndex
        return VideoEditParameters(
            filterName: index > 0 ? manager.filterName(at: index) : nil,
            brightness: brightness,
            contrast: contrast,
            saturation: saturation,
            blurIntensity: blurIntensity ?? 0,
            exposure: exposure,
            shadows: shadows,
            highlights: highlights,
            temperature: temperature,
            tint: tint,
            filmGrainIntensity: filmGrainIntensity,
            // Il vecchio valore predefinito, 1, valeva già come la grana più fine
            filmGrainSize: min(filmGrainSize, FilmGrain.defaultSize)
        )
    }

    // MARK: - UserDefaults

    private static func key(for identifier: String) -> String { "video_settings_\(identifier)" }

    static func load(for identifier: String) -> VideoEditParameters? {
        guard let data = UserDefaults.standard.data(forKey: key(for: identifier)) else { return nil }
        do {
            return try JSONDecoder().decode(VideoEditSettings.self, from: data).parameters
        } catch {
            camLog("❌ Impostazioni del video illeggibili: \(error)")
            return nil
        }
    }

    static func save(_ parameters: VideoEditParameters, for identifier: String) {
        guard let data = try? JSONEncoder().encode(VideoEditSettings(parameters)) else { return }
        UserDefaults.standard.set(data, forKey: key(for: identifier))
    }
}
