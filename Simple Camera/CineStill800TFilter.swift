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

        // CORREZIONE: Non ridimensionare automaticamente - mantieni qualità originale
        let ciIn = inputCI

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

        // CORREZIONE: Applica sempre la grana con intensità media per CineStill800T
        let finalCI = applyGrainToCIImage(greenTint, amount: 18) // Grana media per CineStill800T

        // Render with sRGB management and high-quality downsample
        let baseOptions: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true,
            .cacheIntermediates: false,
            .allowLowPower: false
        ]
        
        // Usa le dimensioni originali dell'immagine come rettangolo di rendering
        let targetRect = CGRect(origin: .zero, size: image.size)
        
        var cgImage = CIContext(options: baseOptions)
            .createCGImage(finalCI, from: targetRect)

        // Fallback to software renderer if needed
        if cgImage == nil {
            var swOpts = baseOptions
            swOpts[.useSoftwareRenderer] = true
            cgImage = CIContext(options: swOpts)
                .createCGImage(finalCI, from: targetRect)
        }

        guard let cg = cgImage else { return nil }
        return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
    }

    // Nuova funzione per applicare la grana (copiata dagli altri filtri)
    private func applyGrainToCIImage(_ image: CIImage, amount: Float) -> CIImage {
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
        
        // Calcola l'intensità della grana (percentuale, ad esempio amount=18 corrisponde a 0.18)
        let grainAmount = min(max(CGFloat(amount) / 100.0, 0), 0.7)
        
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

    // puoi personalizzare o richiamare il tuo enhanceWithGrain esistente
    func enhanceWithGrain(image: UIImage, amount: Float) -> UIImage? {
        return image
    }
}
