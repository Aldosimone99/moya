import UIKit
import CoreImage
import AVFoundation

class LomoChrome92Filter {
    // MARK: - Singleton
    static let shared = LomoChrome92Filter()
    
    private init() {}
    
    // MARK: - Properties
    
    /// Verifica se il file CUBE è disponibile nel bundle dell'app
    var isCUBEFileAvailable: Bool {
        guard let cubeURL = Bundle.main.url(forResource: "LomoChrome92", withExtension: "cube") else {
            print("File CUBE LomoChrome92.cube non trovato nel bundle")
            return false
        }
        return FileManager.default.fileExists(atPath: cubeURL.path)
    }
    
    // MARK: - Filter Methods
    
    /// Applica il filtro LomoChrome 92 all'immagine fornita
    /// - Parameter image: L'immagine originale
    /// - Returns: L'immagine con il filtro applicato, o nil in caso di errore
    func applyLomoChrome92(to image: UIImage) -> UIImage? {
        // Verifica la disponibilità del file CUBE
        guard let cubeURL = Bundle.main.url(forResource: "LomoChrome92", withExtension: "cube") else {
            print("❌ File CUBE LomoChrome92.cube non trovato nel bundle")
            return nil
        }
        
        // Crea un CIImage dall'immagine originale
        guard let ciImage = CIImage(image: image) else {
            print("❌ Impossibile creare CIImage dall'immagine originale")
            return nil
        }
        
        // Crea il filtro ColorCube da file CUBE
        guard let colorCubeFilter = CIFilter(name: "CIColorCubeWithColorSpace") else {
            print("❌ Filtro CIColorCubeWithColorSpace non disponibile")
            return nil
        }
        
        do {
            // Log di debug
            print("📂 Lettura file CUBE da: \(cubeURL.path)")
            
            // Parse .cube file e ottieni dimensione + dati LUT
            guard let (cubeDimension, cubeData) = parseCubeFile() else {
                print("❌ Errore parsing file .cube")
                return nil
            }
            print("📦 LUT dimensione: \(cubeDimension)x\(cubeDimension)x\(cubeDimension), byte: \(cubeData.count)")
            
            // Imposta i parametri del filtro ColorCube
            colorCubeFilter.setValue(ciImage, forKey: kCIInputImageKey)
            colorCubeFilter.setValue(cubeData, forKey: "inputCubeData")
            colorCubeFilter.setValue(cubeDimension, forKey: "inputCubeDimension")
            colorCubeFilter.setValue(CGColorSpace(name: CGColorSpace.sRGB), forKey: "inputColorSpace")
            
            // Ottieni l'immagine filtrata
            guard let outputCIImage = colorCubeFilter.outputImage else {
                print("❌ Impossibile ottenere l'immagine filtrata")
                return nil
            }
            
            // Applica effetti aggiuntivi caratteristici del LomoChrome (vignettatura e grana)
            let enhancedImage = outputCIImage
            
            // Crea un context per il rendering
            let context = CIContext(options: [
                .useSoftwareRenderer: false,
                .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
            ])
            
            // Crea un CGImage dall'immagine filtrata
            guard let outputCGImage = context.createCGImage(enhancedImage, from: enhancedImage.extent) else {
                print("❌ Impossibile creare CGImage dall'immagine filtrata")
                return nil
            }
            
            // Crea un UIImage dal CGImage
            let filteredImage = UIImage(cgImage: outputCGImage, scale: image.scale, orientation: image.imageOrientation)
            print("✅ Filtro LomoChrome92 applicato con successo")
            return filteredImage
            
        } catch {
            print("❌ Errore durante l'elaborazione del file CUBE: \(error.localizedDescription)")
            return nil
        }
    }
    
