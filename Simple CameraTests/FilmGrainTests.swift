import Testing
import CoreImage
@testable import Simple_Camera

/// La grana: dove si vede, quanto, e che sia la stessa a ogni risoluzione.
struct FilmGrainTests {
    /// Contesto senza gestione del colore: si misurano i valori del kernel
    private static let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull(),
                                                     .workingFormat: CIFormat.RGBAf])
    private let extent = CGRect(x: 0, y: 0, width: 2048, height: 1536)
    private let area = CGRect(x: 200, y: 200, width: 400, height: 400)

    private func flat(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, extent: CGRect? = nil) -> CIImage {
        CIImage(color: CIColor(red: r, green: g, blue: b, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!)
            .cropped(to: extent ?? self.extent)
    }

    private func channels(_ image: CIImage) -> [[Double]] {
        let width = Int(area.width), height = Int(area.height)
        var data = [Float](repeating: 0, count: width * height * 4)
        Self.context.render(image, toBitmap: &data, rowBytes: width * 16, bounds: area, format: .RGBAf, colorSpace: nil)
        return (0..<3).map { c in stride(from: c, to: data.count, by: 4).map { Double(data[$0]) } }
    }

    private func mean(_ v: [Double]) -> Double { v.reduce(0, +) / Double(v.count) }

    private func deviation(_ v: [Double]) -> Double {
        let m = mean(v)
        return (v.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(v.count)).squareRoot()
    }

    private func correlation(_ a: [Double], _ b: [Double]) -> Double {
        let ma = mean(a), mb = mean(b)
        return zip(a, b).map { ($0 - ma) * ($1 - mb) }.reduce(0, +) / Double(a.count) / (deviation(a) * deviation(b))
    }

    @Test func showsInTheMidtonesAndFadesInBlackAndWhite() {
        let grain = FilmGrain(strength: 0.05, size: 1.3)
        func amount(_ v: CGFloat) -> Double { deviation(channels(flat(v, v, v).addingFilmGrain(grain))[1]) }
        let mid = amount(0.35)
        #expect(abs(mid - 0.05) < 0.005)
        #expect(amount(0.92) < mid * 0.35)
        #expect(amount(1) < mid * 0.12)
        #expect(amount(0) < mid * 0.12)
        #expect(amount(0.15) > amount(0.8))
    }

    @Test(arguments: [0.1, 0.35, 0.6, 0.85])
    func keepsTheAverageTone(value: CGFloat) {
        let output = channels(flat(value, value, value).addingFilmGrain(FilmGrain(intensity: 1, toolSize: 0.5)))
        for channel in output { #expect(abs(mean(channel) - Double(value)) < 0.004) }
    }

    @Test func isNeutralOnGraysAndSlightlyColoredOnColors() {
        let grain = FilmGrain(strength: 0.05, size: 1.3)
        let gray = channels(flat(0.5, 0.5, 0.5).addingFilmGrain(grain))
        #expect(zip(gray[0], gray[2]).allSatisfy { abs($0 - $1) < 0.001 })
        let color = channels(flat(0.6, 0.4, 0.3).addingFilmGrain(grain))
        let shared = correlation(color[0], color[2])
        #expect(shared > 0.7 && shared < 0.99)
    }

    /// Filtro e strumento insieme: con lo stesso disegno a misure diverse si vedevano striature.
    @Test func filterAndToolGrainAreDifferentPatterns() {
        let gray = flat(0.4, 0.4, 0.4)
        let filter = channels(gray.filterGrain(amount: 0.2))[1]
        let tool = channels(gray.addingFilmGrain(FilmGrain(strength: 0.05, size: 1.4)))[1]
        #expect(abs(correlation(filter, tool)) < 0.05)
    }

    /// Granelli morbidi e non rumore a pixel: i pixel vicini si somigliano, quelli lontani no.
    @Test func grainsAreClumps() {
        let g = channels(flat(0.4, 0.4, 0.4).addingFilmGrain(FilmGrain(strength: 0.05, size: 2)))[1]
        #expect(correlation(Array(g.dropLast(1)), Array(g.dropFirst(1))) > 0.6)
        #expect(abs(correlation(Array(g.dropLast(40)), Array(g.dropFirst(40)))) < 0.1)
    }

    /// Il file a piena risoluzione, ridotto alla misura dell'anteprima, ha gli stessi granelli.
    @Test func fullSizeFileLooksLikeThePreview() {
        let grain = FilmGrain(intensity: 0.8, toolSize: 0.5)
        let preview = channels(flat(0.5, 0.5, 0.5).addingFilmGrain(grain))[1]
        let double = CGRect(x: 0, y: 0, width: 4096, height: 3072)
        let export = channels(flat(0.5, 0.5, 0.5, extent: double).addingFilmGrain(grain)
            .transformed(by: CGAffineTransform(scaleX: 0.5, y: 0.5)))[1]
        #expect(correlation(preview, export) > 0.9)
        #expect(abs(deviation(preview) / deviation(export) - 1) < 0.1)
    }

    @Test func toolSizeMakesTheGrainCoarser() {
        #expect(FilmGrain(intensity: 1, toolSize: 0.38).size > FilmGrain(intensity: 1, toolSize: 0.75).size)
        // Il vecchio predefinito (1.0) salvato nelle modifiche vale come quello di oggi
        #expect(FilmGrain(intensity: 1, toolSize: 1) == FilmGrain(intensity: 1, toolSize: FilmGrain.defaultSize))
    }

    @Test func patternChangesOverTimeAndIsRepeatable() {
        #expect(FilmGrain.seed(at: 0) != FilmGrain.seed(at: 1.0 / 24))
        #expect(FilmGrain.seed(at: 1.0 / 24) == FilmGrain.seed(at: 1.0 / 24))
        #expect(FilmGrain.seed(at: .nan) == 0)
        #expect((0..<4096).contains(FilmGrain.seed(at: 1_234_567.8)))
    }

    @Test func zeroIntensityLeavesTheImageAlone() {
        let image = flat(0.4, 0.4, 0.4)
        #expect(image.addingFilmGrain(FilmGrain(intensity: 0, toolSize: 0.5)) === image)
    }
}
