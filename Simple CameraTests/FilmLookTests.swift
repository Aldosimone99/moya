import Testing
import CoreImage
import UIKit
@testable import Simple_Camera

/// Le ricette dei filtri: catalogo completo, LUT valide, nessun filtro "vuoto",
/// video con lo stesso colore della foto. Il look esatto è sorvegliato da
/// `FilmCatalogMeasurementTests` (carattere misurato di ogni filtro).
struct FilmLookTests {

    static var filterNames: [String] { Array(FilterManager.shared.filters.dropFirst()) }

    @Test func everyFilterHasARecipe() {
        for name in Self.filterNames {
            #expect(FilmLook.named(name) != nil, "Manca la ricetta di \(name)")
        }
        #expect(FilmLook.all.count == Self.filterNames.count)
        #expect(FilmLook.named("Normale") == nil)
    }

    @Test(arguments: FilmLookTests.filterNames)
    func lutLoadsAndIsAccepted(name: String) throws {
        let look = try #require(FilmLook.named(name))
        guard let file = look.lutFile else { return }   // pellicole base senza LUT
        let cube = try #require(LUTFilterCache.shared.cube(named: file), "\(file).dat mancante o non valido")
        #expect([32, 64].contains(cube.dimension))
        let output = CIImage(color: .gray).cropped(to: CGRect(x: 0, y: 0, width: 4, height: 4))
            .applyingFilter("CIColorCube", parameters: ["inputCubeDimension": cube.dimension, "inputCubeData": cube.data])
        #expect(!output.extent.isEmpty)
    }

    /// I tre formati dei `.dat` (8, 16 bit, Float32) danno gli stessi valori; lunghezze sbagliate no
    @Test func lutLoaderReadsEveryFormat() throws {
        let bytes = (0..<24).map { UInt8($0 * 11) }
        let header = withUnsafeBytes(of: UInt32(2).littleEndian) { Data($0) }
        var wide = header, float = header
        for b in bytes {
            withUnsafeBytes(of: (UInt16(b) * 257).littleEndian) { wide.append(contentsOf: $0) }
            withUnsafeBytes(of: (Float(b) / 255).bitPattern.littleEndian) { float.append(contentsOf: $0) }
        }
        for raw in [header + Data(bytes), wide, float] {
            let cube = try #require(LUTLoader.decodeDAT(raw))
            #expect(cube.dimension == 2)
            let rgba = cube.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            #expect(rgba.count == 32)
            for i in 0..<8 {
                for c in 0..<3 { #expect(abs(rgba[i * 4 + c] - Float(bytes[i * 3 + c]) / 255) < 1e-5) }
                #expect(rgba[i * 4 + 3] == 1)
            }
        }
        #expect(LUTLoader.decodeDAT(header + Data(bytes.dropLast())) == nil)
    }

    /// Ogni `.dat` nel bundle appartiene a un filtro (niente LUT orfane)
    @Test func noUnusedLUTsInTheBundle() throws {
        let bundle = Bundle(for: LUTFilterCache.self)
        let files = Set((bundle.urls(forResourcesWithExtension: "dat", subdirectory: nil) ?? [])
            .map { $0.deletingPathExtension().lastPathComponent })
        let used = Set(FilmLook.all.compactMap(\.lutFile))
        #expect(!files.isEmpty)
        #expect(files == used, "Non usate: \(files.subtracting(used)), mancanti: \(used.subtracting(files))")
    }

    @Test(arguments: FilmLookTests.filterNames)
    func everyFilterChangesTheImage(name: String) {
        let input = FramePipelineTests.testInput
        let output = FramePipeline().applyFilter(named: name, intensity: 1, to: input)
        let diff = FramePipelineTests.difference(input, output, extent: input.extent)
        #expect(diff.mean > 3, "\(name) non cambia l'immagine: \(diff)")
    }

    /// Video: stesso colore della foto, ma senza la grana fissa del filtro
    @Test(arguments: ["Sicilian Mood 2", "Film 6", "Expired BW", "Cinematic 14", "KodakPortra800", "CineStill800T"])
    func videoMatchesPhotoWithoutGrain(name: String) throws {
        let input = FramePipelineTests.testInput
        let look = try #require(FilmLook.named(name))
        let photo = FramePipeline().filtered(input, look: look)
        let video = FramePipeline().filtered(input, look: look, grain: .averaged)

        // Stesso colore: le medie di zona coincidono (la grana ha media quasi nulla)
        let blur: (CIImage) -> CIImage = {
            $0.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 6]).cropped(to: input.extent)
        }
        let color = FramePipelineTests.difference(blur(photo), blur(video), extent: input.extent.insetBy(dx: 12, dy: 12))
        #expect(color.mean < 3, "\(name): colore \(color)")

        // Senza grana: l'uscita video è liscia quanto l'ingresso
        let grainPhoto = FramePipelineTests.difference(photo, blur(photo), extent: input.extent.insetBy(dx: 12, dy: 12))
        let grainVideo = FramePipelineTests.difference(video, blur(video), extent: input.extent.insetBy(dx: 12, dy: 12))
        #expect(grainVideo.mean < grainPhoto.mean, "\(name): grana foto \(grainPhoto), video \(grainVideo)")
    }

    /// FC5: nell'export (più grande dell'anteprima) la grana del filtro va ingrandita, altrimenti
    /// ridotta alla misura dell'anteprima quasi sparisce.
    @Test func scaledGrainMatchesPreviewWhenDownsampled() throws {
        let look = try #require(FilmLook.named("Expired 4"))
        let pipeline = FramePipeline()
        let preview = CGRect(x: 0, y: 0, width: 200, height: 200)
        let gray = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5))
        let previewGrain = Self.grain(pipeline.filtered(gray.cropped(to: preview), look: look), extent: preview)

        let export = CGRect(x: 0, y: 0, width: 400, height: 400)
        func downsampled(_ options: FilmGrainOptions) -> Double {
            let big = pipeline.filtered(gray.cropped(to: export), look: look, grain: options)
            let small = big.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: 0.5])
                .cropped(to: preview)
            return Self.grain(small, extent: preview.insetBy(dx: 4, dy: 4))
        }
        let scaled = downsampled(FilmGrainOptions(scale: 2))
        let unscaled = downsampled(.standard)
        #expect(abs(scaled - previewGrain) / previewGrain < 0.35, "anteprima \(previewGrain), export \(scaled)")
        #expect(unscaled < previewGrain * 0.75, "senza scala \(unscaled)")
    }

    /// Differenza media tra pixel vicini (0…255)
    static func grain(_ image: CIImage, extent: CGRect) -> Double {
        let px = FramePipelineTests.pixels(image, extent: extent)
        let w = Int(extent.width), h = Int(extent.height)
        var sum = 0.0, n = 0.0
        for y in 0..<h {
            for x in 1..<w {
                let i = (y * w + x) * 4
                sum += abs(Double(px[i + 1]) - Double(px[i - 3])); n += 1
            }
        }
        return sum / n
    }

    @Test func uiImagePathKeepsScaleAndOrientation() throws {
        let cg = try #require(FramePipelineTests.cameraContext.createCGImage(FramePipelineTests.testInput,
                                                                            from: FramePipelineTests.testInput.extent))
        let image = UIImage(cgImage: cg, scale: 3, orientation: .right)
        let out = try #require(FilterManager.shared.applyFilter(named: "Film 2", to: image))
        #expect(out.scale == 3 && out.imageOrientation == .right && out.size == image.size)
        #expect(FilterManager.shared.applyFilter(named: "Filtro inesistente", to: image) == nil)
    }
}
