import Testing
import UIKit
import CoreImage
import ImageIO
@testable import Simple_Camera

/// Fogli di confronto dei filtri, da guardare a occhio per decidere cosa tenere
/// (task-filtri.md, fase A). Gira solo se si chiede:
///
///     TEST_RUNNER_FILTER_SHEET_OUTPUT=<cartella> \
///     TEST_RUNNER_FILTER_SHEET_INPUT=<cartella di foto>   (facoltativo) \
///     xcodebuild test ... -only-testing:"Simple CameraTests/FilterComparisonSheetTests"
///
/// Scrive un JPEG per famiglia (una riga per filtro, una colonna per foto, l'originale in cima)
/// e uno per foto con tutti i filtri. I filtri che la misura propone di togliere hanno
/// l'etichetta rossa col sostituto. Grana del filtro sostituita dalla sua media, per
/// confrontare solo il colore.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["FILTER_SHEET_OUTPUT"] != nil))
struct FilterComparisonSheetTests {

    /// Filtri proposti per la rimozione (filtro → sostituto), segnati in rosso sui fogli.
    /// La proposta di task-filtri.md §2 è stata applicata il 20/12/2026 (`FilterCatalog.removedIDs`).
    static let proposedRemovals: [String: String] = [:]

    static let cell = 320
    static let labelWidth = 260

