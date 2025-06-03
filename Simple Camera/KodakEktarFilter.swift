import UIKit
import CoreImage
import MetalKit

// Singleton class that handles applying the Kodak Ektar filter using the CUBE file
class KodakEktarFilter {
    
    // Singleton instance
    static let shared = KodakEktarFilter()
    
    // Private initializer for singleton pattern
    private init() {
        // Check if CUBE file exists on initialization
        checkCUBEFileAvailability()
    }
    
    // Metal device for processing
    private let device = MTLCreateSystemDefaultDevice()
    
    // ColorCube instance for the Kodak Ektar filter
    private var colorCube: CIFilter?
    
    // Flag indicating if the CUBE file is available and loaded
    private(set) var isCUBEFileAvailable = false
    
    // Aggiunta della proprietà per salvare la dimensione del LUT
    private var cubeDimension: Int = 0
    
    // MARK: - CUBE File Loading
    
    // Load and check the availability of the CUBE file
    private func checkCUBEFileAvailability() {
        guard let device = device else {
            print("❌ Metal device not available, cannot load CUBE file")
            return
        }
        print("🔍 Cercando file .cube nel bundle...")
        // Prima prova: trova qualsiasi .cube in bundle
        let cubeURLs = Bundle.main.urls(forResourcesWithExtension: "cube", subdirectory: nil) ?? []
        print("📁 .cube trovati: \(cubeURLs.map { $0.lastPathComponent })")
        var foundPath: String? = nil
        if let url = cubeURLs.first {
            foundPath = url.path
            print("✅ Trovato .cube: \(url.lastPathComponent)")
        }
        // Se non trovato ancora, prova nomi specifici
        if foundPath == nil {
            let possibleNames = ["Kodak Ektar", "KodakEktar", "kodak_ektar"]
            for name in possibleNames {
                if let path = Bundle.main.path(forResource: name, ofType: "cube") {
                    foundPath = path
                    print("✅ File CUBE trovato con nome: \(name).cube")
                    break
                }
            }
        }
        guard let path = foundPath else {
            print("❌ Nessun file .cube trovato in bundle. Verifica di aver aggiunto 'Kodak Ektar.cube' a Copy Bundle Resources.")
            return
        }
        do {
            let cubeString = try String(contentsOfFile: path, encoding: .utf8)
            guard let (dimension, cubeData) = parseCubeFile(cubeString) else {
                print("❌ Fallito il parsing del .cube")
                return
            }
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ CIColorCube non disponibile")
                return
            }
            // Imposta la dimensione e i dati del LUT
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            colorCube = filter
            cubeDimension = dimension    // Assegna la dimensione originale
            print("✅ Kodak Ektar.cube caricato: dimensione \(dimension)")
            isCUBEFileAvailable = true
        } catch {
            print("❌ Errore caricando .cube: \(error)")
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
            if trimmedLine.isEmpty || trimmedLine.hasPrefix("#") {
                continue
            }
            
            // Extract LUT size
            if trimmedLine.hasPrefix("LUT_3D_SIZE") {
                let components = trimmedLine.components(separatedBy: .whitespaces)
                if components.count >= 2, let dim = Int(components[1]) {
                    dimension = dim
                    print("📊 Parsed LUT dimension: \(dimension)")
                }
                continue
            }
            
            // Parse RGB triplets (values between 0-1)
            let components = trimmedLine.components(separatedBy: .whitespaces)
                .filter { !$0.isEmpty }
            
            if components.count >= 3,
               let r = Float(components[0]),
               let g = Float(components[1]),
               let b = Float(components[2]) {
                values.append(contentsOf: [r, g, b, 1.0]) // RGBA with alpha=1
            }
        }
        
        // Check if we have the expected number of values
        let expectedCount = dimension * dimension * dimension * 4
        if values.count == expectedCount {
            let data = Data(bytes: values, count: values.count * MemoryLayout<Float>.size)
            return (dimension, data)
        } else if !values.isEmpty {
            print("⚠️ Incorrect number of values in CUBE file: expected \(expectedCount), got \(values.count)")
        }
        
