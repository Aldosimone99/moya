import UIKit
import CoreImage
import AVFoundation

// MARK: - Strutture di supporto condivise
/// Struttura per gestire il color cube 3D
struct MonoChromeColorCube {
    let data: NSData
    let dimension: Int
    let colorSpace: CGColorSpace?
    
    init(cubeData: Data, dimension: Int, colorSpace: CGColorSpace?) throws {
        let dataSize = dimension * dimension * dimension * 4 * MemoryLayout<Float>.size
        let processedCubeData = MonoChromeCubeProcessor.processCubeFile(data: cubeData, size: dimension)
        
        self.data = processedCubeData as NSData
        self.dimension = dimension
        self.colorSpace = colorSpace
    }
}

// Classe per elaborare il file CUBE
class MonoChromeCubeProcessor {
    static func processCubeFile(data: Data, size: Int) -> Data {
        print("🔄 Inizio elaborazione file CUBE MonoChrome di dimensione: \(size)x\(size)x\(size)")
        
        guard let content = String(data: data, encoding: .utf8) else {
            print("❌ Impossibile convertire i dati del file CUBE in stringa")
            return Data()
        }
        
        let lines = content.components(separatedBy: .newlines)
        var rgbValues: [Float] = []
        
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            
            // Ignora linee vuote, commenti e intestazioni
            if trimmedLine.isEmpty || trimmedLine.hasPrefix("#") || 
               trimmedLine.hasPrefix("TITLE") || trimmedLine.hasPrefix("LUT_") ||
               trimmedLine.hasPrefix("DOMAIN_") {
                continue
            }
            
            let components = trimmedLine.components(separatedBy: .whitespaces)
                .filter { !$0.isEmpty }
            
            if components.count == 3, 
               let r = Float(components[0]),
               let g = Float(components[1]),
               let b = Float(components[2]) {
                rgbValues.append(r)
                rgbValues.append(g)
                rgbValues.append(b)
                rgbValues.append(1.0) // Alpha
            }
        }
        
        let expectedSize = size * size * size * 4
        print("📊 Valori RGB estratti: \(rgbValues.count), attesi: \(expectedSize)")
        
        if rgbValues.count != expectedSize {
            print("⚠️ Il numero di valori RGB estratti non corrisponde alla dimensione dichiarata")
            // Riempi o tronca se necessario
            if rgbValues.count < expectedSize {
                rgbValues.append(contentsOf: Array(repeating: 0.0, count: expectedSize - rgbValues.count))
            } else if rgbValues.count > expectedSize {
                rgbValues = Array(rgbValues.prefix(expectedSize))
            }
        }
        
        // CRASH FIX: Sostituita UnsafeBufferPointer con withUnsafeBytes per thread-safety (iPhone 13)
        let processedData = rgbValues.withUnsafeBytes { bytes in
            return Data(bytes)
        }
        print("✅ Dati del cubo MonoChrome elaborati con successo: \(processedData.count) byte")
        
        return processedData
    }
}

class MonoChromeFilter {
    // CIContext condiviso per tutte le operazioni
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    
    // MARK: - Singleton
    static let shared = MonoChromeFilter()
    
    private init() {}
    
    // MARK: - Properties
    
    /// Verifica se il file CUBE è disponibile nel bundle dell'app
    var isCUBEFileAvailable: Bool {
        guard let cubeURL = Bundle.main.url(forResource: "MonoChrome", withExtension: "cube") else {
            print("File CUBE MonoChrome.cube non trovato nel bundle")
            return false
        }
        return FileManager.default.fileExists(atPath: cubeURL.path)
    }
    
    // Proprietà per memorizzare in cache il color cube
    private var cachedColorCube: MonoChromeColorCube?
    
    // MARK: - Filter Methods
    
    /// Determina la dimensione del cubo dal contenuto del file
    private func determineCubeDimensionFromFile(_ data: Data) -> Int {
        guard let content = String(data: data, encoding: .utf8) else {
            print("⚠️ Impossibile leggere il contenuto del file, uso dimensione default 64")
            return 64
        }
        
        let lines = content.components(separatedBy: .newlines)
        
        // Cerca la riga LUT_3D_SIZE
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            if trimmedLine.hasPrefix("LUT_3D_SIZE") {
                let components = trimmedLine.components(separatedBy: .whitespaces)
                if components.count >= 2, let size = Int(components[1]) {
                    print("📏 Dimensione cubo trovata nel file: \(size)")
                    // CORREZIONE: Normalizza a dimensioni standard per Core Image
                    let normalizedSize = normalizeToStandardCubeSize(size)
                    if normalizedSize != size {
                        print("🔧 Dimensione normalizzata da \(size) a \(normalizedSize) per compatibilità Core Image")
                    }
                    return normalizedSize
                }
            }
        }
        
