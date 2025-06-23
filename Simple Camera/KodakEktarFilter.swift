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
            let data = Data(bytes: values, count: values.count * MemoryLayout<Float>.size)
            print("✅ Parsed \(values.count/4) RGB triplets (expected \(expectedCount/4))")
            return (dimension, data)
        } else if (!values.isEmpty && dimension > 0) {
            if values.count > expectedCount {
                print("⚠️ Truncating excess values to fit expected dimension")
                let truncatedValues = Array(values.prefix(expectedCount))
                let data = Data(bytes: truncatedValues, count: truncatedValues.count * MemoryLayout<Float>.size)
                return (dimension, data)
            }
        }
        
        return nil
    }

    // MARK: - Image Processing
    
    // Apply the Kodak Ektar filter to an image
    func applyKodakEktar(to image: UIImage) -> UIImage? {
        print("🎞️ DEBUG: Inizio applicazione filtro Kodak Ektar")
        print("🔍 DEBUG: Dimensioni immagine input: \(image.size)")
        print("🔍 DEBUG: CUBE file disponibile: \(isCUBEFileAvailable)")
        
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
        let dimensionsToTry = [64, 32, 16, 8] // CORRETTO: Prova prima la dimensione corretta
        
        for dimension in dimensionsToTry {
            print("🔄 Tentativo con dimensione CUBE: \(dimension)")
            if let result = applyEktarWithDimension(dimension, to: processImage, originalImage: image, originalSize: image.size) {
                print("✅ Successo con dimensione \(dimension)")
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
        print("🔍 DEBUG: Cube data size: \(cubeData.count) bytes")
        
        guard let filter = CIFilter(name: "CIColorCube") else { 
            print("❌ Impossibile creare filtro CIColorCube")
            return nil
        }
        
        filter.setValue(dimension, forKey: "inputCubeDimension") 
        filter.setValue(cubeData, forKey: "inputCubeData")
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        
        guard let outputCIImage = filter.outputImage else {
            print("❌ Failed with dimension \(dimension) - no output image produced")
            return nil
        }
        
        print("✅ Filtro CIColorCube ha prodotto output con dimensione \(dimension)")
        
        if isImageAllWhiteOrBlack(outputCIImage) {
            print("⚠️ Output appears to be all white/black with dimension \(dimension), trying next dimension...")
            return nil
        }
        
        let adjustedImage = adjustEktarColors(outputCIImage)
        print("✅ Colori Ektar regolati")
        
        // CORREZIONE: Non ridimensionare - usa le dimensioni originali
        let finalCIImage = adjustedImage
        let grainedCIImage = applyGrainToCIImage(finalCIImage, amount: 8) // RIDOTTO: da 15 a 8 per ridurre aloni
        print("✅ Grana applicata")
        
        let result = renderFinalImage(from: grainedCIImage, with: originalImage)
        print("✅ Immagine finale renderizzata: \(result != nil ? "successo" : "fallita")")
        return result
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
        
        processedImage = applyGrainToCIImage(processedImage, amount: 15)
        return renderFinalImage(from: processedImage, with: originalImage)
    }
    
    // Nuova funzione per applicare la grana (ridotta per evitare aloni)
    private func applyGrainToCIImage(_ image: CIImage, amount: Float) -> CIImage {
        // SICUREZZA: Usa autoreleasepool e protezioni contro crash
        return autoreleasepool { () -> CIImage in
            // CORREZIONE: Mantieni l'extent originale
            let originalExtent = image.extent
            
            // SICUREZZA: Riduci drasticamente l'amount per evitare aloni
            let safeAmount = max(0, min(amount * 0.3, 15)) // Ridotto da amount a amount * 0.3 e max a 15
            
            guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage?.cropped(to: originalExtent) else {
                return image
            }
            
            let noiseScale: CGFloat = 0.8 // Ridotto da 1.2 a 0.8 per grana più fine
            let scaledNoise = noise.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
            
            // CORREZIONE: Assicurati che il rumore sia croppato all'extent originale
            let croppedNoise = scaledNoise.cropped(to: originalExtent)
            
            // Converti il rumore in scala di grigi con contrasto ridotto
            guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
                return image
            }
            grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
            grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
            grayNoiseFilter.setValue(1.2, forKey: kCIInputContrastKey) // Ridotto da 2.0 a 1.2
            grayNoiseFilter.setValue(-0.1, forKey: kCIInputBrightnessKey) // Leggero scurimento
            
            guard let grayNoise = grayNoiseFilter.outputImage else {
                return image
            }
            
            // Usa un valore molto ridotto per il grainAmount
            let grainAmount = max(0.0, min(0.15, CGFloat(safeAmount) / 50.0)) // Ridotto il max da 1.0 a 0.15
            
            // Usa Overlay invece di MultiplyBlendMode per un effetto più naturale
            guard let blendFilter = CIFilter(name: "CIOverlayBlendMode") else {
                return image
            }
            
            blendFilter.setValue(image, forKey: kCIInputImageKey)
            blendFilter.setValue(grayNoise, forKey: kCIInputBackgroundImageKey)
            
            guard let blendedImage = blendFilter.outputImage else {
                return image
            }
            
            // Applica un leggero blur per ammorbidire la grana e ridurre gli aloni
            guard let blurFilter = CIFilter(name: "CIGaussianBlur") else {
                return blendedImage.extent != originalExtent ? blendedImage.cropped(to: originalExtent) : blendedImage
            }
            
            blurFilter.setValue(blendedImage, forKey: kCIInputImageKey)
            blurFilter.setValue(0.3, forKey: kCIInputRadiusKey) // Blur molto leggero
            
            guard let softBlendedImage = blurFilter.outputImage else {
                return blendedImage.extent != originalExtent ? blendedImage.cropped(to: originalExtent) : blendedImage
            }
            
            // CORREZIONE: Assicurati che il risultato finale mantenga l'extent originale
            return softBlendedImage.extent != originalExtent ? softBlendedImage.cropped(to: originalExtent) : softBlendedImage
        }
    }

    // Improved grain function that minimizes haloing artifacts
    func enhanceWithGrain(image: UIImage, amount: Float) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            return nil
        }
        
        // Crea un generatore di rumore
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator"),
              let noiseImage = noiseFilter.outputImage else {
            return nil
        }
        
        // Aumenta ulteriormente la scala del rumore per evidenziare la grana
        let noiseScale = 5.0 // Aumentato da 4.0 a 5.0
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: ciImage.extent)
        
        // Converte il rumore in scala di grigi con contrasto ancora maggiore
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return nil
        }
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(2.0, forKey: kCIInputContrastKey) // Aumentato da 1.5 a 2.0
        grayNoiseFilter.setValue(0.0, forKey: kCIInputBrightnessKey)
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return nil
        }
        
        // Usa direttamente il valore di amount per il grainAmount
        let grainAmount = max(0.0, min(1.0, CGFloat(amount)))
        
        // Applica filtro alfa
        guard let alphaFilter = CIFilter(name: "CIColorMatrix") else {
            return nil
        }
        
        alphaFilter.setValue(grayNoise, forKey: kCIInputImageKey)
        alphaFilter.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
        alphaFilter.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
        alphaFilter.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
        alphaFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: grainAmount), forKey: "inputAVector")
        
        guard let alphaGrain = alphaFilter.outputImage else {
            return nil
        }
        
        // Usa Multiply per fondere la grana con l'immagine originale
        guard let blendFilter = CIFilter(name: "CIMultiplyBlendMode") else {
            return nil
        }
        
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(ciImage, forKey: kCIInputBackgroundImageKey)
        
        guard let blendedImage = blendFilter.outputImage else {
            return nil
        }
        
        let context = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true
        ])
        
        guard let outputCGImage = context.createCGImage(blendedImage, from: blendedImage.extent) else {
            return nil
        }
        
        return UIImage(cgImage: outputCGImage, scale: image.scale, orientation: image.imageOrientation)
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
