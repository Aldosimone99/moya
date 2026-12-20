import UIKit
import ImageIO
import UniformTypeIdentifiers

/// Codifica del risultato dell'editor in JPEG, fuori dal main thread.
///
/// Prima la foto editata passava da `UIImage.jpegData` due volte (0,95 nell'editor e 0,98
/// nella Home, sul main thread), in sRGB e senza metadati. Qui:
/// - **R5** i pixel restano in Display P3 (il profilo viaggia nel file);
/// - **R6** EXIF, TIFF e GPS dell'originale vengono copiati, con l'orientamento del risultato;
/// - **R7** una sola compressione: la Home scrive questi byte così come sono.
enum PhotoEditExporter {

    static let jpegQuality: CGFloat = 0.95

    /// JPEG dell'immagine con i metadati dell'originale.
    /// - Parameters:
    ///   - metadata: proprietà dell'originale (`CGImageSourceCopyPropertiesAtIndex`), se esistono.
    ///   - removeLocation: toglie il GPS (per la condivisione).
    static func jpegData(
        from image: UIImage,
        metadata: [CFString: Any]?,
        quality: CGFloat = jpegQuality,
        removeLocation: Bool = false
    ) -> Data? {
        guard let cgImage = image.cgImage ?? renderedCGImage(image) else { return nil }
        // `image.cgImage` non ha l'orientamento applicato: lo si scrive nel tag EXIF
        let orientation = image.cgImage == nil ? .up : CGImagePropertyOrientation(image.imageOrientation)
        let properties = Self.properties(from: metadata ?? [:], width: cgImage.width, height: cgImage.height,
                                         orientation: orientation, quality: quality, removeLocation: removeLocation)

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    /// Proprietà da scrivere: quelle dell'originale, con dimensioni e orientamento del risultato.
    static func properties(
        from metadata: [CFString: Any],
        width: Int,
        height: Int,
        orientation: CGImagePropertyOrientation,
        quality: CGFloat,
        removeLocation: Bool
    ) -> [CFString: Any] {
        var properties = metadata
        // Le dimensioni, la profondità e il profilo sono quelli dell'immagine nuova
        for key in [kCGImagePropertyPixelWidth, kCGImagePropertyPixelHeight, kCGImagePropertyDepth,
                    kCGImagePropertyColorModel, kCGImagePropertyProfileName, kCGImagePropertyHasAlpha,
                    kCGImagePropertyJFIFDictionary] {
            properties[key] = nil
        }
        properties[kCGImagePropertyOrientation] = orientation.rawValue
        if var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = orientation.rawValue
            properties[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = width
            exif[kCGImagePropertyExifPixelYDimension] = height
            properties[kCGImagePropertyExifDictionary] = exif
        }
        if removeLocation {
            properties[kCGImagePropertyGPSDictionary] = nil
        }
        properties[kCGImageDestinationLossyCompressionQuality] = quality
        return properties
    }

    /// Metadati del file (EXIF, TIFF, GPS…); `nil` se il file non si legge.
    static func metadata(of url: URL) -> [CFString: Any]? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    }

    /// Per le `UIImage` senza `CGImage` (es. da `CIImage`): disegna con l'orientamento applicato.
    private static func renderedCGImage(_ image: UIImage) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(at: .zero)
        }.cgImage
    }
}

extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
