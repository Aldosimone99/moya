//
//  GalleryThumbnailStore.swift
//  Simple Camera
//
//  Miniature della griglia Home.
//  Prima ogni miniatura decodificava la foto intera (12–48 MP) a ogni avvio.
//  Ora: ImageIO legge solo una versione ridotta del JPEG, la ritaglia come prima
//  (quadrato 300 pt, aspect fill centrato) e la salva in Caches. All'avvio dopo
//  si legge già pronta dal disco.
//

import UIKit
import ImageIO
import UniformTypeIdentifiers

final class GalleryThumbnailStore {
    static let shared = GalleryThumbnailStore()

    /// Lato del quadrato in punti (identico alla vecchia createVSCOThumbnail).
    static let thumbnailSide: CGFloat = 300

    private let memory = NSCache<NSString, UIImage>()
    private let documentsURL: URL
    private let directoryURL: URL
    private let scale: CGFloat
    private let fileManager = FileManager.default

    init(documentsURL: URL? = nil, directoryURL: URL? = nil, scale: CGFloat? = nil) {
        let fm = FileManager.default
        self.documentsURL = documentsURL ?? fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.directoryURL = directoryURL
            ?? fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("GridThumbnails", isDirectory: true)
        // Stessa scala che usava UIGraphicsImageRenderer di default (schermo principale).
        self.scale = scale ?? UIGraphicsImageRendererFormat.preferred().scale
        try? fm.createDirectory(at: self.directoryURL, withIntermediateDirectories: true)

        // ~200 miniature da 900×900 px ≈ 650 MB sarebbero troppe: il limite vero è il costo in byte.
        memory.countLimit = 200
        memory.totalCostLimit = 60 * 1024 * 1024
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

        guard let image = Self.makeThumbnail(fromFileAt: sourceURL, side: Self.thumbnailSide, scale: scale) else {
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

    /// Quadrato side×side pt, aspect fill centrato: stessa geometria di createVSCOThumbnail,
    /// ma partendo da una versione ridotta del JPEG invece della foto intera.
    static func makeThumbnail(fromFileAt url: URL, side: CGFloat, scale: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,
              width > 0, height > 0
        else { return nil }

        // Il lato corto deve coprire il quadrato in pixel: il lato lungo cresce in proporzione.
        let targetPixels = Double(side * scale)
        let longSide = max(width, height)
        let shortSide = min(width, height)
        let maxPixelSize = min(longSide, ceil(targetPixels * longSide / shortSide))

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // applica l'orientamento EXIF
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let reduced = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        let reducedImage = UIImage(cgImage: reduced)
        let thumbnailSize = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true

        return UIGraphicsImageRenderer(size: thumbnailSize, format: format).image { context in
            let imageAspect = reducedImage.size.width / reducedImage.size.height
            let rect: CGRect
            if imageAspect > 1 {
                let scaledWidth = side * imageAspect
                rect = CGRect(x: (side - scaledWidth) / 2, y: 0, width: scaledWidth, height: side)
            } else {
                let scaledHeight = side / imageAspect
                rect = CGRect(x: 0, y: (side - scaledHeight) / 2, width: side, height: scaledHeight)
            }
            context.cgContext.clip(to: CGRect(origin: .zero, size: thumbnailSize))
            reducedImage.draw(in: rect)
        }
    }

    private static func writeJPEG(_ cgImage: CGImage, to url: URL) {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, cgImage, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return }
        try? (data as Data).write(to: url, options: .atomic)
    }
}
