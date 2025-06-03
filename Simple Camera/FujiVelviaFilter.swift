import UIKit
import CoreImage
import AVFoundation

class FujiVelviaFilter {
    static let shared = FujiVelviaFilter()
    private init() {}
    
    // CORREZIONE: Rendi accessibile colorCube per preview diretta
    internal var colorCube: CIFilter?
    private var _isCUBEFileAvailable = false
    
    var isCUBEFileAvailable: Bool {
        if colorCube == nil {
            loadCUBEFile()
        }
        return _isCUBEFileAvailable
    }
    
    private func loadCUBEFile() {
        print("🔍 Cercando il file CUBE 'Fuji Velvia 100.cube'...")
        
        guard let path = Bundle.main.path(forResource: "Fuji Velvia 100", ofType: "cube") else {
            print("❌ Fuji Velvia 100.cube file non trovato in bundle")
            _isCUBEFileAvailable = false
            return
        }
        
        do {
            let cubeString = try String(contentsOfFile: path, encoding: .utf8)
            
            guard let dimensionAndData = parseCubeFile(cubeString) else {
                print("❌ Failed to parse Fuji Velvia 100 CUBE file")
                _isCUBEFileAvailable = false
                return
            }
            
            let dimension = dimensionAndData.0
            let cubeData = dimensionAndData.1
            
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ FujiVelvia: CIColorCube filter not available")
                _isCUBEFileAvailable = false
                return
            }
            
            let safeDimension = min(dimension, 32)
            filter.setValue(safeDimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            colorCube = filter
            
            print("✅ Fuji Velvia 100.cube file loaded successfully with dimension \(safeDimension)")
            _isCUBEFileAvailable = true
        } catch {
            print("❌ Error loading Fuji Velvia 100.cube file: \(error)")
            _isCUBEFileAvailable = false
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
    
    func applyFujiVelvia(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            print("❌ Cannot apply Fuji Velvia filter, invalid input image")
            return nil
        }
        
        if !isCUBEFileAvailable {
            print("⚠️ CUBE file not available, using fallback filter")
            return applyVelviaFallbackFilter(to: ciImage, originalImage: image)
        }
        
        print("📸 Applying Fuji Velvia filter from CUBE file...")
        
        // CORREZIONE: Usa sempre l'immagine originale senza ridimensionamenti
        let processImage = ciImage
        
        let dimensionsToTry = [16, 8, 32]
        for dimension in dimensionsToTry {
            if let result = applyVelviaWithDimension(dimension, to: processImage, originalImage: image) {
                return result
            }
        }
        
        print("⚠️ CUBE filter failed, using fallback velvia simulation...")
        if let result = applyVelviaFallbackFilter(to: ciImage, originalImage: image) {
            print("✅ Fallback Fuji Velvia filter applied successfully")
            return result
        }
        
        print("❌ All attempts to apply Fuji Velvia filter failed")
        return nil
    }
    
    private func applyVelviaWithDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        guard let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data else {
            print("❌ Failed to get cube data")
            return nil
        }
        
        print("🔄 Trying Fuji Velvia filter with cube dimension: \(dimension)...")
        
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
        
        if hasColorArtifacts(outputCIImage) {
            print("⚠️ Output has color artifacts/halos with dimension \(dimension), trying next dimension...")
            return nil
        }
        
        let adjustedImage = adjustVelviaColors(outputCIImage)
        
        // CORREZIONE: Applica la grana direttamente senza ridimensionamenti
        let grainedCIImage = applyGrainToCIImage(adjustedImage, amount: 20)
        
        return renderFinalImage(from: grainedCIImage, with: originalImage)
    }
    
    private func hasColorArtifacts(_ image: CIImage) -> Bool {
        let ciContext = CIContext(options: nil)
        
        let sampleSize = CGSize(width: 20, height: 20)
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
        var redValues: [Double] = []
        var greenValues: [Double] = []
        var blueValues: [Double] = []
        
        for y in 0..<Int(sampleSize.height) {
            for x in 0..<Int(sampleSize.width) {
                let pixelInfo = ((Int(sampleSize.width) * y) + x) * bytesPerPixel
                
                let r = Double(data[pixelInfo]) / 255.0
                let g = Double(data[pixelInfo + 1]) / 255.0
                let b = Double(data[pixelInfo + 2]) / 255.0
                
                redValues.append(r)
                greenValues.append(g)
                blueValues.append(b)
            }
        }
        
        let redStdDev = standardDeviation(redValues)
        let greenStdDev = standardDeviation(greenValues)
        let blueStdDev = standardDeviation(blueValues)
        
        let threshold = 0.4
        return redStdDev > threshold || greenStdDev > threshold || blueStdDev > threshold
    }
    
