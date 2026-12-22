import AVFoundation
import Photos
import UIKit
import UniformTypeIdentifiers

/// Import dal rullino: un elemento alla volta, dal file originale, annullabile.
/// In memoria sta al massimo una foto, e ciò che è già arrivato in galleria ci resta.
enum GalleryImporter {

    /// Un file pronto in una cartella temporanea: chi lo riceve ne fa una copia.
    enum File {
        case photo(URL)
        case video(URL, thumbnail: UIImage)

        var url: URL {
            switch self {
            case .photo(let url), .video(let url, _): return url
            }
        }
    }

    struct Progress: Equatable {
        /// Posizione dell'elemento in corso, da 1.
        var current: Int
        var total: Int
        /// Quota dell'elemento in corso già scaricata (0–1).
        var fraction: Double

        var overall: Double { (Double(current - 1) + fraction) / Double(total) }
    }

    struct Outcome<Source> {
        var imported: [Source] = []
        var wasCancelled = false
        /// La galleria non riesce a salvare (di solito manca spazio): l'import si ferma qui.
        var saveError: Error?
    }

    /// Prepara e aggiunge gli elementi in ordine. Un elemento non disponibile si salta;
    /// annullando il `Task` ci si ferma all'elemento in corso.
    @MainActor
    static func run<Source>(
        _ sources: [Source],
        load: @MainActor (Source, @escaping @MainActor (Double) -> Void) async throws -> File,
        add: @MainActor (File) throws -> Void,
        onProgress: @escaping @MainActor (Progress) -> Void
    ) async -> Outcome<Source> {
        var outcome = Outcome<Source>()
        for (index, source) in sources.enumerated() {
            if Task.isCancelled { break }
            onProgress(Progress(current: index + 1, total: sources.count, fraction: 0))

            let file: File
            do {
                file = try await load(source) { fraction in
                    onProgress(Progress(current: index + 1, total: sources.count, fraction: min(max(fraction, 0), 1)))
                }
            } catch {
                if Task.isCancelled || error is CancellationError { break }
                if isOutOfSpace(error) {
                    outcome.saveError = error
                    break
                }
                camLog("❌ Elemento \(index + 1) non importato: \(error)")
                continue
            }

            defer { try? FileManager.default.removeItem(at: file.url) }
            if Task.isCancelled { break }
            do {
                try add(file)
                outcome.imported.append(source)
            } catch {
                outcome.saveError = error
                break
            }
        }
        outcome.wasCancelled = Task.isCancelled
        return outcome
    }

    private static func isOutOfSpace(_ error: Error) -> Bool {
        let error = error as NSError
        return (error.domain == NSCocoaErrorDomain && error.code == CocoaError.fileWriteOutOfSpace.rawValue)
            || (error.domain == NSPOSIXErrorDomain && error.code == Int(ENOSPC))
    }

    // MARK: - Foto

    /// Il file così com'è se è già un JPEG; altrimenti (HEIC, PNG…) una conversione a piena
    /// risoluzione con gli stessi metadati e lo stesso profilo colore. `nil` per i RAW.
    static func jpegData(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }),
              !type.conforms(to: .rawImage) else { return nil }
        if type.conforms(to: .jpeg) { return data }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImageFromSource(destination, source, CGImageSourceGetPrimaryImageIndex(source), [
            kCGImageDestinationLossyCompressionQuality: 0.95,
            kCGImageDestinationBackgroundColor: UIColor.white.cgColor // sotto le parti trasparenti dei PNG
        ] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }

    private static func temporaryURL(_ pathExtension: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("import_\(UUID().uuidString).\(pathExtension)")
    }
}

// MARK: - Rullino Foto

extension GalleryImporter {

    enum LoadError: Error { case unavailable, unreadable }

    /// Scarica l'elemento (da iCloud se serve) e lo prepara in un file temporaneo.
    /// Se è stato modificato in Foto si importa la versione modificata.
    @MainActor
    static func load(_ asset: PHAsset, onProgress: @escaping @MainActor (Double) -> Void) async throws -> File {
        let report: (Double) -> Void = { fraction in Task { @MainActor in onProgress(fraction) } }
        return asset.mediaType == .video
            ? try await loadVideo(asset, report: report)
            : try await loadPhoto(asset, report: report)
    }