        // Se non trovata, conta le righe di dati
        var dataLineCount = 0
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            if !trimmedLine.isEmpty && 
               !trimmedLine.hasPrefix("#") && 
               !trimmedLine.hasPrefix("TITLE") && 
               !trimmedLine.hasPrefix("LUT_") && 
               !trimmedLine.hasPrefix("DOMAIN_") {
                let components = trimmedLine.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
                if components.count == 3 {
                    dataLineCount += 1
                }
            }
        }
        
        // Calcola la dimensione dal numero di righe
        let dimension = Int(round(pow(Double(dataLineCount), 1.0/3.0)))
        print("📏 Dimensione cubo calcolata dal numero di righe (\(dataLineCount)): \(dimension)")
        let normalizedDimension = normalizeToStandardCubeSize(dimension)
        return normalizedDimension
    }
    
    /// Normalizza la dimensione del cubo a valori standard supportati da Core Image
    private func normalizeToStandardCubeSize(_ size: Int) -> Int {
        // Core Image funziona meglio con dimensioni potenze di 2 o multipli specifici
        let standardSizes = [16, 32, 64, 128]
        
        // Se la dimensione è già standard, usala
        if standardSizes.contains(size) {
            return size
        }
        
        // Trova la dimensione standard più vicina
        if size <= 16 { return 16 }
        if size <= 32 { return 32 }
        if size <= 64 { return 64 }
        return 64 // Default sicuro per MonoChrome
    }
    
    /// Applica il filtro MonoChrome all'immagine fornita usando il file LUT
    /// - Parameter image: L'immagine originale
    /// - Returns: L'immagine con il filtro applicato, o nil in caso di errore
    func applyMonoChrome(to image: UIImage) -> UIImage? {
        print("🎬 Inizio applicazione filtro MonoChrome")
        
        // Verifica disponibilità del file CUBE
        guard isCUBEFileAvailable else {
            print("❌ File CUBE MonoChrome non disponibile")
            return nil
        }
        
        guard let cubeURL = Bundle.main.url(forResource: "MonoChrome", withExtension: "cube") else {
            print("❌ File CUBE MonoChrome.cube non trovato nel bundle")
            return nil
        }
        
        guard let ciImage = CIImage(image: image) else {
            print("❌ Impossibile creare CIImage dall'immagine originale")
            return nil
        }
        
        // Carica o usa il color cube dalla cache
        if cachedColorCube == nil {
            do {
                print("📂 Lettura file CUBE da: \(cubeURL.path)")
                let cubeData = try Data(contentsOf: cubeURL)
                print("📦 Dimensione dati CUBE: \(cubeData.count) byte")
                
                // Determina la dimensione del cubo dal file
                let cubeDimension = determineCubeDimensionFromFile(cubeData)
                print("🧊 Dimensione cubo rilevata: \(cubeDimension)")
                
                let colorCube = try createColorCube(with: cubeData, dimension: cubeDimension, colorSpace: CGColorSpaceCreateDeviceRGB())
                cachedColorCube = colorCube
                print("✅ Color cube MonoChrome creato e memorizzato in cache")
            } catch {
                print("❌ Errore durante l'elaborazione del file CUBE MonoChrome: \(error.localizedDescription)")
                return applyFallbackMonochromeFilter(to: image)
            }
        }
        
        guard let colorCube = cachedColorCube else {
            print("❌ Color cube non disponibile, uso filtro fallback")
            return applyFallbackMonochromeFilter(to: image)
        }
        
        // Applica il filtro CIColorCubeWithColorSpace con gestione errori migliorata
        guard let colorCubeFilter = CIFilter(name: "CIColorCubeWithColorSpace") else {
            print("❌ Filtro CIColorCubeWithColorSpace non disponibile, uso filtro fallback")
            return applyFallbackMonochromeFilter(to: image)
        }
        
        let colorCubeData = colorCube.data as Data
        print("🔄 Applicazione filtro MonoChrome con \(colorCubeData.count) byte di dati, dimensione \(colorCube.dimension)")
        
        colorCubeFilter.setValue(ciImage, forKey: kCIInputImageKey)
        colorCubeFilter.setValue(colorCubeData, forKey: "inputCubeData")
        colorCubeFilter.setValue(colorCube.dimension, forKey: "inputCubeDimension")
        
        // CORREZIONE: Non imposta inputColorSpace se può causare problemi
        if let colorSpace = colorCube.colorSpace {
            colorCubeFilter.setValue(colorSpace, forKey: "inputColorSpace")
        }
        
        guard let outputCIImage = colorCubeFilter.outputImage else {
            print("❌ Impossibile ottenere l'immagine filtrata MonoChrome, uso filtro fallback")
            return applyFallbackMonochromeFilter(to: image)
        }
        
        // Crea l'immagine finale
        guard let outputCGImage = ciContext.createCGImage(outputCIImage, from: outputCIImage.extent) else {
            print("❌ Impossibile creare CGImage dall'immagine filtrata MonoChrome, uso filtro fallback")
            return applyFallbackMonochromeFilter(to: image)
        }
        
        let filteredImage = UIImage(cgImage: outputCGImage, scale: image.scale, orientation: image.imageOrientation)
        print("✅ Filtro MonoChrome applicato con successo")
        return filteredImage
    }
    
    /// Applica un filtro monocromatico di fallback quando il CUBE LUT non funziona
    private func applyFallbackMonochromeFilter(to image: UIImage) -> UIImage? {
        print("🔄 Applicazione filtro MonoChrome fallback (bianco e nero di alta qualità)")
        
        guard let ciImage = CIImage(image: image) else {
            print("❌ Impossibile creare CIImage per il filtro fallback")
            return nil
        }
        
        // Crea un filtro bianco e nero di alta qualità
        guard let bwFilter = CIFilter(name: "CIColorControls") else {
            print("❌ Filtro CIColorControls non disponibile")
            return nil
        }
        
        bwFilter.setValue(ciImage, forKey: kCIInputImageKey)
        bwFilter.setValue(0.0, forKey: kCIInputSaturationKey) // Rimuovi saturazione completamente
        bwFilter.setValue(1.1, forKey: kCIInputContrastKey) // Aumenta leggermente il contrasto
        bwFilter.setValue(-0.05, forKey: kCIInputBrightnessKey) // Scurisci leggermente
        
        guard let bwImage = bwFilter.outputImage else {
            print("❌ Impossibile applicare il filtro bianco e nero")
            return nil
        }
        
        // Aggiungi un effetto vintage opzionale
        guard let vignetteFilter = CIFilter(name: "CIVignette") else {
            // Se la vignetta non è disponibile, restituisci solo il B&W
            guard let outputCGImage = ciContext.createCGImage(bwImage, from: bwImage.extent) else {
                return nil
            }
            return UIImage(cgImage: outputCGImage, scale: image.scale, orientation: image.imageOrientation)
        }
        
        vignetteFilter.setValue(bwImage, forKey: kCIInputImageKey)
        vignetteFilter.setValue(0.8, forKey: kCIInputIntensityKey)
        vignetteFilter.setValue(1.5, forKey: kCIInputRadiusKey)
        
        guard let finalImage = vignetteFilter.outputImage,
              let outputCGImage = ciContext.createCGImage(finalImage, from: finalImage.extent) else {
            // Fallback al solo B&W se la vignetta fallisce
            guard let outputCGImage = ciContext.createCGImage(bwImage, from: bwImage.extent) else {
                return nil
            }
            return UIImage(cgImage: outputCGImage, scale: image.scale, orientation: image.imageOrientation)
        }
        
        print("✅ Filtro MonoChrome fallback applicato con successo")
        return UIImage(cgImage: outputCGImage, scale: image.scale, orientation: image.imageOrientation)
    }
    
    // MARK: - Helper Methods
    
    /// Crea un color cube dai dati del file CUBE
    private func createColorCube(with cubeData: Data, dimension: Int, colorSpace: CGColorSpace?) throws -> MonoChromeColorCube {
        print("🎲 Creando color cube MonoChrome: \(dimension)x\(dimension)x\(dimension)")
        
        let cube = try MonoChromeColorCube(cubeData: cubeData, dimension: dimension, colorSpace: colorSpace)
        
        print("🎲 Color cube MonoChrome creato con \((cube.data as Data).count) byte di dati")
        return cube
    }
    
    /// Aggiunge un effetto di grana all'immagine per MonoChrome
    /// - Parameters:
    ///   - image: L'immagine da modificare
    ///   - amount: La quantità di grana da aggiungere (0.0 - 1.0)
    /// - Returns: L'immagine con grana aggiunta, o nil in caso di errore
    func enhanceWithGrain(image: UIImage, amount: Float) -> UIImage? {
        // Protezione contro valori estremi
        if amount <= 0 || amount > 100 {
            return image
        }
        
        return autoreleasepool { () -> UIImage? in
            guard let ciImage = CIImage(image: image) else {
                return image
            }
            
            // Applica grana specifica per MonoChrome (più sottile per B&W)
            let processedImage = applyMonochromeGrain(to: ciImage, amount: amount)
            
            guard let cgImage = ciContext.createCGImage(processedImage, from: processedImage.extent) else {
                return image
            }
            
            return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        }
    }
    
    /// Crea una miniatura dell'immagine per l'anteprima rapida
    func createThumbnail(from image: UIImage) -> UIImage? {
        let size = CGSize(width: 300, height: 300)
        
        UIGraphicsBeginImageContextWithOptions(size, false, 1.0)
        image.draw(in: CGRect(origin: .zero, size: size))
        let thumbnail = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        
        return thumbnail
    }
    
    // Metodo specifico per applicare grana monocromatica
    private func applyMonochromeGrain(to image: CIImage, amount: Float) -> CIImage {
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator"),
              let noiseImage = noiseFilter.outputImage else {
            return image
        }
        
        // Grana più fine per immagini monocromatiche
        let noiseScale = 1.8
        let scaledNoise = noiseImage.transformed(by: CGAffineTransform(scaleX: noiseScale, y: noiseScale))
        let croppedNoise = scaledNoise.cropped(to: image.extent)
        
        // Contrasto più alto per grana B&W
        guard let grayNoiseFilter = CIFilter(name: "CIColorControls") else {
            return image
        }
        
        grayNoiseFilter.setValue(croppedNoise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0.0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(3.0, forKey: kCIInputContrastKey)
        grayNoiseFilter.setValue(-0.1, forKey: kCIInputBrightnessKey)
        
        guard let grayNoise = grayNoiseFilter.outputImage else {
            return image
        }
        
        // Intensità ridotta per MonoChrome
        let grainAmount = max(0.0, min(0.4, CGFloat(amount) / 4.0))
        
        guard let alphaFilter = CIFilter(name: "CIColorMatrix") else {
            return image
        }
        
        alphaFilter.setValue(grayNoise, forKey: kCIInputImageKey)
        alphaFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: grainAmount), forKey: "inputAVector")
        
        guard let alphaGrain = alphaFilter.outputImage else {
            return image
        }
        
        // Usa SoftLight per grana più naturale su B&W
        guard let blendFilter = CIFilter(name: "CISoftLightBlendMode") else {
            return image
        }
        
        blendFilter.setValue(alphaGrain, forKey: kCIInputImageKey)
        blendFilter.setValue(image, forKey: kCIInputBackgroundImageKey)
        
        return blendFilter.outputImage ?? image
    }
    
    // MARK: - Static Methods per integrazione sistema
    
    /// Metodo statico per applicare filtri CUBE in modo unificato
    /// - Parameters:
    ///   - filterName: Nome del filtro da applicare
    ///   - image: Immagine da processare
    /// - Returns: Immagine filtrata o nil se il filtro non è disponibile
    static func applyCubeFilter(filterName: String, to image: UIImage) -> UIImage? {
        switch filterName {
        case "MonoChrome":
            return MonoChromeFilter.shared.applyMonoChrome(to: image)
        case "KodakPortra400":
            return KodakPortra400Filter.shared.applyKodakPortra400(to: image)
        case "KodakGold200":
            return KodakGoldFilter.shared.applyKodakGold(to: image)
        case "KodakPortra800":
            return KodakPortra800Filter.shared.applyKodakPortra800(to: image)
        case "Kodak Ektar":
            return KodakEktarFilter.shared.applyKodakEktar(to: image)
        case "CineStill800T":
            return CineStill800TFilter.shared.apply(to: image)
        case "Ilford HP5":
            return IlfordHP5Filter.shared.applyIlfordHP5(to: image)
        case "Fuji Velvia":
            return FujiVelviaFilter.shared.applyFujiVelvia(to: image)
        default:
            print("⚠️ Filtro CUBE '\(filterName)' non riconosciuto")
            return nil
        }
    }
    
    /// Verifica se un filtro CUBE è disponibile
    /// - Parameter filterName: Nome del filtro
    /// - Returns: true se il filtro è disponibile
    static func isCubeFilterAvailable(filterName: String) -> Bool {
        switch filterName {
        case "MonoChrome":
            return MonoChromeFilter.shared.isCUBEFileAvailable
        case "KodakPortra400":
            return KodakPortra400Filter.shared.isCUBEFileAvailable
        case "KodakGold200":
            return KodakGoldFilter.shared.isCUBEFileAvailable
        case "KodakPortra800":
            return KodakPortra800Filter.shared.isCUBEFileAvailable
        case "Kodak Ektar":
            return KodakEktarFilter.shared.isCUBEFileAvailable
        case "CineStill800T":
            return CineStill800TFilter.shared.isCUBEFileAvailable
        case "Ilford HP5":
            return IlfordHP5Filter.shared.isCUBEFileAvailable
        case "Fuji Velvia":
            return FujiVelviaFilter.shared.isCUBEFileAvailable
        default:
            return false
        }
    }
}
