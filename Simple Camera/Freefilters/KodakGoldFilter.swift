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
        return autoreleasepool { () -> UIImage? in
            print("🎞️ Tentativo di applicare KodakGold200 a immagine")
            
            guard let filter = loadCUBEFilter() else {
                print("❌ Impossibile caricare il filtro KodakGold200")
                return nil
            }
            
            // CORRETTO: Gestisci sia UIImage normali che quelle create da CIImage con protezione memoria
            let ciImage: CIImage
            if let existingCIImage = image.ciImage {
                // L'immagine ha già un CIImage (tipico per immagini elaborate)
                ciImage = existingCIImage
                print("✅ Usando CIImage esistente dall'UIImage")
            } else if let cgImage = image.cgImage {
                // L'immagine ha un CGImage (tipico per immagini da file o fotocamera)
                ciImage = CIImage(cgImage: cgImage)
                print("✅ Creato CIImage da CGImage")
            } else {
                print("❌ UIImage non ha né cgImage né ciImage disponibili")
                return nil
            }
            
            filter.setValue(ciImage, forKey: kCIInputImageKey)
            
            guard let outputImage = filter.outputImage else {
                print("❌ Filtro KodakGold200 non ha prodotto output")
                return nil
            }
            
            // CORRETTO: Usa autoreleasepool per il context CIContext
            return autoreleasepool { () -> UIImage? in
                let context = CIContext()
                guard let resultCGImage = context.createCGImage(outputImage, from: outputImage.extent) else {
                    print("❌ Impossibile creare CGImage dal risultato del filtro")
                    return nil
                }
                
                let resultImage = UIImage(cgImage: resultCGImage, scale: image.scale, orientation: image.imageOrientation)
                print("✅ Filtro KodakGold200 applicato con successo")
                return resultImage
            }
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