    private func standardDeviation(_ values: [Double]) -> Double {
        guard values.count > 1 else { return 0 }
        
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.map { pow($0 - mean, 2) }.reduce(0, +) / Double(values.count)
        return sqrt(variance)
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
    
    private func adjustVelviaColors(_ image: CIImage) -> CIImage {
        var processedImage = image
        
        // Regolazioni più moderate per evitare oversaturation che causa aloni
        let colorControls = CIFilter(name: "CIColorControls")!
        colorControls.setValue(processedImage, forKey: kCIInputImageKey)
        colorControls.setValue(1.02, forKey: kCIInputContrastKey) // Ridotto da 1.05
        colorControls.setValue(0.005, forKey: kCIInputBrightnessKey) // Ridotto da 0.01
        colorControls.setValue(1.08, forKey: kCIInputSaturationKey) // Ridotto da 1.15
        
        if let output = colorControls.outputImage {
            processedImage = output
        }
        
        return processedImage
    }
    
    private func applyVelviaFallbackFilter(to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        print("🖌 Using fallback Velvia simulation filter...")
        var processedImage = ciImage
        
        // 1. Saturazione alta caratteristica del Velvia
        if let colorControls = CIFilter(name: "CIColorControls") {
            colorControls.setValue(processedImage, forKey: kCIInputImageKey)
            colorControls.setValue(1.25, forKey: kCIInputSaturationKey) // Saturazione alta
            colorControls.setValue(1.08, forKey: kCIInputContrastKey) // Contrasto aumentato
            colorControls.setValue(0.02, forKey: kCIInputBrightnessKey) // Luminosità leggermente aumentata
            if let output = colorControls.outputImage {
                processedImage = output
            }
        }
        
        // 2. Enfatizza i rossi e i verdi (caratteristica del Velvia)
        if let colorMatrix = CIFilter(name: "CIColorMatrix") {
            colorMatrix.setValue(processedImage, forKey: kCIInputImageKey)
            colorMatrix.setValue(CIVector(x: 1.1, y: 0, z: 0, w: 0), forKey: "inputRVector") // Più rossi
            colorMatrix.setValue(CIVector(x: 0, y: 1.05, z: 0, w: 0), forKey: "inputGVector") // Più verdi
            colorMatrix.setValue(CIVector(x: 0, y: 0, z: 0.95, w: 0), forKey: "inputBVector") // Meno blu
            if let output = colorMatrix.outputImage {
                processedImage = output
            }
        }
        
        // 3. Temperatura leggermente più calda
        if let temperatureFilter = CIFilter(name: "CITemperatureAndTint") {
            temperatureFilter.setValue(processedImage, forKey: kCIInputImageKey)
            temperatureFilter.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            temperatureFilter.setValue(CIVector(x: 6200, y: 0), forKey: "inputTargetNeutral") // Più caldo
            if let output = temperatureFilter.outputImage {
                processedImage = output
            }
        }
        
        // Aggiungi la grana al termine delle regolazioni
        processedImage = applyGrainToCIImage(processedImage, amount: 20)
        return renderFinalImage(from: processedImage, with: originalImage)
    }
    
    private func applyGrainToCIImage(_ image: CIImage, amount: Float) -> CIImage {
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage?.cropped(to: image.extent) else {
            return image
        }
        
        let noiseScale: CGFloat = 1.2
        let scaledNoise = noise.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls", parameters: [
            kCIInputImageKey: scaledNoise,
            kCIInputSaturationKey: 0,
            kCIInputContrastKey: 1.5,
            kCIInputBrightnessKey: 0
        ])?.outputImage else {
            return image
        }
        // Calcola l'intensità della grana (percentuale, ad esempio amount=20 corrisponde a 0.20)
        let grainAmount = min(max(CGFloat(amount) / 100.0, 0), 0.7)
        guard let alphaGrain = CIFilter(name: "CIColorMatrix", parameters: [
            kCIInputImageKey: grayNoiseFilter,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: grainAmount)
        ])?.outputImage else {
            return image
        }
        guard let blendFilter = CIFilter(name: "CISoftLightBlendMode", parameters: [
            kCIInputImageKey: alphaGrain,
            kCIInputBackgroundImageKey: image
        ])?.outputImage else {
            return image
        }
        return blendFilter
    }
    
    private func renderFinalImage(from ciImage: CIImage, with originalImage: UIImage) -> UIImage? {
        let renderingOptions: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true,
            .cacheIntermediates: false,
            .allowLowPower: false
        ]
        
        // CORREZIONE: Usa sempre ciImage.extent come IlfordHP5Filter
        let targetRect = ciImage.extent
        
        if let outputCGImage = createCGImage(from: ciImage, with: renderingOptions, rect: targetRect) {
            print("✅ Fuji Velvia filter successfully applied (hardware rendering)")
            // CORREZIONE: Applica la normalizzazione dell'orientamento
            let tempImage = UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: .up)
            return preserveOriginalImageProperties(tempImage, originalImage: originalImage)
        }
        
        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            print("✅ Fuji Velvia filter successfully applied (software rendering)")
            // CORREZIONE: Applica la normalizzazione dell'orientamento
            let tempImage = UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: .up)
            return preserveOriginalImageProperties(tempImage, originalImage: originalImage)
        }
        
        print("❌ Both hardware and software rendering failed")
        return nil
    }
    
    // CORREZIONE: Metodo semplificato identico a PhotoEditViewController
    private func preserveOriginalImageProperties(_ filteredImage: UIImage, originalImage: UIImage) -> UIImage {
        guard let cgImage = filteredImage.cgImage else {
            return filteredImage
        }
        
        // Forza le dimensioni originali se necessario
        let targetSize = originalImage.size
        let currentSize = filteredImage.size
        
        var finalCGImage = cgImage
        
        if targetSize != currentSize {
            let renderer = UIGraphicsImageRenderer(size: targetSize)
            let resizedImage = renderer.image { context in
                UIImage(cgImage: cgImage, scale: filteredImage.scale, orientation: .up).draw(in: CGRect(origin: .zero, size: targetSize))
            }
            
            if let newCGImage = resizedImage.cgImage {
                finalCGImage = newCGImage
            }
        }
        
        // Applica orientamento originale
        return UIImage(
            cgImage: finalCGImage,
            scale: originalImage.scale,
            orientation: originalImage.imageOrientation
        )
    }
    
    // CORREZIONE: Il metodo createCGImage deve essere identico a IlfordHP5Filter
    private func createCGImage(from ciImage: CIImage, with options: [CIContextOption: Any], rect: CGRect) -> CGImage? {
        let context = CIContext(options: options)
        
        do {
            return context.createCGImage(ciImage, from: rect)
        } catch {
            print("⚠️ Error creating CGImage: \(error)")
            return nil
        }
    }
}
