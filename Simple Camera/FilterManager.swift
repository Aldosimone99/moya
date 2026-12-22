import Foundation
import UIKit

class FilterManager {
    static let shared = FilterManager()
    
    private init() {
        print("🔍 DEBUG FilterManager: Initializing with \(filters.count) filters")
        print("📋 Filtri disponibili: \(filters)")
    }
    
    // MARK: - Filter Data

    /// "Normale" + gli id del catalogo. L'indice è usato dalla fotocamera e dall'editor video
    /// (che salva anche il nome); l'editor foto lavora con gli id (`FilterCatalog`).
    let filters: [String] = [FilterCatalog.noneID] + FilterCatalog.all.map(\.id)

    var filterThumbnailNames: [String] {
        [FilterCatalog.noneID.lowercased()] + FilterCatalog.all.map(\.thumbnailAsset)
    }

    // MARK: - Filter Application
    
    /// Applica il filtro (ricetta `FilmLook`) a una `UIImage`. `nil` se il filtro non esiste.
    func applyFilter(named filterName: String, to image: UIImage) -> UIImage? {
        FramePipeline.shared.apply(named: filterName, to: image)
    }

    // MARK: - Filter Names

    func displayName(for filterName: String) -> String {
        FilterCatalog.displayName(for: filterName)
    }

    // MARK: - Filter Utilities
    
    func isFilterAvailable(_ filterName: String) -> Bool {
        return filters.contains(filterName)
    }
    
    /// Deprecated: non usare più l'indice globale per applicare filtri, solo per compatibilità con salvataggio stato
    func filterIndex(for filterName: String) -> Int? {
        let name = FilterCatalog.currentID(for: filterName)
        return filters.firstIndex(where: { $0 == name })
    }
    
    func filterName(at index: Int) -> String? {
        guard index >= 0 && index < filters.count else { return nil }
        return filters[index]
    }
    
    func thumbnailName(for filterName: String) -> String {
        FilterCatalog.info(for: filterName)?.thumbnailAsset ?? "normale"
    }
    
    
    // MARK: - Filter Blending

    // Funzione di blending immagini
    func blendImages(base: UIImage, overlay: UIImage, alpha: CGFloat) -> UIImage? {
        guard let baseCI = CIImage(image: base), let overlayCI = CIImage(image: overlay) else { return base }
        // Crea una maschera bianca con opacità alpha
        let maskColor = CIColor(red: 1, green: 1, blue: 1, alpha: alpha)
        let maskImage = CIImage(color: maskColor).cropped(to: baseCI.extent)
        guard let blendFilter = CIFilter(name: "CIBlendWithAlphaMask") else { return base }
        blendFilter.setValue(overlayCI, forKey: kCIInputImageKey)
        blendFilter.setValue(baseCI, forKey: kCIInputBackgroundImageKey)
        blendFilter.setValue(maskImage, forKey: kCIInputMaskImageKey)
        guard let blendedOutput = blendFilter.outputImage else { return base }
        let context = CIContext()
        guard let cgImage = context.createCGImage(blendedOutput, from: blendedOutput.extent) else { return base }
        return UIImage(cgImage: cgImage, scale: base.scale, orientation: base.imageOrientation)
    }

    // Funzione di grana
    func applyGrainEffect(to image: UIImage, intensity: CGFloat) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return image }
        let grainFilter = CIFilter(name: "CIRandomGenerator")
        guard let grainImage = grainFilter?.outputImage else { return image }
        let scale = max(image.size.width, image.size.height) / 512.0
        let scaledGrain = grainImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).cropped(to: ciImage.extent)
        let blendFilter = CIFilter(name: "CIOverlayBlendMode")
        blendFilter?.setValue(ciImage, forKey: kCIInputImageKey)
        blendFilter?.setValue(scaledGrain, forKey: kCIInputBackgroundImageKey)
        guard let blendedImage = blendFilter?.outputImage else { return image }
        let opacityFilter = CIFilter(name: "CIColorMatrix")
        opacityFilter?.setValue(blendedImage, forKey: kCIInputImageKey)
        opacityFilter?.setValue(CIVector(x: 0, y: 0, z: 0, w: CGFloat(intensity * 0.3)), forKey: "inputAVector")
        guard let finalImage = opacityFilter?.outputImage else { return image }
        let context = CIContext()
        guard let cgImage = context.createCGImage(finalImage, from: finalImage.extent) else { return image }
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }
    
    // MARK: - Filter State Management
    
    func removeFilterState(identifier: String) {
        let defaults = UserDefaults.standard
        var editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] ?? [:]
        editedPhotos.removeValue(forKey: identifier)
        defaults.set(editedPhotos, forKey: "EditedPhotos")
        defaults.synchronize()
        print("🗑️ FilterManager: Stato filtro rimosso per foto \(identifier)")
    }
    
    // MARK: - GPU Optimized Methods
    
    /// Applica un filtro direttamente su CIImage, senza render intermedi.
    /// Il risultato è nel working space di `context`. `nil` se il filtro non esiste.
    func applyCIFilter(named filterName: String, to ciImage: CIImage, context: CIContext) -> CIImage? {
        guard let look = FilmLook.named(filterName) else { return nil }
        return FramePipeline.shared.filtered(ciImage, look: look)
    }
}