    @Test func writeComparisonSheets() throws {
        let env = ProcessInfo.processInfo.environment
        let output = URL(fileURLWithPath: try #require(env["FILTER_SHEET_OUTPUT"]))
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let photos = Self.loadPhotos(from: env["FILTER_SHEET_INPUT"])
        #expect(!photos.isEmpty)

        // Tutte le uscite, una volta sola: [id filtro][foto]
        var cells: [String: [UIImage]] = [:]
        for info in FilterCatalog.all {
            let look = try #require(info.look, "\(info.id) senza ricetta")
            cells[info.id] = photos.map { Self.render(FramePipeline.shared.filtered($0, look: look, grain: .averaged)) }
        }
        let originals = photos.map { Self.render($0) }

        // Un foglio per famiglia
        for category in FilterCategory.allCases {
            let infos = FilterCatalog.filters(in: category)
            guard !infos.isEmpty else { continue }
            var rows: [(title: String, subtitle: String, removal: String?, images: [UIImage])] =
                [("Originale", "", nil, originals)]
            rows += infos.map { ($0.displayName, $0.id, Self.proposedRemovals[$0.id], cells[$0.id]!) }
            let sheet = Self.familySheet(rows: rows)
            try Self.write(sheet, to: output.appendingPathComponent("famiglia-\(category.rawValue).jpg"))
        }

        // Un foglio per foto con tutti i filtri
        for (index, original) in originals.enumerated() {
            var tiles: [(String, String?, UIImage)] = [("Originale", nil, original)]
            tiles += FilterCatalog.all.map { (Self.title(of: $0), Self.proposedRemovals[$0.id], cells[$0.id]![index]) }
            try Self.write(Self.photoSheet(tiles: tiles), to: output.appendingPathComponent("foto-\(index + 1).jpg"))
        }
    }

    // MARK: - Foto

    /// Foto della cartella (ritagliate quadrate a `cell` px, orientamento applicato);
    /// senza cartella, la tavola colori di `FilmCatalogChart`.
    static func loadPhotos(from folder: String?) -> [CIImage] {
        let exts: Set<String> = ["jpg", "jpeg", "heic", "png"]
        let urls = folder.flatMap { try? FileManager.default.contentsOfDirectory(
            at: URL(fileURLWithPath: $0), includingPropertiesForKeys: nil) }?
            .filter { exts.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []
        let images: [CGImage] = urls.compactMap { url in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: cell * 3
            ] as CFDictionary)
        }
        let sources = images.isEmpty ? [FilmCatalogChart.image().cgImage!] : images
        return sources.map { cg in
            let image = CIImage(cgImage: cg)
            let side = min(image.extent.width, image.extent.height)
            let crop = CGRect(x: (image.extent.width - side) / 2, y: (image.extent.height - side) / 2,
                              width: side, height: side)
            let scale = CGFloat(cell) / side
            return image.cropped(to: crop)
                .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY)
                    .concatenating(CGAffineTransform(scaleX: scale, y: scale)))
                .cropped(to: CGRect(x: 0, y: 0, width: cell, height: cell))
        }
    }

    static func render(_ image: CIImage) -> UIImage {
        let rect = CGRect(x: 0, y: 0, width: cell, height: cell)
        let cg = FramePipeline.sharedContext.createCGImage(image, from: rect, format: .RGBA8,
                                                           colorSpace: FilmLook.sRGB)!
        return UIImage(cgImage: cg)
    }

    // MARK: - Fogli

    static func familySheet(rows: [(title: String, subtitle: String, removal: String?, images: [UIImage])]) -> UIImage {
        let columns = rows.first?.images.count ?? 0
        let gap = 4
        let size = CGSize(width: labelWidth + columns * (cell + gap), height: rows.count * (cell + gap))
        return draw(size: size) {
            for (r, row) in rows.enumerated() {
                let y = CGFloat(r * (cell + gap))
                label(row.title, subtitle: row.subtitle, removal: row.removal,
                      in: CGRect(x: 12, y: y + 12, width: CGFloat(labelWidth - 24), height: CGFloat(cell - 24)))
                for (c, image) in row.images.enumerated() {
                    image.draw(in: CGRect(x: CGFloat(labelWidth + c * (cell + gap)), y: y,
                                          width: CGFloat(cell), height: CGFloat(cell)))
                }
            }
        }
    }

    static func photoSheet(tiles: [(String, String?, UIImage)]) -> UIImage {
        let columns = 8, caption = 64, gap = 4
        let rows = (tiles.count + columns - 1) / columns
        let size = CGSize(width: columns * (cell + gap), height: rows * (cell + caption))
        return draw(size: size) {
            for (i, tile) in tiles.enumerated() {
                let x = CGFloat((i % columns) * (cell + gap)), y = CGFloat((i / columns) * (cell + caption))
                tile.2.draw(in: CGRect(x: x, y: y, width: CGFloat(cell), height: CGFloat(cell)))
                label(tile.0, subtitle: "", removal: tile.1,
                      in: CGRect(x: x + 6, y: y + CGFloat(cell) + 4, width: CGFloat(cell - 12), height: CGFloat(caption - 8)))
            }
        }
    }

    /// Nome mostrato, con l'id se è diverso (gli Expired sono rinumerati: task-filtri.md usa gli id)
    static func title(of info: FilterInfo) -> String {
        info.displayName == info.id ? info.displayName : "\(info.displayName) [\(info.id)]"
    }

    static func label(_ title: String, subtitle: String, removal: String?, in rect: CGRect) {
        let text = NSMutableAttributedString(string: title, attributes: [
            .font: UIFont.boldSystemFont(ofSize: 22),
            .foregroundColor: removal == nil ? UIColor.white : UIColor.systemRed
        ])
        if !subtitle.isEmpty && subtitle != title {
            text.append(NSAttributedString(string: "\n\(subtitle)", attributes: [
                .font: UIFont.systemFont(ofSize: 15), .foregroundColor: UIColor.lightGray
            ]))
        }
        if let removal {
            text.append(NSAttributedString(string: "\nproposta: togliere → \(FilterCatalog.info(for: removal).map(title(of:)) ?? removal)", attributes: [
                .font: UIFont.systemFont(ofSize: 15), .foregroundColor: UIColor.systemRed
            ]))
        }
        text.draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
    }

    static func draw(size: CGSize, _ body: () -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(white: 0.07, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            body()
        }
    }

    static func write(_ image: UIImage, to url: URL) throws {
        try #require(image.jpegData(compressionQuality: 0.88)).write(to: url)
    }
}
