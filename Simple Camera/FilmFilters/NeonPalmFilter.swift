import UIKit
import CoreImage

class NeonPalmFilter {
    static let shared = NeonPalmFilter()
    
    private init() {
        print("✨ Inizializzazione NeonPalmFilter...")
        checkCUBEFileAvailability()
        print("✨ NeonPalmFilter inizializzato - CUBE disponibile: \(isCUBEFileAvailable)")
    }
    
    private let device = MTLCreateSystemDefaultDevice()
    private var colorCube: CIFilter?
    private(set) var isCUBEFileAvailable = false
    private var cubeDimension: Int? // salva la dimensione effettiva del LUT
    
    // MARK: - CUBE File Loading
    
    private func checkCUBEFileAvailability() {
        guard device != nil else {
            isCUBEFileAvailable = false
            return
        }
        let possibleNames = ["neonpalm", "NeonPalm", "NEONPALM", "Neon Palm", "neon palm", "NEON PALM"]
        var datPath: String? = nil
        var cubePath: String? = nil
        for name in possibleNames {
            if let path = Bundle.main.path(forResource: name, ofType: "dat", inDirectory: "FilmFilters") {
                datPath = path
                break
            }
        }
        if datPath == nil {
            for name in possibleNames {
                if let path = Bundle.main.path(forResource: name, ofType: "dat") {
                    datPath = path
                    break
                }
            }
        }
        if datPath == nil {
            for name in possibleNames {
                if let path = Bundle.main.path(forResource: name, ofType: "cube", inDirectory: "FilmFilters") {
                    cubePath = path
                    break
                }
            }
        }
        if datPath == nil && cubePath == nil {
            for name in possibleNames {
                if let path = Bundle.main.path(forResource: name, ofType: "cube") {
                    cubePath = path
                    break
                }
            }
        }
        if let datPath {
            do {
                let raw = try Data(contentsOf: URL(fileURLWithPath: datPath))
                let headerSize = MemoryLayout<UInt32>.size
                guard raw.count > headerSize else {
                    isCUBEFileAvailable = false
                    return
                }
                let dim = Int(raw.withUnsafeBytes { $0.load(as: UInt32.self) }.littleEndian)
                guard (2...128).contains(dim) else {
                    isCUBEFileAvailable = false
                    return
                }
                let payload = raw.dropFirst(headerSize)
                let floatCount = payload.count / MemoryLayout<Float>.size
                let vox = Int64(dim) * Int64(dim) * Int64(dim)
                let expRGB  = Int(vox * 3)
                let expRGBA = Int(vox * 4)
                var cubeData: Data
                if floatCount == expRGBA {
                    cubeData = payload
                } else if floatCount == expRGB {
                    var rgba = [Float]()
                    rgba.reserveCapacity(expRGBA)
                    payload.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) in
                        let src = ptr.bindMemory(to: Float.self)
                        for i in stride(from: 0, to: src.count, by: 3) {
                            rgba.append(src[i])
                            rgba.append(src[i+1])
                            rgba.append(src[i+2])
                            rgba.append(1.0)
                        }
                    }
                    // CRASH FIX: Usa withUnsafeBytes per creazione sicura di Data (iPhone 13)
                    cubeData = rgba.withUnsafeBytes { bytes in
                        Data(bytes)
                    }
                } else {
                    isCUBEFileAvailable = false
                    return
                }
                guard let f = CIFilter(name: "CIColorCube") else {
                    isCUBEFileAvailable = false
                    return
                }
                f.setValue(dim, forKey: "inputCubeDimension")
                f.setValue(cubeData, forKey: "inputCubeData")
                colorCube = f
                cubeDimension = dim
                isCUBEFileAvailable = true
                return
            } catch {
                isCUBEFileAvailable = false
            }
        }
        if let cubePath {
            do {
                let cubeString = try String(contentsOfFile: cubePath, encoding: .utf8)
                guard let (dimension, cubeData) = parseCubeFile(cubeString) else {
                    isCUBEFileAvailable = false
                    return
                }
                guard let filter = CIFilter(name: "CIColorCube") else {
                    isCUBEFileAvailable = false
                    return
                }
                filter.setValue(dimension, forKey: "inputCubeDimension")
                filter.setValue(cubeData, forKey: "inputCubeData")
                colorCube = filter
                cubeDimension = dimension
                isCUBEFileAvailable = true
                return
            } catch {
                isCUBEFileAvailable = false
                return
            }
        }
        isCUBEFileAvailable = false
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
                let components = trimmedLine.components(separatedBy: .whitespaces)
                if (components.count >= 2 && Int(components[1]) != nil) {
                    dimension = Int(components[1])!
                    print("📊 Parsed LUT dimension: \(dimension)")
                }
                continue
            }
            let components = trimmedLine.components(separatedBy: .whitespaces)
                .filter { !$0.isEmpty }
            if (components.count >= 3 && Float(components[0]) != nil && Float(components[1]) != nil && Float(components[2]) != nil) {
                values.append(contentsOf: [Float(components[0])!, Float(components[1])!, Float(components[2])!, 1.0])
            }
        }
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
    
    func apply(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            print("❌ Cannot apply Neon Palm filter, invalid input image")
            return nil
        }
        if !isCUBEFileAvailable {
            print("⚠️ CUBE file not available, returning original image")
            return image
        }
        print("✨ Applying Neon Palm filter from CUBE file...")
        let processImage = ciImage
        var dimensionsToTry: [Int] = []
        if let dim = cubeDimension {
            dimensionsToTry.append(dim)
        }
        dimensionsToTry.append(contentsOf: [64, 32, 16, 8].filter { $0 != cubeDimension })
        for dimension in dimensionsToTry {
            if let result = applyWithCubeDimension(dimension, to: processImage, originalImage: image) {
                // Applica grana dopo il LUT
                if let ciResult = CIImage(image: result) {
                    let withGrain = applyGrainToCIImage(ciResult, amount: 0.25) // Grana più presente per look neon
                    let enhanced = applyNeonEnhancement(withGrain)
                    return renderFinalImage(from: enhanced, with: image)
                }
                return result
            }
        }
        print("❌ All attempts to apply Neon Palm filter failed")
        return nil
    }
    
    // Funzione per aggiungere grana con intensità neon
    private func applyGrainToCIImage(_ image: CIImage, amount: Float) -> CIImage {
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator"),
              let noiseImage = noiseFilter.outputImage else {
            return image
        }
        
        // Scala la grana per renderla simile a una pellicola vintage vibrante
        let noiseScale = 1.5 // Grana più marcata per look neon retrò
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: image.extent)
        
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return image
        }
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(1.3, forKey: kCIInputContrastKey) // Contrasto elevato per grana definita
        grayNoiseFilter.setValue(-0.02, forKey: kCIInputBrightnessKey) // Leggero scurimento per contrasto neon
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return image
        }
        
        let grainAmount = max(0.0, min(0.5, CGFloat(amount))) // Limite alto per look neon marcato
        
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
        
        guard let blendFilter = CIFilter(name: "CIOverlayBlendMode") else {
            return image
        }
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(image, forKey: kCIInputBackgroundImageKey)
        
        // Assicurati che l'immagine finale mantenga le dimensioni originali
        guard let blendedImage = blendFilter.outputImage else {
            return image
        }
        
        return blendedImage.cropped(to: image.extent)
    }
    
    // Funzione per esaltare i toni neon tropicali
    private func applyNeonEnhancement(_ image: CIImage) -> CIImage {
        guard let colorFilter = CIFilter(name: "CIColorControls") else {
            return image
        }
        
        // Aumento significativo della saturazione e contrasto per look neon vibrante
        colorFilter.setValue(image, forKey: kCIInputImageKey)
        colorFilter.setValue(1.25, forKey: kCIInputSaturationKey) // Saturazione elevata per effetto neon
        colorFilter.setValue(1.15, forKey: kCIInputContrastKey) // Contrasto alto per pop vibrante
        colorFilter.setValue(-0.05, forKey: kCIInputBrightnessKey) // Leggero scurimento per far risaltare i neon
        
        guard let enhancedImage = colorFilter.outputImage else {
            return image
        }
        
        // Aggiunge un leggero bloom per simulare l'effetto neon
        guard let bloomFilter = CIFilter(name: "CIBloom") else {
            return enhancedImage
        }
        bloomFilter.setValue(enhancedImage, forKey: kCIInputImageKey)
        bloomFilter.setValue(0.3, forKey: kCIInputIntensityKey) // Bloom moderato
        bloomFilter.setValue(15.0, forKey: kCIInputRadiusKey) // Raggio contenuto
        
        // IMPORTANTE: Croppa l'immagine alle dimensioni originali per evitare problemi con le cornici
        guard let bloomedImage = bloomFilter.outputImage else {
            return enhancedImage
        }
        
        // Croppa l'immagine alle dimensioni originali
        let croppedImage = bloomedImage.cropped(to: image.extent)
        
        return croppedImage
    }
    
    private func applyWithCubeDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        guard let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data,
              cubeData.count > 0 else {
            print("❌ Invalid CUBE data for dimension \(dimension)")
            return nil
        }
        let expectedSize = dimension * dimension * dimension * 4 * MemoryLayout<Float>.size
        if cubeData.count < expectedSize {
            print("❌ CUBE data too small for dimension \(dimension): expected \(expectedSize), got \(cubeData.count)")
            return nil
        }
        return autoreleasepool { () -> UIImage? in
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ Cannot create CIColorCube filter")
                return nil
            }
            print("🔄 Trying Neon Palm filter with cube dimension: \(dimension)...")
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            filter.setValue(ciImage, forKey: kCIInputImageKey)
            guard filter.value(forKey: "inputCubeDimension") as? Int == dimension,
                  filter.value(forKey: "inputCubeData") != nil,
                  filter.value(forKey: kCIInputImageKey) != nil else {
                print("❌ Filter configuration failed for dimension \(dimension)")
                return nil
            }
            guard let outputCIImage = filter.outputImage else {
                print("❌ Filter failed to produce output for dimension \(dimension)")
                return nil
            }
            guard !outputCIImage.extent.isEmpty,
                  outputCIImage.extent.width > 0,
                  outputCIImage.extent.height > 0 else {
                print("❌ Invalid output image extent for dimension \(dimension)")
                return nil
            }
            return renderFinalImage(from: outputCIImage, with: originalImage)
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
        let targetRect = ciImage.extent
        if let outputCGImage = createCGImage(from: ciImage, with: renderingOptions, rect: targetRect) {
            print("✅ Neon Palm filter successfully applied (hardware rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            print("✅ Neon Palm filter successfully applied (software rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        print("❌ Both hardware and software rendering failed")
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
}
