import UIKit
import Vision

/// "Rullino automatico": analizza la foto e sceglie il filtro (rullino) più adatto, con una
/// correzione di base e un tocco di pellicola (lift dei neri, vignetta, grana).
///
/// Usa i filtri così come sono (niente modifiche al loro look): li descrive con `FilmCatalog`
/// e verifica i candidati applicandoli a una miniatura della foto.
enum AutoRoll {

    // MARK: - Profilo della scena

    enum Subject: String, CaseIterable {
        case portrait, night, sea, snow, sunset, food, city, nature, landscape
    }

    struct SceneProfile: Equatable {
        var stats: FilmLookMetrics.Stats
        /// Area del volto più grande rispetto all'immagine (0…1). Solo il più grande: una via
        /// con tanti passanti piccoli non è un ritratto.
        var faceCoverage: Double = 0
        /// Soggetti riconosciuti (Vision on-device). Vuoto se la classificazione non è disponibile.
        var subjects: Set<Subject> = []

        var isPortrait: Bool { faceCoverage > 0.02 || subjects.contains(.portrait) }
        var isLowLight: Bool { stats.p50 < 0.22 || subjects.contains(.night) }
        var keepsBlue: Bool { subjects.contains(.sea) || subjects.contains(.snow) }
    }

    /// Lato della miniatura usata per le statistiche
    static let analysisSide: CGFloat = 256

    /// Analizza la foto (da chiamare fuori dal main thread: Vision può richiedere centinaia di ms).
    static func analyze(_ image: UIImage, useVision: Bool = true) -> SceneProfile {
        let thumb = thumbnail(image, side: analysisSide)
        let stats = FilmLookMetrics.Pixels(thumb).map(FilmLookMetrics.stats) ?? .init()
        var profile = SceneProfile(stats: stats)
        guard useVision, let cg = thumb.cgImage else { return profile }

        let handler = VNImageRequestHandler(cgImage: cg, orientation: .up)
        let faces = VNDetectFaceRectanglesRequest()
        let classify = VNClassifyImageRequest()
        try? handler.perform([faces, classify])
        profile.faceCoverage = (faces.results ?? []).map { Double($0.boundingBox.width * $0.boundingBox.height) }.max() ?? 0
        let labels = (classify.results ?? []).filter { $0.confidence > 0.3 }.map { $0.identifier.lowercased() }
        profile.subjects = subjects(from: labels)
        return profile
    }

    /// Etichette di `VNClassifyImageRequest` → soggetti
    static func subjects(from labels: [String]) -> Set<Subject> {
        let map: [(Subject, [String])] = [
            // Solo etichette di ritratto: "people", "person", "adult" escono anche per una via con
            // passanti (il ritratto vero lo dicono i volti, vedi `faceCoverage`)
            (.portrait, ["portrait", "selfie"]),
            (.night, ["night", "dark", "fireworks", "concert"]),
            (.sea, ["beach", "sea", "ocean", "shore", "lake", "underwater", "pool"]),
            (.snow, ["snow", "ice", "ski", "glacier", "winter"]),
            (.sunset, ["sunset", "sunrise", "dusk"]),
            (.food, ["food", "dish", "meal", "dessert", "fruit", "drink", "coffee", "cake"]),
            (.city, ["city", "building", "street", "architecture", "skyscraper", "urban", "bridge"]),
            (.nature, ["plant", "tree", "forest", "foliage", "grass", "flower", "garden", "jungle"]),
            (.landscape, ["mountain", "landscape", "waterfall", "canyon", "valley", "hill", "desert", "sky", "cloud"]),
        ]
        var result = Set<Subject>()
        for label in labels {
            // Parole intere ("food_dessert" → food, dessert): con `contains` "street" faceva "tree"
            let tokens = Set(label.split(whereSeparator: { !$0.isLetter }).map(String.init))
            for (subject, words) in map where words.contains(where: tokens.contains) {
                result.insert(subject)
            }
        }
        return result
    }

    // MARK: - Scelta

    struct Candidate: Equatable {
        /// Id del filtro (`FilterCatalog`)
        let filterID: String
        let score: Double
    }

    /// Ordine del catalogo, per spareggiare i punteggi uguali in modo stabile
    private static let catalogOrder: [String: Int] =
        Dictionary(uniqueKeysWithValues: FilmCatalog.entries.enumerated().map { ($1.name, $0) })

    private static func ranks(_ a: Candidate, before b: Candidate) -> Bool {
        a.score != b.score ? a.score > b.score : (catalogOrder[a.filterID] ?? 0) < (catalogOrder[b.filterID] ?? 0)
    }

    /// Obiettivi "pellicola" del risultato
    private static let targetWarmth = 0.035
    private static let targetRange = 0.78
    private static let targetColorfulness = 0.30
    private static let targetMidtone = 0.47

