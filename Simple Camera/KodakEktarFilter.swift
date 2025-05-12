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
            colorCube = CIFilter(name: "CIColorCube")
            colorCube?.setValue(dimension, forKey: "inputCubeDimension")
            colorCube?.setValue(cubeData, forKey: "inputCubeData")
            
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
        guard isCUBEFileAvailable, let colorCube = colorCube, 
              let ciImage = CIImage(image: image) else {
            print("❌ Cannot apply Kodak Ektar filter, CUBE file not available or invalid input")
            if !isCUBEFileAvailable {
                print("   - CUBE file not available")
            }
            if colorCube == nil {
                print("   - colorCube filter not initialized")
            }
            if CIImage(image: image) == nil {
                print("   - Cannot create CIImage from input")
            }
            return nil
        }
        
        print("🎞️ Applying Kodak Ektar filter from CUBE file...")
        
        // Apply the ColorCube filter directly from the CUBE file
        colorCube.setValue(ciImage, forKey: kCIInputImageKey)
        
        guard let outputCIImage = colorCube.outputImage else {
            print("❌ Failed to generate output image from Kodak Ektar filter")
            return nil
        }
        
        // Create a CIContext for rendering
        let context = CIContext(options: [.workingColorSpace: NSNull()])
        
        // Create a CGImage from the filtered CIImage
        guard let outputCGImage = context.createCGImage(outputCIImage, from: outputCIImage.extent) else {
            print("❌ Failed to create CGImage from filtered image")
            return nil
        }
        
        print("✅ Kodak Ektar filter successfully applied")
        
        // Create and return a UIImage from the filtered CGImage
        return UIImage(cgImage: outputCGImage, scale: image.scale, orientation: image.imageOrientation)
    }
    
    // Enhance the image with film grain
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
        let noiseScale = 1.8 // Higher value for finer grain
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: ciImage.extent)
        
        // Convert the noise to grayscale
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return nil
        }
        
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(1.3, forKey: kCIInputContrastKey) // Lower contrast for subtler grain
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return nil
        }
        
        // Adjust grain opacity based on amount (0-1)
        // Make Ektar grain more subtle
        let grainAmount = max(0.0, min(1.0, CGFloat(amount) / 5.0)) // Even more subtle (1/5 of input value)
        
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
        
        // Use soft light blend for natural grain appearance
        guard let blendFilter = CIFilter(name: "CISoftLightBlendMode") else {
            return nil
        }
        
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(ciImage, forKey: kCIInputBackgroundImageKey)
        
        guard let blendedImage = blendFilter.outputImage else {
            return nil
        }
        
        // Render the final image
        let context = CIContext()
        guard let outputCGImage = context.createCGImage(blendedImage, from: blendedImage.extent) else {
            return nil
        }
        
        return UIImage(cgImage: outputCGImage, scale: image.scale, orientation: image.imageOrientation)
    }
}
