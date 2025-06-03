import UIKit
import CoreImage
import AVFoundation

// MARK: - Strutture di supporto
/// Struttura per gestire il color cube 3D
struct AVAsset3DColorCube {
    let data: NSData
    let dimension: Int
    let colorSpace: CGColorSpace?
    
    init(cubeData: Data, dimension: Int, colorSpace: CGColorSpace?) throws {
        // Convertire i dati del file CUBE in un array di Float
        // Ogni voce nel file CUBE rappresenta un valore RGB triplo (r, g, b)
        let dataSize = dimension * dimension * dimension * 4 * MemoryLayout<Float>.size
        let cubeData = ProcessCubeData.processCubeFile(data: cubeData, size: dimension)
        
        self.data = cubeData as NSData
        self.dimension = dimension
        self.colorSpace = colorSpace
    }
}

// Nuova classe per elaborare il file CUBE
class ProcessCubeData {
    static func processCubeFile(data: Data, size: Int) -> Data {
        // Logger per il debug
        print("🔄 Inizio elaborazione file CUBE di dimensione: \(size)x\(size)x\(size)")
        
        // Converti i dati in una stringa
        guard let content = String(data: data, encoding: .utf8) else {
            print("❌ Impossibile convertire i dati del file CUBE in stringa")
            return Data()
        }
        
        // Rimuovi commenti e intestazione
        var lines = content.components(separatedBy: .newlines)
        
        // Array per contenere i valori RGB
        var rgbValues: [Float] = []
        
        // Salta i commenti e le intestazioni
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            
            // Ignora linee vuote, commenti e intestazioni
            if trimmedLine.isEmpty || trimmedLine.hasPrefix("#") || 
               trimmedLine.hasPrefix("TITLE") || trimmedLine.hasPrefix("LUT_") ||
               trimmedLine.hasPrefix("DOMAIN_") {
                continue
            }
            
            // Dividi la linea in componenti (R G B)
            let components = trimmedLine.components(separatedBy: .whitespaces)
                .filter { !$0.isEmpty }
            
            // Se abbiamo 3 componenti (R, G, B), li convertiamo in Float
            if components.count == 3, 
               let r = Float(components[0]),
               let g = Float(components[1]),
               let b = Float(components[2]) {
                rgbValues.append(r)  // R
                rgbValues.append(g)  // G
                rgbValues.append(b)  // B
                rgbValues.append(1.0) // Alpha (sempre 1.0)
            }
        }
        
        // Debug: controlla il numero di valori RGB ottenuti
        let expectedSize = size * size * size * 4 // RGBA
        print("📊 Valori RGB estratti: \(rgbValues.count), attesi: \(expectedSize)")
        
        if rgbValues.count != expectedSize {
            print("⚠️ Il numero di valori RGB estratti non corrisponde alla dimensione dichiarata")
            print("⚠️ Dimensione cubo dichiarata: \(size), trovata: \(Int(pow(Double(rgbValues.count / 4), 1.0/3.0) + 0.5))")
        }
        
        // Converti l'array di Float in Data usando un UnsafeBufferPointer per maggiore sicurezza
        let processedData = Data(buffer: UnsafeBufferPointer(start: rgbValues, count: rgbValues.count))
        print("✅ Dati del cubo elaborati con successo: \(processedData.count) byte")
        
        return processedData
    }
}

class KodakPortra400Filter {
    // CIContext condiviso per tutte le operazioni (evita creazioni ripetute)
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    
    // MARK: - Singleton
    static let shared = KodakPortra400Filter()
    
    private init() {}
    
    // MARK: - Properties
    
    /// Verifica se il file CUBE è disponibile nel bundle dell'app
    var isCUBEFileAvailable: Bool {
        guard let cubeURL = Bundle.main.url(forResource: "KodakPortra400", withExtension: "cube") else {
            print("File CUBE KodakPortra400.cube non trovato nel bundle")
            return false
        }
        return FileManager.default.fileExists(atPath: cubeURL.path)
    }
    
    // Aggiungi una proprietà per memorizzare in cache il color cube
    private var cachedColorCube: AVAsset3DColorCube?
    
    // MARK: - Filter Methods
    