    /// Punteggio di compatibilità (più alto = meglio) a partire dal risultato previsto o misurato.
    static func score(result: FilmLookMetrics.Stats, traits: FilmTraits, profile: SceneProfile,
                      clipping: Double = 0, neutralDrift: Double = 0) -> Double {
        var score = 0.0
        let warmthTarget = profile.keepsBlue ? min(targetWarmth, profile.stats.warmth) : targetWarmth
        score -= abs(result.warmth - warmthTarget) * 5
        score -= abs(result.tint) * 4
        score -= abs(result.dynamicRange - targetRange) * 2
        score -= abs(result.colorfulness - targetColorfulness) * 2.5
        score -= abs(result.p50 - targetMidtone) * 1.0
        score -= clipping * 6
        // Nebbia, nuvole, neve, muri bianchi che prendono una dominante (es. viola)
        score -= max(0, neutralDrift - 0.03) * 12

        let isMono = traits.monochrome || traits.saturation < 0.15
        if isMono {
            // Bianco e nero solo per scene senza colore (Hasler: < 15/255)
            score += profile.stats.colorfulness < 0.06 ? 0.15 : -1.5
        }
        if profile.isPortrait { score -= traits.skinShift * 5 }
        if profile.isLowLight { score += min(traits.grain, 0.012) * 10 }
        return score
    }

    /// Risultato previsto applicando un filtro, dalla misura sulla tavola di prova.
    static func predicted(_ s: FilmLookMetrics.Stats, _ t: FilmTraits) -> FilmLookMetrics.Stats {
        var r = s
        r.warmth = s.warmth + t.warmth
        r.tint = s.tint + t.tint
        let mid = (s.p5 + s.p95) / 2
        r.p5 = mid - (mid - s.p5) * t.contrast + t.brightness
        r.p95 = mid + (s.p95 - mid) * t.contrast + t.brightness
        r.p50 = s.p50 + t.brightness
        r.colorfulness = s.colorfulness * t.saturation
        return r
    }

    /// Filtri esclusi dalla scelta (contrasto quasi nullo). Ilford HP5 risultava a contrasto 0
    /// solo per la vignetta nera sulla tavola di prova, corretta il 20/12/2026: ora può uscire.
    static func isUsable(_ t: FilmTraits) -> Bool { t.contrast > 0.3 }

    /// Classifica i filtri per la scena: prima con le regole (catalogo), poi verificando i migliori
    /// sulla miniatura vera. Restituisce fino a `count` candidati di famiglie diverse.
    static func recommend(
        for profile: SceneProfile,
        thumbnail: UIImage?,
        count: Int = 3,
        verify: Int = 6,
        applyFilter: (String, UIImage) -> UIImage? = { FilterManager.shared.applyFilter(named: $0, to: $1) }
    ) -> [Candidate] {
        let ranked = FilmCatalog.entries
            .filter { isUsable($0.traits) && FilterCatalog.info(for: $0.name) != nil }
            .map { Candidate(filterID: $0.name,
                             score: score(result: predicted(profile.stats, $0.traits), traits: $0.traits, profile: profile)) }
            .sorted(by: ranks)

        var checked = Array(ranked.prefix(verify))
        if let thumbnail, let input = FilmLookMetrics.Pixels(thumbnail) {
            let inputClipping = clipping(input)
            checked = checked.map { c in
                guard let traits = FilmCatalog.traits(for: c.filterID),
                      let out = applyFilter(c.filterID, thumbnail),
                      let px = FilmLookMetrics.Pixels(out, size: CGSize(width: input.width, height: input.height)) else { return c }
                let measured = FilmLookMetrics.stats(px)
                let extraClipping = max(0, clipping(px) - inputClipping)
                return Candidate(filterID: c.filterID,
                                 score: score(result: measured, traits: traits, profile: profile,
                                              clipping: extraClipping, neutralDrift: neutralDrift(from: input, to: px)))
            }
            .sorted(by: ranks)
        }

        // Alternative di famiglie diverse, poi le altre
        var result: [Candidate] = []
        var families = Set<String>()
        for c in checked + ranked.dropFirst(verify) where result.count < count {
            let f = FilterCatalog.info(for: c.filterID)?.category.rawValue ?? "base"
            if families.insert(f).inserted { result.append(c) }
        }
        return result
    }

