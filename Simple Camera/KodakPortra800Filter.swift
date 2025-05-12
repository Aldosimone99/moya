import UIKit
import CoreImage

class KodakPortra800Filter {
    
    // Singleton accessor
    static let shared = KodakPortra800Filter()
    
    // CUBE file name (make sure this matches your actual file name without extension)
    private let cubeFileName = "KodakPortra800"
    
    // Check if the CUBE file exists in the bundle
    var isCUBEFileAvailable: Bool {
        Bundle.main.url(forResource: cubeFileName, withExtension: "cube") != nil
    }
    
    // Apply the KodakPortra800 filter using CUBE file
    func applyKodakPortra800(to image: UIImage) -> UIImage? {
        // Create CIImage from UIImage
        guard let ciImage = CIImage(image: image) else {
            print("❌ KodakPortra800: Failed to create CIImage from input image")
            return nil
        }
        
        // Check if the CUBE file exists
        guard let cubeURL = Bundle.main.url(forResource: cubeFileName, withExtension: "cube") else {
            print("❌ KodakPortra800: CUBE file not found in bundle")
            return nil
        }
        
        // Apply the ColorCube filter with the CUBE file
        guard let filter = CIFilter(name: "CIColorCube") else {
            print("❌ KodakPortra800: CIColorCube filter not available")
            return nil
        }
        
        do {
            // Read the CUBE data
            let cubeData = try Data(contentsOf: cubeURL)
            
            // Parse the CUBE file to extract dimensions and data
            if let (cubeData, cubeDimension) = parseCUBEFile(fileData: cubeData) {
                // Set filter parameters
                filter.setValue(ciImage, forKey: kCIInputImageKey)
                filter.setValue(cubeData, forKey: "inputCubeData")
                filter.setValue(cubeDimension, forKey: "inputCubeDimension")
                
                // Optional: set color space
                // filter.setValue(NSNull(), forKey: "inputColorSpace") // Uses working color space
                
                // Apply the filter
                if let outputImage = filter.outputImage {
                    // Create context and render to CGImage
                    let context = CIContext(options: [
                        CIContextOption.workingColorSpace: CGColorSpace(name: CGColorSpace.displayP3)!,
                        CIContextOption.outputColorSpace: CGColorSpace(name: CGColorSpace.displayP3)!
                    ])
                    if let cgImage = context.createCGImage(outputImage, from: outputImage.extent) {
                        // Create UIImage with the same orientation as the original
                        let filteredImage = UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
                        print("✅ KodakPortra800: Successfully applied CUBE filter")
                        return filteredImage
                    }
                }
            }
        } catch {
            print("❌ KodakPortra800: Error reading CUBE file: \(error.localizedDescription)")
        }
        
        return nil
    }
    
    // Parse the CUBE file format
    private func parseCUBEFile(fileData: Data) -> (Data, NSNumber)? {
        guard let fileContent = String(data: fileData, encoding: .utf8) else {
            print("❌ KodakPortra800: Failed to read CUBE file content")
            return nil
        }
        
        let lines = fileContent.components(separatedBy: .newlines)
        var dimension: Int = 0
        var rgbData: [Float] = []
        
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            
            // Skip comments and empty lines
            if trimmedLine.isEmpty || trimmedLine.hasPrefix("#") {
                continue
            }
            
            // Extract size information
            if trimmedLine.hasPrefix("LUT_3D_SIZE") {
                let parts = trimmedLine.components(separatedBy: .whitespaces)
                if parts.count >= 2, let size = Int(parts[1]) {
                    dimension = size
                    print("📊 KodakPortra800: CUBE dimension = \(dimension)")
                }
            } else if !trimmedLine.contains("LUT_3D_") {
                // This is a data line with RGB values
                let components = trimmedLine.components(separatedBy: .whitespaces)
                    .filter { !$0.isEmpty }
                
                if components.count >= 3,
                   let r = Float(components[0]),
                   let g = Float(components[1]),
                   let b = Float(components[2]) {
                    rgbData.append(r)
                    rgbData.append(g)
                    rgbData.append(b)
                    rgbData.append(1.0)
                }
            }
        }
        
        // Verify we got the right amount of data
        let expectedDataPoints = dimension * dimension * dimension
        if rgbData.count / 4 == expectedDataPoints {
            print("✅ KodakPortra800: CUBE file parsed successfully with \(rgbData.count / 4) data points")
            let data = Data(bytes: rgbData, count: rgbData.count * MemoryLayout<Float>.size)
            return (data, NSNumber(value: dimension))
        } else {
            print("❌ KodakPortra800: CUBE file data count mismatch - expected \(expectedDataPoints*4), got \(rgbData.count)")
            return nil
        }
    }
    
    // Apply grain and other adjustments on top of the CUBE filter
    func enhanceWithGrain(image: UIImage, amount: Float) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return nil }
        
        // Create a Core Image context
        let context = CIContext()
        
        // Apply grain effect
        let noisyImage = applyGrain(to: ciImage, amount: Double(amount))
        
        // Create the final image
        if let cgImage = context.createCGImage(noisyImage, from: noisyImage.extent) {
            return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        }
        return nil
    }
    
    private func applyGrain(to image: CIImage, amount: Double) -> CIImage {
        // Skip if no grain needed
        if amount <= 0 {
            return image
        }
        
        // Create random noise
        let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!
        
        // Scale the grain appropriately
        let scale = CGFloat(2.5) // Fixed grain size for film look
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        let scaledNoise = noise.transformed(by: transform)
        
        // Convert to monochrome noise for film-like grain
        let monochromeFilter = CIFilter(name: "CIColorControls")!
        monochromeFilter.setValue(scaledNoise, forKey: kCIInputImageKey)
        monochromeFilter.setValue(0.0, forKey: kCIInputSaturationKey) // Remove color
        monochromeFilter.setValue(1.3, forKey: kCIInputContrastKey) // Boost contrast
        
        guard let monochrome = monochromeFilter.outputImage else { return image }
        
        // Adjust grain opacity based on amount (0.0-1.0)
        let grainAmount = min(max(amount, 0), 1) * 0.2 // Max 20% opacity for natural look
        
        // Apply alpha to grain
        let alphaFilter = CIFilter(name: "CIColorMatrix")!
        alphaFilter.setValue(monochrome, forKey: kCIInputImageKey)
        alphaFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: CGFloat(grainAmount)), forKey: "inputAVector")
        
        guard let grainWithAlpha = alphaFilter.outputImage else { return image }
        
        // Crop to match original image size
        let croppedGrain = grainWithAlpha.cropped(to: image.extent)
        
        // Blend grain with original image using soft light for film-like effect
        let blendFilter = CIFilter(name: "CISoftLightBlendMode")!
        blendFilter.setValue(croppedGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(image, forKey: kCIInputBackgroundImageKey)
        
        return blendFilter.outputImage ?? image
    }
}
