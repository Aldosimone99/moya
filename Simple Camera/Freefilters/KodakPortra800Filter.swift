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
            
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            colorCube = filter
            
            print("✅ KodakPortra800.cube file loaded successfully with dimension \(dimension)")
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
    
    func applyKodakPortra800(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            print("❌ Cannot apply KodakPortra800 filter, invalid input image")
            return nil
        }
        
        if !isCUBEFileAvailable {
            print("⚠️ CUBE file not available, using fallback filter")
            return applyPortraFallbackFilter(to: ciImage, originalImage: image)
        }
        
        print("🎬 Applying KodakPortra800 filter from CUBE file...")
        
        return autoreleasepool { () -> UIImage? in
            guard let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data else {
                print("❌ Cannot get cube data from cached filter")
                return applyPortraFallbackFilter(to: ciImage, originalImage: image)
            }
            
            guard let dimension = colorCube?.value(forKey: "inputCubeDimension") as? Int else {
                print("❌ Cannot get cube dimension from cached filter")
                return applyPortraFallbackFilter(to: ciImage, originalImage: image)
            }
            
            print("📊 Using CUBE dimension: \(dimension), data size: \(cubeData.count) bytes")
            
            // Verifica che i dati siano della dimensione corretta
            let expectedSize = dimension * dimension * dimension * 4 * MemoryLayout<Float>.size
            if cubeData.count != expectedSize {
                print("⚠️ CUBE data size mismatch: expected \(expectedSize), got \(cubeData.count)")
                return applyPortraFallbackFilter(to: ciImage, originalImage: image)
            }
            
            // Crea un nuovo filtro per ogni applicazione (evita problemi di stato)
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ Cannot create CIColorCube filter")
                return applyPortraFallbackFilter(to: ciImage, originalImage: image)
            }
            
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            filter.setValue(ciImage, forKey: kCIInputImageKey)
            
            guard let outputImage = filter.outputImage else {
                print("❌ Filter failed to produce output")
                return applyPortraFallbackFilter(to: ciImage, originalImage: image)
            }
            
            guard !outputImage.extent.isEmpty,
                  outputImage.extent.width > 0,
                  outputImage.extent.height > 0 else {
                print("❌ Invalid output image extent")
                return applyPortraFallbackFilter(to: ciImage, originalImage: image)
            }
            
            print("✅ CUBE filter applied successfully, adding grain...")
            
            // Applica grana più visibile dopo il LUT (Portra 800 = ISO alto = più grana)
            let withGrain = applyGrainToCIImage(outputImage, amount: 0.22)
            
            return renderFinalImage(from: withGrain, with: image)
        }
    }
    
    // AGGIUNTO: funzione per aggiungere grana
    private func applyGrainToCIImage(_ image: CIImage, amount: Float) -> CIImage {
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator"),
              let noiseImage = noiseFilter.outputImage else {
            return image
        }
        
        let noiseScale = 1.2
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: image.extent)
        
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return image
        }
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(1.1, forKey: kCIInputContrastKey)
        grayNoiseFilter.setValue(-0.02, forKey: kCIInputBrightnessKey)
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return image
        }
        
        let grainAmount = max(0.0, min(0.5, CGFloat(amount)))
        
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
        
        guard let blendFilter = CIFilter(name: "CISoftLightBlendMode") else {
            return image
        }
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(image, forKey: kCIInputBackgroundImageKey)
        
        return blendFilter.outputImage ?? image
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
        
        // Create the final image
        return renderFinalImage(from: processedImage, with: originalImage)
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
            print("✅ KodakPortra800 filter successfully applied (hardware rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            print("✅ KodakPortra800 filter successfully applied (software rendering)")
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