    /// Quanto si colorano le zone quasi grigie della foto (media della croma acquisita,
    /// al netto di uno spostamento caldo/freddo uniforme che è il carattere voluto del rullino).
    static func neutralDrift(from input: FilmLookMetrics.Pixels, to output: FilmLookMetrics.Pixels) -> Double {
        guard input.width == output.width, input.height == output.height else { return 0 }
        var warm = 0.0, green = 0.0, n = 0.0
        var i = 0
        let a = input.data, b = output.data
        while i < a.count {
            let r0 = Double(a[i]) / 255, g0 = Double(a[i + 1]) / 255, b0 = Double(a[i + 2]) / 255
            let l = FilmLookMetrics.luma(r0, g0, b0)
            if FilmLookMetrics.chroma(r0, g0, b0) < 0.08 && l > 0.2 && l < 0.97 {
                let r1 = Double(b[i]) / 255, g1 = Double(b[i + 1]) / 255, b1 = Double(b[i + 2]) / 255
                warm += (r1 - b1) - (r0 - b0)
                green += (g1 - 0.5 * (r1 + b1)) - (g0 - 0.5 * (r0 + b0))
                n += 1
            }
            i += 4
        }
        // Troppo pochi neutri: la misura non dice nulla
        guard n > Double(input.width * input.height) * 0.03 else { return 0 }
        warm /= n; green /= n
        // Il verde/magenta conta pieno; il caldo solo oltre una dose da pellicola
        return sqrt(green * green * 4 + pow(max(0, abs(warm) - 0.06), 2))
    }

    /// Frazione di pixel bruciati o chiusi
    static func clipping(_ px: FilmLookMetrics.Pixels) -> Double {
        var clipped = 0.0, n = 0.0
        px.forEach { r, g, b in
            let l = FilmLookMetrics.luma(r, g, b)
            if l > 0.985 || l < 0.012 { clipped += 1 }
            n += 1
        }
        return n > 0 ? clipped / n : 0
    }

    // MARK: - Ricetta

    /// Correzione di base e tocco di pellicola. Dipende solo dalla foto (non dal filtro scelto),
    /// così riaprendo la foto si ottiene lo stesso risultato.
    static func look(for profile: SceneProfile) -> SmartVintageLook {
        let s = profile.stats
        // Esposizione: porta i mezzitoni verso ~0,47, con prudenza
        let ev = s.p50 > 0.01 ? log2(targetMidtone / s.p50) * 0.45 : 0
        let exposure = max(-0.35, min(0.35, ev))
        // Neri "pellicola": meno lift se i neri sono già alti
        let lift = max(0.0, min(0.3, 0.3 - s.p5 * 1.5))
        // Vignetta leggera (non dipende da Vision: il look deve essere ricalcolabile uguale)
        let vignette = 0.25
        return SmartVintageLook(
            brightness: 0, contrast: 1, saturation: 1,
            exposure: CGFloat(exposure), shadows: 0, fade: 0,
            blackLift: CGFloat(lift), coolTint: 0,
            vignetteIntensity: CGFloat(vignette), blurIntensity: 0,
            filmGrainIntensity: 0, filmGrainSize: CleanGrainConfig.defaultSize
        )
    }

    /// Grana da aggiungere con il filtro scelto (0 se il filtro ne ha già abbastanza)
    static func grain(for profile: SceneProfile, traits: FilmTraits?) -> CGFloat {
        if let traits, traits.grain >= 0.009 { return 0 }
        if profile.isPortrait { return 0.15 }
        return profile.isLowLight ? 0.35 : 0.22
    }

    // MARK: - Didascalia

    /// Motivo breve della scelta (chiavi di Localizable.strings), al massimo due parti.
    static func reasonKeys(for profile: SceneProfile) -> [String] {
        var keys: [String] = []
        let order: [(Subject, String)] = [
            (.portrait, "auto_ritratto"), (.night, "auto_notte"), (.sunset, "auto_tramonto"),
            (.sea, "auto_mare"), (.snow, "auto_neve"), (.food, "auto_cibo"),
            (.city, "auto_citta"), (.nature, "auto_natura"), (.landscape, "auto_paesaggio")
        ]
        if profile.faceCoverage > 0.02 { keys.append("auto_ritratto") }
        for (subject, key) in order where keys.isEmpty && profile.subjects.contains(subject) { keys.append(key) }

        let s = profile.stats
        if s.p50 < 0.22 && !keys.contains("auto_notte") { keys.append("auto_luce_bassa") }
        else if s.warmth > 0.07 { keys.append("auto_luce_calda") }
        else if s.warmth < -0.03 { keys.append("auto_luce_fredda") }
        else if s.dynamicRange < 0.55 { keys.append("auto_scena_piatta") }
        else if s.dynamicRange > 0.92 { keys.append("auto_contrasto_forte") }
        else if s.colorfulness < 0.08 { keys.append("auto_colori_spenti") }
        else if s.colorfulness > 0.40 { keys.append("auto_colori_vivaci") }
        return Array(keys.prefix(2))
    }

    // MARK: - Helper

    /// Miniatura con lato lungo `side`, orientamento applicato, sRGB.
    static func thumbnail(_ image: UIImage, side: CGFloat) -> UIImage {
        let w = image.size.width, h = image.size.height
        guard w > 0, h > 0 else { return image }
        let scale = min(1, side / max(w * image.scale, h * image.scale))
        let size = CGSize(width: max(1, (w * image.scale * scale).rounded()), height: max(1, (h * image.scale * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
