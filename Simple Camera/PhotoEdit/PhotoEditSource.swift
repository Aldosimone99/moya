import UIKit
import ImageIO

/// Da dove arriva l'originale dell'editor e come se ne ricava la base di editing.
///
/// Con un file su disco l'originale non viene decodificato all'apertura: la base ridotta
/// (~3 MP) si legge con `CGImageSource` (miniatura con orientamento applicato), e l'immagine
/// intera si decodifica solo al salvataggio. Una foto da 48 MP non occupa più ~190 MB
/// per tutta la sessione.
enum PhotoEditSource {
    case memory(UIImage)
    case file(URL)

    /// Pixel massimi della base di editing (~3 MP)
    static let maxEditingPixels: CGFloat = 2048 * 1536

    /// Dimensioni in pixel dell'originale, con l'orientamento già applicato.
    var pixelSize: CGSize? {
        switch self {
        case .memory(let image):
            return CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        case .file(let url):
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? CGFloat,
                  let h = props[kCGImagePropertyPixelHeight] as? CGFloat else { return nil }
            let orientation = (props[kCGImagePropertyOrientation] as? UInt32) ?? 1
            // Orientamenti EXIF 5–8 scambiano larghezza e altezza
            return orientation >= 5 ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
        }
    }

    /// `true` se l'originale supera la soglia e va ridotto per l'editing.
    var needsDownscale: Bool {
        guard let size = pixelSize else { return false }
        return size.width * size.height > Self.maxEditingPixels
    }

    /// Pixel massimi della base di dettaglio, caricata quando si zooma (~12 MP, ~48 MB)
    static let maxDetailPixels: CGFloat = 4096 * 3072

    /// Base di editing: originale ridotta a ~3 MP, orientamento `.up`.
    func editingBase() -> UIImage? {
        base(maxPixels: Self.maxEditingPixels)
    }

    /// Base per lo zoom: originale ridotta a ~12 MP (o intera se più piccola). `nil` se non
    /// avrebbe più pixel della base di editing.
    func detailBase() -> UIImage? {
        guard needsDownscale else { return nil }
        return base(maxPixels: Self.maxDetailPixels)
    }

    /// Originale ridotta a `maxPixels`, orientamento `.up`.
    func base(maxPixels: CGFloat) -> UIImage? {
        guard let size = pixelSize, size.width > 0, size.height > 0 else { return nil }
        let pixels = size.width * size.height
        guard pixels > maxPixels else {
            // Da file, intera ma con l'orientamento applicato (come le basi ridotte)
            if case .file = self, let full = fullResolution(), full.imageOrientation != .up {
                return thumbnail(maxPixelSize: max(size.width, size.height))
            }
            return fullResolution()
        }
        let scale = sqrt(maxPixels / pixels)
        let target = CGSize(width: size.width * scale, height: size.height * scale)

        switch self {
        case .memory(let image):
            // Stesso ridimensionamento di prima (UIKit, orientamento applicato); la soglia ora è in pixel
            let points = CGSize(width: target.width / image.scale, height: target.height / image.scale)
            return image.resized(to: points)
        case .file:
            return thumbnail(maxPixelSize: max(target.width, target.height))
        }
    }

    private func thumbnail(maxPixelSize: CGFloat) -> UIImage? {
        guard case .file(let url) = self,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxPixelSize.rounded())
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg, scale: 1, orientation: .up)
    }

    /// EXIF, TIFF e GPS dell'originale (solo da file: un'immagine in memoria non li ha).
    func metadata() -> [CFString: Any]? {
        guard case .file(let url) = self else { return nil }
        return PhotoEditExporter.metadata(of: url)
    }

    /// Originale a piena risoluzione. Per un file viene decodificato a ogni chiamata: usarla
    /// solo al salvataggio (anche fuori dal main thread).
    func fullResolution() -> UIImage? {
        switch self {
        case .memory(let image):
            return image
        case .file(let url):
            return UIImage(contentsOfFile: url.path)
        }
    }
}

private extension UIImage {
    /// Ridimensionata, con l'orientamento applicato
    func resized(to size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        switch cgImage?.alphaInfo {
        case .none?, .noneSkipFirst?, .noneSkipLast?: format.opaque = true
        default: format.opaque = false
        }
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
