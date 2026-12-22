import UIKit

/// Misure di colore su immagini piccole (tavola di prova, miniature): usate per descrivere i
/// filtri (catalogo) e per verificare il risultato di un filtro su una foto (Rullino automatico).
enum FilmLookMetrics {

    /// Pixel RGBA 8 bit sRGB di un'immagine, ridotta a `size` (con orientamento applicato).
    struct Pixels {
        let width: Int
        let height: Int
        let data: [UInt8]

        init?(_ image: UIImage, size: CGSize? = nil) {
            let target = size ?? CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
            let w = max(1, Int(target.width.rounded())), h = max(1, Int(target.height.rounded()))
            var buffer = [UInt8](repeating: 0, count: w * h * 4)
            let ok: Bool = buffer.withUnsafeMutableBytes { raw in
                guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                          bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
                UIGraphicsPushContext(ctx)
                ctx.translateBy(x: 0, y: CGFloat(h))
                ctx.scaleBy(x: 1, y: -1)
                image.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
                UIGraphicsPopContext()
                return true
            }
            guard ok else { return nil }
            width = w; height = h; data = buffer
        }

        /// Colore (0…1) del pixel x, y
        func rgb(_ x: Int, _ y: Int) -> (r: Double, g: Double, b: Double) {
            let i = (y * width + x) * 4
            return (Double(data[i]) / 255, Double(data[i + 1]) / 255, Double(data[i + 2]) / 255)
        }

        /// Colore medio di un rettangolo (in pixel)
        func mean(_ rect: CGRect) -> (r: Double, g: Double, b: Double) {
            var r = 0.0, g = 0.0, b = 0.0, n = 0.0
            let x0 = max(0, Int(rect.minX)), x1 = min(width, Int(rect.maxX))
            let y0 = max(0, Int(rect.minY)), y1 = min(height, Int(rect.maxY))
            guard x1 > x0, y1 > y0 else { return (0, 0, 0) }
            for y in y0..<y1 { for x in x0..<x1 { let c = rgb(x, y); r += c.r; g += c.g; b += c.b; n += 1 } }
            return (r / n, g / n, b / n)
        }

        /// Tutti i pixel (per statistiche globali)
        func forEach(_ body: (Double, Double, Double) -> Void) {
            var i = 0
            while i < data.count {
                body(Double(data[i]) / 255, Double(data[i + 1]) / 255, Double(data[i + 2]) / 255)
                i += 4
            }
        }
    }

    static func luma(_ r: Double, _ g: Double, _ b: Double) -> Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }

    /// Croma semplice: distanza dal grigio
    static func chroma(_ r: Double, _ g: Double, _ b: Double) -> Double { max(r, g, b) - min(r, g, b) }

    /// Statistiche globali di un'immagine
    struct Stats: Equatable {
        /// Percentili di luminanza
        var p5 = 0.0, p50 = 0.0, p95 = 0.0
        /// Colorfulness di Hasler–Süsstrunk (0 = grigio, ~0,6+ = molto colorata), su scala 0…1
        var colorfulness = 0.0
        /// Calore: media di (R − B) nei mezzitoni (positivo = caldo)
        var warmth = 0.0
        /// Dominante verde/magenta: media di G − (R+B)/2 (positivo = verde)
        var tint = 0.0
        /// Dettaglio: differenza media tra pixel vicini
        var detail = 0.0

        var dynamicRange: Double { p95 - p5 }
    }

    static func stats(_ px: Pixels) -> Stats {
        var hist = [Int](repeating: 0, count: 256)
        var rgSum = 0.0, ybSum = 0.0, rgSq = 0.0, ybSq = 0.0, n = 0.0
        var warm = 0.0, tint = 0.0, mid = 0.0
        px.forEach { r, g, b in
            let l = luma(r, g, b)
            hist[min(255, Int(l * 255))] += 1
            let rg = r - g, yb = 0.5 * (r + g) - b
            rgSum += rg; ybSum += yb; rgSq += rg * rg; ybSq += yb * yb; n += 1
            if l > 0.15 && l < 0.85 { warm += r - b; tint += g - 0.5 * (r + b); mid += 1 }
        }
        var s = Stats()
        guard n > 0 else { return s }
        func percentile(_ p: Double) -> Double {
            let target = Int(p * n)
            var acc = 0
            for (i, c) in hist.enumerated() { acc += c; if acc > target { return Double(i) / 255 } }
            return 1
        }
        s.p5 = percentile(0.05); s.p50 = percentile(0.5); s.p95 = percentile(0.95)
        let mRG = rgSum / n, mYB = ybSum / n
        let sdRG = sqrt(max(0, rgSq / n - mRG * mRG)), sdYB = sqrt(max(0, ybSq / n - mYB * mYB))
        s.colorfulness = sqrt(sdRG * sdRG + sdYB * sdYB) + 0.3 * sqrt(mRG * mRG + mYB * mYB)
        if mid > 0 { s.warmth = warm / mid; s.tint = tint / mid }

        var d = 0.0, dn = 0.0
        for y in stride(from: 0, to: px.height - 1, by: 2) {
            for x in stride(from: 0, to: px.width - 1, by: 2) {
                let a = px.rgb(x, y), b = px.rgb(x + 1, y), c = px.rgb(x, y + 1)
                d += abs(luma(a.r, a.g, a.b) - luma(b.r, b.g, b.b)) + abs(luma(a.r, a.g, a.b) - luma(c.r, c.g, c.b))
                dn += 2
            }
        }
        s.detail = dn > 0 ? d / dn : 0
        return s
    }
}
