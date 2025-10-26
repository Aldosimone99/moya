import UIKit
import CoreImage
import MetalKit

// Singleton class that handles applying the Ilford HP5 filter using the CUBE file
class IlfordHP5Filter {
    
    // Singleton instance
    static let shared = IlfordHP5Filter()
    
    // Private initializer for singleton pattern
    private init() {
        // Check if CUBE file exists on initialization
        checkCUBEFileAvailability()
    }
    
    // Metal device for processing
    private let device = MTLCreateSystemDefaultDevice()
    
    // ColorCube instance for the Ilford HP5 filter
    private var colorCube: CIFilter?
    
    // Flag indicating if the CUBE file is available and loaded
    private(set) var isCUBEFileAvailable = false
    
    // MARK: - CUBE File Loading
    
    // Load and check the availability of the CUBE file
    private func checkCUBEFileAvailability() {
        guard let device = device else {
            isCUBEFileAvailable = false
            return
        }
        
        // Prova diversi modi di cercare il file
        let possibleNames = ["Ilford HP5", "IlfordHP5", "ilford_hp5"]
        var foundPath: String? = nil
        
        for name in possibleNames {
            if let path = Bundle.main.path(forResource: name, ofType: "cube") {
                foundPath = path
                break
            }
        }
        
        guard let path = foundPath else {
            isCUBEFileAvailable = false
            return
        }
        
        do {
            // Load CUBE file content
            let cubeString = try String(contentsOfFile: path, encoding: .utf8)
            
            // Parse the CUBE file and extract dimension and data
            guard let (dimension, cubeData) = parseCubeFile(cubeString) else {
                isCUBEFileAvailable = false
                return
            }
            
            // Create the color cube filter
            guard let filter = CIFilter(name: "CIColorCube") else {
                isCUBEFileAvailable = false
                return
            }
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            colorCube = filter
            
            isCUBEFileAvailable = true
        } catch {
            isCUBEFileAvailable = false
        }
    }
    
    // Parse the CUBE file content to get dimension and data
    private func parseCubeFile(_ content: String) -> (Int, Data)? {
        let lines = content.components(separatedBy: .newlines)
        var dimension: Int = 0
        var values: [Float] = []
        
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            
            // Skip comments and empty lines
            if (trimmedLine.isEmpty || trimmedLine.hasPrefix("#")) {
                continue
            }
            
            // Extract LUT size
            if (trimmedLine.hasPrefix("LUT_3D_SIZE")) {
                let components = trimmedLine.components(separatedBy: .whitespaces)
                if (components.count >= 2 && Int(components[1]) != nil) {
                    dimension = Int(components[1])!
                }
                continue
            }
            
            // Parse RGB triplets (values between 0-1)
            let components = trimmedLine.components(separatedBy: .whitespaces)
                .filter { !$0.isEmpty }
            
            if (components.count >= 3 && Float(components[0]) != nil && Float(components[1]) != nil && Float(components[2]) != nil) {
                values.append(contentsOf: [Float(components[0])!, Float(components[1])!, Float(components[2])!, 1.0]) // RGBA with alpha=1
            }
        }
        
        // Check if we have the expected number of values
        let expectedCount = dimension * dimension * dimension * 4
        if (values.count == expectedCount) {
            // CRASH FIX: Usa withUnsafeBytes per creazione sicura di Data (iPhone 13)
            let data = values.withUnsafeBytes { bytes in
                Data(bytes)
            }
            return (dimension, data)
        }
        
