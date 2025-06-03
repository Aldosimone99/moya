import UIKit
import CoreImage

class CineStill800TFilter {
    static let shared = CineStill800TFilter()

    // CORREZIONE: Rendi accessibile cubeFilter per preview diretta
    internal let cubeFilter: CIFilter?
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
        else { 
            print("❌ CineStill800T filter or input not available")
            return nil 
        }

        print("📸 Applying CineStill800T filter from CUBE file...")

        // CORREZIONE: Usa sempre l'immagine originale senza ridimensionamenti
        let ciIn = inputCI

        // Linearize
        let linear = ciIn.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 2.2])
        filter.setValue(linear, forKey: kCIInputImageKey)
        
        guard let cubed = filter.outputImage else {
            print("❌ CineStill800T filter failed to produce output")
            return nil
        }

        // Re-encode gamma
        let gammaEncoded = cubed.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 1/2.2])

        // add a slight fade (reduce contrast, lift shadows)
        let faded = gammaEncoded.applyingFilter("CIColorControls", parameters: [
            kCIInputContrastKey: 0.9,
            kCIInputBrightnessKey: 0.01
        ])

        // boost green channel for CineStill800T look
        let greenTint = faded.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: 1.00, y: 0.00, z: 0.00, w: 0),
            "inputGVector": CIVector(x: 0.00, y: 1.05, z: 0.00, w: 0),
            "inputBVector": CIVector(x: 0.00, y: 0.00, z: 1.00, w: 0),
            "inputAVector": CIVector(x: 0.00, y: 0.00, z: 0.00, w: 1)
        ])

        // CORREZIONE: Applica sempre la grana con intensità media per CineStill800T
        let finalCI = applyGrainToCIImage(greenTint, amount: 18)

        // CORREZIONE: Usa rendering ottimizzato mantenendo dimensioni originali
        return renderOptimizedImage(from: finalCI, with: image)
    }
    
    // CORRETTO: Rendering ottimizzato che copia il pattern di IlfordHP5Filter
    private func renderOptimizedImage(from ciImage: CIImage, with originalImage: UIImage) -> UIImage? {
        let renderingOptions: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true,
            .cacheIntermediates: false,
            .allowLowPower: false
        ]
        
        // CORREZIONE: Usa sempre ciImage.extent come IlfordHP5Filter
        let targetRect = ciImage.extent
        
        if let outputCGImage = createCGImage(from: ciImage, with: renderingOptions, rect: targetRect) {
            print("✅ CineStill800T filter successfully applied (hardware rendering)")
            // CORREZIONE: Applica la normalizzazione dell'orientamento
            let tempImage = UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: .up)
            return preserveOriginalImageProperties(tempImage, originalImage: originalImage)
        }

        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            print("✅ CineStill800T filter successfully applied (software rendering)")
            // CORREZIONE: Applica la normalizzazione dell'orientamento
            let tempImage = UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: .up)
            return preserveOriginalImageProperties(tempImage, originalImage: originalImage)
        }

        print("❌ CineStill800T rendering failed with both hardware and software")
        return nil
    }
    
    // CORREZIONE: Metodo semplificato identico a PhotoEditViewController
    private func preserveOriginalImageProperties(_ filteredImage: UIImage, originalImage: UIImage) -> UIImage {
        guard let cgImage = filteredImage.cgImage else {
            return filteredImage
        }
        
        let targetSize = originalImage.size
        let currentSize = filteredImage.size
        
        var finalCGImage = cgImage
        
        if targetSize != currentSize {
            let renderer = UIGraphicsImageRenderer(size: targetSize)
            let resizedImage = renderer.image { context in
                UIImage(cgImage: cgImage, scale: filteredImage.scale, orientation: .up).draw(in: CGRect(origin: .zero, size: targetSize))
            }
            
            if let newCGImage = resizedImage.cgImage {
                finalCGImage = newCGImage
            }
        }
        
        return UIImage(
            cgImage: finalCGImage,
            scale: originalImage.scale,
            orientation: originalImage.imageOrientation
        )
    }
    
    // NUOVO: Aggiungo il metodo createCGImage mancante, copiato da IlfordHP5Filter
    private func createCGImage(from ciImage: CIImage, with options: [CIContextOption: Any], rect: CGRect) -> CGImage? {
        let context = CIContext(options: options)
        
        do {
            return context.createCGImage(ciImage, from: rect)
        } catch {
            print("⚠️ Error creating CGImage: \(error)")
            return nil
        }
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
