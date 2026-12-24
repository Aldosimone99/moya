import Testing
import UIKit
import CoreImage
@testable import Simple_Camera

/// Catalogo tipizzato dei filtri (F3/F4, FC6) e miniature generate dalla foto (F2).
struct FilterCatalogTests {

    static let bundle = Bundle(for: LUTFilterCache.self)

    @Test func catalogDrivesFilterManagerAndRecipes() {
        let ids = FilterCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count, "Id duplicati")
        #expect(FilterManager.shared.filters == [FilterCatalog.noneID] + ids)
        #expect(Set(ids) == Set(FilmLook.all.map(\.name)))
        #expect(FilterCatalog.all.allSatisfy { $0.look != nil })
    }

    /// Gli id sono salvati nelle modifiche delle foto: non vanno rinominati
    @Test func savedIdsStayStable() {
        for id in ["Kodak Ektar", "KodakGold200", "KodakPortra400", "KodakPortra800", "CineStill800T",
                   "Ilford HP5", "Fuji Velvia", "Sicilian Mood 7", "Film 1", "Expired 17", "Expired BW",
                   "Expired Sepia", "Cinematic 16", "Retro Airy", "Retro Neon"] {
            #expect(FilterCatalog.info(for: id) != nil, "\(id) non è più nel catalogo")
        }
    }

    @Test func categoriesMatchTheBar() {
        #expect(FilterCatalog.filters(in: .base).count == 7)
        #expect(FilterCatalog.filters(in: .sicilianMood).count == 5)
        #expect(FilterCatalog.filters(in: .film).count == 5)
        #expect(FilterCatalog.filters(in: .expired).count == 12)
        #expect(FilterCatalog.filters(in: .cinematic).count == 13)
        #expect(FilterCatalog.filters(in: .retro).count == 12)
        #expect(FilterCatalog.all.count == 54)
        #expect(FilterCategory.folders.allSatisfy { !FilterCatalog.filters(in: $0).isEmpty })
    }

    @Test func everyFilterAndFolderHasAThumbnail() {
        for info in FilterCatalog.all {
            #expect(UIImage(named: info.thumbnailAsset, in: Self.bundle, with: nil) != nil, "Manca \(info.thumbnailAsset)")
        }
        for folder in FilterCategory.folders {
            #expect(UIImage(named: folder.folderThumbnail, in: Self.bundle, with: nil) != nil, "Manca \(folder.folderThumbnail)")
        }
    }

    /// FC6: nei nomi mostrati non compaiono i nomi delle aziende
    @Test func displayNamesHaveNoCompanyNames() {
        for info in FilterCatalog.all {
            #expect(!info.displayName.isEmpty)
            for brand in ["Kodak", "Fuji", "Ilford", "CineStill"] {
                #expect(!info.displayName.localizedCaseInsensitiveContains(brand), "\(info.displayName)")
            }
        }
        #expect(FilterCatalog.displayName(for: "Expired BW") == "Expired B&W")
        // Nessun buco dopo le rimozioni: i nomi mostrati sono numerati di seguito, gli id restano
        #expect(FilterCatalog.displayName(for: "Expired 3") == "Expired 2")
        #expect(FilterCatalog.displayName(for: "Expired 17") == "Expired 10")
        #expect(FilterCatalog.displayName(for: "Expired 7") == "Expired 1")
        #expect(FilterCatalog.displayName(for: "Sicilian Mood 7") == "Sicilian Mood 5")
        #expect(FilterCatalog.displayName(for: "Film 9") == "Film B&W")
        #expect(FilterCatalog.displayName(for: "Cinematic 14") == "Cinematic 11")
        #expect(FilterCatalog.displayName(for: "Cinematic 15") == "Cinematic B&W 1")
        #expect(FilterCatalog.displayName(for: "Cinematic 16") == "Cinematic B&W 2")
        for category in FilterCategory.folders {
            let numbers = FilterCatalog.filters(in: category).filter { !$0.displayName.contains("B&W") }.compactMap { Int($0.displayName.split(separator: " ").last ?? "") }
            #expect(numbers == Array(1..<numbers.count + 1), "\(category.title): \(numbers)")
        }
        #expect(FilterCatalog.displayName(for: FilterCatalog.noneID) == FilterCatalog.noneID)
    }

    /// I filtri tolti (Expired 7, doppione di Expired 1, e i 20 quasi uguali del 20/12/2026):
    /// le modifiche salvate con il loro id si aprono col sostituto, in foto e video.
    @Test(arguments: FilterCatalog.removedIDs.map { ($0.key, $0.value) })
    func removedFilterOpensAsItsReplacement(removed: String, replacement: String) {
        #expect(!FilterManager.shared.filters.contains(removed))
        #expect(FilterCatalog.info(for: removed)?.id == replacement)
        #expect(FilmLook.named(removed)?.name == replacement)
        #expect(FilterManager.shared.filterIndex(for: removed) == FilterManager.shared.filterIndex(for: replacement))
        #expect(FilterManager.shared.filterIndex(for: removed) != nil)
        #expect(PhotoEditState(filterID: removed, adjustments: nil).filterID == replacement)
        // Il sostituto non è a sua volta un filtro tolto
        #expect(FilterCatalog.removedIDs[replacement] == nil)
        #expect(UIImage(named: removed.replacingOccurrences(of: " ", with: "").lowercased(), in: Self.bundle, with: nil) == nil)
    }

    @Test func removedLUTsAreNotInTheBundle() {
        for file in ["EXPIRED 7", "sicilianmood3", "FILM 10", "EXPIRED 15", "CINEMATIC 17"] {
            #expect(Self.bundle.url(forResource: file, withExtension: "dat") == nil, "\(file)")
        }
    }

    // MARK: - Miniature

    static func photo() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600), format: format).image { ctx in
            let colors: [UIColor] = [.systemTeal, .orange, .brown, .systemGreen]
            for (i, c) in colors.enumerated() {
                c.setFill()
                ctx.fill(CGRect(x: i * 200, y: 0, width: 200, height: 600))
            }
        }
    }

    @Test func aspectFillCropsToCardSize() {
        let small = FilterThumbnailRenderer.aspectFill(Self.photo(), to: FilterThumbnailRenderer.pixelSize)
        #expect(small.size == FilterThumbnailRenderer.pixelSize)
        #expect(small.scale == 1)
    }

    @Test func thumbnailShowsTheFilter() throws {
        let small = FilterThumbnailRenderer.aspectFill(Self.photo(), to: FilterThumbnailRenderer.pixelSize)
        let input = CIImage(cgImage: try #require(small.cgImage))
        let renderer = FilterThumbnailRenderer()
        let look = try #require(FilmLook.named("Expired BW"))
        let thumb = try #require(renderer.render(input, look: look))
        #expect(thumb.size == FilterThumbnailRenderer.pixelSize)
        let diff = try #require(PhotoEditRendererTests.difference(thumb, small))
        #expect(diff.mean > 5)
    }

    @MainActor
    @Test func thumbnailsArriveForRequestedFilters() async throws {
        let renderer = FilterThumbnailRenderer()
        renderer.setSource(Self.photo())
        for _ in 0..<200 where renderer.source == nil { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(renderer.source != nil)

        renderer.request("Film 2")
        renderer.request("Filtro inesistente")
        for _ in 0..<300 where renderer.images["Film 2"] == nil { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(renderer.images["Film 2"] != nil)
        #expect(renderer.images["Filtro inesistente"] == nil)

        // Nuova sorgente: le miniature vecchie spariscono
        renderer.setSource(nil)
        #expect(renderer.images.isEmpty && renderer.source == nil)
    }
}