    /*
    /// Applica effetti tipici delle fotocamere Lomo (vignettatura e grana)
    private func applyLomoEffects(to ciImage: CIImage) -> CIImage {
        var resultImage = ciImage

        // 2. Saturazione neutra (nessuna saturazione aggiuntiva)
        if let saturatedImage = applySaturation(to: resultImage, amount: 0.8) {
            resultImage = saturatedImage
        }

        // 4. Aggiungi grana caratteristica (intensità ulteriormente abbassata)
        let grainAmount: Float = 1.0  // Intensità della grana (0-100)
        resultImage = applyGrainToCIImage(resultImage, amount: grainAmount)

        return resultImage
    }
    /// Applica una leggera curva S per migliorare contrasto luci/ombre
    private func applyToneCurve(to image: CIImage) -> CIImage? {
        guard let toneFilter = CIFilter(name: "CIToneCurve") else { return nil }
        toneFilter.setValue(image, forKey: kCIInputImageKey)
        toneFilter.setValue(CIVector(x: 0.0, y: 0.0), forKey: "inputPoint0")
        toneFilter.setValue(CIVector(x: 0.25, y: 0.22), forKey: "inputPoint1")
        toneFilter.setValue(CIVector(x: 0.50, y: 0.50), forKey: "inputPoint2")
        toneFilter.setValue(CIVector(x: 0.75, y: 0.78), forKey: "inputPoint3")
        toneFilter.setValue(CIVector(x: 1.0, y: 1.0), forKey: "inputPoint4")
        return toneFilter.outputImage
    }
    
    /// Aggiungi effetto vignettatura all'immagine
    private func applyVignette(to image: CIImage, radius: CGFloat, intensity: CGFloat) -> CIImage? {
        guard let vignetteFilter = CIFilter(name: "CIVignette") else {
            return nil
        }
        
        vignetteFilter.setValue(image, forKey: kCIInputImageKey)
        vignetteFilter.setValue(radius, forKey: kCIInputRadiusKey)
        vignetteFilter.setValue(intensity, forKey: kCIInputIntensityKey)
        
        return vignetteFilter.outputImage
    }
    
    /// Regola la saturazione dell'immagine
    private func applySaturation(to image: CIImage, amount: CGFloat) -> CIImage? {
        guard let colorControlsFilter = CIFilter(name: "CIColorControls") else {
            return nil
        }
        
        colorControlsFilter.setValue(image, forKey: kCIInputImageKey)
        colorControlsFilter.setValue(amount, forKey: kCIInputSaturationKey)
        
        return colorControlsFilter.outputImage
    }
    
    /// Applica grana all'immagine (effetto pellicola)
    private func applyGrainToCIImage(_ image: CIImage, amount: Float) -> CIImage {
        // Create a random noise generator
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator"),
              let noiseImage = noiseFilter.outputImage else {
            return image
        }
        
        // Grana naturale di tipo LomoChrome
        let noiseScale = 1.5 // Valore specifico per LomoChrome (grana più grossa)
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: image.extent)
        
        // Regola il contrasto del rumore
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return image
        }
        
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(2.5, forKey: kCIInputContrastKey) // Contrasto specifico per LomoChrome
        grayNoiseFilter.setValue(-0.02, forKey: kCIInputBrightnessKey)
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return image
        }
        
        // Intensità della grana per effetto LomoChrome
        let grainAmount = max(0.0, min(0.75, CGFloat(amount) / 2.5))
        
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
        
        // Usa Overlay per una grana tipica di LomoChrome
        guard let blendFilter = CIFilter(name: "CIOverlayBlendMode") else {
            return image
        }
        
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(image, forKey: kCIInputBackgroundImageKey)
        
        guard let blendedImage = blendFilter.outputImage else {
            return image
        }
        
        return blendedImage
    }
    */
    
    /// Legge e parse il file .cube, estraendo dimensione e dati LUT (Float)
    private func parseCubeFile() -> (dimension: Int, data: Data)? {
        // Trova il file .cube nel bundle
        guard let url = Bundle.main.url(forResource: "LomoChrome92", withExtension: "cube"),
              let content = try? String(contentsOf: url) else {
            return nil
        }
        let lines = content.components(separatedBy: .newlines)
        var dimension: Int = 0
        var floats: [Float] = []
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            // Salta commenti e righe vuote
            if trimmed.hasPrefix("#") || trimmed.isEmpty { continue }
            let lower = trimmed.lowercased()
            // Rileva dimensione LUT
            if lower.hasPrefix("lut_3d_size") {
                let parts = trimmed.split(separator: " ")
                if parts.count >= 2, let size = Int(parts[1]) {
                    dimension = size
                }
            }
            // Righe di valori
            else if let first = trimmed.first, first.isNumber || first == "-" || first == "." {
                let comps = trimmed.split(separator: " ").filter { !$0.isEmpty }
                if comps.count >= 3,
                   let r = Float(comps[0]),
                   let g = Float(comps[1]),
                   let b = Float(comps[2]) {
                    // Clamp RGB values tra 0 e 1 per evitare artefatti
                    let clampedR = min(max(r, 0), 1)
                    let clampedG = min(max(g, 0), 1)
                    let clampedB = min(max(b, 0), 1)
                    floats.append(contentsOf: [clampedR, clampedG, clampedB, 1.0])
                }
            }
        }
        // Verifica coerenza dei dati
        guard dimension > 0, floats.count == dimension * dimension * dimension * 4 else {
            return nil
        }
        // Crea Data da array di Float
        let data = floats.withUnsafeBufferPointer { ptr in Data(buffer: ptr) }
        return (dimension, data)
    }
    
    // MARK: - Helper Methods
    
    /// Crea una miniatura dell'immagine per l'anteprima rapida
    /// - Parameter image: L'immagine originale
    /// - Returns: Una miniatura dell'immagine
    func createThumbnail(from image: UIImage) -> UIImage? {
        let size = CGSize(width: 300, height: 300)
        
        UIGraphicsBeginImageContextWithOptions(size, false, 1.0)
        image.draw(in: CGRect(origin: .zero, size: size))
        let thumbnail = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        return thumbnail
    }
    
    // Metodo per creare un color cube dai dati del file CUBE
    private func createColorCube(with cubeData: Data, dimension: Int, colorSpace: CGColorSpace?) throws -> AVAsset3DColorCube {
        // Aggiunto debug per monitorare la creazione del color cube
        print("🎲 Creando color cube: \(dimension)x\(dimension)x\(dimension)")
        
        // Crea un'istanza di AVAsset3DColorCube con i dati forniti
        let cube = try AVAsset3DColorCube(cubeData: cubeData, dimension: dimension, colorSpace: colorSpace)
        
        print("🎲 Color cube creato con \((cube.data as Data).count) byte di dati")
        return cube
    }
}