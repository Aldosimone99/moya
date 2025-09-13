import UIKit
import CoreImage

class SicilianMood2Filter {
    static let shared = SicilianMood2Filter()
    
    private init() {
        checkCUBEFileAvailability()
    }
    
    private let device = MTLCreateSystemDefaultDevice()
    private var colorCube: CIFilter?
    private(set) var isCUBEFileAvailable = false
    private var cubeDimension: Int?
    
    private func checkCUBEFileAvailability() {
        guard device != nil else {
            print("❌ [SicilianMood2Filter] Metal device non disponibile")
            isCUBEFileAvailable = false
            return
        }
        let possibleNames = ["sicilianmood2", "SicilianMood2", "SICILIANMOOD2", "sicilian mood 2", "Sicilian Mood 2"]
        var datPath: String? = nil
        var cubePath: String? = nil
        // 1) Preferisci .dat (binario, non compresso)
        for n in possibleNames {
            if let p = Bundle.main.path(forResource: n, ofType: "dat") {
                datPath = p
                break
            }
        }
        // 2) Fallback .cube solo se non hai trovato .dat
        if datPath == nil {
            for n in possibleNames {
                if let p = Bundle.main.path(forResource: n, ofType: "cube") {
                    cubePath = p
                    break
                }
            }
        }
        // --- Caricamento DAT ---
        if let datPath {
            print("[SicilianMood2Filter] Carico DAT: \(datPath)")
            do {
                let raw = try Data(contentsOf: URL(fileURLWithPath: datPath))
                let headerSize = MemoryLayout<UInt32>.size
                guard raw.count > headerSize else {
                    throw NSError(domain: "LUT", code: -10, userInfo: [NSLocalizedDescriptionKey: "DAT troppo piccolo"])
                }
                let dim = Int(raw.withUnsafeBytes { $0.load(as: UInt32.self) }.littleEndian)
                guard (2...128).contains(dim) else {
                    let firstBytes = raw.prefix(8).map { String(format: "%02X", $0) }.joined(separator: " ")
                    print("❌ [SicilianMood2Filter] Header bytes: \(firstBytes)")
                    throw NSError(domain: "LUT", code: -15, userInfo: [NSLocalizedDescriptionKey: "Dimensione LUT non valida (\(dim))"])
                }
                let payload = raw.dropFirst(headerSize)
                let floatCount = payload.count / MemoryLayout<Float>.size
                let vox = Int64(dim) * Int64(dim) * Int64(dim)
                let expRGB  = Int(vox * 3)
                let expRGBA = Int(vox * 4)
                print("[SicilianMood2Filter] dim=\(dim) floatCount=\(floatCount) expRGB=\(expRGB) expRGBA=\(expRGBA)")
                var cubeData: Data
                if floatCount == expRGBA {
                    cubeData = payload
                } else if floatCount == expRGB {
                    // RGB -> RGBA
                    var rgba = [Float]()
                    rgba.reserveCapacity(expRGBA)
                    payload.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) in
                        let src = ptr.bindMemory(to: Float.self)
                        for i in stride(from: 0, to: src.count, by: 3) {
                            rgba.append(src[i])
                            rgba.append(src[i+1])
                            rgba.append(src[i+2])
                            rgba.append(1.0)
                        }
                    }
                    // CRASH FIX: Usa withUnsafeBytes per creazione sicura di Data (iPhone 13)
                    cubeData = rgba.withUnsafeBytes { bytes in
                        Data(bytes)
                    }
                } else {
                    throw NSError(domain: "LUT", code: -11, userInfo: [NSLocalizedDescriptionKey: "FloatCount non valido (\(floatCount))"])
                }
                guard let f = CIFilter(name: "CIColorCube") else {
                    print("❌ [SicilianMood2Filter] CIColorCube non disponibile")
                    isCUBEFileAvailable = false
                    return
                }
                f.setValue(dim, forKey: "inputCubeDimension")
                f.setValue(cubeData, forKey: "inputCubeData")
                colorCube = f
                cubeDimension = dim
                isCUBEFileAvailable = true
                print("✅ [SicilianMood2Filter] DAT caricato dim=\(dim)")
                return
            } catch {
                print("❌ [SicilianMood2Filter] Errore DAT: \(error)")
                isCUBEFileAvailable = false
                // Continua con il fallback .cube
            }
        }
        // --- Fallback .cube ---
        if let cubePath {
            print("[SicilianMood2Filter] Carico CUBE: \(cubePath)")
            do {
                let txt = try String(contentsOfFile: cubePath, encoding: .utf8)
                guard let (dimension, cubeData) = parseCubeFile(txt) else {
                    print("❌ [SicilianMood2Filter] parseCubeFile fallita")
                    isCUBEFileAvailable = false
                    return
                }
                guard let f = CIFilter(name: "CIColorCube") else {
                    print("❌ [SicilianMood2Filter] CIColorCube non disponibile")
                    isCUBEFileAvailable = false
                    return
                }
                f.setValue(dimension, forKey: "inputCubeDimension")
                f.setValue(cubeData, forKey: "inputCubeData")
                colorCube = f
                cubeDimension = dimension
                isCUBEFileAvailable = true
                print("✅ [SicilianMood2Filter] CUBE caricato dim=\(dimension)")
                return
            } catch {
                print("❌ [SicilianMood2Filter] Errore CUBE: \(error)")
                isCUBEFileAvailable = false
                return
            }
        }
        print("❌ [SicilianMood2Filter] Nessun file LUT trovato")
        isCUBEFileAvailable = false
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
            // CRASH FIX: Usa withUnsafeBytes per creazione sicura di Data (iPhone 13)
            let data = values.withUnsafeBytes { bytes in
                Data(bytes)
            }
            return (dimension, data)
        }
        return nil
    }
    
    func apply(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            print("❌ Cannot apply SicilianMood2 filter, invalid input image")
            return nil
        }
        if !isCUBEFileAvailable {
            print("⚠️ CUBE file not available, returning original image")
            return image
        }
        print("🎬 Applying SicilianMood2 filter from CUBE file...")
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
        print("❌ All attempts to apply SicilianMood2 filter failed")
        return nil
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

    private func applyWithCubeDimension(_ dimension: Int, to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        guard let cubeData = colorCube?.value(forKey: "inputCubeData") as? Data,
              cubeData.count > 0 else {
            print("❌ Invalid CUBE data for dimension \(dimension)")
            return nil
        }
        let expectedSize = dimension * dimension * dimension * 4 * MemoryLayout<Float>.size
        if cubeData.count < expectedSize {
            print("❌ CUBE data too small for dimension \(dimension): expected \(expectedSize), got \(cubeData.count)")
            return nil
        }
        return autoreleasepool { () -> UIImage? in
            guard let filter = CIFilter(name: "CIColorCube") else {
                print("❌ Cannot create CIColorCube filter")
                return nil
            }
            print("🔄 Trying SicilianMood2 filter with cube dimension: \(dimension)...")
            filter.setValue(dimension, forKey: "inputCubeDimension")
            filter.setValue(cubeData, forKey: "inputCubeData")
            filter.setValue(ciImage, forKey: kCIInputImageKey)
            guard filter.value(forKey: "inputCubeDimension") as? Int == dimension,
                  filter.value(forKey: "inputCubeData") != nil,
                  filter.value(forKey: kCIInputImageKey) != nil else {
                print("❌ Filter configuration failed for dimension \(dimension)")
                return nil
            }
            guard let outputCIImage = filter.outputImage else {
                print("❌ Filter failed to produce output for dimension \(dimension)")
                return nil
            }
            guard !outputCIImage.extent.isEmpty,
                  outputCIImage.extent.width > 0,
                  outputCIImage.extent.height > 0 else {
                print("❌ Invalid output image extent for dimension \(dimension)")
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
            print("✅ SicilianMood2 filter successfully applied (hardware rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            print("✅ SicilianMood2 filter successfully applied (software rendering)")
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
