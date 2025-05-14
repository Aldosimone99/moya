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
        
        // Converti l'array di Float in Data
        let data = Data(bytes: rgbValues, count: rgbValues.count * MemoryLayout<Float>.size)
        print("✅ Dati del cubo elaborati con successo: \(data.count) byte")
        
        return data
    }
}

class KodakPortra400Filter {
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
    
    // MARK: - Filter Methods
    
    /// Applica il filtro Kodak Portra 400 all'immagine fornita
    /// - Parameter image: L'immagine originale
    /// - Returns: L'immagine con il filtro applicato, o nil in caso di errore
    func applyKodakPortra400(to image: UIImage) -> UIImage? {
        // Verifica la disponibilità del file CUBE
        guard let cubeURL = Bundle.main.url(forResource: "KodakPortra400", withExtension: "cube") else {
            print("❌ File CUBE KodakPortra400.cube non trovato nel bundle")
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
            
            // Carica i dati del file CUBE
            let cubeData = try Data(contentsOf: cubeURL)
            print("📦 Dimensione dati CUBE: \(cubeData.count) byte")
            
            // Processa il file CUBE con una dimensione di 64x64x64 (standard per molti file CUBE)
            let cubeDimension: Int = 64
            
            // Creazione color cube con gestione degli errori migliorata
            print("🧊 Inizio creazione color cube \(cubeDimension)x\(cubeDimension)x\(cubeDimension)")
            let colorCube = try createColorCube(with: cubeData, dimension: cubeDimension, colorSpace: CGColorSpaceCreateDeviceRGB())
            print("✅ Color cube creato con successo")
            
            // Controllo sul data del color cube
            guard let colorCubeData = colorCube.data as Data? else {
                print("❌ Impossibile convertire i dati del ColorCube")
                return nil
            }
            
            print("🔄 Applicazione filtro con \(colorCubeData.count) byte di dati")
            
            // Imposta i parametri del filtro
            colorCubeFilter.setValue(ciImage, forKey: kCIInputImageKey)
            colorCubeFilter.setValue(colorCubeData, forKey: "inputCubeData")
            colorCubeFilter.setValue(cubeDimension, forKey: "inputCubeDimension")
            colorCubeFilter.setValue(colorCube.colorSpace, forKey: "inputColorSpace")
            
            // Ottieni l'immagine filtrata
            guard let outputCIImage = colorCubeFilter.outputImage else {
                print("❌ Impossibile ottenere l'immagine filtrata")
                return nil
            }
            
            // Crea un context per il rendering
            let context = CIContext(options: [.useSoftwareRenderer: false])
            
            // Crea un CGImage dall'immagine filtrata
            guard let outputCGImage = context.createCGImage(outputCIImage, from: outputCIImage.extent) else {
                print("❌ Impossibile creare CGImage dall'immagine filtrata")
                return nil
            }
            
            // Crea un UIImage dal CGImage
            let filteredImage = UIImage(cgImage: outputCGImage, scale: image.scale, orientation: image.imageOrientation)
            print("✅ Filtro KodakPortra400 applicato con successo")
            return filteredImage
            
        } catch {
            print("❌ Errore durante l'elaborazione del file CUBE: \(error.localizedDescription)")
            return nil
        }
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
        let noiseScale = 1.4 // Valore specifico per Portra 400 (grana più fine del Portra 800)
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: image.extent)
        
        // Regola il contrasto del rumore per una grana visibile ma non eccessiva
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return image
        }
        
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(2.4, forKey: kCIInputContrastKey) // Valore specifico per Portra 400
        grayNoiseFilter.setValue(-0.04, forKey: kCIInputBrightnessKey) // Leggermente più chiaro del Portra 800
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return image
        }
        
        // Riduzione dell'intensità della grana per un effetto più naturale
        // Portra 400 ha una grana leggermente più ridotta rispetto al Portra 800
        let grainAmount = max(0.0, min(0.65, CGFloat(amount) / 3.0))
        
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
        
        // Usa Overlay per una grana tipica di Portra 400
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
