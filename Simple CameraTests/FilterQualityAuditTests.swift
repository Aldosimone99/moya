import Testing
import UIKit
import CoreImage
@testable import Simple_Camera

/// Misure di qualità di ogni filtro (sezione 12.4 fatta in automatico): inversioni di tono,
/// nero/bianco, gradini (banding) su una rampa di grigi e su un cielo, neutralità dei B/N.
/// Le soglie vengono dalla verifica del 20/12/2026 (vedi PHOTO_EDITOR_REFACTORING.md §12.5).
struct FilterQualityAuditTests {

    struct Ramp {
        static let steps = 256
        /// Bande alte 64 px (i filtri con vignetta o sfocature hanno bisogno di un'immagine vera)
        static let band = 64
        static let height = band * 3
        /// Riga 0: grigi 0…1. Riga 1: cielo (azzurro scuro → chiaro). Riga 2: pelle (scura → chiara).
        static func image() -> CIImage {
            var data = [Float](repeating: 1, count: steps * height * 4)
            for x in 0..<steps {
                let t = Float(x) / Float(steps - 1)
                let rows: [(Float, Float, Float)] = [
                    (t, t, t),
                    (0.20 + 0.55 * t, 0.38 + 0.47 * t, 0.68 + 0.29 * t),
                    (0.30 + 0.62 * t, 0.18 + 0.62 * t, 0.12 + 0.58 * t)
                ]
                for y in 0..<height {
                    let c = rows[y / band]
                    let i = (y * steps + x) * 4
                    data[i] = c.0; data[i + 1] = c.1; data[i + 2] = c.2; data[i + 3] = 1
                }
            }
            let bytes = Data(bytes: data, count: data.count * 4)
            return CIImage(bitmapData: bytes, bytesPerRow: steps * 16,
                           size: CGSize(width: steps, height: height), format: .RGBAf,
                           colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        }
    }

    struct Row { var r: [Double]; var g: [Double]; var b: [Double]
        var luma: [Double] { (0..<r.count).map { 0.2126 * r[$0] + 0.7152 * g[$0] + 0.0722 * b[$0] } }
    }

    static func render(_ image: CIImage) -> [Row] {
        let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!])
        var px = [UInt8](repeating: 0, count: Ramp.steps * Ramp.height * 4)
        context.render(image, toBitmap: &px, rowBytes: Ramp.steps * 4,
                       bounds: CGRect(x: 0, y: 0, width: Ramp.steps, height: Ramp.height),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        // Righe del bitmap nello stesso ordine dei dati; si legge il centro di ogni banda
        return (0..<3).map { row in
            let y = row * Ramp.band + Ramp.band / 2
            var r: [Double] = [], g: [Double] = [], b: [Double] = []
            for x in 0..<Ramp.steps {
                let i = (y * Ramp.steps + x) * 4
                r.append(Double(px[i])); g.append(Double(px[i + 1])); b.append(Double(px[i + 2]))
            }
            return Row(r: r, g: g, b: b)
        }
    }

    struct Report {
        var inversion = 0.0, black = 0.0, white = 0.0, maxJump = 0.0, flatRun = 0
        var skyInversion = 0.0, skyJump = 0.0, skyFlat = 0, skinInversion = 0.0
        var grayChroma = 0.0, shadowClip = 0, highlightClip = 0
    }

    static func analyze(_ rows: [Row]) -> Report {
        var rep = Report()
        func stats(_ l: [Double], from: Int = 8, to: Int = 247) -> (inv: Double, jump: Double, flat: Int) {
            var inv = 0.0, jump = 0.0, flat = 0, run = 0
            for i in from..<to {
                let d = l[i + 1] - l[i]
                if d < 0 { inv += -d }
                jump = max(jump, abs(d))
                if abs(d) < 0.5 { run += 1; flat = max(flat, run) } else { run = 0 }
            }
            return (inv, jump, flat)
        }
        let gray = rows[0].luma
        let g = stats(gray)
        rep.inversion = g.inv; rep.maxJump = g.jump; rep.flatRun = g.flat
        rep.black = gray[0]; rep.white = gray[Ramp.steps - 1]
        let s = stats(rows[1].luma, from: 0, to: Ramp.steps - 1)
        rep.skyInversion = s.inv; rep.skyJump = s.jump; rep.skyFlat = s.flat
        rep.skinInversion = stats(rows[2].luma, from: 0, to: Ramp.steps - 1).inv
        rep.grayChroma = (0..<Ramp.steps).map { i in
            let c = [rows[0].r[i], rows[0].g[i], rows[0].b[i]]
            return c.max()! - c.min()!
        }.max()!
        rep.shadowClip = (0..<Ramp.steps).filter { gray[$0] <= 1 }.count
        rep.highlightClip = (0..<Ramp.steps).filter { gray[$0] >= 254 }.count
        return rep
    }

    /// Tutti i filtri, con la tabella (`TEST_RUNNER_FILTER_AUDIT_OUTPUT=<cartella>` per salvarla).
    @Test func everyFilterPassesTheQualityChecks() throws {
        let input = Ramp.image()
        var lines = ["filtro | inv | nero | bianco | salto | piatto | cielo inv/salto/piatto | pelle inv | croma grigi | clip ombre/luci"]
        lines.append("INPUT | \(fmt(Self.analyze(Self.render(input))))")
        for look in FilmLook.all {
            let out = FramePipeline.shared.filtered(input, look: look, grain: .averaged)
            let r = Self.analyze(Self.render(out))
            lines.append("\(look.name) | \(fmt(r))")

            // Sfumature: cielo e pelle non devono "tornare indietro" (Film 9 aveva 12,7 e 10,3)
            #expect(r.skyInversion <= 2, "\(look.name): inversioni sul cielo \(r.skyInversion)")
            #expect(r.skinInversion <= 3, "\(look.name): inversioni sulla pelle \(r.skinInversion)")
            // Grigi: gli Expired hanno un piccolo ritorno nelle ombre sollevate (5–10 livelli)
            #expect(r.inversion <= 12, "\(look.name): inversioni sui grigi \(r.inversion)")
            // Niente gradini visibili (banding) sulla rampa di grigi
            #expect(r.maxJump <= 8, "\(look.name): salto \(r.maxJump)")
            // Il nero non diventa grigio chiaro (Expired BW/Sepia in sRGB lineare: 158)
            #expect(r.black <= 100, "\(look.name): nero a \(r.black)")
            #expect(r.white - r.black >= 140, "\(look.name): gamma \(r.black)…\(r.white)")
        }
        // I B/N sono neutri
        for name in ["Expired BW"] {
            let look = try #require(FilmLook.named(name))
            let r = Self.analyze(Self.render(FramePipeline.shared.filtered(input, look: look, grain: .averaged)))
            #expect(r.grayChroma <= 2, "\(name): croma \(r.grayChroma)")
        }
        if let dir = ProcessInfo.processInfo.environment["FILTER_AUDIT_OUTPUT"] {
            let url = URL(fileURLWithPath: dir).appendingPathComponent("FilterQualityAudit.txt")
            try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        }
    }

    private func fmt(_ r: Report) -> String {
        String(format: "%.1f | %.0f | %.0f | %.0f | %d | %.1f/%.0f/%d | %.1f | %.0f | %d/%d",
               r.inversion, r.black, r.white, r.maxJump, r.flatRun,
               r.skyInversion, r.skyJump, r.skyFlat, r.skinInversion, r.grayChroma, r.shadowClip, r.highlightClip)
    }
}