        return nil
    }
    
    // MARK: - Image Processing
    
    // Apply the Ilford HP5 filter to an image
    func applyIlfordHP5(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            return nil
        }
        
        if !isCUBEFileAvailable {
            return applyBWFallbackFilter(to: ciImage, originalImage: image)
        }
        
        // CORREZIONE: Non ridimensionare - usa l'immagine originale
        let processImage = ciImage
        
        let dimensionsToTry = [16, 8]
        
        for dimension in dimensionsToTry {
            if let result = applyIlfordWithCubeDimension(dimension, to: processImage, originalImage: image, originalSize: image.size) {
                return result
            }
        }
        
        // Fallback silenzioso
        return applyBWFallbackFilter(to: ciImage, originalImage: image)
    }
    
    // Helper method to apply the filter with a specific cube dimension
    private func applyIlfordWithCubeDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage, originalSize: CGSize) -> UIImage? {
        // SICUREZZA: Verifica che i dati CUBE siano validi prima dell'uso
        guard let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data,
              cubeData.count > 0 else {
            return nil
        }
        
        // SICUREZZA: Calcola la dimensione attesa e verifica compatibilità
        let expectedSize = dimension * dimension * dimension * 4 * MemoryLayout<Float>.size
        if cubeData.count < expectedSize {
            return nil
        }
        
        // SICUREZZA: Usa autoreleasepool per gestire la memoria
        return autoreleasepool { () -> UIImage? in
            // Create a new filter instance with the specified dimension
            guard let filter = CIFilter(name: "CIColorCube") else {
                return nil
            }
            
            // SICUREZZA: Imposta i parametri con controlli aggiuntivi
            do {
                filter.setValue(dimension, forKey: "inputCubeDimension")
                filter.setValue(cubeData, forKey: "inputCubeData")
                filter.setValue(ciImage, forKey: kCIInputImageKey)
                
                // SICUREZZA: Verifica che il filtro sia configurato correttamente
                guard filter.value(forKey: "inputCubeDimension") as? Int == dimension,
                      filter.value(forKey: "inputCubeData") != nil,
                      filter.value(forKey: kCIInputImageKey) != nil else {
                    return nil
                }
                
                // SICUREZZA: Ottieni l'output con gestione degli errori
                guard let outputCIImage = filter.outputImage else {
                    return nil
                }
                
                // SICUREZZA: Verifica che l'immagine di output sia valida
                guard !outputCIImage.extent.isEmpty,
                      outputCIImage.extent.width > 0,
                      outputCIImage.extent.height > 0 else {
                    return nil
                }
                
                // Se il contentrasto è troppo alto, ridurlo
                let adjustedImage = adjustContrast(outputCIImage, factor: 0.85)
                
                // Render with optimized settings
                return renderFinalImage(from: adjustedImage, with: originalImage)
                
            } catch {
                return nil
            }
        }
    }
    
    // Helper method to adjust contrast (riduce il contrasto eccessivo)
    private func adjustContrast(_ image: CIImage, factor: CGFloat) -> CIImage {
        let filter = CIFilter(name: "CIColorControls")!
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(factor, forKey: kCIInputContrastKey) // Valore < 1 riduce il contrasto
        // Non modificare la luminosità
        return filter.outputImage ?? image
    }
    
    // Fallback filter that simulates Ilford HP5 look using standard CIFilters
    private func applyBWFallbackFilter(to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        var processedImage = ciImage
        
        // 1. Converti in B&W con contrasto moderato
        if let bwFilter = CIFilter(name: "CIPhotoEffectMono") {
            bwFilter.setValue(processedImage, forKey: kCIInputImageKey)
            if let output = bwFilter.outputImage {
                processedImage = output
            }
        }
        
        // 2. Regola il contrasto e luminosità per similare HP5 ma più naturale
        if let adjustFilter = CIFilter(name: "CIColorControls") {
            adjustFilter.setValue(processedImage, forKey: kCIInputImageKey)
            adjustFilter.setValue(0.95, forKey: kCIInputContrastKey)
            adjustFilter.setValue(0.0, forKey: kCIInputSaturationKey)
            adjustFilter.setValue(0.05, forKey: kCIInputBrightnessKey)
            if let output = adjustFilter.outputImage {
                processedImage = output
            }
        }
        
        // 3. Aggiungi una leggera tonalità seppia per avere l'effetto pellicola
        if let sepiaFilter = CIFilter(name: "CISepiaTone") {
            sepiaFilter.setValue(processedImage, forKey: kCIInputImageKey)
            sepiaFilter.setValue(0.1, forKey: kCIInputIntensityKey)
            if let output = sepiaFilter.outputImage {
                processedImage = output
            }
        }
        
        // 4. Aggiungi una vignetta più sottile
        if let vignetteFilter = CIFilter(name: "CIVignette") {
            vignetteFilter.setValue(processedImage, forKey: kCIInputImageKey)
            vignetteFilter.setValue(1.0, forKey: kCIInputRadiusKey)
            vignetteFilter.setValue(0.2, forKey: kCIInputIntensityKey)
            if let output = vignetteFilter.outputImage {
                processedImage = output
            }
        }
        
        // Create the final image
        return renderFinalImage(from: processedImage, with: originalImage)
    }
    
    // Helper method to render the final image with proper color management
    private func renderFinalImage(from ciImage: CIImage, with originalImage: UIImage) -> UIImage? {
        let renderingOptions: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true,
            .cacheIntermediates: false,
            .allowLowPower: false
        ]
        
        // CORREZIONE: Usa l'extent dell'immagine processata invece delle dimensioni originali
        let targetRect = ciImage.extent
        
        if let outputCGImage = createCGImage(from: ciImage, with: renderingOptions, rect: targetRect) {
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        // Fallback silenzioso con software renderer
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        return nil
    }
    
    private func createCGImage(from ciImage: CIImage, with options: [CIContextOption: Any], rect: CGRect) -> CGImage? {
        let context = CIContext(options: options)
        
        do {
            return context.createCGImage(ciImage, from: rect)
        } catch {
            return nil
        }
    }
}
