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
        state.filterIndex = 3
        state.exposure = 0.4
        state.filmGrainIntensity = 0.5
        PhotoEditStore.save(state, includeVintageLook: false, filterName: "Filtro3", identifier: "a",
                            directory: dir, removeLegacy: { _ in })
        #expect(FileManager.default.fileExists(atPath: PhotoEditStore.fileURL(for: "a", in: dir).path))

        let loaded = PhotoEditStore.load(identifier: "a", directory: dir,
                                         filterIndexForName: { $0 == "Filtro3" ? 3 : nil },
                                         legacy: { _ in nil })
        #expect(loaded == state)
    }

    @Test func savingNoChangesRemovesTheFile() throws {
        let dir = try Self.tempDirectory()
        var state = PhotoEditState()
        state.exposure = 0.2
        PhotoEditStore.save(state, includeVintageLook: false, filterName: nil, identifier: "b",
                            directory: dir, removeLegacy: { _ in })
        PhotoEditStore.save(PhotoEditState(), includeVintageLook: false, filterName: nil, identifier: "b",
                            directory: dir, removeLegacy: { _ in })
        #expect(!FileManager.default.fileExists(atPath: PhotoEditStore.fileURL(for: "b", in: dir).path))
    }

    @Test func legacyEntryIsReadAndRemovedOnSave() throws {
        let dir = try Self.tempDirectory()
        let legacy: (String) -> (filterIndex: Int, adjustments: [String: Any]?)? = { id in
            id == "c" ? (2, ["contrast": CGFloat(1.3)]) : nil
        }
        let loaded = try #require(PhotoEditStore.load(identifier: "c", directory: dir,
                                                      filterIndexForName: { _ in nil }, legacy: legacy))
        #expect(loaded.filterIndex == 2)
        #expect(loaded.contrast == 1.3)

        var removed: [String] = []
        PhotoEditStore.save(loaded, includeVintageLook: false, filterName: "F", identifier: "c",
                            directory: dir, removeLegacy: { removed.append($0) })
        #expect(removed == ["c"])
    }

    @Test func missingEditsLoadAsNil() throws {
        let dir = try Self.tempDirectory()
        #expect(PhotoEditStore.load(identifier: "none", directory: dir,
                                    filterIndexForName: { _ in nil }, legacy: { _ in nil }) == nil)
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
