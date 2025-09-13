import UIKit
import CoreImage
import MetalKit

// Singleton class that handles applying the Kodak Ektar filter using the CUBE file
class KodakEktarFilter {
    
    // Singleton instance
    static let shared = KodakEktarFilter()
    
    // Private initializer for singleton pattern
    private init() {
        loadCUBEFile()
    }
    
    // ColorCube filter instance
    private var colorCube: CIFilter?
    private var cubeDimension: Int = 64
    
    // Flag indicating if the CUBE file is available and loaded
    private(set) var isCUBEFileAvailable = false
    
    // MARK: - CUBE File Loading
    
    private func loadCUBEFile() {
        print("🔍 Cercando il file CUBE 'Kodak Ektar.cube'...")
        
        guard let path = Bundle.main.path(forResource: "Kodak Ektar", ofType: "cube") else {
            print("❌ Kodak Ektar.cube file non trovato in bundle")
            isCUBEFileAvailable = false
            return
        }
        
        do {
            let content = try String(contentsOfFile: path)
            if let (dimension, data) = parseCubeFile(content) {
                colorCube = CIFilter(name: "CIColorCube")
                colorCube?.setValue(dimension, forKey: "inputCubeDimension")
                colorCube?.setValue(data, forKey: "inputCubeData")
                cubeDimension = dimension
                isCUBEFileAvailable = true
                print("✅ Kodak Ektar CUBE file loaded successfully (dimension: \(dimension))")
            } else {
                print("❌ Failed to parse Kodak Ektar CUBE file")
                isCUBEFileAvailable = false
            }
        } catch {
            print("❌ Error reading Kodak Ektar CUBE file: \(error)")
            isCUBEFileAvailable = false
        }
    }
    
    private func parseCubeFile(_ content: String) -> (Int, Data)? {
        let lines = content.components(separatedBy: .newlines)
        var dimension: Int = 0
        var values: [Float] = []
        
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            
            if (trimmedLine.isEmpty || trimmedLine.hasPrefix("#")) {
                continue
            }
            
            if (trimmedLine.hasPrefix("LUT_3D_SIZE")) {
                let components = trimmedLine.components(separatedBy: .whitespacesAndNewlines)
                if (components.count >= 2 && Int(components[1]) != nil) {
                    dimension = Int(components[1])!
                    print("📊 Parsed LUT dimension: \(dimension)")
                }
                continue
            }
            
            if trimmedLine.hasPrefix("DOMAIN_MIN") || trimmedLine.hasPrefix("DOMAIN_MAX") {
                continue
            }
            
            let components = trimmedLine.components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
            
            if components.count >= 3,
               let r = Float(components[0]),
               let g = Float(components[1]),
               let b = Float(components[2]) {
                
                let safeR = max(0.0, min(1.0, r))
                let safeG = max(0.0, min(1.0, g))
                let safeB = max(0.0, min(1.0, b))
                
                values.append(contentsOf: [safeR, safeG, safeB, 1.0])
            }
        }
        
        let expectedCount = dimension * dimension * dimension * 4
        if (values.count == expectedCount) {
            // CRASH FIX: Usa withUnsafeBytes per creazione sicura di Data (iPhone 13)
            let data = values.withUnsafeBytes { bytes in
                Data(bytes)
            }
            print("✅ Parsed \(values.count/4) RGB triplets (expected \(expectedCount/4))")
            return (dimension, data)
        } else if (!values.isEmpty && dimension > 0) {
            if values.count > expectedCount {
                print("⚠️ Truncating excess values to fit expected dimension")
                let truncatedValues = Array(values.prefix(expectedCount))
                // CRASH FIX: Usa withUnsafeBytes per creazione sicura di Data (iPhone 13)
                let data = truncatedValues.withUnsafeBytes { bytes in
                    Data(bytes)
                }
                return (dimension, data)
            }
        }
        
