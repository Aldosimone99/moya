import UIKit

/// Una foto da scrivere a piena risoluzione: salvataggio e condivisione.
/// Tutto ciò che serve è copiato alla creazione, sul main thread; il lavoro è in background.
struct PhotoEditExportJob {
    let source: PhotoEditSource
    let editingBase: UIImage
    let renderer: PhotoEditRenderer
    let parameters: PhotoEditRenderer.Parameters

    struct Output {
        let image: UIImage
        /// JPEG in P3 con i metadati dell'originale, già codificato: si scrive così com'è
        let data: Data
    }

    /// - Parameter originalURL: dove conservare l'originale intatta, se non c'è già. Si scrive prima
    ///   di tutto: la galleria sovrascrive la foto, e senza originale non si potrebbe più tornare indietro.
    /// - Parameter completion: sul main thread, `nil` se non è riuscito.
    func save(keepingOriginalAt originalURL: URL, completion: @escaping (Output?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let output = keepOriginal(at: originalURL) ? render(removeLocation: false) : nil
            DispatchQueue.main.async { completion(output) }
        }
    }

    /// File temporaneo da condividere, senza posizione GPS: la foto esce dall'app.
    func makeShareableFile(completion: @escaping (URL?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyyMMdd-HHmmss"
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("moya-\(formatter.string(from: Date())).jpg")
            let isWritten = render(removeLocation: true).map { (try? $0.data.write(to: url, options: .atomic)) != nil }
            DispatchQueue.main.async { completion(isWritten == true ? url : nil) }
        }
    }

    private func render(removeLocation: Bool) -> Output? {
        autoreleasepool {
            let image = renderedImage()
            return PhotoEditExporter.jpegData(from: image, metadata: source.metadata(), removeLocation: removeLocation)
                .map { Output(image: image, data: $0) }
        }
    }

    private func renderedImage() -> UIImage {
        guard source.needsDownscale, let original = source.fullResolution() else {
            return renderer.render(base: editingBase, parameters: parameters)
        }
        // Blur e grana mantengono la dimensione relativa dell'anteprima
        let effectScale = max(1, min(original.size.width / editingBase.size.width,
                                     original.size.height / editingBase.size.height))
        return renderer.render(base: original, parameters: parameters, effectScale: effectScale)
    }

    /// Il file sorgente si copia byte per byte, un'immagine in memoria si codifica una volta.
    private func keepOriginal(at url: URL) -> Bool {
        guard !FileManager.default.fileExists(atPath: url.path) else { return true }
        do {
            switch source {
            case .file(let sourceURL):
                try FileManager.default.copyItem(at: sourceURL, to: url)
            case .memory(let image):
                guard let data = PhotoEditExporter.jpegData(from: image, metadata: nil) else { return false }
                try data.write(to: url, options: .atomic)
            }
            return true
        } catch {
            camLog("❌ Originale non conservata, la foto non viene modificata: \(error)")
            return false
        }
    }
}
