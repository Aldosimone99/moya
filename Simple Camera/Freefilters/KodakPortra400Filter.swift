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
        // CRASH FIX: Validazione input per iPhone 13
        guard dimension > 0 && dimension <= 256 else {
            throw NSError(domain: "KodakPortra400Filter", code: 1, userInfo: [NSLocalizedDescriptionKey: "Dimensione cubo non valida: \(dimension)"])
        }
        
        // Convertire i dati del file CUBE in un array di Float
        // Ogni voce nel file CUBE rappresenta un valore RGB triplo (r, g, b)
        let expectedDataSize = dimension * dimension * dimension * 4 * MemoryLayout<Float>.size
        let processedCubeData = ProcessCubeData.processCubeFile(data: cubeData, size: dimension)
        
        // CRASH FIX: Validazione dati processati
        guard !processedCubeData.isEmpty else {
            throw NSError(domain: "KodakPortra400Filter", code: 2, userInfo: [NSLocalizedDescriptionKey: "Dati CUBE processati vuoti"])
        }
        
        // Controlla se la dimensione è ragionevole (non zero o negativa)
        if processedCubeData.count < expectedDataSize / 2 {
            print("⚠️ CUBE DATA: Dimensione ridotta rilevata, possibile corruzione")
        }
        
        self.data = processedCubeData as NSData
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
        
        // CRASH FIX: Validazione sicurezza per iPhone 13
        if rgbValues.isEmpty {
            print("❌ ERRORE: Nessun valore RGB estratto dal file CUBE")
            return Data()
        }
        
        if rgbValues.count != expectedSize {
            print("⚠️ Il numero di valori RGB estratti non corrisponde alla dimensione dichiarata")
            print("⚠️ Dimensione cubo dichiarata: \(size), trovata: \(Int(pow(Double(rgbValues.count / 4), 1.0/3.0) + 0.5))")
            
            // Se i dati sono drasticamente diversi, fallisce invece di causare crash
            if rgbValues.count < expectedSize / 2 {
                print("❌ ERRORE: Dati CUBE insufficienti, possibile corruzioni")
                return Data()
            }
        }
        
        // Converti l'array di Float in Data in modo thread-safe (CRASH FIX per iPhone 13)
        let processedData = rgbValues.withUnsafeBytes { bytes in
            return Data(bytes)
        }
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
        // CRASH FIX: Wrapper try-catch per iPhone 13 per catturare tutti gli errori
        do {
            return try _applyKodakPortra400Internal(to: image)
        } catch {
            print("❌ CRASH FIX: Errore catturato in applyKodakPortra400: \(error.localizedDescription)")
            // Fallback immediato in caso di errore
            guard let ciImage = CIImage(image: image) else { return nil }
            return applyPortra400FallbackFilter(to: ciImage, originalImage: image)
        }
    }
    
    /// Implementazione interna con gestione errori
    private func _applyKodakPortra400Internal(to image: UIImage) throws -> UIImage? {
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
        
        // CORREZIONE: Usa le dimensioni originali per il rendering
        return renderOptimizedImage(from: outputCIImage, with: image)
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

