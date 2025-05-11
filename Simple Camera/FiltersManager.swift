import UIKit
import CoreImage

class FiltersManager {
    
    // Singleton per accesso condiviso
    static let shared = FiltersManager()
    
    // Elenco di tutti i filtri disponibili - corretto con i nomi esatti dei file XMP
    let availableFilters = [
        "Nessun filtro",
        "KodakPortra400",
        "KodakPortra800",
        "KodakGold200",
        "Kodak Sunset",
        "Kodak Ektar",
        "CineStill400D", 
        "CineStill800T", 
        "CineStill800T2",
        "Fuji Superia 400 Base",
        "Fuji Superia 400 Color",
        "LomoChrome 92",
        "LomoChrome Metropolis",
        "LomoChrome MetropolisCold",
        "Ilford HP5",
        "Ilford OrthoPlus",
        "Ilford SFX200",
        "Film Base Preset"
    ]
    
    // Abbreviazioni per i nomi dei filtri
    let filterAbbreviations: [String: String] = [
        "Nessun filtro": "Originale",
        "KodakPortra400": "P400",
        "KodakPortra800": "P800",
        "KodakGold200": "GOLD",
        "Kodak Sunset": "SUNSET",
        "Kodak Ektar": "EKTAR",
        "CineStill400D": "CS400D",
        "CineStill800T": "CS800T",
        "CineStill800T2": "CS800T2",
        "Fuji Superia 400 Base": "SUP400",
        "Fuji Superia 400 Color": "SUP400C",
        "LomoChrome 92": "LOMO92",
        "LomoChrome Metropolis": "METRO",
        "LomoChrome MetropolisCold": "METROC",
        "Ilford HP5": "HP5",
        "Ilford OrthoPlus": "ORTHO+",
        "Ilford SFX200": "SFX200",
        "Film Base Preset": "FILM"
    ]
    
    // MARK: - Generazione anteprime dei filtri
    
    func generateFilterPreviews(for image: UIImage) -> [UIImage] {
        var previews: [UIImage] = []
        
        // Prima anteprima: immagine originale (nessun filtro)
        previews.append(image)
        
        // Genera anteprima per ogni filtro disponibile (tranne "Nessun filtro")
        for filterName in availableFilters.dropFirst() {
            // Log di debug prima di cercare il file
            print("🔍 Generazione anteprima per filtro: \(filterName)")
            
            if let xmpURL = Bundle.main.url(forResource: filterName, withExtension: "xmp") {
                print("✅ File XMP trovato: \(xmpURL.lastPathComponent)")
                
                if let edits = parseXMP(from: xmpURL),
                   let filteredImage = applyXMPEdits(edits, to: image) {
                    previews.append(filteredImage)
                    print("✅ Anteprima generata con successo per \(filterName)")
                } else {
                    // Se c'è un errore, usa l'immagine originale come fallback e mostra errore
                    previews.append(image)
                    print("❌ Errore nel generare l'anteprima per il filtro: \(filterName) - XMP caricato ma applicazione fallita")
                }
            } else {
                // File XMP non trovato
                previews.append(image)
                print("❌ File XMP non trovato per filtro: \(filterName)")
            }
        }
        
        return previews
    }
    
    // MARK: - Applicazione filtri
    
    func applyXMPEdits(_ edits: LightroomEdit, to image: UIImage) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { 
            print("❌ Impossibile creare CIImage dall'immagine")
            return nil 
        }
        
        // Applica tutte le modifiche all'immagine
        if let processedCIImage = applyEditsToCIImage(edits, ciImage: ciImage) {
            let context = CIContext()
            if let cgImage = context.createCGImage(processedCIImage, from: processedCIImage.extent) {
                return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
            } else {
                print("❌ Impossibile creare CGImage dall'immagine processata")
            }
        } else {
            print("❌ applyEditsToCIImage ha restituito nil")
        }
        
