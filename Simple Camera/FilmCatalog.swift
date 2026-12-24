import UIKit

/// Carattere di un filtro, misurato applicandolo alla tavola di prova `FilmCatalogChart`.
/// Solo descrizione: il look dei filtri non cambia.
struct FilmTraits: Equatable {
    /// Spostamento caldo/freddo sui grigi (R − B): positivo = scalda
    var warmth: Double
    /// Spostamento verde/magenta sui grigi: positivo = verde
    var tint: Double
    /// Contrasto in uscita / contrasto in ingresso (rampa di grigi 15–85 %)
    var contrast: Double
    /// Variazione media di luminosità sui grigi
    var brightness: Double
    /// Saturazione in uscita / in ingresso sulle tinte di prova
    var saturation: Double
    /// Il filtro rende in bianco e nero (o quasi)
    var monochrome: Bool
    /// Quanto cambia la pelle (0 = invariata, 0,15+ = molto)
    var skinShift: Double
    /// Grana propria del filtro (differenza media tra pixel vicini su un grigio uniforme)
    var grain: Double

    func isClose(to other: FilmTraits) -> Bool {
        abs(warmth - other.warmth) < 0.01 && abs(tint - other.tint) < 0.01 &&
        abs(contrast - other.contrast) < 0.02 && abs(brightness - other.brightness) < 0.01 &&
        abs(saturation - other.saturation) < 0.02 && monochrome == other.monochrome &&
        abs(skinShift - other.skinShift) < 0.01 && abs(grain - other.grain) < 0.003
    }

    func swiftLiteral(name: String) -> String {
        func f(_ v: Double) -> String { String(format: "%.3f", v) }
        return "        .init(name: \"\(name)\", traits: .init(warmth: \(f(warmth)), tint: \(f(tint)), contrast: \(f(contrast)), brightness: \(f(brightness)), saturation: \(f(saturation)), monochrome: \(monochrome), skinShift: \(f(skinShift)), grain: \(f(grain)))),"
    }
}

/// Tavola colori di prova: rampa di grigi, tre toni di pelle, cielo, mare, verde, rosso, giallo.
enum FilmCatalogChart {
    static let patch = 32
    static let grays: [Double] = [0.05, 0.15, 0.25, 0.35, 0.45, 0.55, 0.65, 0.75, 0.85, 0.95]
    static let skins: [(Double, Double, Double)] = [(0.87, 0.68, 0.58), (0.72, 0.52, 0.40), (0.46, 0.31, 0.23)]
    static let colors: [(Double, Double, Double)] = [
        (0.45, 0.65, 0.90), (0.15, 0.45, 0.60), (0.30, 0.50, 0.20), (0.80, 0.22, 0.20), (0.90, 0.80, 0.30)
    ]