    /// Applica il filtro Kodak Portra 400 all'immagine fornita
    /// - Parameter image: L'immagine originale
    /// - Returns: L'immagine con il filtro applicato, o nil in caso di errore
    func applyKodakPortra400(to image: UIImage) -> UIImage? {
        // CORREZIONE: Usa lo stesso pattern ottimizzato degli altri filtri
        guard let ciImage = CIImage(image: image) else {
            print("❌ Cannot apply KodakPortra400 filter, invalid input image")
            return nil
        }
        
        // Se non è ancora in cache, carica ed elabora il cube, altrimenti usa quello memorizzato
        if cachedColorCube == nil {
            guard let cubeURL = Bundle.main.url(forResource: "KodakPortra400", withExtension: "cube") else {
                print("❌ File CUBE KodakPortra400.cube non trovato nel bundle")
                return applyPortra400FallbackFilter(to: ciImage, originalImage: image)
            }
            
            do {
                let cubeData = try Data(contentsOf: cubeURL)
                let cubeDimension: Int = 32 // Ridotto da 64 a 32 per prestazioni migliori
                let colorCube = try createColorCube(with: cubeData, dimension: cubeDimension, colorSpace: CGColorSpaceCreateDeviceRGB())
                cachedColorCube = colorCube
            } catch {
                print("❌ Errore durante l'elaborazione del file CUBE: \(error.localizedDescription)")
                return applyPortra400FallbackFilter(to: ciImage, originalImage: image)
            }
        }
        
        guard let colorCube = cachedColorCube,
              let colorCubeData = colorCube.data as Data? else {
            return applyPortra400FallbackFilter(to: ciImage, originalImage: image)
        }
        
        // CORREZIONE: Usa CIColorCube invece di CIColorCubeWithColorSpace per stabilità
        guard let colorCubeFilter = CIFilter(name: "CIColorCube") else {
            print("❌ Filtro CIColorCube non disponibile")
            return applyPortra400FallbackFilter(to: ciImage, originalImage: image)
        }
        
        colorCubeFilter.setValue(ciImage, forKey: kCIInputImageKey)
        colorCubeFilter.setValue(colorCubeData, forKey: "inputCubeData")
        colorCubeFilter.setValue(32, forKey: "inputCubeDimension") // Usa dimensione sicura
        
        guard let outputCIImage = colorCubeFilter.outputImage else {
            print("❌ Impossibile ottenere l'immagine filtrata")
            return applyPortra400FallbackFilter(to: ciImage, originalImage: image)
        }
        
        // Applica grana ridotta per Portra 400
        let grainedCIImage = applyGrainToCIImage(outputCIImage, amount: 12)
        
        // CORREZIONE: Usa le dimensioni originali per il rendering
        return renderOptimizedImage(from: grainedCIImage, with: image)
    }
    
    // NUOVO: Filtro di fallback per Portra 400
    private func applyPortra400FallbackFilter(to ciImage: CIImage, originalImage: UIImage) -> UIImage? {
        print("🖌 Using fallback Portra 400 simulation filter...")
        var processedImage = ciImage
        
        if let colorControls = CIFilter(name: "CIColorControls") {
            colorControls.setValue(processedImage, forKey: kCIInputImageKey)
            colorControls.setValue(1.08, forKey: kCIInputSaturationKey)
            colorControls.setValue(0.95, forKey: kCIInputContrastKey)
            colorControls.setValue(0.02, forKey: kCIInputBrightnessKey)
            if let output = colorControls.outputImage {
                processedImage = output
            }
        }
        
        if let temperatureFilter = CIFilter(name: "CITemperatureAndTint") {
            temperatureFilter.setValue(processedImage, forKey: kCIInputImageKey)
            temperatureFilter.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            temperatureFilter.setValue(CIVector(x: 6200, y: 0), forKey: "inputTargetNeutral")
            if let output = temperatureFilter.outputImage {
                processedImage = output
            }
        }
        
        processedImage = applyGrainToCIImage(processedImage, amount: 12)
        return renderOptimizedImage(from: processedImage, with: originalImage)
    }
    
    // NUOVO: Rendering ottimizzato
    private func renderOptimizedImage(from ciImage: CIImage, with originalImage: UIImage) -> UIImage? {
        let renderingOptions: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .highQualityDownsample: true,
            .cacheIntermediates: false,
            .allowLowPower: false
        ]
        
        let context = CIContext(options: renderingOptions)
        // CORREZIONE: Torna ad usare l'extent dell'immagine processata (funzionava già)
        let targetRect = ciImage.extent
        
        if let outputCGImage = context.createCGImage(ciImage, from: targetRect) {
            print("✅ Filtro KodakPortra400 applicato con successo")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        return nil
    }
    
