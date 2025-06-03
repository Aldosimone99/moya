import UIKit
import CoreImage
import MetalKit

class KodakPortra800Filter {
    static let shared = KodakPortra800Filter()
    private init() {
        checkCUBEFileAvailability()
    }
    
    private let device = MTLCreateSystemDefaultDevice()
    // CORREZIONE: Rendi accessibile colorCube per preview diretta
    internal var colorCube: CIFilter?
    private(set) var isCUBEFileAvailable = false
    
    private func checkCUBEFileAvailability() {
        guard let device = device else {
            print("❌ Metal device not available, cannot load CUBE file")
            isCUBEFileAvailable = false
            return
        }
        
        print("🔍 Cercando il file CUBE 'KodakPortra800.cube'...")
        
        let possibleNames = ["KodakPortra800", "Kodak Portra800", "kodak_portra800"]
        var foundPath: String? = nil
        
        for name in possibleNames {
            if let path = Bundle.main.path(forResource: name, ofType: "cube") {
                foundPath = path
                print("✅ File CUBE trovato con nome: \(name)")
                break
            }
        }
        
        guard let path = foundPath else {
            print("❌ KodakPortra800.cube file non trovato in bundle con nessuno dei nomi provati")
            isCUBEFileAvailable = false
            return
        }
        
        do {
            let cubeString = try String(contentsOfFile: path, encoding: .utf8)
            
            guard let dimensionAndData = parseCubeFile(cubeString) else {
                print("❌ Failed to parse KodakPortra800 CUBE file")
                isCUBEFileAvailable = false
                return
            }
            
            let dimension = dimensionAndData.0
            let cubeData = dimensionAndData.1
            
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ KodakPortra800: CIColorCube filter not available")
                isCUBEFileAvailable = false
                return
            }
            
            let safeDimension = min(dimension, 32)
            filter.setValue(safeDimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            colorCube = filter
            
            print("✅ KodakPortra800.cube file loaded successfully with dimension \(safeDimension)")
            isCUBEFileAvailable = true
        } catch {
            print("❌ Error loading KodakPortra800.cube file: \(error)")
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
    
    func applyKodakPortra800(to image: UIImage) -> UIImage? {
        return autoreleasepool { () -> UIImage? in
            guard let ciImage = CIImage(image: image) else {
                print("❌ Cannot apply KodakPortra800 filter, invalid input image")
                return nil
            }
            
            // CORREZIONE: Usa sempre l'immagine originale senza ridimensionamenti
            let processImage = ciImage
            
            if !isCUBEFileAvailable {
                print("⚠️ CUBE file not available, using fallback filter")
                return applyPortraFallbackFilter(to: processImage, originalImage: image)
            }
            
            print("📸 Applying KodakPortra800 filter from CUBE file...")
            
            let safeDimension = 16
            if let result = applyPortraWithCubeDimension(safeDimension, to: processImage, originalImage: image) {
                return result
            }
            
            print("⚠️ CUBE filter failed, using fallback portra simulation...")
            if let result = applyPortraFallbackFilter(to: processImage, originalImage: image) {
                print("✅ Fallback KodakPortra800 filter applied successfully")
                return result
            }
            
            print("❌ All attempts to apply KodakPortra800 filter failed")
            return nil
        }
    }
    
    private func applyPortraWithCubeDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        guard let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data else {
            print("❌ Failed to get cube data")
            return nil
        }
        
        print("🔄 Trying KodakPortra800 filter with cube dimension: \(dimension)...")
        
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
        
        let adjustedImage = adjustPortraColors(outputCIImage)
        
        // CORREZIONE: Applica la grana direttamente senza ridimensionamenti
        let grainedCIImage = applyGrainToCIImage(adjustedImage, amount: 25)
        
        return renderFinalImage(from: grainedCIImage, with: originalImage)
    }
    
    private func isImageAllWhiteOrBlack(_ image: CIImage) -> Bool {
        let ciContext = CIContext(options: nil)
        
        // Crea una versione ridotta dell'immagine per il test
        let sampleSize = CGSize(width: 10, height: 10)
        let scaleX = sampleSize.width / image.extent.width
        let scaleY = sampleSize.height / image.extent.height
        let scaledImage = image.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        
        guard let cgImage = ciContext.createCGImage(scaledImage, from: scaledImage.extent) else {
            return false
        }
        
        // Crea bitmap context per analizzare i pixel
        guard let dataProvider = cgImage.dataProvider,
              let pixelData = dataProvider.data,
              let data = CFDataGetBytePtr(pixelData) else {
            return false
        }
        
        let bytesPerPixel = cgImage.bitsPerPixel / 8
        var totalWhitePixels = 0
        var totalDarkPixels = 0
        let pixelCount = Int(sampleSize.width * sampleSize.height)
        
        // Verifica se l'immagine è prevalentemente bianca o nera
        for y in 0..<Int(sampleSize.height) {
            for x in 0..<Int(sampleSize.width) {
                let pixelInfo = ((Int(sampleSize.width) * y) + x) * bytesPerPixel
                
                // For RGBA pixelData
                let r = data[pixelInfo]
                let g = data[pixelInfo + 1]
                let b = data[pixelInfo + 2]
                
                // Considera bianco se tutti i canali sono molto luminosi
                if r > 230 && g > 230 && b > 230 {
                    totalWhitePixels += 1
                }
                
                // Considera nero se tutti i canali sono molto scuri
                if r < 25 && g < 25 && b < 25 {
                    totalDarkPixels += 1
                }
            }
        }
        
        // Se più dell'85% dei pixel è bianco o nero, l'immagine è probabilmente invalida
        let whitePercentage = Double(totalWhitePixels) / Double(pixelCount)
        let blackPercentage = Double(totalDarkPixels) / Double(pixelCount)
        
        return whitePercentage > 0.85 || blackPercentage > 0.85
    }
    
    private func adjustPortraColors(_ image: CIImage) -> CIImage {
        var processedImage = image
        
        // 1. Regola il contrasto per evitare immagini eccessivamente contrastate
        let contrastFilter = CIFilter(name: "CIColorControls")!
        contrastFilter.setValue(processedImage, forKey: kCIInputImageKey)
        contrastFilter.setValue(0.92, forKey: kCIInputContrastKey) // Riduzione del contrasto
        contrastFilter.setValue(0.02, forKey: kCIInputBrightnessKey) // Leggero aumento luminosità
        contrastFilter.setValue(1.05, forKey: kCIInputSaturationKey) // Leggero aumento saturazione
        
        if let output = contrastFilter.outputImage {
            processedImage = output
        }
        
        return processedImage
    }
    
    private func applyPortraFallbackFilter(to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        print("🖌 Using fallback Portra 800 simulation filter...")
        var processedImage = ciImage
        
        // 1. Regolazione colori per simulare Portra 800
        if let colorControls = CIFilter(name: "CIColorControls") {
            colorControls.setValue(processedImage, forKey: kCIInputImageKey)
            colorControls.setValue(1.1, forKey: kCIInputSaturationKey) // Saturazione moderata
            colorControls.setValue(0.92, forKey: kCIInputContrastKey) // Contrasto leggermente ridotto
            colorControls.setValue(0.04, forKey: kCIInputBrightnessKey) // Luminosità leggermente aumentata
            if let output = colorControls.outputImage {
                processedImage = output
            }
        }
        
        // 2. Temperatura colore più calda (caratteristica del Portra)
        if let temperatureFilter = CIFilter(name: "CITemperatureAndTint") {
            temperatureFilter.setValue(processedImage, forKey: kCIInputImageKey)
            temperatureFilter.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral") 
            temperatureFilter.setValue(CIVector(x: 5900, y: 0), forKey: "inputTargetNeutral") // Più caldo
            if let output = temperatureFilter.outputImage {
                processedImage = output
            }
        }
        
        // 3. Leggero vignetting per l'effetto pellicola
        if let vignetteFilter = CIFilter(name: "CIVignette") {
            vignetteFilter.setValue(processedImage, forKey: kCIInputImageKey)
            vignetteFilter.setValue(1.3, forKey: kCIInputRadiusKey)
            vignetteFilter.setValue(0.15, forKey: kCIInputIntensityKey)
            if let output = vignetteFilter.outputImage {
                processedImage = output
            }
        }
        
        // 4. Regolazione toni per migliorare le carnagioni
        let skinToneFilter = CIFilter(name: "CIHueAdjust")!
        skinToneFilter.setValue(processedImage, forKey: kCIInputImageKey)
        skinToneFilter.setValue(0.03, forKey: kCIInputAngleKey) // Leggero shift verso toni più caldi
        if let output = skinToneFilter.outputImage {
            processedImage = output
        }
        
        // 5. Aggiungi grana caratteristica del Portra 800
        processedImage = applyGrainToCIImage(processedImage, amount: 25) // Grana media per Portra 800
        
        // Create the final image
        return renderFinalImage(from: processedImage, with: originalImage)
    }
    
    private func applyGrainToCIImage(_ image: CIImage, amount: Float) -> CIImage {
        // SICUREZZA: Usa autoreleasepool e protezioni contro crash
        return autoreleasepool { () -> CIImage in
            // SICUREZZA: Verifica che amount sia in un range sicuro
            let safeAmount = max(0, min(amount, 50)) // Limita a 50 per sicurezza
            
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
            
            // SICUREZZA: Calcola l'intensità della grana con limiti sicuri
            let grainAmount = min(max(CGFloat(safeAmount) / 100.0, 0), 0.5) // Ridotto da 0.7 a 0.5
            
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
            print("✅ KodakPortra800 filter successfully applied (hardware rendering)")
            // CORREZIONE: Applica la normalizzazione dell'orientamento
            let tempImage = UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: .up)
            return preserveOriginalImageProperties(tempImage, originalImage: originalImage)
        }
        
        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            print("✅ KodakPortra800 filter successfully applied (software rendering)")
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
        
        // PASSO 1: Forza le dimensioni originali se necessario
        let targetSize = originalImage.size
        let currentSize = filteredImage.size
        
        var finalCGImage = cgImage
        
        // Se le dimensioni sono diverse, ridimensiona
        if targetSize != currentSize {
            let renderer = UIGraphicsImageRenderer(size: targetSize)
            let resizedImage = renderer.image { context in
                // IMPORTANTE: Usa l'immagine filtrata con orientamento .up per evitare rotazioni
                UIImage(cgImage: cgImage, scale: filteredImage.scale, orientation: .up).draw(in: CGRect(origin: .zero, size: targetSize))
            }
            
            if let newCGImage = resizedImage.cgImage {
                finalCGImage = newCGImage
            }
        }
        
        // PASSO 2: Crea l'immagine finale con orientamento originale
        let finalImage = UIImage(
            cgImage: finalCGImage,
            scale: originalImage.scale,
            orientation: originalImage.imageOrientation // Mantieni orientamento originale
        )
        
        return finalImage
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
}