    private static func loadPhoto(_ asset: PHAsset, report: @escaping (Double) -> Void) async throws -> File {
        let data = try await photoData(of: asset, report: report)
        var jpeg = autoreleasepool { jpegData(from: data) }
        if jpeg == nil {
            // RAW: lo sviluppa Foto, i metadati arrivano dall'originale
            let image = try await renderedImage(of: asset, report: report)
            let metadata = CGImageSourceCreateWithData(data as CFData, nil)
                .flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] } ?? [:]
            let kept = metadata.filter {
                [kCGImagePropertyExifDictionary, kCGImagePropertyGPSDictionary, kCGImagePropertyTIFFDictionary].contains($0.key)
            }
            jpeg = PhotoEditExporter.jpegData(from: image, metadata: kept)
        }
        guard let jpeg = jpeg else { throw LoadError.unreadable }
        let url = temporaryURL("jpg")
        try jpeg.write(to: url)
        return .photo(url)
    }

    private static func photoData(of asset: PHAsset, report: @escaping (Double) -> Void) async throws -> Data {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.version = .current
        options.progressHandler = { fraction, _, _, _ in report(fraction) }
        return try await CancellableRequest.run { request in
            let id = PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, info in
                request.finish(data.map { .success($0) } ?? .failure(info?[PHImageErrorKey] as? Error ?? LoadError.unavailable))
            }
            return { PHImageManager.default().cancelImageRequest(id) }
        }
    }

    private static func renderedImage(of asset: PHAsset, report: @escaping (Double) -> Void) async throws -> UIImage {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat // una sola risposta
        options.progressHandler = { fraction, _, _, _ in report(fraction) }
        return try await CancellableRequest.run { request in
            let id = PHImageManager.default().requestImage(for: asset, targetSize: PHImageManagerMaximumSize,
                                                           contentMode: .aspectFit, options: options) { image, info in
                request.finish(image.map { .success($0) } ?? .failure(info?[PHImageErrorKey] as? Error ?? LoadError.unavailable))
            }
            return { PHImageManager.default().cancelImageRequest(id) }
        }
    }

    private static func loadVideo(_ asset: PHAsset, report: @escaping (Double) -> Void) async throws -> File {
        let resources = PHAssetResource.assetResources(for: asset)
        guard let resource = resources.first(where: { $0.type == .fullSizeVideo }) ?? resources.first(where: { $0.type == .video })
        else { throw LoadError.unavailable }

        // La pulizia della galleria conosce solo .mov e .mp4
        let isMPEG4 = ["mp4", "m4v"].contains((resource.originalFilename as NSString).pathExtension.lowercased())
        let url = temporaryURL(isMPEG4 ? "mp4" : "mov")
        do {
            try await write(resource, to: url, report: report)
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 1600, height: 1600)
            return .video(url, thumbnail: UIImage(cgImage: try await generator.image(at: .zero).image))
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    /// Scrive il video su disco a pezzi, man mano che arriva.
    private static func write(_ resource: PHAssetResource, to url: URL, report: @escaping (Double) -> Void) async throws {
        try Data().write(to: url)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        options.progressHandler = report
        try await CancellableRequest<Void>.run { request in
            let id = PHAssetResourceManager.default().requestData(for: resource, options: options) { data in
                do { try handle.write(contentsOf: data) } catch { request.finish(.failure(error)) }
            } completionHandler: { error in
                request.finish(error.map { .failure($0) } ?? .success(()))
            }
            return { PHAssetResourceManager.default().cancelDataRequest(id) }
        }
    }
}

/// Una richiesta a Foto come `async`: risponde una volta sola, e se il `Task` è annullato
/// risponde subito e ferma il download.
private final class CancellableRequest<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<Value, Error>?
    private var continuation: CheckedContinuation<Value, Error>?

    /// `start` avvia la richiesta e restituisce come fermarla.
    static func run(_ start: (CancellableRequest) -> () -> Void) async throws -> Value {
        let request = CancellableRequest()
        let stop = start(request)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { request.wait($0) }
        } onCancel: {
            request.finish(.failure(CancellationError()))
            stop()
        }
    }

    private func wait(_ continuation: CheckedContinuation<Value, Error>) {
        let ready: Result<Value, Error>? = lock.withLock {
            if result == nil { self.continuation = continuation }
            return result
        }
        if let ready = ready { continuation.resume(with: ready) }
    }

    func finish(_ result: Result<Value, Error>) {
        let waiting: CheckedContinuation<Value, Error>? = lock.withLock {
            guard self.result == nil else { return nil }
            self.result = result
            defer { continuation = nil }
            return continuation
        }
        waiting?.resume(with: result)
    }
}
