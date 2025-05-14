import UIKit
import CoreImage
import MetalKit

// Singleton class that handles applying the Kodak Portra 800 filter using the CUBE file
class KodakPortra800Filter {
    
    // Singleton instance
    static let shared = KodakPortra800Filter()
    
    // Private initializer for singleton pattern
    private init() {
        // Check if CUBE file exists on initialization
        checkCUBEFileAvailability()
    }
    
    // Metal device for processing
    private let device = MTLCreateSystemDefaultDevice()
    
    // ColorCube instance for the Kodak Portra 800 filter
    private var colorCube: CIFilter?
    
    // Flag indicating if the CUBE file is available and loaded
    private(set) var isCUBEFileAvailable = false
    
    // MARK: - CUBE File Loading
    
    // Load and check the availability of the CUBE file
    private func checkCUBEFileAvailability() {
        guard let device = device else {
            print("❌ Metal device not available, cannot load CUBE file")
            isCUBEFileAvailable = false
            return
        }
        
        // Aggiungiamo debug per verificare il caricamento
        print("🔍 Cercando il file CUBE 'KodakPortra800.cube'...")
        
        // Prova diversi modi di cercare il file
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
            // Load CUBE file content
            let cubeString = try String(contentsOfFile: path, encoding: .utf8)
            
            // Parse the CUBE file and extract dimension and data
            guard let dimensionAndData = parseCubeFile(cubeString) else {
                print("❌ Failed to parse KodakPortra800 CUBE file")
                isCUBEFileAvailable = false
                return
            }
            
            let dimension = dimensionAndData.0
            let cubeData = dimensionAndData.1
            
            // Create the color cube filter
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ KodakPortra800: CIColorCube filter not available")
                isCUBEFileAvailable = false
                return
            }
            
