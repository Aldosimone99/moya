import UIKit
import CoreImage

class KodakGoldFilter {
    static let shared = KodakGoldFilter()
    
    private var cubeFilter: CIFilter?
    private var _isCUBEFileAvailable: Bool?
    
    var isCUBEFileAvailable: Bool {
        if let cached = _isCUBEFileAvailable {
            return cached
        }
        
        // Carica e cache il risultato
        _isCUBEFileAvailable = loadCUBEFilter() != nil
        return _isCUBEFileAvailable ?? false
    }
    
    // NUOVO: Metodo pubblico per accedere al filtro CIFilter direttamente
    func loadCUBEFilter() -> CIFilter? {
        return loadCUBEFilterPrivate()
    }
    
    // RINOMINATO: Metodo privato originale
    private func loadCUBEFilterPrivate() -> CIFilter? {
        if let cached = cubeFilter {
            return cached
        }
        
        // Debug più dettagliato per trovare il problema
        print("🔍 Cercando file CUBE per KodakGold200...")
        print("📁 Bundle main path: \(Bundle.main.bundlePath)")
        
        // Lista tutti i file .cube nel bundle per debug
        if let bundleContents = try? FileManager.default.contentsOfDirectory(atPath: Bundle.main.bundlePath) {
            let cubeFiles = bundleContents.filter { $0.contains(".cube") }
            print("📋 File .cube trovati nel bundle: \(cubeFiles)")
        }
        
        guard let cubeURL = Bundle.main.url(forResource: "KodakGold200", withExtension: "cube") else {
            print("❌ File KodakGold200.cube non trovato nel bundle")
            
            // Prova anche con percorsi alternativi
            let alternativeNames = ["kodak_gold_200", "KodakGold", "kodakgold200"]
            for altName in alternativeNames {
                if let altURL = Bundle.main.url(forResource: altName, withExtension: "cube") {
                    print("✅ Trovato file alternativo: \(altName).cube")
                    return loadCUBEFromURL(altURL)
                }
            }
            
            return nil
        }
        
        print("✅ File KodakGold200.cube trovato: \(cubeURL.path)")
        return loadCUBEFromURL(cubeURL)
    }
    
    private func loadCUBEFromURL(_ cubeURL: URL) -> CIFilter? {
        do {
            let cubeData = try Data(contentsOf: cubeURL)
            print("📊 Dimensione file CUBE: \(cubeData.count) bytes")
            
            // Parse the CUBE file instead of using raw data
            guard let (parsedData, dimension) = parseCUBEFile(fileData: cubeData) else {
                print("❌ Errore nel parsing del file CUBE")
                return nil
            }
            
            let filter = CIFilter(name: "CIColorCube")
            filter?.setValue(parsedData, forKey: "inputCubeData")
            filter?.setValue(dimension, forKey: "inputCubeDimension")
            
            // Cache il filtro
            cubeFilter = filter
            print("✅ Filtro KodakGold200 caricato e cached con successo")
            return filter
        } catch {
            print("❌ Errore nel caricamento del file CUBE: \(error)")
            return nil
        }
    }
    
    // Apply the KodakGold filter using CUBE file
    func applyKodakGold(to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else {
            print("❌ Cannot apply KodakGold filter, invalid input image")
            return nil
        }
        
        guard let filter = loadCUBEFilter() else {
            print("❌ Impossibile caricare il filtro KodakGold200")
            return nil
        }
        
        print("🎬 Applying KodakGold filter from CUBE file...")
        
        return autoreleasepool { () -> UIImage? in
            filter.setValue(ciImage, forKey: kCIInputImageKey)
            
            guard let outputImage = filter.outputImage else {
                print("❌ Filtro KodakGold200 non ha prodotto output")
                return nil
            }
            
            guard !outputImage.extent.isEmpty,
                  outputImage.extent.width > 0,
                  outputImage.extent.height > 0 else {
                print("❌ Invalid output image extent")
                return nil
            }
            
            // Applica grana leggera dopo il LUT (Gold ha grana più fine)
            let withGrain = applyGrainToCIImage(outputImage, amount: 0.12)
            
            return renderFinalImage(from: withGrain, with: image)
        }
    }
    
    // AGGIUNTO: funzione per aggiungere grana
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
            print("✅ KodakGold filter successfully applied (hardware rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions, rect: targetRect) {
            print("✅ KodakGold filter successfully applied (software rendering)")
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
    
    // Parse the CUBE file format
    private func parseCUBEFile(fileData: Data) -> (Data, NSNumber)? {
        guard let fileContent = String(data: fileData, encoding: .utf8) else {
            print("❌ KodakGold: Failed to read CUBE file content")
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
                    print("📊 KodakGold: CUBE dimension = \(dimension)")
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
                    rgbData.append(1.0) // Alpha = 1.0
                }
            }
        }
        
        // Verify we got the right amount of data
        let expectedDataPoints = dimension * dimension * dimension
        if rgbData.count / 4 == expectedDataPoints {
            print("✅ KodakGold: CUBE file parsed successfully with \(rgbData.count / 4) data points")
            // CRASH FIX: Usa withUnsafeBytes per creazione sicura di Data (iPhone 13)
            let data = rgbData.withUnsafeBytes { bytes in
                Data(bytes)
            }
            return (data, NSNumber(value: dimension))
        } else {
            print("❌ KodakGold: CUBE file data count mismatch - expected \(expectedDataPoints*4), got \(rgbData.count)")
            return nil
        }
    }
}

// Aggiungi questa estensione per ruotare UIImage
extension UIImage {
    func rotated(by radians: CGFloat) -> UIImage? {
        // Calcola le dimensioni del nuovo contesto
        let rotatedViewBox = UIView(frame: CGRect(origin: .zero, size: self.size))
        rotatedViewBox.transform = CGAffineTransform(rotationAngle: radians)
        let rotatedSize = rotatedViewBox.frame.size
        
        UIGraphicsBeginImageContextWithOptions(rotatedSize, false, self.scale)
        guard let context = UIGraphicsGetCurrentContext() else { return nil }
        
        // Sposta il contesto al centro
        context.translateBy(x: rotatedSize.width/2, y: rotatedSize.height/2)
        // Ruota il contesto
        context.rotate(by: radians)
        // Disegna l'immagine centrata
        self.draw(in: CGRect(x: -self.size.width/2, y: -self.size.height/2,
                             width: self.size.width, height: self.size.height))
        
        let rotatedImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return rotatedImage
    }
}