        return nil
    }
    
    // MARK: - Processamento XMP
    
    func parseXMP(from url: URL) -> LightroomEdit? {
        do {
            let xmpData = try Data(contentsOf: url)
            guard let xmpString = String(data: xmpData, encoding: .utf8) else {
                print("❌ Impossibile leggere il contenuto del file XMP come stringa")
                return nil
            }
            
            // Check per i filtri in bianco e nero (necessitano di trattamento speciale)
            let isMonochrome: Bool
            let filterName = url.deletingPathExtension().lastPathComponent
            if ["Ilford HP5", "Ilford OrthoPlus", "Ilford SFX200"].contains(filterName) {
                isMonochrome = true
                print("🔄 Rilevato filtro monocromatico: \(filterName)")
            } else {
                isMonochrome = false
            }
            
            // Parametri di base
            let exposure = extractValue(from: xmpString, key: "crs:Exposure2012") ?? 
                           extractValue(from: xmpString, key: "crs:Exposure") ?? 0.0
            let contrast = extractValue(from: xmpString, key: "crs:Contrast2012") ?? 
                          extractValue(from: xmpString, key: "crs:Contrast") ?? 0.0
            let highlights = extractValue(from: xmpString, key: "crs:Highlights2012") ?? 0.0
            let shadows = extractValue(from: xmpString, key: "crs:Shadows2012") ?? 0.0
            let whites = extractValue(from: xmpString, key: "crs:Whites2012") ?? 0.0
            let blacks = extractValue(from: xmpString, key: "crs:Blacks2012") ?? 0.0
            let clarity = extractValue(from: xmpString, key: "crs:Clarity2012") ?? 
                        extractValue(from: xmpString, key: "crs:Clarity") ?? 0.0
            let vibrance = extractValue(from: xmpString, key: "crs:Vibrance") ?? 0.0
            let saturation = extractValue(from: xmpString, key: "crs:Saturation") ?? 0.0
            let texture = extractValue(from: xmpString, key: "crs:Texture") ?? 0.0
            let dehaze = extractValue(from: xmpString, key: "crs:Dehaze") ?? 0.0
            
            // Temperature e tinta
            let temperature = extractValue(from: xmpString, key: "crs:Temperature") ?? 0.0
            let tint = extractValue(from: xmpString, key: "crs:Tint") ?? 0.0
            
            // Grana
            let grainAmount = extractValue(from: xmpString, key: "crs:GrainAmount") ?? 0.0
            let grainSize = extractValue(from: xmpString, key: "crs:GrainSize") ?? 25.0
            let grainFrequency = extractValue(from: xmpString, key: "crs:GrainFrequency") ?? 50.0
            
            // Black-and-white mix details (using GrayMixer keys)
            var bwMix: BlackAndWhiteMix? = nil
            let bwRed = extractValue(from: xmpString, key: "crs:GrayMixerRed")
            let bwOrange = extractValue(from: xmpString, key: "crs:GrayMixerOrange")
            let bwYellow = extractValue(from: xmpString, key: "crs:GrayMixerYellow")
            let bwGreen = extractValue(from: xmpString, key: "crs:GrayMixerGreen")
            let bwAqua = extractValue(from: xmpString, key: "crs:GrayMixerAqua")
            let bwBlue = extractValue(from: xmpString, key: "crs:GrayMixerBlue")
            let bwPurple = extractValue(from: xmpString, key: "crs:GrayMixerPurple")
            let bwMagenta = extractValue(from: xmpString, key: "crs:GrayMixerMagenta")
            
            // Se è un filtro in bianco e nero o almeno uno dei mixer è presente
            if isMonochrome || [bwRed, bwOrange, bwYellow, bwGreen, bwAqua, bwBlue, bwPurple, bwMagenta].contains(where: { $0 != nil }) {
                bwMix = BlackAndWhiteMix(
                    red: bwRed ?? 0.0,
                    orange: bwOrange ?? 0.0,
                    yellow: bwYellow ?? 0.0,
                    green: bwGreen ?? 0.0,
                    aqua: bwAqua ?? 0.0,
                    blue: bwBlue ?? 0.0,
                    purple: bwPurple ?? 0.0,
                    magenta: bwMagenta ?? 0.0
                )
                print("🔍 Impostazioni B&W mix: Red=\(bwRed ?? 0.0), Green=\(bwGreen ?? 0.0), Blue=\(bwBlue ?? 0.0)")
            }
            
            // Altamente prioritari per i filtri Ilford
            let shadowTint = extractValue(from: xmpString, key: "crs:ShadowTint") ?? 0.0
            
            // Log dei parametri principali per debug
            print("""
            📊 Parametri XMP estratti per \(url.lastPathComponent):
            - Exposure: \(exposure)
            - Contrast: \(contrast)
            - Highlights: \(highlights)
            - Shadows: \(shadows)
            - Whites: \(whites)
            - Blacks: \(blacks)
            - Clarity: \(clarity)
            - Vibrance: \(vibrance)
            - Saturation: \(saturation)
            - Temperature: \(temperature)
            - Tint: \(tint)
            - Grain: \(grainAmount) (\(grainSize), \(grainFrequency))
            - Is B&W: \(isMonochrome)
            """)
            
            // Costruisci e restituisci l'oggetto LightroomEdit
            return LightroomEdit(
                exposure: exposure,
                contrast: contrast,
                highlights: highlights,
                shadows: shadows,
                whites: whites,
                blacks: blacks,
                texture: texture,
                clarity: clarity,
                dehaze: dehaze,
                vibrance: vibrance,
                saturation: saturation,
                temperature: temperature,
                tint: tint,
                grainAmount: grainAmount,
                grainSize: grainSize,
                grainFrequency: grainFrequency,
                shadowTint: shadowTint,
                bwMix: bwMix,
                isMonochrome: isMonochrome
            )
        } catch {
            print("❌ Errore nel parsing del file XMP: \(error)")
            return nil
        }
    }
    
    // MARK: - Applicazione Filtro
    
    func applyEditsToCIImage(_ edits: LightroomEdit, ciImage: CIImage, currentXMP: String? = nil) -> CIImage? {
        var processedImage = ciImage
        
        // Debug info
        print("🖌️ Applico filtro" + (currentXMP != nil ? " \(currentXMP!)" : ""))
        
        // 1. Controlla se è un filtro in bianco e nero ed eventualmente applica la conversione B&W subito
        if edits.isMonochrome || ["Ilford HP5", "Ilford OrthoPlus", "Ilford SFX200"].contains(currentXMP ?? "") {
            print("◼️ Applicazione conversione in bianco e nero...")
            
            // Forza conversione a bianco e nero con saturazione zero
            let bwFilter = CIFilter(name: "CIColorControls")!
            bwFilter.setValue(processedImage, forKey: kCIInputImageKey)
            bwFilter.setValue(0.0, forKey: kCIInputSaturationKey) // 0.0 = completamente B&N
            
            if let bwOutput = bwFilter.outputImage {
                processedImage = bwOutput
                print("✅ Conversione B&W completata")
            } else {
                print("❌ Errore nella conversione B&W")
            }
            
            // Applica il BW Mixer se presente
            if let bwMix = edits.bwMix {
                print("🔄 Applicazione B&W mixer...")
                
                // Usa un approccio più sofisticato con matrice colori
                let redValue = CGFloat(1.0 + bwMix.red / 100.0)
                let greenValue = CGFloat(1.0 + bwMix.green / 100.0)
                let blueValue = CGFloat(1.0 + bwMix.blue / 100.0)
                
                let matrixFilter = CIFilter(name: "CIColorMatrix")!
                matrixFilter.setValue(processedImage, forKey: kCIInputImageKey)
                matrixFilter.setValue(CIVector(x: redValue, y: 0, z: 0, w: 0), forKey: "inputRVector")
                matrixFilter.setValue(CIVector(x: 0, y: greenValue, z: 0, w: 0), forKey: "inputGVector")
                matrixFilter.setValue(CIVector(x: 0, y: 0, z: blueValue, w: 0), forKey: "inputBVector")
                matrixFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector") // Mantiene alpha
                
                if let matrixOutput = matrixFilter.outputImage {
                    processedImage = matrixOutput
                    print("✅ B&W mixer applicato con successo")
                }
            }
        }
        
        // 2. Applica le regolazioni base del colore (per filtri colorati)
        if !edits.isMonochrome && (edits.temperature != 0 || edits.tint != 0) {
            print("🌡️ Applico temperatura (\(edits.temperature)) e tinta (\(edits.tint))...")
            let filter = CIFilter(name: "CITemperatureAndTint")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            
            let temperatureVector = CIVector(x: CGFloat(6500 + edits.temperature * 50), y: CGFloat(edits.tint))
            filter.setValue(temperatureVector, forKey: "inputTargetNeutral")
            filter.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            
            if let output = filter.outputImage {
                processedImage = output
                print("✅ Temperatura e tinta applicate")
            }
        }
        
        // 3. Applica il resto dei parametri in sequenza
        
        // Esposizione
        if edits.exposure != 0 {
            print("☀️ Applico esposizione (\(edits.exposure))...")
            let filter = CIFilter(name: "CIExposureAdjust")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(edits.exposure, forKey: kCIInputEVKey)
            if let output = filter.outputImage {
                processedImage = output
                print("✅ Esposizione applicata")
            }
        }
        
        // Contrasto
        if edits.contrast != 0 {
            print("⚖️ Applico contrasto (\(edits.contrast))...")
            let filter = CIFilter(name: "CIColorControls")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            // Contrast in Lightroom -100 to +100, scale to 0.5 to 1.5
            let contrastValue = 1.0 + (edits.contrast / 100.0)
            filter.setValue(contrastValue, forKey: kCIInputContrastKey)
            if let output = filter.outputImage {
                processedImage = output
                print("✅ Contrasto applicato")
            }
        }
        
        // Highlights and shadows (simulazione con HighlightShadowAdjust)
        if edits.highlights != 0 || edits.shadows != 0 {
            print("🔆 Applico alte luci (\(edits.highlights)) e ombre (\(edits.shadows))...")
            let filter = CIFilter(name: "CIHighlightShadowAdjust")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            
            // Map from Lightroom values to Core Image
            let highlightValue = 1.0 - (edits.highlights / 100.0) * 0.5 // 0.5-1.5 range
            let shadowValue = 0.5 + (edits.shadows / 100.0) * 0.5 // 0-1 range
            
            filter.setValue(highlightValue, forKey: "inputHighlightAmount")
            filter.setValue(shadowValue, forKey: "inputShadowAmount")
            
            if let output = filter.outputImage {
                processedImage = output
                print("✅ Alte luci e ombre applicate")
            }
        }
        
        // Vibrance e Saturation (se non è B&W)
        if !edits.isMonochrome && (edits.vibrance != 0 || edits.saturation != 0) {
            if edits.vibrance != 0 {
                print("🎨 Applico vibrance (\(edits.vibrance))...")
                let filter = CIFilter(name: "CIVibrance")!
                filter.setValue(processedImage, forKey: kCIInputImageKey)
                filter.setValue(edits.vibrance / 100.0, forKey: kCIInputAmountKey)
                if let output = filter.outputImage {
                    processedImage = output
                }
            }
            
            if edits.saturation != 0 {
                print("🌈 Applico saturazione (\(edits.saturation))...")
                let filter = CIFilter(name: "CIColorControls")!
                filter.setValue(processedImage, forKey: kCIInputImageKey)
                // Saturation in Lightroom -100 to +100, scale to 0 to 2
                let saturationValue = 1.0 + (edits.saturation / 100.0)
                filter.setValue(saturationValue, forKey: kCIInputSaturationKey)
                if let output = filter.outputImage {
                    processedImage = output
                }
            }
            
            print("✅ Vibrance e saturazione applicate")
        }
        
        // Clarity e texture (simulazione con UnsharpMask)
        if edits.clarity != 0 {
            print("👓 Applico clarity (\(edits.clarity))...")
            processedImage = applyUnsharpMask(to: processedImage, radius: 20.0, intensity: edits.clarity / 100.0)
        }
        
        if edits.texture != 0 {
            print("🧵 Applico texture (\(edits.texture))...")
            processedImage = applyUnsharpMask(to: processedImage, radius: 5.0, intensity: edits.texture / 100.0)
        }
        
        // Applica grain solo se specificato ed è un valore positivo
        if edits.grainAmount > 0 {
            print("📎 Applico grana (amount: \(edits.grainAmount), size: \(edits.grainSize))...")
            processedImage = applyGrain(to: processedImage, 
                                      amount: edits.grainAmount / 100.0, 
                                      size: edits.grainSize / 50.0, 
                                      frequency: edits.grainFrequency / 50.0)
            print("✅ Grana applicata")
        }
        
        print("✅ Applicazione filtro completata")
        return processedImage
    }
    
    // MARK: - Helper Methods
    
    // Helper per estrarre valori da XMP
    func extractValue(from xmpString: String, key: String) -> Double? {
        let pattern = "\(key)=\"([^\"]+)\""
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(xmpString.startIndex..<xmpString.endIndex, in: xmpString)
        if let match = regex.firstMatch(in: xmpString, options: [], range: range),
           let valueRange = Range(match.range(at: 1), in: xmpString) {
            let valueString = String(xmpString[valueRange])
            
            // Gestione dei prefissi + e -
            if valueString.hasPrefix("+") {
                return Double(valueString.dropFirst())
            } else {
                return Double(valueString)
            }
        }
        return nil
    }
    
    // Helper per estrarre punti della curva di tono
    func extractToneCurveSequence(from xmpString: String, key: String) -> [CGPoint]? {
        let startTag = "<\(key)>\n    <rdf:Seq>"
        let endTag = "</rdf:Seq>"
        
        guard let startRange = xmpString.range(of: startTag),
              let endRange = xmpString.range(of: endTag, range: startRange.upperBound..<xmpString.endIndex) else {
            return nil
        }
        
        let contentRange = startRange.upperBound..<endRange.lowerBound
        let content = xmpString[contentRange]
        
        // Parse each line of the sequence
        var points: [CGPoint] = []
        let lines = content.split(separator: "\n")
        
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("<rdf:li>") && trimmed.hasSuffix("</rdf:li>") {
                // Extract point data
                let pointData = trimmed.dropFirst("<rdf:li>".count).dropLast("</rdf:li>".count).trimmingCharacters(in: .whitespacesAndNewlines)
                let components = pointData.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                
                if components.count == 2,
                   let x = Double(components[0]),
                   let y = Double(components[1]) {
                    points.append(CGPoint(x: x, y: y))
                }
            }
        }
        
        return points.isEmpty ? nil : points
    }
    
    // Applica unsharpmask per simulare clarity/texture
    func applyUnsharpMask(to image: CIImage, radius: Double, intensity: Double) -> CIImage {
        guard let filter = CIFilter(name: "CIUnsharpMask") else { return image }
        
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        filter.setValue(intensity, forKey: kCIInputIntensityKey)
        
        return filter.outputImage ?? image
    }
    
    // Applica dehaze (simulazione)
    func applyDehaze(to image: CIImage, amount: Double) -> CIImage {
        guard let filter = CIFilter(name: "CIColorControls") else { return image }
        
        filter.setValue(image, forKey: kCIInputImageKey)
        
        // Dehaze è una combinazione di contrasto e luminosità
        let contrastAmount = 1.0 + (amount * 0.5)  // Aumenta il contrasto
        filter.setValue(contrastAmount, forKey: kCIInputContrastKey)
        
        // Aumenta anche la saturazione leggermente per simulare l'effetto dehaze
        let saturationAmount = 1.0 + (amount * 0.2)
        filter.setValue(saturationAmount, forKey: kCIInputSaturationKey)
        
        return filter.outputImage ?? image
    }
    
    // Applica HSL adjustments
    func applyHSLAdjustments(to image: CIImage, hslAdjustments: HSLAdjustments) -> CIImage {
        // Questa è una simulazione approssimativa delle regolazioni HSL
        // Per un'implementazione completa, servirebbe un filtro personalizzato
        
        var processedImage = image
        
        // Applica regolazioni base di colore
        if let filter = CIFilter(name: "CIHueAdjust") {
            // Utilizziamo una media ponderata degli aggiustamenti di tonalità
            let avgHueShift = (
                hslAdjustments.hue.red +
                hslAdjustments.hue.orange +
                hslAdjustments.hue.yellow +
                hslAdjustments.hue.green +
                hslAdjustments.hue.aqua +
                hslAdjustments.hue.blue +
                hslAdjustments.hue.purple +
                hslAdjustments.hue.magenta
            ) / 8.0 * 0.02 // Scala il valore per approssimare i gradi di rotazione
            
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(avgHueShift, forKey: kCIInputAngleKey)
            
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // Applica regolazioni di saturazione
        if let filter = CIFilter(name: "CIColorControls") {
            // Media ponderata delle regolazioni di saturazione
            let avgSaturationShift = (
                hslAdjustments.saturation.red +
                hslAdjustments.saturation.orange +
                hslAdjustments.saturation.yellow +
                hslAdjustments.saturation.green +
                hslAdjustments.saturation.aqua +
                hslAdjustments.saturation.blue +
                hslAdjustments.saturation.purple +
                hslAdjustments.saturation.magenta
            ) / 8.0 / 100.0 // Scala per ottenere un valore tra -1 e 1
            
            let saturationValue = 1.0 + avgSaturationShift
            
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(max(0, min(2, saturationValue)), forKey: kCIInputSaturationKey)
            
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // Applica regolazioni di luminanza
        if let filter = CIFilter(name: "CIColorControls") {
            // Media ponderata delle regolazioni di luminosità
            let avgBrightnessShift = (
                hslAdjustments.luminance.red +
                hslAdjustments.luminance.orange +
                hslAdjustments.luminance.yellow +
                hslAdjustments.luminance.green +
                hslAdjustments.luminance.aqua +
                hslAdjustments.luminance.blue +
                hslAdjustments.luminance.purple +
                hslAdjustments.luminance.magenta
            ) / 8.0 / 100.0 // Scala per ottenere un valore tra -1 e 1
            
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(avgBrightnessShift, forKey: kCIInputBrightnessKey)
            
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        return processedImage
    }
    
    // Applica split toning
    func applySplitToning(to image: CIImage, splitToning: SplitToning) -> CIImage {
        // Convertiamo hue a valori 0-1 per CoreImage (Lightroom usa 0-360)
        let shadowHue = splitToning.shadowHue / 360.0
        let highlightHue = splitToning.highlightHue / 360.0
        
        // Convertiamo saturation a valori 0-1 per CoreImage
        let shadowSat = splitToning.shadowSaturation / 100.0
        let highlightSat = splitToning.highlightSaturation / 100.0
        
        // Convertiamo balance a valori -1 to 1
        let balance = splitToning.balance / 100.0
        
        // Utilizziamo filtri CIColorCube o custom per simulare split toning
        // Questa è una simulazione semplificata
        let filter = CIFilter(name: "CIColorControls")!
        filter.setValue(image, forKey: kCIInputImageKey)
        
        // Simuliamo l'effetto regolando saturazione globale
        let avgSaturation = (shadowSat + highlightSat) / 2.0
        filter.setValue(1.0 + avgSaturation / 5.0, forKey: kCIInputSaturationKey)
        
        guard let satAdjusted = filter.outputImage else { return image }
        
        // Simuliamo l'effetto tonale con una leggera modifica della tonalità
        let hueFilter = CIFilter(name: "CIHueAdjust")!
        hueFilter.setValue(satAdjusted, forKey: kCIInputImageKey)
        
        // Utilizziamo una media ponderata delle tonalità in base al bilanciamento
        let balanceValue = (balance + 1.0) / 2.0 // Converto da -1..1 a 0..1
        let weightedHue = (highlightHue * balanceValue + shadowHue * (1.0 - balanceValue)) 
        let hueShift = (weightedHue - 0.5) * 0.2 // Riduciamo l'intensità dell'effetto
        
        hueFilter.setValue(hueShift, forKey: kCIInputAngleKey)
        
        return hueFilter.outputImage ?? image
    }
    
    // Applica color grading
    func applyColorGrading(to image: CIImage, colorGrading: ColorGrading) -> CIImage {
        var processedImage = image
        
        // Applica global adjustments
        if colorGrading.globalSat > 0 || colorGrading.globalLum != 0 {
            let filter = CIFilter(name: "CIColorControls")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            
            // Saturation
            if colorGrading.globalSat > 0 {
                filter.setValue(1.0 + colorGrading.globalSat / 100.0, forKey: kCIInputSaturationKey)
            }
            
            // Luminosity
            if colorGrading.globalLum != 0 {
                filter.setValue(colorGrading.globalLum / 100.0, forKey: kCIInputBrightnessKey)
            }
            
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // Global Hue
        if colorGrading.globalHue != 0 {
            let filter = CIFilter(name: "CIHueAdjust")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            
            // Convert from 0-360 to radians
            let angle = colorGrading.globalHue / 360.0 * 2.0 * Double.pi
            filter.setValue(angle, forKey: kCIInputAngleKey)
            
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        return processedImage
    }
    
    // Applica regolazioni RGB
    func applyRGBAdjustments(to image: CIImage, redHue: Double, redSaturation: Double, 
                           greenHue: Double, greenSaturation: Double, 
                           blueHue: Double, blueSaturation: Double) -> CIImage {
        var processedImage = image
        
        // Questa è una simulazione semplificata delle regolazioni RGB
        // Applica prima le modifiche di hue
        if redHue != 0 || greenHue != 0 || blueHue != 0 {
            // La media delle modifiche di hue per i tre canali
            let avgHueShift = (redHue + greenHue + blueHue) / 3.0
            
            let filter = CIFilter(name: "CIHueAdjust")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(avgHueShift * 0.01, forKey: kCIInputAngleKey)
            
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // Applica poi le modifiche di saturazione
        if redSaturation != 0 || greenSaturation != 0 || blueSaturation != 0 {
            // La media delle modifiche di saturazione per i tre canali
            let avgSatShift = (redSaturation + greenSaturation + blueSaturation) / 3.0
            
            let filter = CIFilter(name: "CIColorControls")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(1.0 + avgSatShift / 100.0, forKey: kCIInputSaturationKey)
            
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        return processedImage
    }
    
    // Applica tone curve
    func applyToneCurve(to image: CIImage, points: [CGPoint]) -> CIImage {
        // Creiamo una curva tonale a partire dai punti forniti
        let filter = CIFilter(name: "CIToneCurve")!
        filter.setValue(image, forKey: kCIInputImageKey)
        
        // Dobbiamo assicurarci di avere almeno 2 punti (0,0) e (1,1)
        if points.count < 2 {
            return image
        }
        
        // Normalizziamo i punti da 0-255 a 0-1
        let normalizedPoints = points.map { CGPoint(x: $0.x / 255.0, y: $0.y / 255.0) }
        
        // Assegna i punti al filtro
        // CIToneCurve richiede punti separati per x e y
        let point0 = normalizedPoints[0]
        let point1 = normalizedPoints.count > 1 ? normalizedPoints[1] : CGPoint(x: 1, y: 1)
        let point2 = normalizedPoints.count > 2 ? normalizedPoints[2] : CGPoint(x: 1, y: 1)
        let point3 = normalizedPoints.count > 3 ? normalizedPoints[3] : CGPoint(x: 1, y: 1)
        let point4 = normalizedPoints.count > 4 ? normalizedPoints[4] : CGPoint(x: 1, y: 1)
        
        filter.setValue(CIVector(cgPoint: point0), forKey: "inputPoint0")
        filter.setValue(CIVector(cgPoint: point1), forKey: "inputPoint1")
        filter.setValue(CIVector(cgPoint: point2), forKey: "inputPoint2")
        filter.setValue(CIVector(cgPoint: point3), forKey: "inputPoint3")
        filter.setValue(CIVector(cgPoint: point4), forKey: "inputPoint4")
        
        return filter.outputImage ?? image
    }
    
    // Applica RGB tone curves (simulazione)
    func applyRGBToneCurves(to image: CIImage, redPoints: [CGPoint], greenPoints: [CGPoint], bluePoints: [CGPoint]) -> CIImage {
        var processedImage = image
        
        // Applica le curve RGB canale per canale
        let colorSpaceFilter = CIFilter(name: "CIColorMatrix")!
        colorSpaceFilter.setValue(processedImage, forKey: kCIInputImageKey)
        
        // Applica curve RGB (simulazione, non completamente accurata)
        // Per una implementazione reale, potrebbe essere necessario un filtro custom
        
        // Questo valore è approssimativo e simulerà solo l'effetto generale
        let redVector = redPoints.isEmpty ? CIVector(x: 1, y: 0, z: 0, w: 0) : CIVector(x: 1.2, y: 0, z: 0, w: 0)
        let greenVector = greenPoints.isEmpty ? CIVector(x: 0, y: 1, z: 0, w: 0) : CIVector(x: 0, y: 1.2, z: 0, w: 0)
        let blueVector = bluePoints.isEmpty ? CIVector(x: 0, y: 0, z: 1, w: 0) : CIVector(x: 0, y: 0, z: 1.2, w: 0)
        
        colorSpaceFilter.setValue(redVector, forKey: "inputRVector")
        colorSpaceFilter.setValue(greenVector, forKey: "inputGVector")
        colorSpaceFilter.setValue(blueVector, forKey: "inputBVector")
        
        if let output = colorSpaceFilter.outputImage {
            processedImage = output
        }
        
        return processedImage
    }
    
    // Applica B&W mix
    func applyBlackAndWhiteMix(to image: CIImage, bwMix: BlackAndWhiteMix) -> CIImage {
        // Applica conversione bianco e nero con mix personalizzato
        // Per una implementazione reale, serve un filtro custom
        // Questa è una simulazione semplificata
        
        let filter = CIFilter(name: "CIColorMonochrome")!
        filter.setValue(image, forKey: kCIInputImageKey)
        
        // Colore neutro per la monocromaticità
        filter.setValue(CIColor(red: 0.7, green: 0.7, blue: 0.7), forKey: "inputColor")
        
        // Intensità della monocromaticità (1.0 = completamente B&N)
        filter.setValue(1.0, forKey: "inputIntensity")
        
        return filter.outputImage ?? image
    }
    
    // Applica grana
    func applyGrain(to image: CIImage, amount: Double, size: Double, frequency: Double) -> CIImage {
        // Crea rumore casuale
        let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!
        
        // Scala la grana in base a size/frequency
        let scale = CGFloat(1.0 + (1.0 - size) * 10.0) // più size è alto, meno scala
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        let scaledNoise = noise.transformed(by: transform)
        
        // Crea un filtro per mescolare l'immagine con il rumore
        let filter = CIFilter(name: "CIBlendWithMask")!
        filter.setValue(image, forKey: kCIInputImageKey)
        
        // Riduci a bianco/nero per simulare la grana
        let monochrome = CIFilter(name: "CIColorControls", parameters: [
            kCIInputImageKey: scaledNoise,
            kCIInputSaturationKey: 0.0,
            kCIInputContrastKey: 1.5
        ])!.outputImage!
        
        // Modula l'intensità della grana
        let grainAlpha = amount * 0.3 // riduce l'intensità per un effetto più naturale
        
        // Crop alla dimensione dell'immagine originale e mescola con soft light
        let croppedGrain = monochrome.cropped(to: image.extent)
        
        let blended = CIFilter(name: "CISoftLightBlendMode", parameters: [
            kCIInputImageKey: croppedGrain.applyingFilter("CIColorMatrix", parameters: [
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(grainAlpha))
            ]),
            kCIInputBackgroundImageKey: image
        ])!.outputImage!
        
        return blended
    }
}

// MARK: - Strutture dati

// Struttura completa per filtri tipo Lightroom
struct LightroomEdit {
    // Basic adjustments
    var exposure: Double = 0.0
    var contrast: Double = 0.0
    var highlights: Double = 0.0
    var shadows: Double = 0.0
    var whites: Double = 0.0
    var blacks: Double = 0.0
    var texture: Double = 0.0
    var clarity: Double = 0.0
    var dehaze: Double = 0.0
    var vibrance: Double = 0.0
    var saturation: Double = 0.0
    
    // White balance
    var temperature: Double = 0.0
    var tint: Double = 0.0
    
    // Effects
    var grainAmount: Double = 0.0
    var grainSize: Double = 25.0
    var grainFrequency: Double = 50.0
    
    // Color adjustments
    var shadowTint: Double = 0.0
    
    // Color mixer RGB
    var redHue: Double = 0.0
    var redSaturation: Double = 0.0
    var greenHue: Double = 0.0
    var greenSaturation: Double = 0.0
    var blueHue: Double = 0.0
    var blueSaturation: Double = 0.0
    
    // Tone curve points
    var toneCurve: [CGPoint] = []
    var toneCurveRed: [CGPoint] = []
    var toneCurveGreen: [CGPoint] = []
    var toneCurveBlue: [CGPoint] = []
    
    // Black & White Mix
    var bwMix: BlackAndWhiteMix? = nil
    
    // HSL Adjustments
    var hslAdjustments: HSLAdjustments = HSLAdjustments()
    
    // Split Toning
    var splitToning: SplitToning = SplitToning()
    
    // Color Grading
    var colorGrading: ColorGrading = ColorGrading()
    
    // Flag for monochrome mode
    var isMonochrome: Bool = false
}

// Struttura per B&W Mix
struct BlackAndWhiteMix {
    var red: Double = 0.0
    var orange: Double = 0.0
    var yellow: Double = 0.0
    var green: Double = 0.0
    var aqua: Double = 0.0
    var blue: Double = 0.0
    var purple: Double = 0.0
    var magenta: Double = 0.0
}

// Struttura per SplitToning
struct SplitToning {
    var shadowHue: Double = 0.0
    var shadowSaturation: Double = 0.0
    var highlightHue: Double = 0.0
    var highlightSaturation: Double = 0.0
    var balance: Double = 0.0
    
    init(shadowHue: Double = 0.0, shadowSaturation: Double = 0.0, 
         highlightHue: Double = 0.0, highlightSaturation: Double = 0.0, 
         balance: Double = 0.0) {
        self.shadowHue = shadowHue
        self.shadowSaturation = shadowSaturation
        self.highlightHue = highlightHue
        self.highlightSaturation = highlightSaturation
        self.balance = balance
    }
}

// Struttura per ColorGrading
struct ColorGrading {
    var midtoneHue: Double = 0.0
    var midtoneSat: Double = 0.0
    var shadowLum: Double = 0.0
    var midtoneLum: Double = 0.0
    var highlightLum: Double = 0.0
    var blending: Double = 50.0
    var globalHue: Double = 0.0
    var globalSat: Double = 0.0
    var globalLum: Double = 0.0
    
    init(midtoneHue: Double = 0.0, midtoneSat: Double = 0.0, 
         shadowLum: Double = 0.0, midtoneLum: Double = 0.0, highlightLum: Double = 0.0,
         blending: Double = 50.0, globalHue: Double = 0.0, globalSat: Double = 0.0, globalLum: Double = 0.0) {
        self.midtoneHue = midtoneHue
        self.midtoneSat = midtoneSat
        self.shadowLum = shadowLum
        self.midtoneLum = midtoneLum
        self.highlightLum = highlightLum
        self.blending = blending
        self.globalHue = globalHue
        self.globalSat = globalSat
        self.globalLum = globalLum
    }
}

// Struttura per HSL Adjustments
struct HSLAdjustment {
    var red: Double = 0.0
    var orange: Double = 0.0
    var yellow: Double = 0.0
    var green: Double = 0.0
    var aqua: Double = 0.0
    var blue: Double = 0.0
    var purple: Double = 0.0
    var magenta: Double = 0.0
    
    init(red: Double = 0.0, orange: Double = 0.0, yellow: Double = 0.0, 
         green: Double = 0.0, aqua: Double = 0.0, blue: Double = 0.0, 
         purple: Double = 0.0, magenta: Double = 0.0) {
        self.red = red
        self.orange = orange
        self.yellow = yellow
        self.green = green
        self.aqua = aqua
        self.blue = blue
        self.purple = purple
        self.magenta = magenta
    }
}

struct HSLAdjustments {
    var hue: HSLAdjustment
    var saturation: HSLAdjustment
    var luminance: HSLAdjustment
    
    init(hue: HSLAdjustment = HSLAdjustment(), 
         saturation: HSLAdjustment = HSLAdjustment(), 
         luminance: HSLAdjustment = HSLAdjustment()) {
        self.hue = hue
        self.saturation = saturation
        self.luminance = luminance
    }
}