        return nil
    }

    // MARK: - Image Processing
    
    // Apply the Kodak Ektar filter to an image
    func applyKodakEktar(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            print("❌ Cannot apply Kodak Ektar filter, invalid input image")
            return nil
        }
        
        if !isCUBEFileAvailable {
            print("⚠️ CUBE file not available, using fallback filter")
            return applyEktarFallbackFilter(to: ciImage, originalImage: image)
        }
        
        print("📸 Applying Kodak Ektar filter from CUBE file...")
        
        // CORREZIONE: Non ridimensionare automaticamente - mantieni qualità originale
        let processImage = ciImage
        let dimensionsToTry = [16, 8, 32]
        
        for dimension in dimensionsToTry {
            if let result = applyEktarWithDimension(dimension, to: processImage, originalImage: image, originalSize: image.size) {
                return result
            }
        }
        
        print("⚠️ CUBE filter failed, using fallback ektar simulation...")
        if let result = applyEktarFallbackFilter(to: ciImage, originalImage: image) {
            print("✅ Fallback Kodak Ektar filter applied successfully")
            return result
        }
        
        print("❌ All attempts to apply Kodak Ektar filter failed")
        return nil
    }
    
    // Helper method to apply the filter with a specific cube dimension
    private func applyEktarWithDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage, originalSize: CGSize) -> UIImage? {
        guard let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data else {
            print("❌ Failed to get cube data")
            return nil
        }
        
        print("🔄 Trying Kodak Ektar filter with cube dimension: \(dimension)...")
        
        guard let filter = CIFilter(name: "CIColorCube") else { 
            return nil
        }
        
        filter.setValue(dimension, forKey: "inputCubeDimension") 
        filter.setValue(cubeData, forKey: "inputCubeData")
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        
        guard let outputCIImage = filter.outputImage else {
            print("❌ Failed with dimension \(dimension) - no output image produced")
            return nil
        }
        
        if isImageAllWhiteOrBlack(outputCIImage) {
            print("⚠️ Output appears to be all white/black with dimension \(dimension), trying next dimension...")
            return nil
        }
        
        let adjustedImage = adjustEktarColors(outputCIImage)
        
        // CORREZIONE: Non ridimensionare - usa le dimensioni originali
        let finalCIImage = adjustedImage
        
        return renderFinalImage(from: finalCIImage, with: originalImage)
    }
    
    // Funzione helper per regolare i colori (ispirata a Portra)
    private func adjustEktarColors(_ image: CIImage) -> CIImage {
        var processedImage = image
        
        let colorControls = CIFilter(name: "CIColorControls")!
        colorControls.setValue(processedImage, forKey: kCIInputImageKey)
        colorControls.setValue(1.03, forKey: kCIInputContrastKey)
        colorControls.setValue(0.008, forKey: kCIInputBrightnessKey)
        colorControls.setValue(1.1, forKey: kCIInputSaturationKey)
        
        if let output = colorControls.outputImage {
            processedImage = output
        }
        
        return processedImage
    }
    
    // Helper method to render the final image with proper color management
    private func renderFinalImage(from ciImage: CIImage, with originalImage: UIImage, targetExtent: CGRect? = nil) -> UIImage? {
        // Try software renderer if hardware renderer fails
        let renderingOptions: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true,
            .cacheIntermediates: false,
            .allowLowPower: false
        ]
        
        // CORREZIONE: Torna ad usare l'extent dell'immagine processata (funzionava già)
        let targetRect = ciImage.extent
        
        if let outputCGImage = createCGImage(from: ciImage, with: renderingOptions, rect: targetRect) {
            print("✅ Kodak Ektar filter successfully applied")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            print("✅ Kodak Ektar filter successfully applied (software rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        return nil
    }
    
    private func createCGImage(from ciImage: CIImage, with options: [CIContextOption: Any], rect: CGRect) -> CGImage? {
        let context = CIContext(options: options)
        
        do {
            return context.createCGImage(ciImage, from: rect)
        } catch {
            print("⚠️ Error creating CGImage: \(error)")
            return nil
        }
    }
    
    // Nuovo metodo fallback simile a Portra per applicare un effetto Ektar modificato per maggiore somiglianza
    private func applyEktarFallbackFilter(to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        print("🖌 Using fallback Ektar simulation filter...")
        var processedImage = ciImage
        
        if let colorControls = CIFilter(name: "CIColorControls") {
            colorControls.setValue(processedImage, forKey: kCIInputImageKey)
            colorControls.setValue(1.15, forKey: kCIInputSaturationKey)
            colorControls.setValue(1.05, forKey: kCIInputContrastKey)
            colorControls.setValue(0.03, forKey: kCIInputBrightnessKey)
            if let output = colorControls.outputImage {
                processedImage = output
            }
        }
        
        if let temperatureFilter = CIFilter(name: "CITemperatureAndTint") {
            temperatureFilter.setValue(processedImage, forKey: kCIInputImageKey)
            temperatureFilter.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            temperatureFilter.setValue(CIVector(x: 6000, y: 0), forKey: "inputTargetNeutral")
            if let output = temperatureFilter.outputImage {
                processedImage = output
            }
        }
        
        return renderFinalImage(from: processedImage, with: originalImage)
    }
    
    private func isImageAllWhiteOrBlack(_ image: CIImage) -> Bool {
        let ciContext = CIContext(options: nil)
        
        let sampleSize = CGSize(width: 10, height: 10)
        let scaleX = sampleSize.width / image.extent.width
        let scaleY = sampleSize.height / image.extent.height
        let scaledImage = image.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        
        guard let cgImage = ciContext.createCGImage(scaledImage, from: scaledImage.extent) else {
            return false
        }
        
        guard let dataProvider = cgImage.dataProvider,
              let pixelData = dataProvider.data,
              let data = CFDataGetBytePtr(pixelData) else {
            return false
        }
        
        let bytesPerPixel = cgImage.bitsPerPixel / 8
        var totalWhitePixels = 0
        var totalDarkPixels = 0
        let pixelCount = Int(sampleSize.width * sampleSize.height)
        
        for y in 0..<Int(sampleSize.height) {
            for x in 0..<Int(sampleSize.width) {
                let pixelInfo = ((Int(sampleSize.width) * y) + x) * bytesPerPixel
                
                let r = data[pixelInfo]
                let g = data[pixelInfo + 1]
                let b = data[pixelInfo + 2]
                
                if r > 230 && g > 230 && b > 230 {
                    totalWhitePixels += 1
                }
                
                if r < 25 && g < 25 && b < 25 {
                    totalDarkPixels += 1
                }
            }
        }
        
        let whitePercentage = Double(totalWhitePixels) / Double(pixelCount)
        let blackPercentage = Double(totalDarkPixels) / Double(pixelCount)
        
        return whitePercentage > 0.85 || blackPercentage > 0.85
    }
}