    static func image() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let size = CGSize(width: patch * 10, height: patch * 2)
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            for (i, v) in grays.enumerated() {
                UIColor(red: v, green: v, blue: v, alpha: 1).setFill()
                ctx.fill(rect(i, 0))
            }
            for (i, c) in (skins + colors).enumerated() {
                UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1).setFill()
                ctx.fill(rect(i, 1))
            }
        }
    }

    static func rect(_ column: Int, _ row: Int) -> CGRect {
        CGRect(x: column * patch, y: row * patch, width: patch, height: patch)
    }

    /// Centro della casella (evita i bordi, dove filtri con blur mescolano le caselle)
    static func inner(_ column: Int, _ row: Int) -> CGRect {
        rect(column, row).insetBy(dx: 8, dy: 8)
    }

    static func measure(input: UIImage, output: UIImage) -> FilmTraits? {
        let size = CGSize(width: patch * 10, height: patch * 2)
        guard let a = FilmLookMetrics.Pixels(input, size: size),
              let b = FilmLookMetrics.Pixels(output, size: size) else { return nil }
        typealias L = FilmLookMetrics

        var warm = 0.0, tint = 0.0, bright = 0.0
        for i in 1...8 {
            let x = a.mean(inner(i, 0)), y = b.mean(inner(i, 0))
            warm += (y.r - y.b) - (x.r - x.b)
            tint += (y.g - 0.5 * (y.r + y.b)) - (x.g - 0.5 * (x.r + x.b))
            bright += L.luma(y.r, y.g, y.b) - L.luma(x.r, x.g, x.b)
        }
        func lumaAt(_ p: L.Pixels, _ i: Int) -> Double { let c = p.mean(inner(i, 0)); return L.luma(c.r, c.g, c.b) }
        let contrastIn = lumaAt(a, 8) - lumaAt(a, 1)
        let contrastOut = lumaAt(b, 8) - lumaAt(b, 1)

        var chromaIn = 0.0, chromaOut = 0.0, maxChromaOut = 0.0
        for i in 0..<(skins.count + colors.count) {
            let x = a.mean(inner(i, 1)), y = b.mean(inner(i, 1))
            chromaIn += L.chroma(x.r, x.g, x.b)
            let c = L.chroma(y.r, y.g, y.b)
            chromaOut += c
            maxChromaOut = max(maxChromaOut, c)
        }

        var skin = 0.0
        for i in 0..<skins.count {
            let x = a.mean(inner(i, 1)), y = b.mean(inner(i, 1))
            skin += sqrt(pow(y.r - x.r, 2) + pow(y.g - x.g, 2) + pow(y.b - x.b, 2))
        }

        // Grana: differenza tra pixel vicini dentro il grigio al 55 %
        var grain = 0.0, n = 0.0
        let g = inner(5, 0)
        for y in Int(g.minY)..<Int(g.maxY) - 1 {
            for x in Int(g.minX)..<Int(g.maxX) - 1 {
                let p = b.rgb(x, y), q = b.rgb(x + 1, y)
                grain += abs(L.luma(p.r, p.g, p.b) - L.luma(q.r, q.g, q.b)); n += 1
            }
        }

        return FilmTraits(
            warmth: warm / 8, tint: tint / 8,
            contrast: contrastIn > 0 ? contrastOut / contrastIn : 1,
            brightness: bright / 8,
            saturation: chromaIn > 0 ? chromaOut / chromaIn : 1,
            monochrome: maxChromaOut < 0.04,
            skinShift: skin / Double(skins.count),
            grain: n > 0 ? grain / n : 0
        )
    }
}

/// Catalogo dei filtri con il loro carattere misurato. Generato da `FilmCatalogMeasurementTests`.
enum FilmCatalog {
    struct Entry {
        /// Id del filtro (`FilterCatalog`)
        let name: String
        let traits: FilmTraits
    }

    private static let byName: [String: FilmTraits] = Dictionary(uniqueKeysWithValues: entries.map { ($0.name, $0.traits) })

    static func traits(for id: String?) -> FilmTraits? {
        id.flatMap { byName[$0] }
    }

