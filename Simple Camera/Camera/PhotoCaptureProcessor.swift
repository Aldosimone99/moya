import CoreImage
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Risultato di uno scatto: l'immagine per la UI e il JPEG già codificato, con i metadati
/// dello scatto (EXIF, GPS, TIFF) e il profilo Display P3, da scrivere su disco così com'è.
struct CaptureResult {
    let image: UIImage
    let jpegData: Data
}

/// Tutto ciò che serve per trasformare i dati grezzi dello scatto nella foto finale.
struct PhotoCaptureRequest {
    /// JPEG/HEIC prodotto da `AVCapturePhoto.fileDataRepresentation()`.
    let data: Data
    /// Specchia in orizzontale (fotocamera frontale).
    let mirror: Bool
    /// Rapporto larghezza/altezza del formato scelto (3:4 → 0.75, 9:16 → 0.5625).
    let targetAspect: CGFloat
    /// Filtro da applicare (già legato a nome e intensità dal chiamante), se c'è.
    let filter: ((CIImage) -> CIImage)?
    /// Grana da applicare dopo il filtro, se attiva.
    let grain: CleanGrainConfig?
    /// Qualità del JPEG finale (0…1).
    var jpegQuality: CGFloat = 0.98
}

enum PhotoCaptureError: Error {
    case unreadableData
    case renderFailed
}

/// Elabora la foto scattata fuori dal main thread: orientamento EXIF, specchio, crop nel
/// formato scelto, filtro e grana nello stesso grafo `CIImage` a piena risoluzione,
/// con un solo render finale (prima c'erano fino a quattro render e conversioni `UIImage`).
final class PhotoCaptureProcessor {

    static let shared = PhotoCaptureProcessor()

    private let queue = DispatchQueue(label: "moya.photo.processing", qos: .userInitiated)
    private let colorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!
    private lazy var context = CIContext(options: [
        .workingColorSpace: colorSpace,
        .outputColorSpace: colorSpace,
        .cacheIntermediates: false
    ])

    /// Elabora in background e richiama `completion` sul main thread.
    func process(_ request: PhotoCaptureRequest,
                 completion: @escaping (Result<CaptureResult, Error>) -> Void) {
        queue.async { [self] in
            let result = Result { try processSynchronously(request) }
            DispatchQueue.main.async { completion(result) }
        }
    }

    /// Versione sincrona (usata dai test e da `process`). Da non chiamare dal main thread.
    func processSynchronously(_ request: PhotoCaptureRequest) throws -> CaptureResult {
        try autoreleasepool {
            // L'orientamento EXIF viene applicato qui: l'immagine esce sempre "dritta".
            guard var image = CIImage(data: request.data,
                                      options: [.applyOrientationProperty: true]) else {
                throw PhotoCaptureError.unreadableData
            }
            image = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX,
                                                            y: -image.extent.minY))

            if request.mirror {
                image = image
                    .transformed(by: CGAffineTransform(scaleX: -1, y: 1))
                    .transformed(by: CGAffineTransform(translationX: image.extent.width, y: 0))
            }

            let cropRect = Self.centeredCrop(of: image.extent.size, aspect: request.targetAspect)
            image = image
                .cropped(to: cropRect)
                .transformed(by: CGAffineTransform(translationX: -cropRect.minX, y: -cropRect.minY))

            if let filter = request.filter {
                image = filter(image)
            }
            if let grain = request.grain {
                image = CleanGrainProcessor.shared.grainedImage(from: image, config: grain)
            }

            let output = CGRect(origin: .zero, size: cropRect.size)
            guard let cgImage = context.createCGImage(image, from: output,
                                                      format: .RGBA8, colorSpace: colorSpace) else {
                throw PhotoCaptureError.renderFailed
            }
            let jpeg = try Self.encodeJPEG(cgImage, sourceData: request.data, quality: request.jpegQuality)
            return CaptureResult(image: UIImage(cgImage: cgImage, scale: 1, orientation: .up), jpegData: jpeg)
        }
    }

    /// Codifica in JPEG conservando i metadati dello scatto originale. L'orientamento è già
    /// applicato ai pixel, quindi il tag diventa 1 e le dimensioni si aggiornano.
    static func encodeJPEG(_ image: CGImage, sourceData: Data, quality: CGFloat) throws -> Data {
        var properties: [CFString: Any] = [:]
        if let source = CGImageSourceCreateWithData(sourceData as CFData, nil),
           let meta = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            properties = meta
        }
        properties[kCGImagePropertyOrientation] = 1
        properties[kCGImagePropertyPixelWidth] = image.width
        properties[kCGImagePropertyPixelHeight] = image.height
        if var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            properties[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = image.width
            exif[kCGImagePropertyExifPixelYDimension] = image.height
            properties[kCGImagePropertyExifDictionary] = exif
        }
        properties[kCGImageDestinationLossyCompressionQuality] = quality

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw PhotoCaptureError.renderFailed
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw PhotoCaptureError.renderFailed }
        return output as Data
    }

    /// Crop centrato che porta `size` al rapporto `aspect` tenendo la massima risoluzione.
    /// Se il rapporto è già quello giusto (tolleranza 1%) restituisce tutta l'immagine.
    static func centeredCrop(of size: CGSize, aspect: CGFloat) -> CGRect {
        let current = size.width / size.height
        if abs(current - aspect) < 0.01 {
            return CGRect(origin: .zero, size: size)
        }
        if current > aspect {
            let width = (size.height * aspect).rounded(.down)
            return CGRect(x: ((size.width - width) / 2).rounded(.down), y: 0,
                          width: width, height: size.height)
        } else {
            let height = (size.width / aspect).rounded(.down)
            return CGRect(x: 0, y: ((size.height - height) / 2).rounded(.down),
                          width: size.width, height: height)
        }
    }
}
