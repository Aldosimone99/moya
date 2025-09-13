
import UIKit
import CoreImage

class CineStill800TFilter {
    static let shared = CineStill800TFilter()

    private let device = MTLCreateSystemDefaultDevice()
    private var colorCube: CIFilter?
    private(set) var isCUBEFileAvailable = false
    private var cubeDimension: Int?

    private init() {
        checkCUBEFileAvailability()
    }

    // MARK: - CUBE File Loading
    private func checkCUBEFileAvailability() {
        guard let device = device else {
            print("❌ Metal device non disponibile, impossibile caricare CUBE file")
            isCUBEFileAvailable = false
            return
        }
        print("🔍 Cercando il file CUBE 'CineStill800T.cube'...")
        let possibleNames = ["CineStill800T", "cinestill800t", "CINESTILL800T", "CineStill 800T", "cinestill 800t"]
        var foundPath: String? = nil
        for name in possibleNames {
            if let path = Bundle.main.path(forResource: name, ofType: "cube") {
                foundPath = path
                print("✅ File CUBE trovato con nome: \(name)")
                break
            }
        }
        guard let path = foundPath else {
            print("❌ CineStill800T.cube file non trovato in bundle con nessuno dei nomi provati")
            isCUBEFileAvailable = false
            return
        }
        do {
            let cubeString = try String(contentsOfFile: path, encoding: .utf8)
            guard let (dimension, cubeData) = parseCubeFile(cubeString) else {
                print("❌ Impossibile parsare CineStill800T CUBE file")
                isCUBEFileAvailable = false
                return
            }
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ CineStill800T: CIColorCube filter non disponibile")
                isCUBEFileAvailable = false
                return
            }
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            colorCube = filter
            cubeDimension = dimension
            if let filter = colorCube {
                print("📦 colorCube filter name: \(filter.name ?? "nil")")
                print("   ‣ inputCubeDimension: \(filter.value(forKey: "inputCubeDimension") ?? "nil")")
                print("   ‣ inputCubeData length: \((filter.value(forKey: "inputCubeData") as? Data)?.count ?? 0)")
            }
            print("✅ CineStill800T.cube file caricato correttamente con dimensione \(dimension)")
            isCUBEFileAvailable = true
        } catch {
            print("❌ Errore nel caricamento CineStill800T.cube file: \(error)")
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
            // CRASH FIX: Usa withUnsafeBytes per creazione sicura di Data (iPhone 13)
            let data = values.withUnsafeBytes { bytes in
                Data(bytes)
            }
            return (dimension, data)
        } else if (!values.isEmpty) {
            print("⚠️ Numero di valori errato nel CUBE file: attesi \(expectedCount), trovati \(values.count)")
        }
        return nil
    }


    // MARK: - Image Processing
    func apply(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            print("❌ Impossibile applicare CineStill800T filter, immagine di input non valida")
            return nil
        }
        if !isCUBEFileAvailable {
            print("⚠️ CUBE file non disponibile, restituisco immagine originale")
            return image
        }
        print("🎬 Applicazione filtro CineStill800T da CUBE file...")
        let processImage = ciImage
        var dimensionsToTry: [Int] = []
        if let dim = cubeDimension {
            dimensionsToTry.append(dim)
        }
        dimensionsToTry.append(contentsOf: [32, 16, 8].filter { $0 != cubeDimension })
        for dimension in dimensionsToTry {
            if let result = applyWithCubeDimension(dimension, to: processImage, originalImage: image) {
                if let ciResult = CIImage(image: result) {
                    let withGrain = applyGrainToCIImage(ciResult, amount: 0.18)
                    return renderFinalImage(from: withGrain, with: image)
                }
                return result
            }
        }
        print("❌ Tutti i tentativi di applicazione filtro CineStill800T falliti")
        return nil
    }

    private func applyWithCubeDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        guard let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data,
              cubeData.count > 0 else {
            print("❌ Dati CUBE non validi per dimensione \(dimension)")
            return nil
        }
        let expectedSize = dimension * dimension * dimension * 4 * MemoryLayout<Float>.size
        if cubeData.count < expectedSize {
            print("❌ Dati CUBE troppo piccoli per dimensione \(dimension): attesi \(expectedSize), trovati \(cubeData.count)")
            return nil
        }
        return autoreleasepool { () -> UIImage? in
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ Impossibile creare CIColorCube filter")
                return nil
            }
            print("🔄 Provo filtro CineStill800T con cube dimension: \(dimension)...")
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            filter.setValue(ciImage, forKey: kCIInputImageKey)
            guard filter.value(forKey: "inputCubeDimension") as? Int == dimension,
                  filter.value(forKey: "inputCubeData") != nil,
                  filter.value(forKey: kCIInputImageKey) != nil else {
                print("❌ Configurazione filtro fallita per dimensione \(dimension)")
                return nil
            }
            guard let outputCIImage = filter.outputImage else {
                print("❌ Filtro non ha prodotto output per dimensione \(dimension)")
                return nil
            }
            guard !outputCIImage.extent.isEmpty,
                  outputCIImage.extent.width > 0,
                  outputCIImage.extent.height > 0 else {
                print("❌ Output image extent non valida per dimensione \(dimension)")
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
            print("✅ CineStill800T filter applicato con successo (hardware rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        print("⚠️ Hardware rendering fallito, provo software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            print("✅ CineStill800T filter applicato con successo (software rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        print("❌ Entrambi i rendering falliti")
        return nil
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
        
        let finalCI = ciImage.cropped(to: ciImage.extent)
        let orientedFinalCI = finalCI.oriented(forExifOrientation: Int32(originalImage.imageOrientation.rawValue))
        let targetRect = orientedFinalCI.extent
        // Crop the ciImage to its extent (like Portra800)
        
        if let outputCGImage = createCGImage(from: orientedFinalCI, with: renderingOptions, rect: targetRect) {
            print("✅ CineStill800T filter successfully applied (hardware rendering)")
            // Semplificato: restituisce direttamente l'immagine normalizzata come Portra800
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }

        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: orientedFinalCI, with: softwareOptions, rect: targetRect) {
            print("✅ CineStill800T filter successfully applied (software rendering)")
            // Semplificato: restituisce direttamente l'immagine normalizzata come Portra800
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }

        print("❌ CineStill800T rendering failed with both hardware and software")
        return nil
    }
    
    

    private func createCGImage(from ciImage: CIImage, with options: [CIContextOption: Any], rect: CGRect) -> CGImage? {
        let context = CIContext(options: options)
        do {
            return context.createCGImage(ciImage, from: rect)
        } catch {
            print("⚠️ Errore creazione CGImage: \(error)")
            return nil
        }
    }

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

}
