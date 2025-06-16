import UIKit
import CoreImage

protocol PhotoEditingToolsDelegate: AnyObject {
    func toolDidUpdateImage(_ image: UIImage)
    func toolDidRequestImageSave()
}

class PhotoEditingTools {
    weak var delegate: PhotoEditingToolsDelegate?
    private var originalImage: UIImage
    private var currentImage: UIImage
    private let context = CIContext()
    
    init(image: UIImage) {
        self.originalImage = image
        self.currentImage = image
    }
    
    // MARK: - Filtri
    func applyFilter(_ filterName: String) {
        guard let ciImage = CIImage(image: currentImage),
              let filter = CIFilter(name: filterName) else { return }
        
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        
        if let outputImage = filter.outputImage,
           let cgImage = context.createCGImage(outputImage, from: outputImage.extent) {
            let filteredImage = UIImage(cgImage: cgImage)
            updateImage(filteredImage)
        }
    }
    
    // MARK: - Regolazioni
    func adjustBrightness(_ value: Float) {
        guard let ciImage = CIImage(image: currentImage),
              let filter = CIFilter(name: "CIColorControls") else { return }
        
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(value, forKey: kCIInputBrightnessKey)
        
        processFilter(filter)
    }
    
    func adjustContrast(_ value: Float) {
        guard let ciImage = CIImage(image: currentImage),
              let filter = CIFilter(name: "CIColorControls") else { return }
        
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(value, forKey: kCIInputContrastKey)
        
        processFilter(filter)
    }
    
    func adjustSaturation(_ value: Float) {
        guard let ciImage = CIImage(image: currentImage),
              let filter = CIFilter(name: "CIColorControls") else { return }
        
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        filter.setValue(value, forKey: kCIInputSaturationKey)
        
        processFilter(filter)
    }
    
    // MARK: - Rotazione e Ritaglio
    func rotateImage() {
        let rotatedImage = currentImage.rotated(by: 90)
        updateImage(rotatedImage)
    }
    
    func flipHorizontally() {
        guard let cgImage = currentImage.cgImage else { return }
        let flippedImage = UIImage(cgImage: cgImage, scale: currentImage.scale, orientation: .upMirrored)
        updateImage(flippedImage)
    }
    
    // MARK: - Reset
    func resetToOriginal() {
        updateImage(originalImage)
    }
    
    // MARK: - Helper Methods
    private func processFilter(_ filter: CIFilter) {
        if let outputImage = filter.outputImage,
           let cgImage = context.createCGImage(outputImage, from: outputImage.extent) {
            let processedImage = UIImage(cgImage: cgImage)
            updateImage(processedImage)
        }
    }
    
    private func updateImage(_ image: UIImage) {
        currentImage = image
        delegate?.toolDidUpdateImage(image)
    }
    
    func getCurrentImage() -> UIImage {
        return currentImage
    }
}

// MARK: - UIImage Extension
extension UIImage {
    func rotated(by degrees: CGFloat) -> UIImage {
        let radians = degrees * .pi / 180
        let rotatedSize = CGRect(origin: .zero, size: size)
            .applying(CGAffineTransform(rotationAngle: radians))
            .integral.size
        
        UIGraphicsBeginImageContext(rotatedSize)
        if let context = UIGraphicsGetCurrentContext() {
            let origin = CGPoint(x: rotatedSize.width / 2, y: rotatedSize.height / 2)
            context.translateBy(x: origin.x, y: origin.y)
            context.rotate(by: radians)
            draw(in: CGRect(x: -origin.x, y: -origin.y, width: size.width, height: size.height))
            let rotatedImage = UIGraphicsGetImageFromCurrentImageContext()
            UIGraphicsEndImageContext()
            return rotatedImage ?? self
        }
        return self
    }
}
