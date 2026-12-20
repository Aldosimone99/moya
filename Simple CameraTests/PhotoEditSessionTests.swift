import Testing
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import Simple_Camera

/// Apertura dell'originale (`PhotoEditSource`) e salvataggio delle modifiche (`PhotoEditStore`).
struct PhotoEditSessionTests {

    // MARK: - PhotoEditSource

    @Test func smallFileIsNotDownscaled() throws {
        let url = try Self.writeJPEG(width: 800, height: 600)
        let source = PhotoEditSource.file(url)
        #expect(source.pixelSize == CGSize(width: 800, height: 600))
        #expect(!source.needsDownscale)
        let base = try #require(source.editingBase())
        #expect(base.size == CGSize(width: 800, height: 600))
    }

    @Test func largeFileBaseIsAboutThreeMegapixels() throws {
        let url = try Self.writeJPEG(width: 4032, height: 3024)
        let source = PhotoEditSource.file(url)
        #expect(source.needsDownscale)
        let base = try #require(source.editingBase())
        let pixels = base.size.width * base.size.height * base.scale * base.scale
        #expect(abs(pixels - PhotoEditSource.maxEditingPixels) / PhotoEditSource.maxEditingPixels < 0.01)
        #expect(abs(base.size.width / base.size.height - 4032.0 / 3024.0) < 0.01)
        #expect(base.imageOrientation == .up)
    }

    /// Zoom: la base di dettaglio ha più pixel della base di editing, fino a ~12 MP
    @Test func detailBaseIsLargerThanTheEditingBase() throws {
        let url = try Self.writeJPEG(width: 4032, height: 3024)
        let source = PhotoEditSource.file(url)
        let base = try #require(source.editingBase())
        let detail = try #require(source.detailBase())
        #expect(detail.size.width > base.size.width * 1.5)
        #expect(detail.size.width * detail.size.height <= PhotoEditSource.maxDetailPixels * 1.01)
        #expect(abs(detail.size.width / detail.size.height - base.size.width / base.size.height) < 0.01)
    }

    @Test func smallFileHasNoDetailBase() throws {
        let url = try Self.writeJPEG(width: 800, height: 600)
        #expect(PhotoEditSource.file(url).detailBase() == nil)
    }

    /// Anche una foto piccola esce dritta (orientamento applicato ai pixel)
    @Test func smallRotatedFileBaseIsUpright() throws {
        let url = try Self.writeJPEG(width: 800, height: 600, orientation: 6)
        let base = try #require(PhotoEditSource.file(url).editingBase())
        #expect(base.imageOrientation == .up)
        #expect(base.size == CGSize(width: 600, height: 800))
    }

    @Test func exifOrientationIsAppliedToTheBase() throws {
        // Orientamento EXIF 6 (ruotata di 90°): la base deve essere verticale
        let url = try Self.writeJPEG(width: 4032, height: 3024, orientation: 6)
        let source = PhotoEditSource.file(url)
        #expect(source.pixelSize == CGSize(width: 3024, height: 4032))
        let base = try #require(source.editingBase())
        #expect(base.size.height > base.size.width)
    }

    @Test func memoryThresholdUsesPixelsNotPoints() {
        // 1400×1100 punti a scala 2 = 6,2 MP: va ridotta (prima la soglia guardava i punti, 1,5 MP)
        let image = Self.image(size: CGSize(width: 1400, height: 1100), scale: 2)
        let source = PhotoEditSource.memory(image)
        #expect(source.needsDownscale)
        let base = source.editingBase()!
        let pixels = base.size.width * base.size.height * base.scale * base.scale
        #expect(pixels <= PhotoEditSource.maxEditingPixels * 1.01)
    }

    @Test func fullResolutionDecodesTheWholeFile() throws {
        let url = try Self.writeJPEG(width: 4032, height: 3024)
        let full = try #require(PhotoEditSource.file(url).fullResolution())
        #expect(full.size.width * full.scale == 4032)
    }

    // MARK: - PhotoEditStore

    @Test func saveAndLoadThroughJSON() throws {
        let dir = try Self.tempDirectory()
        var state = PhotoEditState()
        state.filterID = "Sicilian Mood 3"
        state.filterIntensity = 0.65
        state.exposure = 0.4
        state.filmGrainIntensity = 0.5
        PhotoEditStore.save(state, includeVintageLook: false, identifier: "a",
                            directory: dir, removeLegacy: { _ in })
        #expect(FileManager.default.fileExists(atPath: PhotoEditStore.fileURL(for: "a", in: dir).path))

        let loaded = PhotoEditStore.load(identifier: "a", directory: dir, legacy: { _ in nil })
        #expect(loaded == state)
    }

    @Test func savingNoChangesRemovesTheFile() throws {
        let dir = try Self.tempDirectory()
        var state = PhotoEditState()
        state.exposure = 0.2
        PhotoEditStore.save(state, includeVintageLook: false, identifier: "b",
                            directory: dir, removeLegacy: { _ in })
        PhotoEditStore.save(PhotoEditState(), includeVintageLook: false, identifier: "b",
                            directory: dir, removeLegacy: { _ in })
        #expect(!FileManager.default.fileExists(atPath: PhotoEditStore.fileURL(for: "b", in: dir).path))
    }

    @Test func legacyEntryIsReadAndRemovedOnSave() throws {
        let dir = try Self.tempDirectory()
        let legacy: (String) -> (filterID: String?, adjustments: [String: Any]?)? = { id in
            id == "c" ? ("KodakGold200", ["contrast": CGFloat(1.3)]) : nil
        }
        let loaded = try #require(PhotoEditStore.load(identifier: "c", directory: dir, legacy: legacy))
        #expect(loaded.filterID == "KodakGold200")
        #expect(loaded.contrast == 1.3)

        var removed: [String] = []
        PhotoEditStore.save(loaded, includeVintageLook: false, identifier: "c",
                            directory: dir, removeLegacy: { removed.append($0) })
        #expect(removed == ["c"])
    }

    @Test func missingEditsLoadAsNil() throws {
        let dir = try Self.tempDirectory()
        #expect(PhotoEditStore.load(identifier: "none", directory: dir, legacy: { _ in nil }) == nil)
    }

    /// Le foto salvate prima della fase 8b (senza intensità) si aprono col filtro al 100%
    @Test func jsonWithoutIntensityLoadsAtFullStrength() throws {
        let dir = try Self.tempDirectory()
        let json = #"{"filter":"Film 4","lastEdited":1,"version":1}"#
        try json.write(to: PhotoEditStore.fileURL(for: "d", in: dir), atomically: true, encoding: .utf8)
        let loaded = try #require(PhotoEditStore.load(identifier: "d", directory: dir, legacy: { _ in nil }))
        #expect(loaded.filterID == "Film 4")
        #expect(loaded.filterIntensity == 1)
    }

    // MARK: - Helper

    static func tempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func image(size: CGSize, scale: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.orange.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor.blue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: size.width / 2, height: size.height / 3))
        }
    }

    /// Scrive un JPEG di prova con l'orientamento EXIF indicato.
    static func writeJPEG(width: Int, height: Int, orientation: UInt32 = 1) throws -> URL {
        let cg = image(size: CGSize(width: width, height: height), scale: 1).cgImage!
        let url = try tempDirectory().appendingPathComponent("original.jpg")
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cg, [kCGImagePropertyOrientation: orientation,
                                              kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        return url
    }
}
