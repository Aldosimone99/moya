import UIKit
import CoreImage

class SicilianMood10Filter {
    static let shared = SicilianMood10Filter()
    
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
        let possibleNames = ["sicilianmood10", "SicilianMood10", "SICILIANMOOD10", "sicilian mood 10", "Sicilian Mood 10"]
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
        guard let ciImage = CIImage(image: image) else { return nil }
        if !isCUBEFileAvailable { return image }
        guard let filter = colorCube else { return image }
        filter.setValue(ciImage, forKey: kCIInputImageKey)
        guard let outputCIImage = filter.outputImage else { return image }
        let context = CIContext()
        guard let cgImage = context.createCGImage(outputCIImage, from: outputCIImage.extent) else { return image }
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }
}
