import UIKit
import CoreImage

class Cinematic7Filter {
    static let shared = Cinematic7Filter()
    
    private init() {
        checkCUBEFileAvailability()
    }
    
    private let device = MTLCreateSystemDefaultDevice()
    private var colorCube: CIFilter?
    private(set) var isCUBEFileAvailable = false
    private var cubeDimension: Int?
    
    private func checkCUBEFileAvailability() {
        guard let device = device else {
            isCUBEFileAvailable = false
            return
        }
        let possibleNames = ["cinematic 7", "cinematic7", "CINEMATIC 7", "Cinematic7"]
        var foundPath: String? = nil
        for name in possibleNames {
            if let path = Bundle.main.path(forResource: name, ofType: "cube") {
                foundPath = path
                break
            }
        }
        guard let path = foundPath else {
            isCUBEFileAvailable = false
            return
        }
        do {
            let cubeString = try String(contentsOfFile: path, encoding: .utf8)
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
        } catch {
            isCUBEFileAvailable = false
        }
    }
    
    private func parseCubeFile(_ content: String) -> (Int, Data)? {
        // ...existing code from Cinematic1Filter...
        let lines = content.components(separatedBy: .newlines)
        var dimension: Int = 0
        var values: [Float] = []
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if (trimmedLine.isEmpty || trimmedLine.hasPrefix("#")) { continue }
            if (trimmedLine.hasPrefix("LUT_3D_SIZE")) {
                let components = trimmedLine.components(separatedBy: .whitespaces)
                if (components.count >= 2 && Int(components[1]) != nil) {
                    dimension = Int(components[1])!
                }
                continue
            }
            let components = trimmedLine.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
            if (components.count >= 3 && Float(components[0]) != nil && Float(components[1]) != nil && Float(components[2]) != nil) {
                values.append(contentsOf: [Float(components[0])!, Float(components[1])!, Float(components[2])!, 1.0])
            }
        }
        let expectedCount = dimension * dimension * dimension * 4
        if (values.count == expectedCount) {
            let data = Data(bytes: values, count: values.count * MemoryLayout<Float>.size)
            return (dimension, data)
        }
        return nil
    }
    
    func apply(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image), isCUBEFileAvailable else { return image }
        var dimensionsToTry: [Int] = []
        if let dim = cubeDimension { dimensionsToTry.append(dim) }
        dimensionsToTry.append(contentsOf: [32, 16, 8].filter { $0 != cubeDimension })
        for dimension in dimensionsToTry {
            if let result = applyWithCubeDimension(dimension, to: ciImage, originalImage: image) {
                if let ciResult = CIImage(image: result) {
                    let withGrain = applyGrainToCIImage(ciResult, amount: 0.18)
                    return renderFinalImage(from: withGrain, with: image)
                }
                return result
            }
        }
        return nil
    }
    
    private func applyGrainToCIImage(_ image: CIImage, amount: Float) -> CIImage {
        // ...existing code from Cinematic1Filter...
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator"),
              let noiseImage = noiseFilter.outputImage else { return image }
        let noiseScale = 1.2
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: image.extent)
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else { return image }
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(1.1, forKey: kCIInputContrastKey)
        grayNoiseFilter.setValue(-0.02, forKey: kCIInputBrightnessKey)
        guard let grayNoise = grayNoiseFilter.outputImage else { return image }
        let grainAmount = max(0.0, min(0.5, CGFloat(amount)))
        guard let alphaFilter = CIFilter(name: "CIColorMatrix") else { return image }
        alphaFilter.setValue(grayNoise, forKey: kCIInputImageKey)
        alphaFilter.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
        alphaFilter.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
        alphaFilter.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
        alphaFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: grainAmount), forKey: "inputAVector")
        guard let alphaGrain = alphaFilter.outputImage else { return image }
        guard let blendFilter = CIFilter(name: "CISoftLightBlendMode") else { return image }
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(image, forKey: kCIInputBackgroundImageKey)
        return blendFilter.outputImage ?? image
    }
    
    private func applyWithCubeDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        guard let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data, cubeData.count > 0 else { return nil }
        let expectedSize = dimension * dimension * dimension * 4 * MemoryLayout<Float>.size
        if cubeData.count < expectedSize { return nil }
        return autoreleasepool {
            guard let filter = CIFilter(name: "CIColorCube") else { return nil }
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            filter.setValue(ciImage, forKey: kCIInputImageKey)
            guard filter.value(forKey: "inputCubeDimension") as? Int == dimension,
                  filter.value(forKey: "inputCubeData") != nil,
                  filter.value(forKey: kCIInputImageKey) != nil else { return nil }
            guard let outputCIImage = filter.outputImage else { return nil }
            guard !outputCIImage.extent.isEmpty,
                  outputCIImage.extent.width > 0,
                  outputCIImage.extent.height > 0 else { return nil }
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
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        return nil
    }
    
    private func createCGImage(from ciImage: CIImage, with options: [CIContextOption: Any], rect: CGRect) -> CGImage? {
        let context = CIContext(options: options)
        return context.createCGImage(ciImage, from: rect)
    }
}