        return nil
    }
    
    // MARK: - Image Processing
    
    // Apply the Kodak Ektar filter to an image
    func applyKodakEktar(to image: UIImage) -> UIImage? {
        // SICUREZZA: Protezione contro crash di memoria
        guard isCUBEFileAvailable else {
            print("❌ CUBE file not available for Kodak Ektar")
            return applyEktarFallbackFilter(to: CIImage(image: image) ?? CIImage(), originalImage: image)
        }
        
        // SICUREZZA: Usa autoreleasepool per gestire meglio la memoria
        return autoreleasepool { () -> UIImage? in
            guard let ciImage = CIImage(image: image) else {
                print("❌ Cannot create CIImage from input")
                return nil
            }
            
            print("🎞️ Applying Kodak Ektar filter from CUBE file...")
            
            // CORREZIONE: Non ridimensionare automaticamente - mantieni qualità originale per le preview
            let processImage = ciImage
            
            // SICUREZZA: Prova solo dimensioni sicure per evitare crash
            let safeDimensions = [min(cubeDimension, 16), 8]
            for dimension in safeDimensions {
                if let output = applyEktarWithCubeDimension(dimension, to: processImage, originalImage: image, originalSize: ciImage.extent.size) {
                    // Controlla se l'immagine risultante non è tutta bianca o nera
                    if !isImageAllWhiteOrBlack(CIImage(image: output) ?? CIImage()) {
                        return output
                    }
                }
            }
            
            // Se tutte le prove falliscono, usa il filtro di fallback
            print("⚠️ Main filter failed, using fallback approach for Kodak Ektar")
            return applyEktarFallbackFilter(to: ciImage, originalImage: image)
        }
    }
    
    // Nuovo metodo fallback simile a Portra per applicare un effetto Ektar modificato per maggiore somiglianza
    private func applyEktarFallbackFilter(to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        print("🖌 Using adjusted fallback Ektar simulation filter (more subtle)...")
        var processedImage = ciImage
        
        // Riduzione ulteriore di contrasto e saturazione
        if let colorControls = CIFilter(name: "CIColorControls") {
            colorControls.setValue(processedImage, forKey: kCIInputImageKey)
            colorControls.setValue(0.90, forKey: kCIInputContrastKey) // Contrasto ulteriormente ridotto
            colorControls.setValue(0.0, forKey: kCIInputBrightnessKey)
            colorControls.setValue(0.90, forKey: kCIInputSaturationKey) // Saturazione ulteriormente ridotta
            if let output = colorControls.outputImage {
                processedImage = output
            }
        }
        
        // Incremento significativo del calore
        if let warmFilter = CIFilter(name: "CITemperatureAndTint") {
            warmFilter.setValue(processedImage, forKey: kCIInputImageKey)
            warmFilter.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            warmFilter.setValue(CIVector(x: 8000, y: 0), forKey: "inputTargetNeutral") // Calore notevolmente aumentato
            if let output = warmFilter.outputImage {
                processedImage = output
            }
        }
        
        // Leggera regolazione di luminosità
        if let brightnessFilter = CIFilter(name: "CIColorControls") {
            brightnessFilter.setValue(processedImage, forKey: kCIInputImageKey)
            brightnessFilter.setValue(0.98, forKey: kCIInputContrastKey)
            brightnessFilter.setValue(0.02, forKey: kCIInputBrightnessKey) // Luminosità molto lieve
            brightnessFilter.setValue(1.0, forKey: kCIInputSaturationKey)
            if let output = brightnessFilter.outputImage {
                processedImage = output
            }
        }

        // Aggiungi la grana al termine delle regolazioni
        processedImage = applyGrainToCIImage(processedImage, amount: 15) // Grana più leggera per Ektar
        return renderFinalImage(from: processedImage, with: originalImage)
    }
    
    // Funzione helper per regolare i colori (ispirata a Portra)
    private func adjustEktarColors(_ image: CIImage) -> CIImage {
        var adjustedImage = image
        if let contrastFilter = CIFilter(name: "CIColorControls") {
            contrastFilter.setValue(adjustedImage, forKey: kCIInputImageKey)
            contrastFilter.setValue(0.97, forKey: kCIInputContrastKey)
            contrastFilter.setValue(0.02, forKey: kCIInputBrightnessKey)
            contrastFilter.setValue(1.02, forKey: kCIInputSaturationKey)
            if let output = contrastFilter.outputImage {
                adjustedImage = output
            }
        }
        return adjustedImage
    }
    
    // Funzione helper per verificare se l'immagine è tutta bianca o nera
    private func isImageAllWhiteOrBlack(_ image: CIImage) -> Bool {
        let ciContext = CIContext(options: nil)
        let sampleSize = CGSize(width: 10, height: 10)
        let scaleX = sampleSize.width / image.extent.width
        let scaleY = sampleSize.height / image.extent.height
        let scaledImage = image.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        
        guard let cgImage = ciContext.createCGImage(scaledImage, from: scaledImage.extent),
              let dataProvider = cgImage.dataProvider,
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
                if r > 230 && g > 230 && b > 230 { totalWhitePixels += 1 }
                if r < 25 && g < 25 && b < 25 { totalDarkPixels += 1 }
            }
        }
        let whitePercentage = Double(totalWhitePixels) / Double(pixelCount)
        let blackPercentage = Double(totalDarkPixels) / Double(pixelCount)
        return whitePercentage > 0.85 || blackPercentage > 0.85
    }
    
    // MARK: - Helper Methods
    
    // Helper method to apply the filter with a specific cube dimension
    private func applyEktarWithCubeDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage, originalSize: CGSize) -> UIImage? {
        // SICUREZZA: Usa autoreleasepool per ogni tentativo di filtro
        return autoreleasepool { () -> UIImage? in
            // Create a new filter instance with the specified dimension
            guard let filter = CIFilter(name: "CIColorCube"),
                  let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data else {
                return nil
            }
            
            print("🔄 Trying Kodak Ektar filter with cube dimension: \(dimension)...")
            
            // SICUREZZA: Proteggi l'applicazione del filtro con try-catch
            do {
                // Set smaller dimension but keep the original data
                filter.setValue(dimension, forKey: "inputCubeDimension") 
                filter.setValue(cubeData, forKey: "inputCubeData")
                filter.setValue(ciImage, forKey: kCIInputImageKey)
                
                guard let outputCIImage = filter.outputImage else {
                    print("❌ Failed with dimension \(dimension)")
                    return nil
                }
                
                // If the image was resized, scale it back up
                let finalCIImage: CIImage
                if ciImage.extent.size != originalSize {
                    print("🔍 Scaling filtered image back to original dimensions...")
                    let scaleX = originalSize.width / ciImage.extent.width
                    let scaleY = originalSize.height / ciImage.extent.height
                    finalCIImage = outputCIImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
                } else {
                    finalCIImage = outputCIImage
                }
                
                // SICUREZZA: Applica la grana in modo protetto
                let grainedCIImage = autoreleasepool { 
                    return applyGrainToCIImage(finalCIImage, amount: 15)
                }
                
                // Render with optimized settings
                return renderFinalImage(from: grainedCIImage, with: originalImage)
                
            } catch {
                print("❌ Errore durante applicazione filtro Kodak Ektar: \(error)")
                return nil
            }
        }
    }
    
    // Helper method to render the final image with proper color management
    private func renderFinalImage(from ciImage: CIImage, with originalImage: UIImage) -> UIImage? {
        // Try software renderer if hardware renderer fails
        let renderingOptions: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true,
            .cacheIntermediates: false,
            .allowLowPower: false
        ]
        
        // Usa le dimensioni originali dell'immagine come rettangolo di rendering
        let targetRect = CGRect(origin: .zero, size: originalImage.size)
        
        // First try with hardware rendering (default)
        if let outputCGImage = createCGImage(from: ciImage, with: renderingOptions, rect: targetRect) {
            print("✅ Kodak Ektar filter successfully applied (hardware rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        // If hardware rendering fails, try software rendering
        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            print("✅ Kodak Ektar filter successfully applied (software rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        print("❌ Both hardware and software rendering failed")
        return nil
    }
    
    // Helper to safely create CGImage with proper error handling
    private func createCGImage(from ciImage: CIImage, with options: [CIContextOption: Any], rect: CGRect) -> CGImage? {
        let context = CIContext(options: options)
        
        do {
            // Use try-catch to handle potential crashes
            return context.createCGImage(ciImage, from: rect)
        } catch {
            print("⚠️ Error creating CGImage: \(error)")
            return nil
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
    
    // Nuova funzione per applicare la grana (copiata da FujiVelviaFilter)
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
}
