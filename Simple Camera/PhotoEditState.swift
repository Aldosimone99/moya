import UIKit

/// Tutti i parametri modificabili dall'utente nell'editor foto, in un unico valore.
///
/// Sostituisce le ~15 proprietà sparse del view controller: caricamento, salvataggio,
/// reset e "modifiche non salvate" lavorano su questo tipo. Su disco lo scrive `PhotoEditStore`.
struct PhotoEditState: Equatable {
    // Filtro
    /// Id del filtro (`FilterCatalog`); `nil` = nessun filtro
    var filterID: String?
    /// Intensità del filtro, 0…1 (F1)
    var filterIntensity: CGFloat = 1.0
    var filterFade: CGFloat = 0.0

    // Strumenti
    var brightness: CGFloat = 0.0
    var contrast: CGFloat = 1.0
    var saturation: CGFloat = 1.0
    var exposure: CGFloat = 0.0
    var shadows: CGFloat = 0.0
    var highlights: CGFloat = 0.0
    /// Caldo/freddo, −1…1 (0 = invariato)
    var warmth: CGFloat = 0.0
    /// Vignetta dell'utente, 0…1 (si somma a quella del Vintage)
    var vignette: CGFloat = 0.0

    // Effetti
    var blurIntensity: CGFloat = 0.0
    var filmGrainIntensity: CGFloat = 0.0
    var filmGrainSize: CGFloat = CleanGrainConfig.defaultSize

    // Vintage
    var vintageEnabled = false
    /// Look calcolato dall'analisi: dipende dalla foto, non è una scelta dell'utente
    var vintageLook: SmartVintageLook = .neutral

    static let grainSizeRange: ClosedRange<CGFloat> = 0.38...0.75

    init() {}

    /// Ricostruisce lo stato salvato. Un id sconosciuto diventa "nessun filtro". Legge sia le
    /// chiavi `filterAI*` sia le vecchie `smartVintage*`.
    init(filterID: String?, filterIntensity: CGFloat = 1.0, adjustments: [String: Any]?) {
        self.filterID = FilterCatalog.info(for: filterID)?.id
        self.filterIntensity = min(max(filterIntensity, 0), 1)
        guard let a = adjustments else { return }

        func value(_ key: String, _ fallback: CGFloat) -> CGFloat {
            (a[key] as? CGFloat) ?? fallback
        }
        func vintage(_ name: String, _ fallback: CGFloat) -> CGFloat {
            (a["filterAI" + name] as? CGFloat) ?? (a["smartVintage" + name] as? CGFloat) ?? fallback
        }

        brightness = value("brightness", 0.0)
        contrast = value("contrast", 1.0)
        saturation = value("saturation", 1.0)
        exposure = value("exposure", 0.0)
        shadows = value("shadows", 0.0)
        highlights = value("highlights", 0.0)
        warmth = min(max(value("warmth", 0.0), -1), 1)
        vignette = min(max(value("vignette", 0.0), 0), 1)
        filterFade = value("filterFade", 0.0)
        blurIntensity = value("blurIntensity", 0.0)
        filmGrainIntensity = value("filmGrainIntensity", 0.0)
        if let size = a["filmGrainSize"] as? CGFloat {
            filmGrainSize = min(max(size, Self.grainSizeRange.lowerBound), Self.grainSizeRange.upperBound)
        }

        let enabled = (a["filterAIEnabled"] as? Bool) ?? (a["smartVintageEnabled"] as? Bool) ?? false
        vintageEnabled = enabled
        if enabled {
            vintageLook = SmartVintageLook(
                brightness: vintage("Brightness", 0.0),
                contrast: vintage("Contrast", 1.0),
                saturation: vintage("Saturation", 1.0),
                exposure: vintage("Exposure", 0.0),
                shadows: vintage("Shadows", 0.0),
                fade: vintage("Fade", 0.0),
                blackLift: vintage("BlackLift", 0.0),
                coolTint: vintage("CoolTint", 0.0),
                vignetteIntensity: vintage("Vignette", 0.0),
                blurIntensity: vintage("Blur", 0.0),
                filmGrainIntensity: vintage("FilmGrainIntensity", 0.0),
                filmGrainSize: vintage("FilmGrainSize", 1.0)
            )
        }
    }

    /// Nessuna modifica rispetto alla foto originale
    var isIdentity: Bool {
        !hasChanges(from: PhotoEditState())
    }

    /// Differenze di scelte dell'utente (il look Vintage calcolato non conta)
    func hasChanges(from other: PhotoEditState) -> Bool {
        filterID != other.filterID ||
        effectiveFilterIntensity != other.effectiveFilterIntensity ||
        filterFade != other.filterFade ||
        brightness != other.brightness ||
        contrast != other.contrast ||
        saturation != other.saturation ||
        exposure != other.exposure ||
        shadows != other.shadows ||
        highlights != other.highlights ||
        warmth != other.warmth ||
        vignette != other.vignette ||
        blurIntensity != other.blurIntensity ||
        filmGrainIntensity != other.filmGrainIntensity ||
        filmGrainSize != other.filmGrainSize ||
        vintageEnabled != other.vintageEnabled
    }

    /// L'intensità conta solo se c'è un filtro
    var effectiveFilterIntensity: CGFloat {
        filterID == nil ? 1.0 : filterIntensity
    }

    /// Dizionario da salvare (solo valori diversi dal default). `nil` se non c'è nulla.
    /// `includeVintageLook`: salva anche il look analizzato (solo se è già stato calcolato).
    func adjustmentsDictionary(includeVintageLook: Bool) -> [String: Any]? {
        var a: [String: Any] = [:]
        if brightness != 0.0 { a["brightness"] = brightness }
        if contrast != 1.0 { a["contrast"] = contrast }
        if saturation != 1.0 { a["saturation"] = saturation }
        if exposure != 0.0 { a["exposure"] = exposure }
        if shadows != 0.0 { a["shadows"] = shadows }
        if highlights != 0.0 { a["highlights"] = highlights }
        if warmth != 0.0 { a["warmth"] = warmth }
        if vignette > 0.0 { a["vignette"] = vignette }
        if filterFade != 0.0 { a["filterFade"] = filterFade }
        if blurIntensity > 0.0 { a["blurIntensity"] = blurIntensity }
        if filmGrainIntensity > 0.0 { a["filmGrainIntensity"] = filmGrainIntensity }
        if filmGrainSize != CleanGrainConfig.defaultSize { a["filmGrainSize"] = filmGrainSize }

        if vintageEnabled || !isIdentity {
            a["filterAIEnabled"] = vintageEnabled
            a["filterAIIntensity"] = vintageEnabled ? CGFloat(1.0) : CGFloat(0.0)
        }
        if vintageEnabled && includeVintageLook {
            let l = vintageLook
            a["filterAIBrightness"] = l.brightness
            a["filterAIContrast"] = l.contrast
            a["filterAISaturation"] = l.saturation
            a["filterAIExposure"] = l.exposure
            a["filterAIShadows"] = l.shadows
            a["filterAIFade"] = l.fade
            a["filterAIBlackLift"] = l.blackLift
            a["filterAICoolTint"] = l.coolTint
            a["filterAIVignette"] = l.vignetteIntensity
            a["filterAIBlur"] = l.blurIntensity
            a["filterAIFilmGrainIntensity"] = l.filmGrainIntensity
            a["filterAIFilmGrainSize"] = l.filmGrainSize
        }
        return a.isEmpty ? nil : a
    }
}