    static let entries: [Entry] = [
        .init(name: "Kodak Ektar", traits: .init(warmth: -0.006, tint: 0.003, contrast: 1.073, brightness: 0.012, saturation: 0.819, monochrome: false, skinShift: 0.076, grain: 0.004)),
        .init(name: "KodakGold200", traits: .init(warmth: 0.060, tint: 0.014, contrast: 1.018, brightness: 0.013, saturation: 0.857, monochrome: false, skinShift: 0.052, grain: 0.010)),
        .init(name: "KodakPortra400", traits: .init(warmth: 0.001, tint: -0.000, contrast: 1.020, brightness: 0.013, saturation: 0.819, monochrome: false, skinShift: 0.068, grain: 0.009)),
        .init(name: "KodakPortra800", traits: .init(warmth: 0.004, tint: -0.002, contrast: 0.975, brightness: 0.011, saturation: 0.886, monochrome: false, skinShift: 0.038, grain: 0.012)),
        .init(name: "CineStill800T", traits: .init(warmth: -0.047, tint: -0.003, contrast: 0.981, brightness: 0.013, saturation: 0.734, monochrome: false, skinShift: 0.100, grain: 0.015)),
        .init(name: "Ilford HP5", traits: .init(warmth: 0.000, tint: 0.000, contrast: 0.915, brightness: -0.003, saturation: 0.000, monochrome: true, skinShift: 0.218, grain: 0.016)),
        .init(name: "Fuji Velvia", traits: .init(warmth: 0.004, tint: -0.002, contrast: 1.074, brightness: -0.006, saturation: 1.143, monochrome: false, skinShift: 0.069, grain: 0.004)),
        .init(name: "Sicilian Mood 1", traits: .init(warmth: 0.069, tint: 0.006, contrast: 0.821, brightness: 0.032, saturation: 0.886, monochrome: false, skinShift: 0.092, grain: 0.015)),
        .init(name: "Sicilian Mood 2", traits: .init(warmth: 0.072, tint: 0.007, contrast: 0.742, brightness: 0.023, saturation: 0.776, monochrome: false, skinShift: 0.101, grain: 0.015)),
        .init(name: "Sicilian Mood 4", traits: .init(warmth: 0.064, tint: 0.005, contrast: 0.923, brightness: 0.092, saturation: 0.961, monochrome: false, skinShift: 0.193, grain: 0.013)),
        .init(name: "Sicilian Mood 6", traits: .init(warmth: 0.012, tint: 0.006, contrast: 0.826, brightness: 0.032, saturation: 0.821, monochrome: false, skinShift: 0.109, grain: 0.015)),
        .init(name: "Sicilian Mood 7", traits: .init(warmth: 0.067, tint: 0.008, contrast: 0.826, brightness: 0.033, saturation: 1.197, monochrome: false, skinShift: 0.092, grain: 0.015)),
        .init(name: "Film 1", traits: .init(warmth: 0.017, tint: -0.000, contrast: 0.787, brightness: 0.091, saturation: 0.861, monochrome: false, skinShift: 0.145, grain: 0.013)),
        .init(name: "Film 2", traits: .init(warmth: 0.015, tint: -0.002, contrast: 0.943, brightness: 0.137, saturation: 0.765, monochrome: false, skinShift: 0.251, grain: 0.012)),
        .init(name: "Film 3", traits: .init(warmth: 0.044, tint: 0.012, contrast: 0.793, brightness: 0.092, saturation: 0.906, monochrome: false, skinShift: 0.136, grain: 0.013)),
        .init(name: "Film 6", traits: .init(warmth: -0.018, tint: 0.018, contrast: 0.794, brightness: 0.091, saturation: 0.819, monochrome: false, skinShift: 0.163, grain: 0.013)),
        .init(name: "Film 9", traits: .init(warmth: 0.031, tint: 0.002, contrast: 0.890, brightness: 0.046, saturation: 0.073, monochrome: false, skinShift: 0.231, grain: 0.014)),
        .init(name: "Expired 1", traits: .init(warmth: 0.086, tint: 0.053, contrast: 0.752, brightness: 0.056, saturation: 0.754, monochrome: false, skinShift: 0.082, grain: 0.015)),
        .init(name: "Expired 3", traits: .init(warmth: 0.161, tint: 0.021, contrast: 0.792, brightness: 0.025, saturation: 0.785, monochrome: false, skinShift: 0.098, grain: 0.015)),
        .init(name: "Expired 4", traits: .init(warmth: -0.067, tint: 0.055, contrast: 0.770, brightness: 0.050, saturation: 0.611, monochrome: false, skinShift: 0.121, grain: 0.015)),
        .init(name: "Expired 5", traits: .init(warmth: 0.173, tint: 0.015, contrast: 0.763, brightness: 0.106, saturation: 0.944, monochrome: false, skinShift: 0.151, grain: 0.014)),
        .init(name: "Expired 6", traits: .init(warmth: 0.111, tint: 0.035, contrast: 0.981, brightness: 0.001, saturation: 0.834, monochrome: false, skinShift: 0.095, grain: 0.016)),
        .init(name: "Expired 8", traits: .init(warmth: -0.040, tint: 0.057, contrast: 0.779, brightness: 0.048, saturation: 0.567, monochrome: false, skinShift: 0.118, grain: 0.016)),
        .init(name: "Expired 9", traits: .init(warmth: -0.076, tint: 0.043, contrast: 0.858, brightness: 0.063, saturation: 0.862, monochrome: false, skinShift: 0.087, grain: 0.015)),
        .init(name: "Expired 10", traits: .init(warmth: -0.145, tint: 0.081, contrast: 0.891, brightness: 0.057, saturation: 0.861, monochrome: false, skinShift: 0.103, grain: 0.014)),
        .init(name: "Expired 16", traits: .init(warmth: 0.030, tint: 0.082, contrast: 0.746, brightness: 0.062, saturation: 0.763, monochrome: false, skinShift: 0.096, grain: 0.015)),
        .init(name: "Expired 17", traits: .init(warmth: 0.056, tint: 0.009, contrast: 0.768, brightness: 0.051, saturation: 0.720, monochrome: false, skinShift: 0.086, grain: 0.015)),
        .init(name: "Expired BW", traits: .init(warmth: 0.000, tint: 0.000, contrast: 0.738, brightness: 0.065, saturation: 0.000, monochrome: true, skinShift: 0.222, grain: 0.019)),
        .init(name: "Expired Sepia", traits: .init(warmth: 0.149, tint: 0.012, contrast: 0.767, brightness: 0.048, saturation: 0.406, monochrome: false, skinShift: 0.113, grain: 0.016)),
        .init(name: "Cinematic 1", traits: .init(warmth: -0.043, tint: -0.021, contrast: 1.025, brightness: 0.000, saturation: 0.923, monochrome: false, skinShift: 0.087, grain: 0.016)),
        .init(name: "Cinematic 2", traits: .init(warmth: -0.040, tint: -0.018, contrast: 1.096, brightness: -0.011, saturation: 1.046, monochrome: false, skinShift: 0.066, grain: 0.016)),
        .init(name: "Cinematic 3", traits: .init(warmth: -0.044, tint: -0.022, contrast: 1.021, brightness: 0.000, saturation: 0.982, monochrome: false, skinShift: 0.105, grain: 0.016)),
        .init(name: "Cinematic 4", traits: .init(warmth: 0.035, tint: 0.046, contrast: 1.020, brightness: -0.001, saturation: 0.620, monochrome: false, skinShift: 0.071, grain: 0.016)),
        .init(name: "Cinematic 5", traits: .init(warmth: 0.035, tint: 0.045, contrast: 0.837, brightness: -0.005, saturation: 0.576, monochrome: false, skinShift: 0.083, grain: 0.016)),
        .init(name: "Cinematic 6", traits: .init(warmth: 0.047, tint: 0.004, contrast: 1.021, brightness: -0.000, saturation: 0.831, monochrome: false, skinShift: 0.048, grain: 0.016)),
        .init(name: "Cinematic 7", traits: .init(warmth: -0.026, tint: 0.012, contrast: 1.024, brightness: 0.000, saturation: 0.862, monochrome: false, skinShift: 0.078, grain: 0.016)),
        .init(name: "Cinematic 8", traits: .init(warmth: -0.043, tint: 0.028, contrast: 1.022, brightness: -0.006, saturation: 0.998, monochrome: false, skinShift: 0.067, grain: 0.016)),
        .init(name: "Cinematic 9", traits: .init(warmth: -0.042, tint: -0.022, contrast: 1.021, brightness: -0.000, saturation: 0.999, monochrome: false, skinShift: 0.068, grain: 0.016)),
        .init(name: "Cinematic 10", traits: .init(warmth: 0.008, tint: 0.000, contrast: 1.023, brightness: 0.001, saturation: 0.930, monochrome: false, skinShift: 0.056, grain: 0.016)),
        .init(name: "Cinematic 14", traits: .init(warmth: -0.104, tint: 0.028, contrast: 1.028, brightness: -0.000, saturation: 0.830, monochrome: false, skinShift: 0.127, grain: 0.016)),
        .init(name: "Cinematic 15", traits: .init(warmth: -0.002, tint: -0.014, contrast: 1.020, brightness: -0.002, saturation: 0.044, monochrome: true, skinShift: 0.205, grain: 0.016)),
        .init(name: "Cinematic 16", traits: .init(warmth: 0.025, tint: 0.001, contrast: 1.089, brightness: 0.089, saturation: 0.067, monochrome: false, skinShift: 0.207, grain: 0.013)),
        .init(name: "Retro Airy", traits: .init(warmth: 0.013, tint: -0.022, contrast: 0.923, brightness: 0.188, saturation: 0.671, monochrome: false, skinShift: 0.332, grain: 0.011)),
        .init(name: "Retro Pastel", traits: .init(warmth: 0.013, tint: -0.021, contrast: 0.761, brightness: 0.126, saturation: 0.887, monochrome: false, skinShift: 0.261, grain: 0.013)),
        .init(name: "Retro Honey", traits: .init(warmth: 0.192, tint: 0.034, contrast: 0.777, brightness: -0.019, saturation: 0.818, monochrome: false, skinShift: 0.130, grain: 0.017)),
        .init(name: "Retro Blush", traits: .init(warmth: 0.160, tint: 0.015, contrast: 0.876, brightness: 0.054, saturation: 0.850, monochrome: false, skinShift: 0.128, grain: 0.014)),
        .init(name: "Retro Lagoon", traits: .init(warmth: -0.016, tint: 0.003, contrast: 0.882, brightness: 0.027, saturation: 1.187, monochrome: false, skinShift: 0.052, grain: 0.016)),
        .init(name: "Retro Sunset", traits: .init(warmth: 0.131, tint: 0.002, contrast: 0.826, brightness: 0.075, saturation: 0.703, monochrome: false, skinShift: 0.113, grain: 0.014)),
        .init(name: "Retro Miami", traits: .init(warmth: 0.037, tint: -0.087, contrast: 0.913, brightness: 0.088, saturation: 0.911, monochrome: false, skinShift: 0.231, grain: 0.013)),
        .init(name: "Retro Flash", traits: .init(warmth: -0.008, tint: 0.028, contrast: 1.119, brightness: 0.100, saturation: 1.068, monochrome: false, skinShift: 0.208, grain: 0.012)),
        .init(name: "Retro Cobalt", traits: .init(warmth: -0.192, tint: 0.045, contrast: 1.042, brightness: 0.045, saturation: 1.081, monochrome: false, skinShift: 0.133, grain: 0.014)),
        .init(name: "Retro Shadow", traits: .init(warmth: 0.023, tint: 0.009, contrast: 1.099, brightness: -0.061, saturation: 0.539, monochrome: false, skinShift: 0.211, grain: 0.018)),
        .init(name: "Retro Booth", traits: .init(warmth: 0.109, tint: 0.000, contrast: 1.143, brightness: 0.036, saturation: 0.294, monochrome: false, skinShift: 0.163, grain: 0.015)),
        .init(name: "Retro Neon", traits: .init(warmth: -0.346, tint: 0.126, contrast: 1.085, brightness: 0.063, saturation: 1.241, monochrome: false, skinShift: 0.278, grain: 0.013)),
    ]
}
