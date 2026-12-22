//
//  GalleryThumbnailStore.swift
//  Simple Camera
//
//  Miniature della griglia Home, con le proporzioni della foto: il ritaglio lo fa solo la cella.
//  ImageIO legge una versione ridotta del JPEG e la salva in Caches; all'avvio dopo si legge già
//  pronta dal disco.
//

import UIKit
import ImageIO
import UniformTypeIdentifiers

final class GalleryThumbnailStore {
    static let shared = GalleryThumbnailStore()
    /// Cartella delle miniature dentro Caches
    static let directoryName = "GalleryThumbnails"

    /// La cella più grande della Home, in punti: la miniatura deve coprirla (iPhone da 440 pt).
    static func cellSize(isLandscape: Bool) -> CGSize {
        isLandscape ? CGSize(width: 400, height: 200) : CGSize(width: 195, height: 300)
    }
    /// Limite per le foto molto allungate (panorami), in pixel.
    static let maximumPixels: Double = 2400

    private let memory = NSCache<NSString, UIImage>()
    private let documentsURL: URL
    private let directoryURL: URL
    private let scale: CGFloat
    private let fileManager = FileManager.default

    init(documentsURL: URL? = nil, directoryURL: URL? = nil, scale: CGFloat? = nil) {
        let fm = FileManager.default
        self.documentsURL = documentsURL ?? fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.directoryURL = directoryURL
            ?? fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(Self.directoryName, isDirectory: true)
        if directoryURL == nil {
            // Le miniature quadrate delle versioni precedenti
            let old = fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("GridThumbnails")
            DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: old) }
        }
        // Stessa scala che usava UIGraphicsImageRenderer di default (schermo principale).
        self.scale = scale ?? UIGraphicsImageRendererFormat.preferred().scale
        try? fm.createDirectory(at: self.directoryURL, withIntermediateDirectories: true)

        // Una miniatura pesa 2–4 MB: circa 40 in memoria, le altre si rileggono dal disco
        memory.totalCostLimit = 120 * 1024 * 1024
    }

    // MARK: - Lettura

    /// Solo memoria: sicura e immediata sul main thread.
    func cachedThumbnail(for path: String) -> UIImage? {
        memory.object(forKey: path as NSString)
    }

    /// Memoria → disco → generazione. Da chiamare fuori dal main thread.
    func thumbnail(for path: String) -> UIImage? {
        if let cached = memory.object(forKey: path as NSString) { return cached }

        let sourceURL = documentsURL.appendingPathComponent(path)
        let thumbURL = thumbnailURL(for: path)

        if isThumbnailFresh(thumbURL, comparedTo: sourceURL),
           let image = loadFromDisk(thumbURL) {
            store(image, for: path)
            return image
        }

        guard let image = Self.makeThumbnail(fromFileAt: sourceURL, scale: scale) else {
            return nil
        }
        if let cgImage = image.cgImage {
            Self.writeJPEG(cgImage, to: thumbURL)
        }
        store(image, for: path)
        return image
    }

    // MARK: - Invalidazione

    /// Da chiamare quando il file della foto viene riscritto o eliminato.
    func invalidate(path: String) {
        memory.removeObject(forKey: path as NSString)
        try? fileManager.removeItem(at: thumbnailURL(for: path))
    }

    func removeAllFromMemory() {
        memory.removeAllObjects()
    }

    /// Cancella dal disco le miniature di foto che non esistono più.
    func removeOrphans(keeping activePaths: Set<String>) {
        guard let files = try? fileManager.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) else { return }
        let activeNames = Set(activePaths.map { thumbnailURL(for: $0).lastPathComponent })
        for file in files where !activeNames.contains(file.lastPathComponent) {
            try? fileManager.removeItem(at: file)
        }
    }

    // MARK: - Interni

    func thumbnailURL(for path: String) -> URL {
        // I path sono nomi di file in Documents ("UUID.jpg"); niente sottocartelle.
        let name = path.replacingOccurrences(of: "/", with: "_")
        return directoryURL.appendingPathComponent(name)
    }

    /// Valida se esiste ed è più recente della foto (le foto modificate riscrivono lo stesso file).
    private func isThumbnailFresh(_ thumbURL: URL, comparedTo sourceURL: URL) -> Bool {
        guard let thumbDate = modificationDate(of: thumbURL) else { return false }
        guard let sourceDate = modificationDate(of: sourceURL) else { return true }
        return thumbDate >= sourceDate
    }

    private func modificationDate(of url: URL) -> Date? {
        (try? fileManager.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private func loadFromDisk(_ url: URL) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        return UIImage(cgImage: cgImage, scale: scale, orientation: .up)
    }

    private func store(_ image: UIImage, for path: String) {
        let cost = image.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        memory.setObject(image, forKey: path as NSString, cost: cost)
    }

    /// Foto intera ridotta quanto basta per coprire la sua cella, dritta (orientamento EXIF applicato).
    static func makeThumbnail(fromFileAt url: URL, scale: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              var width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              var height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width > 0, height > 0
        else { return nil }
        if (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1 > 4 { swap(&width, &height) }

        let cell = cellSize(isLandscape: width > height)
        let ratio = max(Double(cell.width * scale) / width, Double(cell.height * scale) / height)
        let longSide = max(width, height)

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // applica l'orientamento EXIF
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(longSide, ceil(longSide * ratio), maximumPixels)
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            .map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
    }

    private static func writeJPEG(_ cgImage: CGImage, to url: URL) {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, cgImage, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return }
        try? (data as Data).write(to: url, options: .atomic)
    }
}