    /// Aggiunge un effetto di grana all'immagine
    /// - Parameters:
    ///   - image: L'immagine da modificare
    ///   - amount: La quantità di grana da aggiungere (0.0 - 1.0)
    /// - Returns: L'immagine con grana aggiunta, o nil in caso di errore
    func enhanceWithGrain(image: UIImage, amount: Float) -> UIImage? {
        // Protezione contro valori estremi che potrebbero causare crash
        if amount <= 0 || amount > 100 {
            return image
        }
        
        // Autoreleasepool per gestire meglio la memoria
        return autoreleasepool { () -> UIImage? in
            // Limitazione delle dimensioni dell'immagine per evitare crash
            let processedImage: UIImage
            let maxDimension: CGFloat = 2500.0
            
            if max(image.size.width, image.size.height) > maxDimension {
                let scale = maxDimension / max(image.size.width, image.size.height)
                let newWidth = image.size.width * scale
                let newHeight = image.size.height * scale
                let newSize = CGSize(width: newWidth, height: newHeight)
                
                UIGraphicsBeginImageContextWithOptions(newSize, false, 1.0)
                defer { UIGraphicsEndImageContext() }
                
                image.draw(in: CGRect(origin: .zero, size: newSize))
                if let resizedImage = UIGraphicsGetImageFromCurrentImageContext() {
                    processedImage = resizedImage
                } else {
                    processedImage = image
                }
            } else {
                processedImage = image
            }
            
            // Continua con la creazione della grana
            guard let ciImage = CIImage(image: processedImage) else {
                return processedImage
            }
            
            guard let noiseFilter = CIFilter(name: "CIRandomGenerator") else {
                return processedImage
            }
            
            guard let noise = noiseFilter.outputImage else {
                return processedImage
            }
            
            // Scala il rumore per ottenere grana di dimensioni appropriate
            let noiseScale = 1.4 // Più alto = grana più fine
            let scaledNoise = noise.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
            
            // Ritaglia il rumore alla dimensione dell'immagine
            let croppedNoise = scaledNoise.cropped(to: ciImage.extent)
            
            // Crea il filtro monocromatico per il rumore (bianco e nero)
            guard let contrastFilter = CIFilter(name: "CIColorControls") else {
                return processedImage
            }
            
            contrastFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
            contrastFilter.setValue(0.0, forKey: kCIInputSaturationKey) // B&N
            contrastFilter.setValue(2.0, forKey: kCIInputContrastKey) // Ridotto per evitare crash
            
            guard let contrastedNoise = contrastFilter.outputImage else {
                return processedImage
            }
            
            // Limita l'intensità della grana per prevenire crash
            let safeAmount = min(50.0, Float(amount))
            let grainAlpha = CGFloat(safeAmount / 200.0) // Ridotto per sicurezza
            
            guard let alphaFilter = CIFilter(name: "CIColorMatrix") else {
                return processedImage
            }
            
            alphaFilter.setValue(contrastedNoise, forKey: kCIInputImageKey)
            alphaFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: grainAlpha), forKey: "inputAVector")
            
            guard let alphaGrain = alphaFilter.outputImage else {
                return processedImage
            }
            
            // Usa blend mode più leggero per evitare problemi con immagini grandi
            guard let blendFilter = CIFilter(name: "CISourceOverCompositing") else {
                return processedImage
            }
            
            blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
            blendFilter.setValue(ciImage, forKey: kCIInputBackgroundImageKey)
            
            guard let blendOutput = blendFilter.outputImage else {
                return processedImage
            }
            
            // Render the final image con CIContext ottimizzato
            let context = CIContext(options: [
                .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                .useSoftwareRenderer: false
            ])
            
            do {
                guard let cgImage = try? context.createCGImage(blendOutput, from: blendOutput.extent) else {
                    return processedImage
                }
                
                return UIImage(cgImage: cgImage, scale: processedImage.scale, orientation: processedImage.imageOrientation)
            } catch {
                print("⚠️ Errore durante la creazione dell'immagine con grana: \(error)")
                return processedImage
            }
        }
    }
    
    // Metodo helper per applicare la grana direttamente alle CIImage
    private func applyGrainToCIImage(_ image: CIImage, amount: Float) -> CIImage {
        // Create a random noise generator
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator"),
              let noiseImage = noiseFilter.outputImage else {
            return image
        }
        
        // Grana naturale tipica del Kodak Portra 400
        let noiseScale = 1.6 // Aumentato da 1.4 per grana più fine
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: image.extent)
        
        // Regola il contrasto del rumore per una grana visibile ma non eccessiva
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return image
        }
        
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(1.8, forKey: kCIInputContrastKey) // Ridotto da 2.4 per grana più sottile
        grayNoiseFilter.setValue(-0.02, forKey: kCIInputBrightnessKey) // Leggermente più scuro
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return image
        }
        
        // Riduzione drastica dell'intensità della grana per Portra 400
        let grainAmount = max(0.0, min(0.25, CGFloat(amount) / 100.0)) // Ridotto drasticamente
        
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
        
        // Usa SoftLight invece di Overlay per una grana più naturale
        guard let blendFilter = CIFilter(name: "CISoftLightBlendMode") else {
            return image
        }
        
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(image, forKey: kCIInputBackgroundImageKey)
        
        guard let blendedImage = blendFilter.outputImage else {
            return image
        }
        
        return blendedImage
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