            // CORREZIONE: Usa dimensioni minori per evitare problemi di memoria
            let safeDimension = min(dimension, 32) // Limita a dimensioni massime sicure
            filter.setValue(safeDimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            colorCube = filter
            
            if let filter = colorCube {
                print("📦 colorCube filter name: \(filter.name ?? "nil")")
                print("   ‣ inputCubeDimension: \(filter.value(forKey: "inputCubeDimension") ?? "nil")")
                print("   ‣ inputCubeData length: \((filter.value(forKey: "inputCubeData") as? Data)?.count ?? 0)")
            }
            
            print("✅ KodakPortra800.cube file loaded successfully with dimension \(safeDimension)")
            isCUBEFileAvailable = true
        } catch {
            print("❌ Error loading KodakPortra800.cube file: \(error)")
            isCUBEFileAvailable = false
        }
    }
    
    // Parse the CUBE file content to get dimension and data
    private func parseCubeFile(_ content: String) -> (Int, Data)? {
        let lines = content.components(separatedBy: .newlines)
        var dimension: Int = 0
        var values: [Float] = []
        
        // Debug: Print some sample lines to verify the file format
        print("🔬 DEBUG: First 5 lines of CUBE file:")
        for i in 0..<min(5, lines.count) {
            print("   \(i): \(lines[i])")
        }
        
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            
            // Skip comments and empty lines
            if (trimmedLine.isEmpty || trimmedLine.hasPrefix("#")) {
                continue
            }
            
            // Extract LUT size
            if (trimmedLine.hasPrefix("LUT_3D_SIZE")) {
                let components = trimmedLine.components(separatedBy: .whitespacesAndNewlines)
                if (components.count >= 2 && Int(components[1]) != nil) {
                    dimension = Int(components[1])!
                    print("📊 Parsed LUT dimension: \(dimension)")
                }
                continue
            }
            
            // CORREZIONE: Ignora le linee DOMAIN_MIN e DOMAIN_MAX che possono causare problemi
            if trimmedLine.hasPrefix("DOMAIN_MIN") || trimmedLine.hasPrefix("DOMAIN_MAX") {
                continue
            }
            
            // Parse RGB triplets (values between 0-1)
            let components = trimmedLine.components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
            
            if components.count >= 3,
               let r = Float(components[0]),
               let g = Float(components[1]),
               let b = Float(components[2]) {
                
                // CORREZIONE: Assicurarsi che i valori siano nell'intervallo 0-1
                let safeR = max(0.0, min(1.0, r))
                let safeG = max(0.0, min(1.0, g))
                let safeB = max(0.0, min(1.0, b))
                
                values.append(contentsOf: [safeR, safeG, safeB, 1.0]) // RGBA with alpha=1
            }
        }
        
        // Check if we have the expected number of values
        let expectedCount = dimension * dimension * dimension * 4
        if (values.count == expectedCount) {
            let data = Data(bytes: values, count: values.count * MemoryLayout<Float>.size)
            print("✅ Parsed \(values.count/4) RGB triplets (expected \(expectedCount/4))")
            // Debug: Print min/max range to check if values are reasonable
            let minVal = values.min() ?? 0
            let maxVal = values.max() ?? 1
            print("   ‣ Value range: \(minVal) to \(maxVal)")
            return (dimension, data)
        } else if (!values.isEmpty) {
            print("⚠️ Incorrect number of values in CUBE file: expected \(expectedCount), got \(values.count)")
            
            // CORREZIONE: Se abbiamo troppi valori, tronchiamo; se ne abbiamo troppo pochi, usiamo un fallback
            if values.count > expectedCount && dimension > 0 {
                print("⚠️ Truncating excess values to fit expected dimension")
                let truncatedValues = Array(values.prefix(expectedCount))
                let data = Data(bytes: truncatedValues, count: truncatedValues.count * MemoryLayout<Float>.size)
                return (dimension, data)
            } else if dimension > 0 {
                // CORREZIONE: Usa un filtro di fallback quando la struttura dei dati non corrisponde
                print("⚠️ Insufficient data points, using fallback approach")
                return nil
            }
        }
        
        return nil
    }
    
    // MARK: - Image Processing
    
    // Apply the Kodak Portra 800 filter to an image
    func applyKodakPortra800(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            print("❌ Cannot apply KodakPortra800 filter, invalid input image")
            return nil
        }
        
        // CORREZIONE: Se il file CUBE non è disponibile, usa direttamente il fallback
        if !isCUBEFileAvailable {
            print("⚠️ CUBE file not available, using fallback filter")
            return applyPortraFallbackFilter(to: ciImage, originalImage: image)
        }
        
        print("📸 Applying KodakPortra800 filter from CUBE file...")
        
        // Added: Print dimensions of input image to verify it's reasonable
        print("   ‣ Input image dimensions: \(ciImage.extent.width)x\(ciImage.extent.height)")
        
        // Downsize large images to avoid memory issues
        let imageSize = ciImage.extent.size
        let maxDimension: CGFloat = 2000 // Limit max dimension to conserve memory
        let isLargeImage = imageSize.width > maxDimension || imageSize.height > maxDimension
        
        let processImage: CIImage
        if (isLargeImage) {
            print("⚠️ Input image is large (\(imageSize.width)x\(imageSize.height)), downsizing for processing...")
            let scale = maxDimension / max(imageSize.width, imageSize.height)
            processImage = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            print("   ‣ Processing at reduced size: \(processImage.extent.width)x\(processImage.extent.height)")
        } else {
            processImage = ciImage
        }
        
        // CORREZIONE: Prima prova dimensioni più piccole che sono più stabili
        let dimensionsToTry = [16, 8, 32] // Modificato l'ordine, inizia con dimensione 16 che è più stabile
        
        for dimension in dimensionsToTry {
            if let result = applyPortraWithCubeDimension(dimension, to: processImage, originalImage: image, originalSize: imageSize) {
                return result
            }
        }
        
        // CORREZIONE: Se tutti i tentativi falliscono, usa il filtro di fallback
        print("⚠️ CUBE filter failed, using fallback portra simulation...")
        if let result = applyPortraFallbackFilter(to: ciImage, originalImage: image) {
            print("✅ Fallback KodakPortra800 filter applied successfully")
            return result
        }
        
        print("❌ All attempts to apply KodakPortra800 filter failed")
        return nil
    }
    
    // Helper method to apply the filter with a specific cube dimension
    private func applyPortraWithCubeDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage, originalSize: CGSize) -> UIImage? {
        // CORREZIONE: Non usare il colorCube preesistente ma creare uno nuovo ogni volta
        guard let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data else {
            print("❌ Failed to get cube data")
            return nil
        }
        
        print("🔄 Trying KodakPortra800 filter with cube dimension: \(dimension)...")
        
        // CORREZIONE: Usa un CIFilter nuovo per evitare contaminazioni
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
        
        // CORREZIONE: Verifica se l'immagine è valida (non bianca/nera)
        if isImageAllWhiteOrBlack(outputCIImage) {
            print("⚠️ Output appears to be all white/black with dimension \(dimension), trying next dimension...")
            return nil
        }
        
        // Se il contrasto è troppo alto, ridurlo
        let adjustedImage = adjustPortraColors(outputCIImage)
        
        // If the image was resized, scale it back up
        let finalCIImage: CIImage
        if (ciImage.extent.size != originalSize) {
            print("🔍 Scaling filtered image back to original dimensions...")
            let scaleX = originalSize.width / ciImage.extent.width
            let scaleY = originalSize.height / ciImage.extent.height
            finalCIImage = adjustedImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        } else {
            finalCIImage = adjustedImage
        }
        
        // Render with optimized settings
        return renderFinalImage(from: finalCIImage, with: originalImage)
    }
    
    // CORREZIONE: Nuova funzione per verificare immagini completamente bianche o nere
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
    
    // CORREZIONE: Funzione regolazione colori ottimizzata per Portra 800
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
        
        // 2. Aggiungi grana caratteristica di Portra 800
        let grainIntensity: Float = 0.3
        processedImage = applyGrainToCIImage(processedImage, amount: grainIntensity)
        
        return processedImage
    }
    
    // Fallback filter that simulates Kodak Portra 800 look using standard CIFilters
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
        let grainIntensity: Float = 0.35 // Grana moderata visibile
        processedImage = applyGrainToCIImage(processedImage, amount: grainIntensity)
        
        // Create the final image
        return renderFinalImage(from: processedImage, with: originalImage)
    }
    
    // Metodo helper per applicare la grana direttamente alle CIImage
    private func applyGrainToCIImage(_ image: CIImage, amount: Float) -> CIImage {
        // Create a random noise generator
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator"),
              let noiseImage = noiseFilter.outputImage else {
            return image
        }
        
        // Grana più naturale tipica del Kodak Portra 800
        let noiseScale = 1.3 // Aumentato per grana più fine e naturale
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: image.extent)
        
        // Regola il contrasto del rumore per una grana visibile ma non eccessiva
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return image
        }
        
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(2.5, forKey: kCIInputContrastKey) // Aumentato da 2.2 a 2.5 per grana più marcata
        grayNoiseFilter.setValue(-0.05, forKey: kCIInputBrightnessKey)
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return image
        }
        
        // Riduzione dell'intensità della grana per un effetto più naturale
        let grainAmount = max(0.0, min(0.7, CGFloat(amount) / 3.0))
        
        guard let alphaFilter = CIFilter(name: "CIColorMatrix") else {
            return image
        }
        
        alphaFilter.setValue(grayNoise, forKey: kCIInputImageKey)
        alphaFilter.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
        alphaFilter.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
        alphaFilter.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
        alphaFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: grainAmount), forKey: "inputAVector")
        
        guard let alphaGrain = alphaFilter.outputImage else {
            return image
        }
        
        // CORREZIONE: Usa Overlay per una grana più visibile tipica di pellicola ad alta sensibilità
        guard let blendFilter = CIFilter(name: "CIOverlayBlendMode") else {
            return image
        }
        
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(image, forKey: kCIInputBackgroundImageKey)
        
        guard let blendedImage = blendFilter.outputImage else {
            return image
        }
        
        return blendedImage
    }
    
    // Helper method to render the final image with proper color management
    private func renderFinalImage(from ciImage: CIImage, with originalImage: UIImage) -> UIImage? {
        // CORREZIONE: Imposta opzioni di rendering migliorate
        let renderingOptions: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true,
            .cacheIntermediates: false // Evita problemi di caching
        ]
        
        // First try with hardware rendering (default)
        if let outputCGImage = createCGImage(from: ciImage, with: renderingOptions) {
            print("✅ KodakPortra800 filter successfully applied (hardware rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        // If hardware rendering fails, try software rendering
        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions) {
            print("✅ KodakPortra800 filter successfully applied (software rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        print("❌ Both hardware and software rendering failed")
        return nil
    }
    
    // Helper to safely create CGImage with proper error handling
    private func createCGImage(from ciImage: CIImage, with options: [CIContextOption: Any]) -> CGImage? {
        let context = CIContext(options: options)
        
        do {
            return context.createCGImage(ciImage, from: ciImage.extent)
        } catch {
            print("⚠️ Error creating CGImage: \(error)")
            return nil
        }
    }

    // Add grain to the image to enhance film-like appearance
    func enhanceWithGrain(image: UIImage, amount: Float) -> UIImage? {
        // Protezione contro valori estremi che potrebbero causare crash
        if amount <= 0 || amount > 100 {
            return image
        }
        
        // Autoreleasepool per gestire meglio la memoria
        return autoreleasepool { () -> UIImage? in
            // Limitazione delle dimensioni dell'immagine per evitare crash
            let processedImage: UIImage
            let maxDimension: CGFloat = 2500.0
            
            if max(image.size.width, image.size.height) > maxDimension {
                let scale = maxDimension / max(image.size.width, image.size.height)
                let newWidth = image.size.width * scale
                let newHeight = image.size.height * scale
                let newSize = CGSize(width: newWidth, height: newHeight)
                
                UIGraphicsBeginImageContextWithOptions(newSize, false, 1.0)
                defer { UIGraphicsEndImageContext() }
                
                image.draw(in: CGRect(origin: .zero, size: newSize))
                if let resizedImage = UIGraphicsGetImageFromCurrentImageContext() {
                    processedImage = resizedImage
                } else {
                    processedImage = image
                }
            } else {
                processedImage = image
            }
            
            // Convert to CIImage
            guard let ciImage = CIImage(image: processedImage) else {
                return processedImage
            }
            
            guard let noiseFilter = CIFilter(name: "CIRandomGenerator") else {
                return processedImage
            }
            
            guard let noise = noiseFilter.outputImage else {
                return processedImage
            }
            
            // Create grain filter con parametri migliorati per più grana
            guard let grainFilter = CIFilter(name: "CIColorMonochrome") else {
                return processedImage
            }
            
            grainFilter.setValue(noise, forKey: kCIInputImageKey)
            grainFilter.setValue(CIColor(red: 0.5, green: 0.5, blue: 0.5), forKey: kCIInputColorKey)
            grainFilter.setValue(1.0, forKey: kCIInputIntensityKey)
            
            guard let monochromeNoise = grainFilter.outputImage else {
                return processedImage
            }
            
            // Crop noise to image size
            let croppedNoise = monochromeNoise.cropped(to: ciImage.extent)
            
            // Aumentiamo il contrasto della grana per renderla più pronunciata
            guard let contrastFilter = CIFilter(name: "CIColorControls") else {
                return processedImage
            }
            
            contrastFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
            contrastFilter.setValue(0.0, forKey: kCIInputSaturationKey) // Manteniamo in bianco e nero
            contrastFilter.setValue(2.0, forKey: kCIInputContrastKey) // Ridotto per evitare crash
            
            guard let contrastedNoise = contrastFilter.outputImage else {
                return processedImage
            }
            
            // Limita l'intensità della grana per prevenire crash
            let safeAmount = min(50.0, Float(amount))
            let grainAlpha = CGFloat(safeAmount / 200.0) // Ridotto per sicurezza
            
            guard let alphaFilter = CIFilter(name: "CIColorMatrix") else {
                return processedImage
            }
            
            alphaFilter.setValue(contrastedNoise, forKey: kCIInputImageKey)
            alphaFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: grainAlpha), forKey: "inputAVector")
            
            guard let alphaGrain = alphaFilter.outputImage else {
                return processedImage
            }
            
            // Usa blend mode più leggero per evitare problemi con immagini grandi
            guard let blendFilter = CIFilter(name: "CISourceOverCompositing") else {
                return processedImage
            }
            
            blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
            blendFilter.setValue(ciImage, forKey: kCIInputBackgroundImageKey)
            
            guard let blendOutput = blendFilter.outputImage else {
                return processedImage
            }
            
            // Render the final image con CIContext ottimizzato
            let context = CIContext(options: [
                .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                .useSoftwareRenderer: false
            ])
            
            do {
                guard let cgImage = try? context.createCGImage(blendOutput, from: blendOutput.extent) else {
                    return processedImage
                }
                
                return UIImage(cgImage: cgImage, scale: processedImage.scale, orientation: processedImage.imageOrientation)
            } catch {
                print("⚠️ Errore durante la creazione dell'immagine con grana: \(error)")
                return processedImage
            }
        }
    }
}
