import UIKit
import CoreImage

class CineStill800TFilter {
    static let shared = CineStill800TFilter()

    private let cubeFilter: CIFilter?
    let isCUBEFileAvailable: Bool
    private let colorSpace = CGColorSpace(name: CGColorSpace.linearSRGB)!

    private init() {
        guard
            let url = Bundle.main.url(forResource: "CineStill800T", withExtension: "cube"),
            let text = try? String(contentsOf: url)
        else {
            cubeFilter = nil
            isCUBEFileAvailable = false
            return
        }

        let lines = text.components(separatedBy: .newlines)
        // estrai dimensione
        let size = lines
            .first { $0.hasPrefix("LUT_3D_SIZE") }
            .flatMap { Int($0.split(separator: " ").last ?? "") } ?? 0
        // solo righe di dati
        let dataLines = lines.filter {
            let t = $0.trimmingCharacters(in: .whitespaces)
            return t.first.map { "0123456789.".contains($0) } ?? false
        }
        // costruisci array di Float RGBA
        var floats = [Float]()
        for l in dataLines {
            let c = l.split(separator: " ")
            if c.count >= 3,
               let r = Float(c[0]),
               let g = Float(c[1]),
               let b = Float(c[2]) {
                floats += [r, g, b, 1]
            }
        }
        if floats.count == size*size*size*4,
           let f = CIFilter(name: "CIColorCubeWithColorSpace") {
            f.setValue(size, forKey: "inputCubeDimension")
            let cubeData = floats.withUnsafeBufferPointer { Data(buffer: $0) }
            f.setValue(cubeData, forKey: "inputCubeData")
            f.setValue(colorSpace, forKey: "inputColorSpace")
            cubeFilter = f
            isCUBEFileAvailable = true
        } else {
            cubeFilter = nil
            isCUBEFileAvailable = false
        }
    }

    // Updated apply method: downsizing, improved context settings and optional grain
    func applyCineStill800T(to image: UIImage, grainAmount: Float = 0.0) -> UIImage? {
        guard isCUBEFileAvailable,
              let filter = cubeFilter,
              let inputCI = CIImage(image: image)
        else { return nil }

        // Downsize large images to avoid memory/halo issues
        let maxDim: CGFloat = 2000
        let ciIn: CIImage = {
            let w = inputCI.extent.width, h = inputCI.extent.height
            if w > maxDim || h > maxDim {
                let scale = maxDim / max(w, h)
                return inputCI.transformed(by: .init(scaleX: scale, y: scale))
            }
            return inputCI
        }()

        // Linearize
        let linear = ciIn.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 2.2])
        filter.setValue(linear, forKey: kCIInputImageKey)
        let cubed = filter.outputImage!

        // Re-encode gamma
        let gammaEncoded = cubed.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 1/2.2])

        // add a slight fade (reduce contrast, lift shadows)
        let faded = gammaEncoded.applyingFilter("CIColorControls", parameters: [
            kCIInputContrastKey: 0.9,     // aumentato leggermente per più contrasto
            kCIInputBrightnessKey: 0.01   // leggermente più caldo
        ])

        // boost green channel for CineStill800T look (ridotto per evitare eccesso di verde)
        let greenTint = faded.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1.00, y: 0.00, z: 0.00, w: 0),
            "inputGVector": CIVector(x: 0.00, y: 1.05, z: 0.00, w: 0),  // da 1.15 → 1.05
            "inputBVector": CIVector(x: 0.00, y: 0.00, z: 1.00, w: 0),
            "inputAVector": CIVector(x: 0.00, y: 0.00, z: 0.00, w: 1)
        ])

        // Optionally add film grain
        let finalCI = grainAmount > 0
            ? (addGrain(to: greenTint, amount: grainAmount) ?? greenTint)
            : greenTint

        // Render with sRGB management and high-quality downsample
        let baseOptions: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true
        ]
        var cgImage = CIContext(options: baseOptions)
            .createCGImage(finalCI, from: finalCI.extent)

        // Fallback to software renderer if needed
        if cgImage == nil {
            var swOpts = baseOptions
            swOpts[.useSoftwareRenderer] = true
            cgImage = CIContext(options: swOpts)
                .createCGImage(finalCI, from: finalCI.extent)
        }

        guard let cg = cgImage else { return nil }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }

    // Grain overlay adapted from KodakEktarFilter
    private func addGrain(to ciImage: CIImage, amount: Float) -> CIImage? {
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage else { return nil }
        let scaledNoise = noise
            .transformed(by: .init(scaleX: 2.0, y: 2.0))
            .cropped(to: ciImage.extent)

        guard let grayNoise = CIFilter(name: "CIColorControls", parameters: [
            kCIInputImageKey: scaledNoise,
            kCIInputSaturationKey: 0.0,
            kCIInputContrastKey: 1.1,
            kCIInputBrightnessKey: 0.0
        ])?.outputImage else { return nil }

        let alpha = CGFloat(max(0, min(1, amount / 8.0)))
        guard let alphaNoise = CIFilter(name: "CIColorMatrix", parameters: [
            kCIInputImageKey: grayNoise,
            "inputRVector": CIVector(x:1, y:0, z:0, w:0),
            "inputGVector": CIVector(x:0, y:1, z:0, w:0),
            "inputBVector": CIVector(x:0, y:0, z:1, w:0),
            "inputAVector": CIVector(x:0, y:0, z:0, w:alpha)
        ])?.outputImage else { return nil }

        return CIFilter(name: "CIOverlayBlendMode", parameters: [
            kCIInputImageKey: alphaNoise,
            kCIInputBackgroundImageKey: ciImage
        ])?.outputImage
    }

    // puoi personalizzare o richiamare il tuo enhanceWithGrain esistente
    func enhanceWithGrain(image: UIImage, amount: Float) -> UIImage? {
        return image
    }
}
