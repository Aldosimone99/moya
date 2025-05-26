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
        guard let ciImage = CIImage(image: image) else {
            print("❌ Impossibile creare CIImage dall'immagine originale")
            return nil
        }
        
        // Se il file CUBE è disponibile, prova a usarlo
        if isCUBEFileAvailable, let (dimension, cubeData) = parseCubeFile() {
            print("🎨 Applying LomoChrome92 filter from CUBE file...")
            
            // Prova diverse dimensioni per la stabilità
            let dimensionsToTry = [16, 8, 32, dimension]
            for testDimension in dimensionsToTry {
                if let result = applyLomoWithCubeDimension(testDimension, cubeData: cubeData, to: ciImage, originalImage: image, originalSize: ciImage.extent.size) {
                    return result
                }
            }
        }
        
        // Fallback alla simulazione se la LUT non funziona
        print("🎨 CUBE file not available or failed, using simulation...")
        let simulatedImage = simulateLomoChrome92Accurate(image: ciImage)
        return renderFinalImage(from: simulatedImage, with: image)
    }
    
    /// Helper method per applicare il filtro con una dimensione specifica del cube
    private func applyLomoWithCubeDimension(_ dimension: Int, cubeData: Data, to ciImage: CIImage, originalImage: UIImage, originalSize: CGSize) -> UIImage? {
        print("🔄 Trying LomoChrome92 filter with cube dimension: \(dimension)...")
        
        // CORREZIONE: Usa CIColorCube invece di CIColorCubeWithColorSpace per evitare problemi
        guard let colorCubeFilter = CIFilter(name: "CIColorCube") else {
            print("❌ Filtro CIColorCube non disponibile")
            return nil
        }
        
        // Imposta i parametri del filtro ColorCube
        colorCubeFilter.setValue(ciImage, forKey: kCIInputImageKey)
        colorCubeFilter.setValue(cubeData, forKey: "inputCubeData")
        colorCubeFilter.setValue(dimension, forKey: "inputCubeDimension")
        
        // Ottieni l'immagine filtrata
        guard let outputCIImage = colorCubeFilter.outputImage else {
            print("❌ Failed with dimension \(dimension) - no output image produced")
            return nil
        }
        
        // Verifica se l'immagine è valida (non completamente bianca/nera)
        if isImageAllWhiteOrBlack(outputCIImage) {
            print("⚠️ Output appears to be all white/black with dimension \(dimension), trying next dimension...")
            return nil
        }
        
        // Applica regolazioni colori per migliorare il look LomoChrome
        let adjustedImage = adjustLomoColors(outputCIImage)

        // Applica la funzione softenBandingInSky per ridurre banding nei cieli
        let blurredImage = softenBandingInSky(from: adjustedImage, originalExtent: adjustedImage.extent)
        // Applica grana anni 90
        let analogGrainImage = applyAnalogGrain(blurredImage, intensity: 0.19)
        // Se l'immagine è stata ridimensionata, scala di nuovo alle dimensioni originali
        let finalCIImage: CIImage
        if ciImage.extent.size != originalSize {
            print("🔍 Scaling filtered image back to original dimensions...")
            let scaleX = originalSize.width / ciImage.extent.width
            let scaleY = originalSize.height / ciImage.extent.height
            finalCIImage = analogGrainImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        } else {
            finalCIImage = analogGrainImage
        }
        
        // Render con impostazioni ottimizzate
        return renderFinalImage(from: finalCIImage, with: originalImage)
    }
    
    /// Regolazione colori specifica per LomoChrome92
    private func adjustLomoColors(_ image: CIImage) -> CIImage {
        var processedImage = image
        
        // 1. Regola il contrasto per evitare immagini eccessivamente contrastate
        let contrastFilter = CIFilter(name: "CIColorControls")!
        contrastFilter.setValue(processedImage, forKey: kCIInputImageKey)
        contrastFilter.setValue(0.95, forKey: kCIInputContrastKey) // Leggera riduzione del contrasto
        contrastFilter.setValue(0.01, forKey: kCIInputBrightnessKey) // Leggero aumento luminosità
        contrastFilter.setValue(1.02, forKey: kCIInputSaturationKey) // Leggero aumento saturazione
        
        if let output = contrastFilter.outputImage {
            processedImage = output
        }
        
        return processedImage
    }
    
    /// Verifica se l'immagine è completamente bianca o nera
    private func isImageAllWhiteOrBlack(_ image: CIImage) -> Bool {
        let ciContext = CIContext(options: nil)
        
        // Crea una versione ridotta dell'immagine per il test
        let sampleSize = CGSize(width: 10, height: 10)
        let scaleX = sampleSize.width / image.extent.width
        let scaleY = sampleSize.height / image.extent.height
        let scaledImage = image.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        
        guard let cgImage = ciContext.createCGImage(scaledImage, from: scaledImage.extent) else {
            return false
        }
        
        // Crea bitmap context per analizzare i pixel
        guard let dataProvider = cgImage.dataProvider,
              let pixelData = dataProvider.data,
              let data = CFDataGetBytePtr(pixelData) else {
            return false
        }
        
        let bytesPerPixel = cgImage.bitsPerPixel / 8
        var totalWhitePixels = 0
        var totalDarkPixels = 0
        let pixelCount = Int(sampleSize.width * sampleSize.height)
        
        // Verifica se l'immagine è prevalentemente bianca o nera
        for y in 0..<Int(sampleSize.height) {
            for x in 0..<Int(sampleSize.width) {
                let pixelInfo = ((Int(sampleSize.width) * y) + x) * bytesPerPixel
                
                let r = data[pixelInfo]
                let g = data[pixelInfo + 1]
                let b = data[pixelInfo + 2]
                
                // Considera bianco se tutti i canali sono molto luminosi
                if r > 230 && g > 230 && b > 230 {
                    totalWhitePixels += 1
                }
                
                // Considera nero se tutti i canali sono molto scuri
                if r < 25 && g < 25 && b < 25 {
                    totalDarkPixels += 1
                }
            }
        }
        
        // Se più dell'85% dei pixel è bianco o nero, l'immagine è probabilmente invalida
        let whitePercentage = Double(totalWhitePixels) / Double(pixelCount)
        let blackPercentage = Double(totalDarkPixels) / Double(pixelCount)
        
        return whitePercentage > 0.85 || blackPercentage > 0.85
    }
    
    /// Helper method per il rendering finale con gestione migliorata degli errori
    private func renderFinalImage(from ciImage: CIImage, with originalImage: UIImage) -> UIImage? {
        // Impostazioni di rendering ottimizzate
        let renderingOptions: [CIContextOption: Any] = [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            .workingFormat: CIFormat.RGBAh,
            .highQualityDownsample: true,
            .cacheIntermediates: false,
            .allowLowPower: false
        ]
        
        // Prima prova con hardware rendering
        if let outputCGImage = createCGImage(from: ciImage, with: renderingOptions) {
            print("✅ LomoChrome92 filter successfully applied (hardware rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        // Se il hardware rendering fallisce, prova con software rendering
        print("⚠️ Hardware rendering failed, trying software renderer...")
        var softwareOptions = renderingOptions
        softwareOptions[.useSoftwareRenderer] = true
        
        if let outputCGImage = createCGImage(from: ciImage, with: softwareOptions) {
            print("✅ LomoChrome92 filter successfully applied (software rendering)")
            return UIImage(cgImage: outputCGImage, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
        
        print("❌ Both hardware and software rendering failed")
        return nil
    }
    
    /// Helper per creare CGImage in modo sicuro con gestione degli errori
    private func createCGImage(from ciImage: CIImage, with options: [CIContextOption: Any]) -> CGImage? {
        let context = CIContext(options: options)
        
        do {
            return context.createCGImage(ciImage, from: ciImage.extent)
        } catch {
            print("⚠️ Error creating CGImage: \(error)")
            return nil
        }
    }

    /// Legge e parse il file .cube, estraendo dimensione e dati LUT (Float)
    private func parseCubeFile() -> (dimension: Int, data: Data)? {
        // Trova il file .cube nel bundle
        guard let url = Bundle.main.url(forResource: "LomoChrome92", withExtension: "cube"),
              let content = try? String(contentsOf: url) else {
            return nil
        }
        
        let lines = content.components(separatedBy: .newlines)
        var dimension: Int = 0
        var values: [Float] = []
        
        // Debug: Print some sample lines to verify the file format
        print("🔬 DEBUG: First 5 lines of LomoChrome92 CUBE file:")
        for i in 0..<min(5, lines.count) {
            print("   \(i): \(lines[i])")
        }
        
        for line in lines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            
            // Skip comments and empty lines
            if (trimmedLine.isEmpty || trimmedLine.hasPrefix("#")) {
                continue
            }
            
            // Extract LUT size
            if (trimmedLine.hasPrefix("LUT_3D_SIZE")) {
                let components = trimmedLine.components(separatedBy: .whitespacesAndNewlines)
                if (components.count >= 2 && Int(components[1]) != nil) {
                    dimension = Int(components[1])!
                    print("📊 Parsed LUT dimension: \(dimension)")
                }
                continue
            }
            
            // CORREZIONE: Ignora le linee DOMAIN_MIN e DOMAIN_MAX che possono causare problemi
            if trimmedLine.hasPrefix("DOMAIN_MIN") || trimmedLine.hasPrefix("DOMAIN_MAX") {
                continue
            }
            
            // Parse RGB triplets (values between 0-1)
            let components = trimmedLine.components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
            
            if components.count >= 3,
               let r = Float(components[0]),
               let g = Float(components[1]),
               let b = Float(components[2]) {
                
                // CORREZIONE: Assicurarsi che i valori siano nell'intervallo 0-1
                let safeR = max(0.0, min(1.0, r))
                let safeG = max(0.0, min(1.0, g))
                let safeB = max(0.0, min(1.0, b))
                
                values.append(contentsOf: [safeR, safeG, safeB, 1.0]) // RGBA with alpha=1
            }
        }
        
        // Check if we have the expected number of values
        let expectedCount = dimension * dimension * dimension * 4
        if (values.count == expectedCount) {
            let data = Data(bytes: values, count: values.count * MemoryLayout<Float>.size)
            print("✅ Parsed \(values.count/4) RGB triplets (expected \(expectedCount/4))")
            // Debug: Print min/max range to check if values are reasonable
            let minVal = values.min() ?? 0
            let maxVal = values.max() ?? 1
            print("   ‣ Value range: \(minVal) to \(maxVal)")
            return (dimension, data)
        } else if (!values.isEmpty) {
            print("⚠️ Incorrect number of values in CUBE file: expected \(expectedCount), got \(values.count)")
            
            // CORREZIONE: Se abbiamo troppi valori, tronchiamo; se ne abbiamo troppo pochi, usiamo un fallback
            if values.count > expectedCount && dimension > 0 {
                print("⚠️ Truncating excess values to fit expected dimension")
                let truncatedValues = Array(values.prefix(expectedCount))
                let data = Data(bytes: truncatedValues, count: truncatedValues.count * MemoryLayout<Float>.size)
                return (dimension, data)
            } else if dimension > 0 {
                // CORREZIONE: Usa un filtro di fallback quando la struttura dei dati non corrisponde
                print("⚠️ Insufficient data points, using fallback approach")
                return nil
            }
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
    
    /// Applica un blur selettivo solo alle zone uniformi per ridurre banding nei cieli
    private func softenBandingInSky(from image: CIImage, originalExtent: CGRect) -> CIImage {
        // 1. Blur più marcato solo sulle aree piatte
        let blurFilter = CIFilter(name: "CIGaussianBlur")!
        blurFilter.setValue(image, forKey: kCIInputImageKey)
        blurFilter.setValue(1.5, forKey: kCIInputRadiusKey)
        guard let blurredImage = blurFilter.outputImage?.cropped(to: originalExtent) else { return image } 

        // 2. Edge detection
        let edges = CIFilter(name: "CIEdges")!
        edges.setValue(image, forKey: kCIInputImageKey)
        edges.setValue(5.0, forKey: "inputIntensity")
        guard let edgeMask = edges.outputImage?.cropped(to: originalExtent) else { return blurredImage }

        // 3. Inverti la maschera
        let invert = CIFilter(name: "CIColorInvert")!
        invert.setValue(edgeMask, forKey: kCIInputImageKey)
        guard let invertedMask = invert.outputImage?.cropped(to: originalExtent) else { return blurredImage }

        // 4. Sfumatura maschera
        let maskBlur = CIFilter(name: "CIGaussianBlur")!
        maskBlur.setValue(invertedMask, forKey: kCIInputImageKey)
        maskBlur.setValue(3.0, forKey: kCIInputRadiusKey)
        guard let softMask = maskBlur.outputImage?.cropped(to: originalExtent) else { return blurredImage }

        // 5. Blend
        let blend = CIFilter(name: "CIBlendWithMask")!
        blend.setValue(blurredImage, forKey: kCIInputImageKey)
        blend.setValue(image, forKey: kCIInputBackgroundImageKey)
        blend.setValue(softMask, forKey: kCIInputMaskImageKey)
        guard let result = blend.outputImage?.cropped(to: originalExtent) else { return blurredImage }

        return result
    }
    
    /// Applica una grana analogica "anni 90" all'immagine finale (anti-banding)
    private func applyAnalogGrain(_ image: CIImage, intensity: Float = 0.19) -> CIImage {
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage?.cropped(to: image.extent) else {
            return image
        }
        // Rendi la grana bianco/nera e più contrastata
        let grayNoiseFilter = CIFilter(name: "CIColorControls")!
        grayNoiseFilter.setValue(noise, forKey: kCIInputImageKey)
        grayNoiseFilter.setValue(0, forKey: kCIInputSaturationKey)
        grayNoiseFilter.setValue(1.8, forKey: kCIInputContrastKey)
        grayNoiseFilter.setValue(0, forKey: kCIInputBrightnessKey)
        guard let grainMap = grayNoiseFilter.outputImage?.cropped(to: image.extent) else {
            return image
        }

        // Blending diretto in softlight: effetto pellicola
        let blend = CIFilter(name: "CISoftLightBlendMode")!
        blend.setValue(image, forKey: kCIInputBackgroundImageKey)
        blend.setValue(grainMap, forKey: kCIInputImageKey)
        guard let softLightResult = blend.outputImage?.cropped(to: image.extent) else {
            return image
        }

        // Ulteriore blending, mixa tra originale e grana
        return image.applyingFilter("CIBlendWithAlphaMask", parameters: [
            kCIInputBackgroundImageKey: softLightResult,
            kCIInputMaskImageKey: grainMap.applyingFilter("CIColorControls", parameters: [
                kCIInputBrightnessKey: NSNumber(value: Double(intensity) - 0.08),
                kCIInputContrastKey: NSNumber(value: 1.3)
            ])
        ])
    }

    /// Simula il look LomoChrome92 direttamente con filtri Core Image (senza LUT)
    func simulateLomoChrome92(image: CIImage) -> CIImage {
        var result = image
        
        // 1. Leggera dominante magenta/verde (simula la palette Lomo)
        if let colorMatrix = CIFilter(name: "CIColorMatrix") {
            colorMatrix.setValue(result, forKey: kCIInputImageKey)
            colorMatrix.setValue(CIVector(x: 1.08, y: 0.04, z: 0, w: 0), forKey: "inputRVector")
            colorMatrix.setValue(CIVector(x: 0.01, y: 1.03, z: 0.03, w: 0), forKey: "inputGVector")
            colorMatrix.setValue(CIVector(x: 0.00, y: 0.06, z: 0.97, w: 0), forKey: "inputBVector")
            colorMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
            if let filtered = colorMatrix.outputImage {
                result = filtered
            }
        }

        // 2. Leggero grading nelle luci/ombre
        if let highlightsShadow = CIFilter(name: "CIHighlightShadowAdjust") {
            highlightsShadow.setValue(result, forKey: kCIInputImageKey)
            highlightsShadow.setValue(0.25, forKey: "inputHighlightAmount")
            highlightsShadow.setValue(0.10, forKey: "inputShadowAmount")
            if let filtered = highlightsShadow.outputImage {
                result = filtered
            }
        }

        // 3. Saturazione, contrasto e luminosità
        if let colorControls = CIFilter(name: "CIColorControls") {
            colorControls.setValue(result, forKey: kCIInputImageKey)
            colorControls.setValue(1.08, forKey: kCIInputSaturationKey)
            colorControls.setValue(0.95, forKey: kCIInputContrastKey)
            colorControls.setValue(0.02, forKey: kCIInputBrightnessKey)
            if let filtered = colorControls.outputImage {
                result = filtered
            }
        }

        // 4. (Facoltativo) Curva S morbida
        if let toneCurve = CIFilter(name: "CIToneCurve") {
            toneCurve.setValue(result, forKey: kCIInputImageKey)
            toneCurve.setValue(CIVector(x: 0, y: 0), forKey: "inputPoint0")
            toneCurve.setValue(CIVector(x: 0.25, y: 0.18), forKey: "inputPoint1")
            toneCurve.setValue(CIVector(x: 0.5, y: 0.52), forKey: "inputPoint2")
            toneCurve.setValue(CIVector(x: 0.75, y: 0.81), forKey: "inputPoint3")
            toneCurve.setValue(CIVector(x: 1, y: 1), forKey: "inputPoint4")
            if let filtered = toneCurve.outputImage {
                result = filtered
            }
        }
        
        // 5. Aggiungi la grana "anni 90"
        result = applyAnalogGrain(result, intensity: 0.18)
        
        // 6. (Facoltativo) Vignettatura vintage
        if let vignette = CIFilter(name: "CIVignette") {
            vignette.setValue(result, forKey: kCIInputImageKey)
            vignette.setValue(0.8, forKey: kCIInputIntensityKey)
            vignette.setValue(2.5, forKey: kCIInputRadiusKey)
            if let filtered = vignette.outputImage {
                result = filtered
            }
        }
        
        return result
    }

    /// Simulazione avanzata del look LomoChrome92 in stile Lightroom (senza LUT)
    func simulateLomoChrome92Accurate(image: CIImage) -> CIImage {
        var result = image

        // 1. Dominante ciano/viola nei blu e magenta sulle ombre
        if let colorMatrix = CIFilter(name: "CIColorMatrix") {
            colorMatrix.setValue(result, forKey: kCIInputImageKey)
            colorMatrix.setValue(CIVector(x: 1.02, y: 0.04, z: 0.06, w: 0), forKey: "inputRVector")
            colorMatrix.setValue(CIVector(x: -0.03, y: 1.08, z: 0.07, w: 0), forKey: "inputGVector")
            colorMatrix.setValue(CIVector(x: 0.05, y: 0.12, z: 1.12, w: 0), forKey: "inputBVector")
            colorMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
            if let filtered = colorMatrix.outputImage {
                result = filtered
            }
        }

        // 2. Color grading ombre/mid/luci
        if let colorControls = CIFilter(name: "CIColorControls") {
            colorControls.setValue(result, forKey: kCIInputImageKey)
            colorControls.setValue(1.13, forKey: kCIInputSaturationKey)
            colorControls.setValue(0.95, forKey: kCIInputContrastKey)
            colorControls.setValue(0.04, forKey: kCIInputBrightnessKey)
            if let filtered = colorControls.outputImage {
                result = filtered
            }
        }

        // 3. CORREZIONE: Usa CITemperatureAndTint invece di CIColorBalance
        if let temperatureFilter = CIFilter(name: "CITemperatureAndTint") {
            temperatureFilter.setValue(result, forKey: kCIInputImageKey)
            temperatureFilter.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            temperatureFilter.setValue(CIVector(x: 6200, y: 150), forKey: "inputTargetNeutral") // Più caldo e magenta
            if let filtered = temperatureFilter.outputImage {
                result = filtered
            }
        }

        // 4. Grading aggiuntivo per le ombre con una seconda matrice colore
        if let shadowMatrix = CIFilter(name: "CIColorMatrix") {
            shadowMatrix.setValue(result, forKey: kCIInputImageKey)
            shadowMatrix.setValue(CIVector(x: 0.98, y: 0.02, z: 0.04, w: 0), forKey: "inputRVector")
            shadowMatrix.setValue(CIVector(x: 0.01, y: 1.02, z: 0.06, w: 0), forKey: "inputGVector")
            shadowMatrix.setValue(CIVector(x: 0.03, y: 0.08, z: 1.05, w: 0), forKey: "inputBVector")
            shadowMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
            shadowMatrix.setValue(CIVector(x: 0.02, y: 0.01, z: 0.03, w: 0), forKey: "inputBiasVector") // Bias per le ombre
            if let filtered = shadowMatrix.outputImage {
                result = filtered
            }
        }

        // 5. Curva S leggera filmica
        if let toneCurve = CIFilter(name: "CIToneCurve") {
            toneCurve.setValue(result, forKey: kCIInputImageKey)
            toneCurve.setValue(CIVector(x: 0, y: 0.01), forKey: "inputPoint0")
            toneCurve.setValue(CIVector(x: 0.24, y: 0.19), forKey: "inputPoint1")
            toneCurve.setValue(CIVector(x: 0.51, y: 0.56), forKey: "inputPoint2")
            toneCurve.setValue(CIVector(x: 0.77, y: 0.83), forKey: "inputPoint3")
            toneCurve.setValue(CIVector(x: 1, y: 0.98), forKey: "inputPoint4")
            if let filtered = toneCurve.outputImage {
                result = filtered
            }
        }

        // 6. Grana vintage
        result = applyAnalogGrain(result, intensity: 0.18)

        // 7. Vignetta morbida
        if let vignette = CIFilter(name: "CIVignette") {
            vignette.setValue(result, forKey: kCIInputImageKey)
            vignette.setValue(0.9, forKey: kCIInputIntensityKey)
            vignette.setValue(2.6, forKey: kCIInputRadiusKey)
            if let filtered = vignette.outputImage {
                result = filtered
            }
        }

        return result
    }
}