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
            print("❌ Metal device not available, cannot load CUBE file")
            isCUBEFileAvailable = false
            return
        }
        
        // Aggiungiamo debug per verificare il caricamento
        print("🔍 Cercando il file CUBE 'Ilford HP5.cube'...")
        
        // Prova diversi modi di cercare il file
        let possibleNames = ["Ilford HP5", "IlfordHP5", "ilford_hp5"]
        var foundPath: String? = nil
        
        for name in possibleNames {
            if let path = Bundle.main.path(forResource: name, ofType: "cube") {
                foundPath = path
                print("✅ File CUBE trovato con nome: \(name)")
                break
            }
        }
        
        guard let path = foundPath else {
            print("❌ Ilford HP5.cube file non trovato in bundle con nessuno dei nomi provati")
            isCUBEFileAvailable = false
            return
        }
        
        do {
            // Load CUBE file content
            let cubeString = try String(contentsOfFile: path, encoding: .utf8)
            
            // Parse the CUBE file and extract dimension and data
            guard let (dimension, cubeData) = parseCubeFile(cubeString) else {
                print("❌ Failed to parse Ilford HP5 CUBE file")
                isCUBEFileAvailable = false
                return
            }
            
            // Create the color cube filter
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ Ilford HP5: CIColorCube filter not available")
                isCUBEFileAvailable = false
                return
            }
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            colorCube = filter
            
            if let filter = colorCube {
                print("📦 colorCube filter name: \(filter.name ?? "nil")")
                print("   ‣ inputCubeDimension: \(filter.value(forKey: "inputCubeDimension") ?? "nil")")
                print("   ‣ inputCubeData length: \((filter.value(forKey: "inputCubeData") as? Data)?.count ?? 0)")
            }
            
            print("✅ Ilford HP5.cube file loaded successfully with dimension \(dimension)")
            isCUBEFileAvailable = true
        } catch {
            print("❌ Error loading Ilford HP5.cube file: \(error)")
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
                    print("📊 Parsed LUT dimension: \(dimension)")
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
            let data = Data(bytes: values, count: values.count * MemoryLayout<Float>.size)
            return (dimension, data)
        } else if (!values.isEmpty) {
            print("⚠️ Incorrect number of values in CUBE file: expected \(expectedCount), got \(values.count)")
        }
        
        return nil
    }
    
    // MARK: - Image Processing
    
    // Apply the Ilford HP5 filter to an image
    func applyIlfordHP5(to image: UIImage) -> UIImage? {
        guard isCUBEFileAvailable,
              let ciImage = CIImage(image: image) else {
            print("❌ Cannot apply Ilford HP5 filter, CUBE file not available or invalid input")
            if (!isCUBEFileAvailable) {
                print("   - CUBE file not available")
            }
            if (CIImage(image: image) == nil) {
                print("   - Cannot create CIImage from input")
            }
            return nil
        }
        
        print("📸 Applying Ilford HP5 filter from CUBE file...")
        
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
        
        // Try progressively smaller cube dimensions until one works
        let dimensionsToTry = [16, 8] // RIDOTTO: Inizia con dimensioni ancora più piccole per evitare crash
        
        for dimension in dimensionsToTry {
            // SICUREZZA: Usa autoreleasepool ma non nel return
            let result = autoreleasepool { () -> UIImage? in
                return applyIlfordWithCubeDimension(dimension, to: processImage, originalImage: image, originalSize: imageSize)
            }
            
            if let finalResult = result {
                print("✅ Ilford HP5 filter applied successfully with dimension \(dimension)")
                return finalResult
            }
        }
        
        // Se il filtro CUBE fallisce, prova un fallback di simulazione B&W
        print("⚠️ CUBE filter failed, using fallback B&W simulation...")
        if let result = applyBWFallbackFilter(to: ciImage, originalImage: image) {
            print("✅ Fallback Ilford HP5 filter applied successfully")
            return result
        }
        
        print("❌ All attempts to apply Ilford HP5 filter failed")
        return nil
    }
    
    // Helper method to apply the filter with a specific cube dimension
    private func applyIlfordWithCubeDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage, originalSize: CGSize) -> UIImage? {
        // SICUREZZA: Verifica che i dati CUBE siano validi prima dell'uso
        guard let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data,
              cubeData.count > 0 else {
            print("❌ Invalid CUBE data for dimension \(dimension)")
            return nil
        }
        
        // SICUREZZA: Calcola la dimensione attesa e verifica compatibilità
        let expectedSize = dimension * dimension * dimension * 4 * MemoryLayout<Float>.size
        if cubeData.count < expectedSize {
            print("❌ CUBE data too small for dimension \(dimension): expected \(expectedSize), got \(cubeData.count)")
            return nil
        }
        
        // SICUREZZA: Usa autoreleasepool per gestire la memoria
        return autoreleasepool { () -> UIImage? in
            // Create a new filter instance with the specified dimension
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ Cannot create CIColorCube filter")
                return nil
            }
            
            print("🔄 Trying Ilford HP5 filter with cube dimension: \(dimension)...")
            
            // SICUREZZA: Imposta i parametri con controlli aggiuntivi
            do {
                filter.setValue(dimension, forKey: "inputCubeDimension")
                filter.setValue(cubeData, forKey: "inputCubeData")
                filter.setValue(ciImage, forKey: kCIInputImageKey)
                
                // SICUREZZA: Verifica che il filtro sia configurato correttamente
                guard filter.value(forKey: "inputCubeDimension") as? Int == dimension,
                      filter.value(forKey: "inputCubeData") != nil,
                      filter.value(forKey: kCIInputImageKey) != nil else {
                    print("❌ Filter configuration failed for dimension \(dimension)")
                    return nil
                }
                
                // SICUREZZA: Ottieni l'output con gestione degli errori
                guard let outputCIImage = filter.outputImage else {
                    print("❌ Filter failed to produce output for dimension \(dimension)")
                    return nil
                }
                
                // SICUREZZA: Verifica che l'immagine di output sia valida
                guard !outputCIImage.extent.isEmpty,
                      outputCIImage.extent.width > 0,
                      outputCIImage.extent.height > 0 else {
                    print("❌ Invalid output image extent for dimension \(dimension)")
                    return nil
                }
                
                // Se il contentrasto è troppo alto, ridurlo
                let adjustedImage = adjustContrast(outputCIImage, factor: 0.85)
                
                // Aggiungi grana direttamente qui - tipica di Ilford HP5
                let grainIntensity: Float = 0.5
                let imageWithGrain = applyGrainToCIImage(adjustedImage, amount: grainIntensity)
                
                // If the image was resized, scale it back up
                let finalCIImage: CIImage
                if (ciImage.extent.size != originalSize) {
                    print("🔍 Scaling filtered image back to original dimensions...")
                    let scaleX = originalSize.width / ciImage.extent.width
                    let scaleY = originalSize.height / ciImage.extent.height
                    finalCIImage = imageWithGrain.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
                } else {
                    finalCIImage = imageWithGrain
                }
                
                // Render with optimized settings
                return renderFinalImage(from: finalCIImage, with: originalImage)
                
            } catch {
                print("❌ Exception during filter application: \(error)")
                return nil
            }
        }
    }
    
    // Helper method to adjust contrast (riduce il contrasto eccessivo)
    private func adjustContrast(_ image: CIImage, factor: CGFloat) -> CIImage {
        let filter = CIFilter(name: "CIColorControls")!
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(factor, forKey: kCIInputContrastKey) // Valore < 1 riduce il contrasto
        filter.setValue(1.05, forKey: kCIInputBrightnessKey) // Aumenta leggermente la luminosità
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
        
        // 5. Aggiungi grana pronunciata caratteristica dell'Ilford HP5
        let grainIntensity: Float = 0.6 // Grana più intensa nel fallback per simulare meglio l'HP5
        processedImage = applyGrainToCIImage(processedImage, amount: grainIntensity)
        
        // Create the final image
        return renderFinalImage(from: processedImage, with: originalImage)
    }
    
    // Nuovo metodo helper per applicare la grana direttamente alle CIImage
    private func applyGrainToCIImage(_ image: CIImage, amount: Float) -> CIImage {
        // Create a random noise generator
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator"),
              let noiseImage = noiseFilter.outputImage else {
            return image
        }
        
        // Grana più naturale tipica dell'Ilford HP5
        let noiseScale = 1.3 // Aumentato per grana più fine e naturale
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: image.extent)
        
        // Regola il contrasto del rumore per una grana visibile ma non eccessiva
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return image
        }
        
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(1.2, forKey: kCIInputContrastKey) // Ridotto per grana più naturale
        grayNoiseFilter.setValue(-0.05, forKey: kCIInputBrightnessKey) // Meno scuro per un effetto più sottile
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return image
        }
        
        // Riduzione dell'intensità della grana per un effetto più naturale
        let grainAmount = max(0.0, min(0.7, CGFloat(amount) / 3.0)) // Rimosso il boost fisso e ridotto il massimo
        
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
        
        // Usa SoftLight per un effetto grana più sottile e naturale
        guard let blendFilter = CIFilter(name: "CISoftLightBlendMode") else { // Cambiato a SoftLight per effetto più naturale
            return image
        }
        
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(image, forKey: kCIInputBackgroundImageKey)
        
        guard let blendedImage = blendFilter.outputImage else {
            return image
        }
        
        // Rimuovo il secondo passaggio di grana che intensificava troppo l'effetto
        return blendedImage
    }
    
    // Helper method to render the final image with proper color management
    private func renderFinalImage(from ciImage: CIImage, with originalImage: UIImage) -> UIImage? {
        // Try software renderer if hardware renderer fails
        let renderingOptions: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true
        ]
        
        // First try with hardware rendering (default)
        if let outputCGImage = createCGImage(from: ciImage, with: renderingOptions) {
            print("✅ Ilford HP5 filter successfully applied (hardware rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        // If hardware rendering fails, try software rendering
        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions) {
            print("✅ Ilford HP5 filter successfully applied (software rendering)")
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

    // Enhanced grain function for HP5 film - versione con grana più naturale
    func enhanceWithGrain(image: UIImage, amount: Float) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            return nil
        }
        
        // Create a random noise generator
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator") else {
            return nil
        }
        
        guard let noiseImage = noiseFilter.outputImage else {
            return nil
        }
        
        // Grana più naturale tipica della Ilford HP5
        let noiseScale = 1.5 // Aumentato per grana più fine
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: ciImage.extent)
        
        // Riduzione del contrasto del rumore per un effetto più naturale
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return nil
        }
        
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(1.1, forKey: kCIInputContrastKey) // Ridotto per un effetto più naturale
        grayNoiseFilter.setValue(-0.02, forKey: kCIInputBrightnessKey) // Ridotto per grana meno marcata
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return nil
        }
        
        // Riduzione dell'intensità della grana per un effetto più naturale
        let grainAmount = max(0.0, min(0.7, CGFloat(amount) / 3.0)) // Rimosso il boost fisso e ridotto il massimo
        
        // Apply an alpha to the grain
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
        
        // Usa SoftLight per un effetto grana più sottile e naturale
        guard let blendFilter = CIFilter(name: "CISoftLightBlendMode") else { // Cambiato a SoftLight per effetto più naturale
            return nil
        }
        
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(ciImage, forKey: kCIInputBackgroundImageKey)
        
        // Ottieni l'immagine risultante dal blend filter (mancava questa riga)
        guard let blendedImage = blendFilter.outputImage else {
            return nil
        }
        
        // Render the final image
        let context = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true
        ])
        
        guard let outputCGImage = context.createCGImage(blendedImage, from: blendedImage.extent) else {
            return nil
        }
        
        return UIImage(cgImage: outputCGImage, scale: image.scale, orientation: image.imageOrientation)
    }
}
