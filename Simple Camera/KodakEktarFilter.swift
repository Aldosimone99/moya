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
    
    // MARK: - CUBE File Loading
    
    // Load and check the availability of the CUBE file
    private func checkCUBEFileAvailability() {
        guard let device = device else {
            print("❌ Metal device not available, cannot load CUBE file")
            isCUBEFileAvailable = false
            return
        }
        
        // Aggiungiamo più debug per capire il problema
        print("🔍 Cercando il file CUBE 'Kodak Ektar.cube'...")
        
        // Lista tutti i file del bundle per debug
        if let bundlePath = Bundle.main.resourcePath {
            let files = try? FileManager.default.contentsOfDirectory(atPath: bundlePath)
            print("📁 File nel bundle: \(files?.prefix(10) ?? [])")
            
            // Cerca file che contengono "ektar" o "cube"
            let ektarFiles = files?.filter { $0.lowercased().contains("ektar") || $0.lowercased().contains("cube") }
            print("📄 File pertinenti trovati: \(ektarFiles ?? [])")
        }
        
        // Prova diversi modi di cercare il file
        let possibleNames = ["Kodak Ektar", "KodakEktar", "kodak_ektar"]
        var foundPath: String? = nil
        var foundName: String? = nil
        
        for name in possibleNames {
            if let path = Bundle.main.path(forResource: name, ofType: "cube") {
                foundPath = path
                foundName = name
                print("✅ File CUBE trovato con nome: \(name)")
                break
            }
        }
        
        guard let path = foundPath else {
            print("❌ Kodak Ektar.cube file non trovato in bundle con nessuno dei nomi provati")
            isCUBEFileAvailable = false
            return
        }
        
        do {
            // Load CUBE file content
            let cubeString = try String(contentsOfFile: path, encoding: .utf8)
            
            // Parse the CUBE file and extract dimension and data
            guard let (dimension, cubeData) = parseCubeFile(cubeString) else {
                print("❌ Failed to parse Kodak Ektar CUBE file")
                isCUBEFileAvailable = false
                return
            }
            
            // Create the color cube filter
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ Kodak Ektar: CIColorCube filter not available")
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
            
            print("✅ Kodak Ektar.cube file loaded successfully with dimension \(dimension)")
            isCUBEFileAvailable = true
        } catch {
            print("❌ Error loading Kodak Ektar.cube file: \(error)")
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
        guard isCUBEFileAvailable,
              let ciImage = CIImage(image: image) else {
            print("❌ Cannot apply Kodak Ektar filter, CUBE file not available or invalid input")
            if !isCUBEFileAvailable {
                print("   - CUBE file not available")
            }
            if CIImage(image: image) == nil {
                print("   - Cannot create CIImage from input")
            }
            return nil
        }
        
        print("🎞️ Applying Kodak Ektar filter from CUBE file...")
        
        // Downsize large images to avoid memory issues
        let imageSize = ciImage.extent.size
        let maxDimension: CGFloat = 2000 // Limit max dimension to conserve memory
        let isLargeImage = imageSize.width > maxDimension || imageSize.height > maxDimension
        
        let processImage: CIImage
        if isLargeImage {
            print("⚠️ Input image is large (\(imageSize.width)x\(imageSize.height)), downsizing for processing...")
            let scale = maxDimension / max(imageSize.width, imageSize.height)
            processImage = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            print("   ‣ Processing at reduced size: \(processImage.extent.width)x\(processImage.extent.height)")
        } else {
            processImage = ciImage
        }
        
        // Try progressively smaller cube dimensions until one works
        let dimensionsToTry = [32, 16] // Start with smaller dimensions to avoid memory issues
        
        for dimension in dimensionsToTry {
            if let result = applyEktarWithCubeDimension(dimension, to: processImage, originalImage: image, originalSize: imageSize) {
                return result
            }
        }
        
        print("❌ All attempts to apply Kodak Ektar filter failed")
        return nil
    }
    
    // Helper method to apply the filter with a specific cube dimension
    private func applyEktarWithCubeDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage, originalSize: CGSize) -> UIImage? {
        // Create a new filter instance with the specified dimension
        guard let filter = CIFilter(name: "CIColorCube"),
              let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data else {
            return nil
        }
        
        print("🔄 Trying Kodak Ektar filter with cube dimension: \(dimension)...")
        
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
        
        // Render with optimized settings
        return renderFinalImage(from: finalCIImage, with: originalImage)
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
            print("✅ Kodak Ektar filter successfully applied (hardware rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        // If hardware rendering fails, try software rendering
        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions) {
            print("✅ Kodak Ektar filter successfully applied (software rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        print("❌ Both hardware and software rendering failed")
        return nil
    }
    
    // Helper to safely create CGImage with proper error handling
    private func createCGImage(from ciImage: CIImage, with options: [CIContextOption: Any]) -> CGImage? {
        let context = CIContext(options: options)
        
        do {
            // Use try-catch to handle potential crashes
            return context.createCGImage(ciImage, from: ciImage.extent)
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
        
        // Create a random noise generator
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator") else {
            return nil
        }
        
        guard let noiseImage = noiseFilter.outputImage else {
            return nil
        }
        
        // Scale and crop the noise to match the target image
        // Ektar has finer grain than some other films
        let noiseScale = 2.0 // Higher value for finer grain (was 1.8)
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: ciImage.extent)
        
        // Convert the noise to grayscale with low-contrast to minimize halo effects
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return nil
        }
        
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey) // Desaturate completely
        grayNoiseFilter.setValue(1.1, forKey: kCIInputContrastKey) // Decreased contrast (was 1.3)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputBrightnessKey) // Neutral brightness
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return nil
        }
        
        // Adjust grain opacity based on amount (0-1)
        // Make Ektar grain even more subtle to reduce haloing
        let grainAmount = max(0.0, min(1.0, CGFloat(amount) / 8.0)) // Much more subtle (1/8 of input value)
        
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
        
        // Use overlay blend mode instead of soft light for better results
        guard let blendFilter = CIFilter(name: "CIOverlayBlendMode") else {
            return nil
        }
        
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(ciImage, forKey: kCIInputBackgroundImageKey)
        
        guard let blendedImage = blendFilter.outputImage else {
            return nil
        }
        
        // Render the final image with improved settings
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
