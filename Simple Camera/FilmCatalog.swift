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
        abs(skinShift - other.skinShift) < 0.01 && abs(grain - other.grain) < 0.01
    }

    func swiftLiteral(index: Int, name: String) -> String {
        func f(_ v: Double) -> String { String(format: "%.3f", v) }
        return "        .init(index: \(index), name: \"\(name)\", traits: .init(warmth: \(f(warmth)), tint: \(f(tint)), contrast: \(f(contrast)), brightness: \(f(brightness)), saturation: \(f(saturation)), monochrome: \(monochrome), skinShift: \(f(skinShift)), grain: \(f(grain)))),"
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
        let index: Int
        let name: String
        let traits: FilmTraits
    }

    static let entries: [Entry] = [
        .init(index: 1, name: "Kodak Ektar", traits: .init(warmth: 0.065, tint: 0.007, contrast: 1.050, brightness: 0.030, saturation: 1.242, monochrome: false, skinShift: 0.096, grain: 0.000)),
        .init(index: 2, name: "KodakGold200", traits: .init(warmth: 0.075, tint: 0.002, contrast: 0.896, brightness: -0.008, saturation: 0.883, monochrome: false, skinShift: 0.043, grain: 0.007)),
        .init(index: 3, name: "KodakPortra400", traits: .init(warmth: 0.038, tint: 0.003, contrast: 0.952, brightness: 0.020, saturation: 1.053, monochrome: false, skinShift: 0.044, grain: 0.000)),
        .init(index: 4, name: "KodakPortra800", traits: .init(warmth: 0.063, tint: 0.005, contrast: 0.807, brightness: 0.029, saturation: 0.931, monochrome: false, skinShift: 0.072, grain: 0.013)),
        .init(index: 5, name: "CineStill800T", traits: .init(warmth: -0.117, tint: 0.047, contrast: 1.044, brightness: 0.044, saturation: 1.201, monochrome: false, skinShift: 0.088, grain: 0.010)),
        .init(index: 6, name: "Ilford HP5", traits: .init(warmth: 0.018, tint: 0.003, contrast: 0.000, brightness: -0.162, saturation: 0.046, monochrome: true, skinShift: 0.823, grain: 0.001)),
        .init(index: 7, name: "Fuji Velvia", traits: .init(warmth: 0.114, tint: 0.017, contrast: 1.132, brightness: 0.048, saturation: 1.410, monochrome: false, skinShift: 0.158, grain: 0.000)),
        .init(index: 8, name: "Sicilian Mood 1", traits: .init(warmth: 0.069, tint: 0.006, contrast: 0.821, brightness: 0.032, saturation: 0.886, monochrome: false, skinShift: 0.092, grain: 0.010)),
        .init(index: 9, name: "Sicilian Mood 2", traits: .init(warmth: 0.072, tint: 0.007, contrast: 0.742, brightness: 0.023, saturation: 0.776, monochrome: false, skinShift: 0.101, grain: 0.010)),
        .init(index: 10, name: "Sicilian Mood 3", traits: .init(warmth: 0.069, tint: 0.008, contrast: 0.804, brightness: 0.039, saturation: 0.845, monochrome: false, skinShift: 0.118, grain: 0.010)),
        .init(index: 11, name: "Sicilian Mood 4", traits: .init(warmth: 0.064, tint: 0.005, contrast: 0.923, brightness: 0.092, saturation: 0.961, monochrome: false, skinShift: 0.193, grain: 0.009)),
        .init(index: 12, name: "Sicilian Mood 5", traits: .init(warmth: 0.067, tint: 0.006, contrast: 0.846, brightness: 0.033, saturation: 0.870, monochrome: false, skinShift: 0.115, grain: 0.010)),
        .init(index: 13, name: "Sicilian Mood 6", traits: .init(warmth: 0.012, tint: 0.006, contrast: 0.826, brightness: 0.032, saturation: 0.821, monochrome: false, skinShift: 0.109, grain: 0.010)),
        .init(index: 14, name: "Sicilian Mood 7", traits: .init(warmth: 0.067, tint: 0.008, contrast: 0.826, brightness: 0.033, saturation: 1.197, monochrome: false, skinShift: 0.092, grain: 0.010)),
        .init(index: 15, name: "Sicilian Mood 8", traits: .init(warmth: 0.010, tint: 0.012, contrast: 0.823, brightness: 0.034, saturation: 0.866, monochrome: false, skinShift: 0.109, grain: 0.010)),
        .init(index: 16, name: "Sicilian Mood 9", traits: .init(warmth: 0.067, tint: 0.006, contrast: 0.821, brightness: 0.032, saturation: 0.959, monochrome: false, skinShift: 0.077, grain: 0.010)),
        .init(index: 17, name: "Sicilian Mood 10", traits: .init(warmth: 0.051, tint: 0.025, contrast: 0.824, brightness: 0.032, saturation: 0.899, monochrome: false, skinShift: 0.087, grain: 0.010)),
        .init(index: 18, name: "Film 1", traits: .init(warmth: 0.014, tint: 0.000, contrast: 0.553, brightness: 0.056, saturation: 0.714, monochrome: false, skinShift: 0.141, grain: 0.007)),
        .init(index: 19, name: "Film 2", traits: .init(warmth: 0.010, tint: -0.000, contrast: 0.667, brightness: 0.083, saturation: 0.604, monochrome: false, skinShift: 0.177, grain: 0.007)),
        .init(index: 20, name: "Film 3", traits: .init(warmth: 0.041, tint: 0.012, contrast: 0.561, brightness: 0.056, saturation: 0.757, monochrome: false, skinShift: 0.129, grain: 0.007)),
        .init(index: 21, name: "Film 4", traits: .init(warmth: 0.015, tint: 0.010, contrast: 0.555, brightness: 0.057, saturation: 0.695, monochrome: false, skinShift: 0.142, grain: 0.007)),
        .init(index: 22, name: "Film 5", traits: .init(warmth: -0.007, tint: 0.002, contrast: 0.561, brightness: 0.057, saturation: 0.635, monochrome: false, skinShift: 0.158, grain: 0.007)),
        .init(index: 23, name: "Film 6", traits: .init(warmth: -0.005, tint: 0.012, contrast: 0.571, brightness: 0.053, saturation: 0.686, monochrome: false, skinShift: 0.160, grain: 0.007)),
        .init(index: 24, name: "Film 7", traits: .init(warmth: 0.063, tint: 0.005, contrast: 0.554, brightness: 0.056, saturation: 0.727, monochrome: false, skinShift: 0.129, grain: 0.007)),
        .init(index: 25, name: "Film 8", traits: .init(warmth: -0.008, tint: 0.003, contrast: 0.671, brightness: 0.081, saturation: 0.688, monochrome: false, skinShift: 0.168, grain: 0.007)),
        .init(index: 26, name: "Film 9", traits: .init(warmth: 0.028, tint: 0.001, contrast: 0.672, brightness: 0.017, saturation: 0.058, monochrome: false, skinShift: 0.240, grain: 0.008)),
        .init(index: 27, name: "Film 10", traits: .init(warmth: 0.024, tint: 0.001, contrast: 0.665, brightness: 0.082, saturation: 0.639, monochrome: false, skinShift: 0.162, grain: 0.007)),
        .init(index: 28, name: "Expired 1", traits: .init(warmth: 0.086, tint: 0.053, contrast: 0.752, brightness: 0.056, saturation: 0.754, monochrome: false, skinShift: 0.082, grain: 0.010)),
        .init(index: 29, name: "Expired 2", traits: .init(warmth: 0.114, tint: 0.037, contrast: 0.728, brightness: 0.060, saturation: 0.748, monochrome: false, skinShift: 0.088, grain: 0.010)),
        .init(index: 30, name: "Expired 3", traits: .init(warmth: 0.161, tint: 0.021, contrast: 0.792, brightness: 0.025, saturation: 0.785, monochrome: false, skinShift: 0.098, grain: 0.010)),
        .init(index: 31, name: "Expired 4", traits: .init(warmth: -0.067, tint: 0.055, contrast: 0.770, brightness: 0.050, saturation: 0.611, monochrome: false, skinShift: 0.121, grain: 0.011)),
        .init(index: 32, name: "Expired 5", traits: .init(warmth: 0.173, tint: 0.015, contrast: 0.763, brightness: 0.106, saturation: 0.944, monochrome: false, skinShift: 0.151, grain: 0.009)),
        .init(index: 33, name: "Expired 6", traits: .init(warmth: 0.111, tint: 0.035, contrast: 0.981, brightness: 0.001, saturation: 0.834, monochrome: false, skinShift: 0.095, grain: 0.011)),
        .init(index: 34, name: "Expired 7", traits: .init(warmth: 0.086, tint: 0.053, contrast: 0.752, brightness: 0.056, saturation: 0.754, monochrome: false, skinShift: 0.082, grain: 0.010)),
        .init(index: 35, name: "Expired 8", traits: .init(warmth: -0.040, tint: 0.057, contrast: 0.779, brightness: 0.048, saturation: 0.567, monochrome: false, skinShift: 0.118, grain: 0.010)),
        .init(index: 36, name: "Expired 9", traits: .init(warmth: -0.076, tint: 0.043, contrast: 0.858, brightness: 0.063, saturation: 0.862, monochrome: false, skinShift: 0.087, grain: 0.010)),
        .init(index: 37, name: "Expired 10", traits: .init(warmth: -0.145, tint: 0.081, contrast: 0.891, brightness: 0.057, saturation: 0.861, monochrome: false, skinShift: 0.103, grain: 0.010)),
        .init(index: 38, name: "Expired 11", traits: .init(warmth: -0.082, tint: 0.045, contrast: 0.778, brightness: 0.048, saturation: 0.535, monochrome: false, skinShift: 0.134, grain: 0.010)),
        .init(index: 39, name: "Expired 12", traits: .init(warmth: -0.009, tint: 0.048, contrast: 0.764, brightness: 0.050, saturation: 0.645, monochrome: false, skinShift: 0.090, grain: 0.010)),
        .init(index: 40, name: "Expired 13", traits: .init(warmth: 0.158, tint: 0.020, contrast: 0.771, brightness: 0.034, saturation: 0.737, monochrome: false, skinShift: 0.100, grain: 0.010)),
        .init(index: 41, name: "Expired 14", traits: .init(warmth: -0.038, tint: 0.033, contrast: 0.854, brightness: 0.063, saturation: 0.850, monochrome: false, skinShift: 0.086, grain: 0.010)),
        .init(index: 42, name: "Expired 15", traits: .init(warmth: -0.068, tint: 0.051, contrast: 0.854, brightness: 0.064, saturation: 0.925, monochrome: false, skinShift: 0.074, grain: 0.010)),
        .init(index: 43, name: "Expired 16", traits: .init(warmth: 0.030, tint: 0.082, contrast: 0.746, brightness: 0.062, saturation: 0.763, monochrome: false, skinShift: 0.096, grain: 0.010)),
        .init(index: 44, name: "Expired 17", traits: .init(warmth: 0.056, tint: 0.009, contrast: 0.768, brightness: 0.051, saturation: 0.720, monochrome: false, skinShift: 0.086, grain: 0.010)),
        .init(index: 45, name: "Expired BW", traits: .init(warmth: 0.000, tint: 0.000, contrast: 0.351, brightness: 0.176, saturation: 0.000, monochrome: true, skinShift: 0.331, grain: 0.013)),
        .init(index: 46, name: "Expired Sepia", traits: .init(warmth: 0.109, tint: 0.017, contrast: 0.374, brightness: 0.159, saturation: 0.284, monochrome: false, skinShift: 0.231, grain: 0.011)),
        .init(index: 47, name: "Cinematic 1", traits: .init(warmth: -0.043, tint: -0.021, contrast: 1.025, brightness: 0.000, saturation: 0.923, monochrome: false, skinShift: 0.087, grain: 0.011)),
        .init(index: 48, name: "Cinematic 2", traits: .init(warmth: -0.040, tint: -0.018, contrast: 1.096, brightness: -0.011, saturation: 1.046, monochrome: false, skinShift: 0.066, grain: 0.011)),
        .init(index: 49, name: "Cinematic 3", traits: .init(warmth: -0.044, tint: -0.022, contrast: 1.021, brightness: 0.000, saturation: 0.982, monochrome: false, skinShift: 0.105, grain: 0.011)),
        .init(index: 50, name: "Cinematic 4", traits: .init(warmth: 0.035, tint: 0.046, contrast: 1.020, brightness: -0.001, saturation: 0.620, monochrome: false, skinShift: 0.071, grain: 0.011)),
        .init(index: 51, name: "Cinematic 5", traits: .init(warmth: 0.035, tint: 0.045, contrast: 0.837, brightness: -0.005, saturation: 0.576, monochrome: false, skinShift: 0.083, grain: 0.011)),
        .init(index: 52, name: "Cinematic 6", traits: .init(warmth: 0.047, tint: 0.004, contrast: 1.021, brightness: -0.000, saturation: 0.831, monochrome: false, skinShift: 0.048, grain: 0.011)),
        .init(index: 53, name: "Cinematic 7", traits: .init(warmth: -0.026, tint: 0.012, contrast: 1.024, brightness: 0.000, saturation: 0.862, monochrome: false, skinShift: 0.078, grain: 0.011)),
        .init(index: 54, name: "Cinematic 8", traits: .init(warmth: -0.043, tint: 0.028, contrast: 1.022, brightness: -0.006, saturation: 0.998, monochrome: false, skinShift: 0.067, grain: 0.011)),
        .init(index: 55, name: "Cinematic 9", traits: .init(warmth: -0.042, tint: -0.022, contrast: 1.021, brightness: -0.000, saturation: 0.999, monochrome: false, skinShift: 0.068, grain: 0.011)),
        .init(index: 56, name: "Cinematic 10", traits: .init(warmth: 0.008, tint: 0.000, contrast: 1.023, brightness: 0.001, saturation: 0.930, monochrome: false, skinShift: 0.056, grain: 0.011)),
        .init(index: 57, name: "Cinematic 11", traits: .init(warmth: -0.035, tint: 0.012, contrast: 1.022, brightness: 0.002, saturation: 0.924, monochrome: false, skinShift: 0.075, grain: 0.011)),
        .init(index: 58, name: "Cinematic 12", traits: .init(warmth: -0.026, tint: -0.015, contrast: 1.024, brightness: 0.010, saturation: 0.904, monochrome: false, skinShift: 0.082, grain: 0.010)),
        .init(index: 59, name: "Cinematic 13", traits: .init(warmth: -0.048, tint: -0.014, contrast: 1.025, brightness: 0.001, saturation: 0.875, monochrome: false, skinShift: 0.093, grain: 0.011)),
        .init(index: 60, name: "Cinematic 14", traits: .init(warmth: -0.104, tint: 0.028, contrast: 1.028, brightness: -0.000, saturation: 0.830, monochrome: false, skinShift: 0.127, grain: 0.011)),
        .init(index: 61, name: "Cinematic 15", traits: .init(warmth: -0.002, tint: -0.014, contrast: 1.020, brightness: -0.002, saturation: 0.044, monochrome: true, skinShift: 0.205, grain: 0.011)),
        .init(index: 62, name: "Cinematic 16", traits: .init(warmth: 0.025, tint: 0.001, contrast: 1.089, brightness: 0.089, saturation: 0.067, monochrome: false, skinShift: 0.207, grain: 0.008)),
        .init(index: 63, name: "Cinematic 17", traits: .init(warmth: 0.000, tint: 0.000, contrast: 0.973, brightness: 0.069, saturation: 0.000, monochrome: true, skinShift: 0.246, grain: 0.010)),
    ]
}
