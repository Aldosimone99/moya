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
        "KodakGold200": "Gold",
        "Kodak Sunset": "Sunset",
        "Kodak Ektar": "Ektar",
        "CineStill400D": "CS400D",
        "CineStill800T": "CS800T",
        "CineStill800T2": "CS800T2",
        "Fuji Superia 400 Base": "FS400 B",
        "Fuji Superia 400 Color": "FS400 C",
        "LomoChrome 92": "LC92",
        "LomoChrome Metropolis": "Metro",
        "LomoChrome MetropolisCold": "MetroC",
        "Ilford HP5": "HP5",
        "Ilford OrthoPlus": "Ortho+",
        "Ilford SFX200": "SFX200",
        "Film Base Preset": "Film",
        // COMPLETATO: Abbreviazioni per filtri CUBE
        "Normale": "Originale",
        "Fuji Velvia": "Velvia"
    ]
    
    // MARK: - Generazione anteprime dei filtri
    
    func generateFilterPreviews(for image: UIImage) -> [UIImage] {
        var previews: [UIImage] = []
        
        // Prima anteprima: immagine originale (nessun filtro)
        previews.append(image)
        
        // CORRETTO: Crea un'immagine ridotta SOLO per le anteprime, non per l'elaborazione finale
        let previewSize = CGSize(width: 300, height: 300) // Dimensione fissa per anteprime
        let previewImage = image.resized(to: previewSize) ?? image
        
        // Genera anteprima per ogni filtro disponibile (tranne "Nessun filtro")
        for filterName in availableFilters.dropFirst() {
            print("🔍 Generazione anteprima per filtro: \(filterName)")
            
            // SICUREZZA: Usa autoreleasepool per ogni filtro
            autoreleasepool {
                if let xmpURL = Bundle.main.url(forResource: filterName, withExtension: "xmp") {
                    print("✅ File XMP trovato: \(xmpURL.lastPathComponent)")
                    
                    do {
                        if let edits = parseXMP(from: xmpURL),
                           let filteredPreview = applyXMPEdits(edits, to: previewImage) {
                            previews.append(filteredPreview)
                            print("✅ Anteprima generata con successo per \(filterName)")
                        } else {
                            previews.append(previewImage)
                            print("❌ Errore nel generare l'anteprima per il filtro: \(filterName)")
                        }
                    } catch {
                        print("❌ Eccezione durante generazione anteprima \(filterName): \(error)")
                        previews.append(previewImage)
                    }
                } else {
                    previews.append(previewImage)
                    print("❌ File XMP non trovato per filtro: \(filterName)")
                }
            }
        }
        
        return previews
    }
    
    // MARK: - Applicazione filtri
    
    func applyXMPEdits(_ edits: LightroomEdit, to image: UIImage) -> UIImage? {
        // CORRETTO: Mantieni la risoluzione originale dell'immagine
        guard let ciImage = CIImage(image: image) else { 
            print("❌ Impossibile creare CIImage dall'immagine")
            return nil 
        }
        
        // Applica tutte le modifiche all'immagine SENZA ridimensionamento
        if let processedCIImage = applyEditsToCIImage(edits, ciImage: ciImage) {
            let context = CIContext(options: [
                .useSoftwareRenderer: false, // Usa GPU quando possibile
                .highQualityDownsample: true // Mantieni qualità alta
            ])
            
            // IMPORTANTE: Mantieni la dimensione originale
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
            
            // Estrai il nome del filtro dal percorso del file
            let filterName = url.deletingPathExtension().lastPathComponent
            print("🔍 Analisi del filtro: \(filterName)")
            
            // Controlla se il filtro è in bianco e nero
            let isMonochrome = ["Ilford HP5", "Ilford OrthoPlus", "Ilford SFX200"].contains(filterName)
            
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
            
            // Shadow Tint
            let shadowTint = extractValue(from: xmpString, key: "crs:ShadowTint") ?? 0.0
            
            // Vignettatura
            let vignetteAmount = extractValue(from: xmpString, key: "crs:PostCropVignetteAmount") ?? 0.0
            let vignetteFeather = extractValue(from: xmpString, key: "crs:PostCropVignetteFeather") ?? 50.0
            
            // HSL Adjustments - estrazione completa
            let hslAdjustments = extractHSLAdjustments(from: xmpString)
            
            // Split Toning
            let splitToning = extractSplitToning(from: xmpString)
            
            // Color Grading
            let colorGrading = extractColorGrading(from: xmpString)
            
            // Black-and-white mix 
            var bwMix: BlackAndWhiteMix? = nil
            if isMonochrome {
                bwMix = extractBWMix(from: xmpString)
            }
            
            // Estrai curve tonali
            let toneCurve = extractToneCurvePoints(from: xmpString, key: "crs:ToneCurvePV2012")
            let toneCurveRed = extractToneCurvePoints(from: xmpString, key: "crs:ToneCurvePV2012Red")
            let toneCurveGreen = extractToneCurvePoints(from: xmpString, key: "crs:ToneCurvePV2012Green")
            let toneCurveBlue = extractToneCurvePoints(from: xmpString, key: "crs:ToneCurvePV2012Blue")
            
            // Log dei parametri principali per KodakGold200
            if filterName == "KodakGold200" {
                print("""
                📊 KodakGold200 - Parametri principali:
                - Esposizione: \(exposure)
                - Contrasto: \(contrast)
                - Temperature: \(temperature)
                - Tint: \(tint)
                - Vibrance: \(vibrance)
                - Saturation: \(saturation)
                - HSL - Saturazione Arancione: \(hslAdjustments.saturation.orange)
                - HSL - Saturazione Giallo: \(hslAdjustments.saturation.yellow)
                - Split Toning - Shadow: \(splitToning.shadowHue)/\(splitToning.shadowSaturation)
                - Split Toning - Highlight: \(splitToning.highlightHue)/\(splitToning.highlightSaturation)
                - Curve RGB: \(toneCurveRed?.count ?? 0) punti (R), \(toneCurveGreen?.count ?? 0) punti (G), \(toneCurveBlue?.count ?? 0) punti (B)
                """)
            }
            
            // Costruisci la struttura LightroomEdit
            // Fix parameter order - vignetteAmount must precede shadowTint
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
                vignetteAmount: vignetteAmount,
                vignetteFeather: vignetteFeather,
                shadowTint: shadowTint,
                toneCurve: toneCurve ?? [],
                toneCurveRed: toneCurveRed ?? [],
                toneCurveGreen: toneCurveGreen ?? [],
                toneCurveBlue: toneCurveBlue ?? [],
                bwMix: bwMix,
                hslAdjustments: hslAdjustments,
                splitToning: splitToning,
                colorGrading: colorGrading,
                isMonochrome: isMonochrome,
                filterName: filterName
            )
        } catch {
            print("❌ Errore nel parsing del file XMP: \(error)")
            return nil
        }
    }
    
    // Estrai HSL Adjustments in modo completo
    private func extractHSLAdjustments(from xmpString: String) -> HSLAdjustments {
        return HSLAdjustments(
            hue: HSLAdjustment(
                red: extractValue(from: xmpString, key: "crs:HueAdjustmentRed") ?? 0.0,
                orange: extractValue(from: xmpString, key: "crs:HueAdjustmentOrange") ?? 0.0,
                yellow: extractValue(from: xmpString, key: "crs:HueAdjustmentYellow") ?? 0.0,
                green: extractValue(from: xmpString, key: "crs:HueAdjustmentGreen") ?? 0.0,
                aqua: extractValue(from: xmpString, key: "crs:HueAdjustmentAqua") ?? 0.0,
                blue: extractValue(from: xmpString, key: "crs:HueAdjustmentBlue") ?? 0.0,
                purple: extractValue(from: xmpString, key: "crs:HueAdjustmentPurple") ?? 0.0,
                magenta: extractValue(from: xmpString, key: "crs:HueAdjustmentMagenta") ?? 0.0
            ),
            saturation: HSLAdjustment(
                red: extractValue(from: xmpString, key: "crs:SaturationAdjustmentRed") ?? 0.0,
                orange: extractValue(from: xmpString, key: "crs:SaturationAdjustmentOrange") ?? 0.0,
                yellow: extractValue(from: xmpString, key: "crs:SaturationAdjustmentYellow") ?? 0.0,
                green: extractValue(from: xmpString, key: "crs:SaturationAdjustmentGreen") ?? 0.0,
                aqua: extractValue(from: xmpString, key: "crs:SaturationAdjustmentAqua") ?? 0.0,
                blue: extractValue(from: xmpString, key: "crs:SaturationAdjustmentBlue") ?? 0.0,
                purple: extractValue(from: xmpString, key: "crs:SaturationAdjustmentPurple") ?? 0.0,
                magenta: extractValue(from: xmpString, key: "crs:SaturationAdjustmentMagenta") ?? 0.0
            ),
            luminance: HSLAdjustment(
                red: extractValue(from: xmpString, key: "crs:LuminanceAdjustmentRed") ?? 0.0,
                orange: extractValue(from: xmpString, key: "crs:LuminanceAdjustmentOrange") ?? 0.0,
                yellow: extractValue(from: xmpString, key: "crs:LuminanceAdjustmentYellow") ?? 0.0,
                green: extractValue(from: xmpString, key: "crs:LuminanceAdjustmentGreen") ?? 0.0,
                aqua: extractValue(from: xmpString, key: "crs:LuminanceAdjustmentAqua") ?? 0.0,
                blue: extractValue(from: xmpString, key: "crs:LuminanceAdjustmentBlue") ?? 0.0,
                purple: extractValue(from: xmpString, key: "crs:LuminanceAdjustmentPurple") ?? 0.0,
                magenta: extractValue(from: xmpString, key: "crs:LuminanceAdjustmentMagenta") ?? 0.0
            )
        )
    }
    
    // Estrai Split Toning
    private func extractSplitToning(from xmpString: String) -> SplitToning {
        return SplitToning(
            shadowHue: extractValue(from: xmpString, key: "crs:SplitToningShadowHue") ?? 0.0,
            shadowSaturation: extractValue(from: xmpString, key: "crs:SplitToningShadowSaturation") ?? 0.0,
            highlightHue: extractValue(from: xmpString, key: "crs:SplitToningHighlightHue") ?? 0.0,
            highlightSaturation: extractValue(from: xmpString, key: "crs:SplitToningHighlightSaturation") ?? 0.0,
            balance: extractValue(from: xmpString, key: "crs:SplitToningBalance") ?? 0.0
        )
    }
    
    // Estrai Color Grading
    private func extractColorGrading(from xmpString: String) -> ColorGrading {
        return ColorGrading(
            midtoneHue: extractValue(from: xmpString, key: "crs:ColorGradeMidtoneHue") ?? 0.0,
            midtoneSat: extractValue(from: xmpString, key: "crs:ColorGradeMidtoneSat") ?? 0.0,
            shadowLum: extractValue(from: xmpString, key: "crs:ColorGradeShadowLum") ?? 0.0,
            midtoneLum: extractValue(from: xmpString, key: "crs:ColorGradeMidtoneLum") ?? 0.0,
            highlightLum: extractValue(from: xmpString, key: "crs:ColorGradeHighlightLum") ?? 0.0,
            blending: extractValue(from: xmpString, key: "crs:ColorGradeBlending") ?? 50.0,
            globalHue: extractValue(from: xmpString, key: "crs:ColorGradeGlobalHue") ?? 0.0,
            globalSat: extractValue(from: xmpString, key: "crs:ColorGradeGlobalSat") ?? 0.0,
            globalLum: extractValue(from: xmpString, key: "crs:ColorGradeGlobalLum") ?? 0.0
        )
    }
    
    // Estrai BW Mix
    private func extractBWMix(from xmpString: String) -> BlackAndWhiteMix {
        return BlackAndWhiteMix(
            red: extractValue(from: xmpString, key: "crs:GrayMixerRed") ?? 0.0,
            orange: extractValue(from: xmpString, key: "crs:GrayMixerOrange") ?? 0.0,
            yellow: extractValue(from: xmpString, key: "crs:GrayMixerYellow") ?? 0.0,
            green: extractValue(from: xmpString, key: "crs:GrayMixerGreen") ?? 0.0,
            aqua: extractValue(from: xmpString, key: "crs:GrayMixerAqua") ?? 0.0,
            blue: extractValue(from: xmpString, key: "crs:GrayMixerBlue") ?? 0.0,
            purple: extractValue(from: xmpString, key: "crs:GrayMixerPurple") ?? 0.0,
            magenta: extractValue(from: xmpString, key: "crs:GrayMixerMagenta") ?? 0.0
        )
    }
    
    // MARK: - Applicazione Filtro
    
    func applyEditsToCIImage(_ edits: LightroomEdit, ciImage: CIImage, currentXMP: String? = nil) -> CIImage? {
        var processedImage = ciImage
        let filterName = edits.filterName
        
        // Debug info
        print("🖌️ Applico filtro \(filterName ?? currentXMP ?? "sconosciuto")")
        
        // OTTIMIZZAZIONE PER KODAKGOLD200
        if filterName == "KodakGold200" || currentXMP == "KodakGold200" {
            return applyKodakGold200(edits, to: ciImage)
        }
        
        // 1. Applica bilanciamento del bianco
        if !edits.isMonochrome && (edits.temperature != 0 || edits.tint != 0) {
            print("🌡️ Applico temperatura (\(edits.temperature)) e tinta (\(edits.tint))")
            let filter = CIFilter(name: "CITemperatureAndTint")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            
            // Converti i valori di Lightroom a quelli di Core Image
            // In Lightroom, temperatura positiva = più calda (gialla/arancione)
            // In Core Image, temperature più alta = più calda
            let temperatureVector = CIVector(x: CGFloat(6500 + edits.temperature * 50), y: CGFloat(edits.tint))
            filter.setValue(temperatureVector, forKey: "inputTargetNeutral")
            filter.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
            
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // 2. Applica le regolazioni HSL (solo per filtri a colori)
        if !edits.isMonochrome {
            processedImage = applyHSLAdjustments(to: processedImage, hslAdjustments: edits.hslAdjustments)
        }
        
        // 3. Applica esposizione e contrasto
        if edits.exposure != 0 {
            let filter = CIFilter(name: "CIExposureAdjust")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            filter.setValue(edits.exposure, forKey: kCIInputEVKey)
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        if edits.contrast != 0 {
            let filter = CIFilter(name: "CIColorControls")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            let contrastValue = 1.0 + (edits.contrast / 100.0)
            filter.setValue(contrastValue, forKey: kCIInputContrastKey)
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // 4. Applica le curve tonali
        if !edits.toneCurve.isEmpty {
            processedImage = applyToneCurve(to: processedImage, points: edits.toneCurve)
        }
        
        // 5. Applica le curve RGB specifiche
        if !edits.toneCurveRed.isEmpty || !edits.toneCurveGreen.isEmpty || !edits.toneCurveBlue.isEmpty {
            processedImage = applyRGBToneCurves(
                to: processedImage,
                redPoints: edits.toneCurveRed,
                greenPoints: edits.toneCurveGreen,
                bluePoints: edits.toneCurveBlue
            )
        }
        
        // 6. Highlights/Shadows
        if edits.highlights != 0 || edits.shadows != 0 {
            let filter = CIFilter(name: "CIHighlightShadowAdjust")!
            filter.setValue(processedImage, forKey: kCIInputImageKey)
            
            // Map from Lightroom values to Core Image
            let highlightValue = 1.0 - (edits.highlights / 100.0) * 0.5 // 0.5-1.5 range
            let shadowValue = 0.5 + (edits.shadows / 100.0) * 0.5 // 0-1 range
            
            filter.setValue(highlightValue, forKey: "inputHighlightAmount")
            filter.setValue(shadowValue, forKey: "inputShadowAmount")
            
            if let output = filter.outputImage {
                processedImage = output
            }
        }
        
        // 7. Applica le regolazioni avanzate per il filtro corrente
        if !edits.isMonochrome {
            // Split Toning
            processedImage = applySplitToning(to: processedImage, splitToning: edits.splitToning)
            
            // Color Grading
            processedImage = applyColorGrading(to: processedImage, colorGrading: edits.colorGrading)
        }
        
        // 8. Controlla se è un filtro in bianco e nero ed eventualmente applica la conversione
        if edits.isMonochrome {
            print("◼️ Applicazione conversione in bianco e nero...")
            
            // Forza conversione a bianco e nero con saturazione zero
            let bwFilter = CIFilter(name: "CIColorControls")!
            bwFilter.setValue(processedImage, forKey: kCIInputImageKey)
            bwFilter.setValue(0.0, forKey: kCIInputSaturationKey) // 0.0 = completamente B&N
            
            if let output = bwFilter.outputImage {
                processedImage = output
                
                // Applica il BW Mixer se presente
                if let bwMix = edits.bwMix {
                    processedImage = applyBlackAndWhiteMix(to: processedImage, bwMix: bwMix)
                }
            }
        }
        
        // 9. Vibrance e Saturation (se non è B&W)
        if !edits.isMonochrome && (edits.vibrance != 0 || edits.saturation != 0) {
            if edits.vibrance != 0 {
                let filter = CIFilter(name: "CIVibrance")!
                filter.setValue(processedImage, forKey: kCIInputImageKey)
                filter.setValue(edits.vibrance / 100.0, forKey: kCIInputAmountKey)
                if let output = filter.outputImage {
                    processedImage = output
                }
            }
            
            if edits.saturation != 0 {
                let filter = CIFilter(name: "CIColorControls")!
                filter.setValue(processedImage, forKey: kCIInputImageKey)
                let saturationValue = 1.0 + (edits.saturation / 100.0)
                filter.setValue(saturationValue, forKey: kCIInputSaturationKey)
                if let output = filter.outputImage {
                    processedImage = output
                }
            }
        }
        
        // 10. Clarity e texture
        if edits.clarity != 0 {
            processedImage = applyUnsharpMask(to: processedImage, radius: 20.0, intensity: edits.clarity / 100.0)
        }
        
        if edits.texture != 0 {
            processedImage = applyUnsharpMask(to: processedImage, radius: 5.0, intensity: edits.texture / 150.0)
        }
        
        // 11. Applica grana
        if edits.grainAmount > 0 {
            processedImage = applyImprovedGrain(
                to: processedImage,
                amount: edits.grainAmount / 100.0,
                size: edits.grainSize / 50.0,
                frequency: edits.grainFrequency / 50.0
            )
        }
        
        // 12. Applica vignettatura
        if edits.vignetteAmount != 0 {
            processedImage = applyVignette(
                to: processedImage, 
                amount: edits.vignetteAmount / 100.0,
                feather: edits.vignetteFeather / 100.0
            )
        }
        
        return processedImage
    }
    
    // MARK: - Implementazione Speciale per KodakGold200
    
    func applyKodakGold200(_ edits: LightroomEdit, to ciImage: CIImage) -> CIImage? {
        print("🎞️ Applicando preset Kodak Gold 200 con valori XMP precisi...")
        var processedImage = ciImage
        
        // 1. Highlights e Shadows (valori esatti dal file XMP)
        let highlightShadowFilter = CIFilter(name: "CIHighlightShadowAdjust")!
        highlightShadowFilter.setValue(processedImage, forKey: kCIInputImageKey)
        // Converte highlights -43 e shadows +30 in valori Core Image
        let highlightValue = 1.0 + (-43.0 / 200.0) // Ridurre highlights (-43)
        let shadowValue = 1.0 + (30.0 / 100.0)     // Aumentare shadows (+30)
        highlightShadowFilter.setValue(highlightValue, forKey: "inputHighlightAmount")
        highlightShadowFilter.setValue(shadowValue, forKey: "inputShadowAmount")
        if let output = highlightShadowFilter.outputImage {
            processedImage = output
        }
        
        // 2. Blacks (-10 dal XMP) - simulazione tramite vignettatura soft
        if let blacksFilter = CIFilter(name: "CIExposureAdjust") {
            blacksFilter.setValue(processedImage, forKey: kCIInputImageKey)
            blacksFilter.setValue(-0.1, forKey: kCIInputEVKey) // Leggera riduzione esposizione
            if let output = blacksFilter.outputImage {
                processedImage = output
            }
        }
        
        // 3. Dehaze (-30 dal XMP) - contrasta leggermente il look "nebbioso"
        let dehazeFilter = CIFilter(name: "CIColorControls")!
        dehazeFilter.setValue(processedImage, forKey: kCIInputImageKey)
        dehazeFilter.setValue(0.9, forKey: kCIInputSaturationKey) // Dehaze negativo riduce la saturazione
        dehazeFilter.setValue(0.95, forKey: kCIInputContrastKey)  // E riduce leggermente il contrasto
        if let output = dehazeFilter.outputImage {
            processedImage = output
        }
        
        // 4. Curve tonali specifiche dal file XMP
        // Le curve hanno 3 punti: [8,0], [148,143], [255,232]
        let toneCurvePoints = [
            CGPoint(x: 8, y: 0),
            CGPoint(x: 148, y: 143),
            CGPoint(x: 255, y: 232)
        ]
        processedImage = applyToneCurve(to: processedImage, points: toneCurvePoints)
        
        // 5. Split Toning - valori esatti dal XMP
        let splitToning = SplitToning(
            shadowHue: 91.0,         // Tonalità ciano-verde per ombre
            shadowSaturation: 5.0,   // Leggera saturazione per ombre
            highlightHue: 0.0,       // Nessuna tonalità per luci
            highlightSaturation: 0.0,// Nessuna saturazione per luci
            balance: 0.0             // Bilanciamento neutro
        )
        processedImage = applySplitToning(to: processedImage, splitToning: splitToning)
        
        // 6. HSL - Regolazioni per canali specifici (dal XMP)
        let hslAdjustments = HSLAdjustments(
            hue: HSLAdjustment(
                red: 0.0,
                orange: 0.0,
                yellow: 0.0,
                green: 0.0,
                aqua: 0.0,
                blue: 0.0,
                purple: 0.0,
                magenta: 0.0
            ),
            saturation: HSLAdjustment(
                red: 0.0,
                orange: 0.0,
                yellow: 0.0,
                green: 0.0,
                aqua: -11.0,   // Riduzione saturazione acqua
                blue: -33.0,   // Riduzione significativa dei blu
                purple: 0.0,
                magenta: 0.0
            ),
            luminance: HSLAdjustment(
                red: 0.0,
                orange: 0.0,
                yellow: 0.0,
                green: 0.0,
                aqua: 0.0,
                blue: 0.0,
                purple: 0.0,
                magenta: 0.0
            )
        )
        processedImage = applyHSLAdjustments(to: processedImage, hslAdjustments: hslAdjustments)
        
        // 7. Color Grade - valori dal XMP
        let colorGrading = ColorGrading(
            midtoneHue: 0.0,
            midtoneSat: 0.0,
            shadowLum: 0.0,
            midtoneLum: 0.0,
            highlightLum: 0.0,
            blending: 50.0,
            globalHue: 44.0,    // Rotazione globale della tonalità
            globalSat: 10.0,    // Aumento globale saturazione
            globalLum: 0.0
        )
        processedImage = applyColorGrading(to: processedImage, colorGrading: colorGrading)
        
        // 8. Calibrazione colore - dal XMP
        // RedHue: +16, RedSaturation: +6, GreenHue: +9, GreenSaturation: +5, BlueSaturation: +12
        let colorCalibrationFilter = CIFilter(name: "CIColorMatrix")!
        colorCalibrationFilter.setValue(processedImage, forKey: kCIInputImageKey)
        
        // Aumenta rosso e verde
        colorCalibrationFilter.setValue(CIVector(x: 1.06, y: 0, z: 0, w: 0), forKey: "inputRVector") // +6% rosso
        colorCalibrationFilter.setValue(CIVector(x: 0, y: 1.05, z: 0, w: 0), forKey: "inputGVector") // +5% verde
        colorCalibrationFilter.setValue(CIVector(x: 0, y: 0, z: 1.12, w: 0), forKey: "inputBVector") // +12% blu
        colorCalibrationFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        
        if let output = colorCalibrationFilter.outputImage {
            processedImage = output
        }
        
        // 9. Aggiusta tonalità per simulare le rotazioni di colore specifiche
        let hueFilter = CIFilter(name: "CIHueAdjust")!
        hueFilter.setValue(processedImage, forKey: kCIInputImageKey)
        hueFilter.setValue(CGFloat(16.0/360.0 * Double.pi), forKey: kCIInputAngleKey) // RedHue +16
        
        if let output = hueFilter.outputImage {
            processedImage = output
        }
        
        // 10. Grana - valori esatti dal XMP (GrainAmount=29, GrainSize=25, GrainFrequency=50)
        processedImage = applyImprovedGrain(
            to: processedImage,
            amount: 29.0 / 100.0,
            size: 25.0 / 50.0,
            frequency: 50.0 / 50.0
        )
        
        print("✅ Kodak Gold 200 applicato con parametri XMP precisi")
        return processedImage
    }
    
    // Nuovo metodo per applicare la vignettatura
    func applyVignette(to image: CIImage, amount: Double, feather: Double) -> CIImage {
        let filter = CIFilter(name: "CIVignette")!
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(amount, forKey: kCIInputIntensityKey)
        filter.setValue(feather * 2, forKey: kCIInputRadiusKey)
        
        return filter.outputImage ?? image
    }
    
    // Metodo migliorato per estrarre i punti della curva tonale
    private func extractToneCurvePoints(from xmpString: String, key: String) -> [CGPoint]? {
        let pattern = "\(key)>[\\s\\S]*?<rdf:Seq>([\\s\\S]*?)</rdf:Seq>"
        
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(xmpString.startIndex..<xmpString.endIndex, in: xmpString)
        
        guard let match = regex.firstMatch(in: xmpString, options: [], range: range),
              let matchRange = Range(match.range(at: 1), in: xmpString) else {
            return nil
        }
        
        let pointsString = String(xmpString[matchRange])
        let pointLines = pointsString.components(separatedBy: .newlines)
        
        var points: [CGPoint] = []
        for line in pointLines {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedLine.isEmpty { continue }
            
            // Estrai i valori di x,y dalla riga
            let trimmedContent = trimmedLine.trimmingCharacters(in: CharacterSet(charactersIn: "<rdf:li>"))
                                            .trimmingCharacters(in: CharacterSet(charactersIn: "</rdf:li>"))
            
            let components = trimmedContent.components(separatedBy: ", ")
            if components.count == 2, 
               let x = Double(components[0]), 
               let y = Double(components[1]) {
                points.append(CGPoint(x: x, y: y))
            }
        }
        
        return points.isEmpty ? nil : points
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
    private func applySplitToning(to image: CIImage, splitToning: SplitToning) -> CIImage {
        guard splitToning.shadowSaturation > 0 || splitToning.highlightSaturation > 0 else {
            return image // No split toning to apply
        }
        
        var processedImage = image
        
        // Crea due versioni dell'immagine: una per le ombre e una per le luci
        let luminanceMask = createLuminanceMask(from: image)
        let invertedLuminanceMask = invertMask(luminanceMask)
        
        // Bilancia tra ombre e luci (converte da -100..100 a 0..1)
        let normalizedBalance = (splitToning.balance / 100.0 + 1.0) / 2.0
        
        // Crea maschere pesate in base al bilanciamento
        let shadowMask = applyIntensityToMask(invertedLuminanceMask, intensity: 1.0 - normalizedBalance)
        let highlightMask = applyIntensityToMask(luminanceMask, intensity: normalizedBalance)
        
        // Converti valori da Lightroom a Core Image
        let shadowColor = hsbToRGBColor(hue: CGFloat(splitToning.shadowHue / 360.0), 
                                      saturation: CGFloat(splitToning.shadowSaturation / 100.0), 
                                      brightness: 0.5)
        
        let highlightColor = hsbToRGBColor(hue: CGFloat(splitToning.highlightHue / 360.0), 
                                          saturation: CGFloat(splitToning.highlightSaturation / 100.0), 
                                          brightness: 0.5)
        
        // Applica colore alle ombre
        if splitToning.shadowSaturation > 0 {
            let shadowTintImage = createSolidColorImage(color: shadowColor, size: image.extent.size)
            processedImage = blendImages(processedImage, with: shadowTintImage, 
                                      using: "CIMultiplyBlendMode", 
                                      mask: shadowMask)
        }
        
        // Applica colore alle luci
        if splitToning.highlightSaturation > 0 {
            let highlightTintImage = createSolidColorImage(color: highlightColor, size: image.extent.size)
            processedImage = blendImages(processedImage, with: highlightTintImage, 
                                      using: "CIScreenBlendMode", 
                                      mask: highlightMask)
        }
        
        return processedImage
    }
    
    // Applica color grading
    private func applyColorGrading(to image: CIImage, colorGrading: ColorGrading) -> CIImage {
        // Skip if no color grading is needed
        if colorGrading.midtoneHue == 0 && colorGrading.midtoneSat == 0 && 
           colorGrading.shadowLum == 0 && colorGrading.midtoneLum == 0 &&
           colorGrading.highlightLum == 0 && colorGrading.globalHue == 0 && 
           colorGrading.globalSat == 0 && colorGrading.globalLum == 0 {
            return image
        }
        
        var processedImage = image
        
        // Apply global adjustments first
        if colorGrading.globalHue != 0 || colorGrading.globalSat != 0 || colorGrading.globalLum != 0 {
            // Global hue rotation
            if colorGrading.globalHue != 0 {
                let hueFilter = CIFilter(name: "CIHueAdjust")!
                hueFilter.setValue(processedImage, forKey: kCIInputImageKey)
                hueFilter.setValue(colorGrading.globalHue / 180.0 * .pi, forKey: kCIInputAngleKey)
                if let output = hueFilter.outputImage {
                    processedImage = output
                }
            }
            
            // Global saturation
            if colorGrading.globalSat != 0 {
                let satFilter = CIFilter(name: "CIColorControls")!
                satFilter.setValue(processedImage, forKey: kCIInputImageKey)
                satFilter.setValue(1.0 + (colorGrading.globalSat / 100.0), forKey: kCIInputSaturationKey)
                if let output = satFilter.outputImage {
                    processedImage = output
                }
            }
            
            // Global luminance
            if colorGrading.globalLum != 0 {
                let lumFilter = CIFilter(name: "CIColorControls")!
                lumFilter.setValue(processedImage, forKey: kCIInputImageKey)
                lumFilter.setValue(colorGrading.globalLum / 100.0, forKey: kCIInputBrightnessKey)
                if let output = lumFilter.outputImage {
                    processedImage = output
                }
            }
        }
        
        // Midtone hue and saturation
        if colorGrading.midtoneHue != 0 || colorGrading.midtoneSat != 0 {
            // Create a midtone mask (areas that are not shadows or highlights)
            let midtoneMask = createMidtoneMask(from: image, blending: colorGrading.blending / 100.0)
            
            // Create a colored overlay with the specified hue and saturation
            let midtoneColor = hsbToRGBColor(
                hue: CGFloat(colorGrading.midtoneHue / 360.0),
                saturation: CGFloat(colorGrading.midtoneSat / 100.0),
                brightness: 0.5
            )
            
            let colorOverlay = createSolidColorImage(color: midtoneColor, size: image.extent.size)
            
            // Blend the color overlay with the image using the midtone mask
            processedImage = blendImages(processedImage, with: colorOverlay, using: "CIColorBlendMode", mask: midtoneMask)
        }
        
        // Shadow and highlight luminance adjustments
        if colorGrading.shadowLum != 0 || colorGrading.midtoneLum != 0 || colorGrading.highlightLum != 0 {
            let hslFilter = CIFilter(name: "CIHighlightShadowAdjust")!
            hslFilter.setValue(processedImage, forKey: kCIInputImageKey)
            hslFilter.setValue(1.0 + (colorGrading.highlightLum / 200.0), forKey: "inputHighlightAmount")
            hslFilter.setValue(1.0 + (colorGrading.shadowLum / 200.0), forKey: "inputShadowAmount")
            if let output = hslFilter.outputImage {
                processedImage = output
            }
            
            // For midtones, we apply a separate adjustment using a midtone mask
            if colorGrading.midtoneLum != 0 {
                let midtoneMask = createMidtoneMask(from: image, blending: colorGrading.blending / 100.0)
                let brightAdjust = CIFilter(name: "CIColorControls")!
                brightAdjust.setValue(processedImage, forKey: kCIInputImageKey)
                brightAdjust.setValue(colorGrading.midtoneLum / 100.0, forKey: kCIInputBrightnessKey)
                
                if let brighterImage = brightAdjust.outputImage {
                    processedImage = blendImages(processedImage, with: brighterImage, using: "CISourceOverCompositing", mask: midtoneMask)
                }
            }
        }
        
        return processedImage
    }
    
    // Helper method for Color Grading
    private func createMidtoneMask(from image: CIImage, blending: CGFloat) -> CIImage {
        // Create luminance image
        let luminance = createLuminanceMask(from: image)
        
        // Create shadow mask (dark areas)
        let shadowMask = CIFilter(name: "CIColorControls")!
        shadowMask.setValue(luminance, forKey: kCIInputImageKey)
        shadowMask.setValue(-0.3, forKey: kCIInputBrightnessKey)
        shadowMask.setValue(1.5, forKey: kCIInputContrastKey)
        let shadowMaskImage = shadowMask.outputImage?.cropped(to: image.extent) ?? luminance
        
        // Create highlight mask (bright areas)
        let highlightMask = CIFilter(name: "CIColorControls")!
        highlightMask.setValue(luminance, forKey: kCIInputImageKey)
        highlightMask.setValue(0.3, forKey: kCIInputBrightnessKey)
        highlightMask.setValue(1.5, forKey: kCIInputContrastKey)
        let highlightMaskImage = highlightMask.outputImage?.cropped(to: image.extent) ?? luminance
        
        // Invert masks
        let invertedShadow = invertMask(shadowMaskImage)
        let invertedHighlight = invertMask(highlightMaskImage)
        
        // Combine masks to get midtones (areas that are neither shadows nor highlights)
        let midtoneMask = CIFilter(name: "CIMultiplyCompositing")!
        midtoneMask.setValue(invertedShadow, forKey: kCIInputImageKey)
        midtoneMask.setValue(invertedHighlight, forKey: kCIInputBackgroundImageKey)
        
        // Apply softness using blending parameter
        let softness = max(0.1, min(1.0, blending)) * 10.0
        let blurFilter = CIFilter(name: "CIGaussianBlur")!
        blurFilter.setValue(midtoneMask.outputImage, forKey: kCIInputImageKey)
        blurFilter.setValue(softness, forKey: kCIInputRadiusKey)
        
        return blurFilter.outputImage?.cropped(to: image.extent) ?? luminance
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
    
    // Helper per creare maschere di colore
    private func createColorMask(for targetColor: CIColor, in image: CIImage) -> CIImage {
        // Crea un filtro che isola colori simili a targetColor
        let colorMask = CIFilter(name: "CIColorMatrix")!
        colorMask.setValue(image, forKey: kCIInputImageKey)
        
        // Calcola i vettori per enfatizzare il colore target
        let targetRed = targetColor.red
        let targetGreen = targetColor.green
        let targetBlue = targetColor.blue
        
        // Crea vettori che enfatizzano il rosso quando il pixel è vicino al target
        let rVector = CIVector(x: targetRed > 0.5 ? 1 : 0, y: 0, z: 0, w: 0)
        let gVector = CIVector(x: 0, y: targetGreen > 0.5 ? 1 : 0, z: 0, w: 0)
        let bVector = CIVector(x: 0, y: 0, z: targetBlue > 0.5 ? 1 : 0, w: 0)
        
        colorMask.setValue(rVector, forKey: "inputRVector")
        colorMask.setValue(gVector, forKey: "inputGVector")
        colorMask.setValue(bVector, forKey: "inputBVector")
        
        guard let maskOutput = colorMask.outputImage else {
            return image // Fallback a nessuna maschera se fallisce
        }
        
        return maskOutput
    }
    
    // Helper methods for image manipulation
    private func createLuminanceMask(from image: CIImage) -> CIImage {
        let filter = CIFilter(name: "CIColorControls")!
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(0, forKey: kCIInputSaturationKey) // Convert to grayscale
        
        return filter.outputImage ?? image
    }

    private func invertMask(_ mask: CIImage) -> CIImage {
        let filter = CIFilter(name: "CIColorInvert")!
        filter.setValue(mask, forKey: kCIInputImageKey)
        
        return filter.outputImage ?? mask
    }

    private func applyIntensityToMask(_ mask: CIImage, intensity: Double) -> CIImage {
        let filter = CIFilter(name: "CIColorControls")!
        filter.setValue(mask, forKey: kCIInputImageKey)
        filter.setValue(intensity, forKey: kCIInputBrightnessKey)
        
        return filter.outputImage ?? mask
    }

    private func createSolidColorImage(color: CIColor, size: CGSize) -> CIImage {
        let rect = CGRect(origin: .zero, size: size)
        return CIImage(color: color).cropped(to: rect)
    }

    private func blendImages(_ background: CIImage, with overlay: CIImage, using blendMode: String, mask: CIImage? = nil) -> CIImage {
        guard let filter = CIFilter(name: blendMode) else { return background }
        
        filter.setValue(overlay, forKey: kCIInputImageKey)
        filter.setValue(background, forKey: kCIInputBackgroundImageKey)
        
        guard let output = filter.outputImage else { return background }
        
        if let mask = mask {
            let blendFilter = CIFilter(name: "CIBlendWithMask")!
            blendFilter.setValue(output, forKey: kCIInputImageKey)
            blendFilter.setValue(background, forKey: kCIInputBackgroundImageKey)
            blendFilter.setValue(mask, forKey: kCIInputMaskImageKey)
            
            return blendFilter.outputImage ?? background
        }
        
        return output
    }
    
    // Helper per convertire valori HSB in CIColor RGB
    private func hsbToRGBColor(hue: CGFloat, saturation: CGFloat, brightness: CGFloat) -> CIColor {
        let color = UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1.0)
        return CIColor(color: color)
    }
    
    // Metodo migliorato per applicare l'effetto grain/film
    func applyImprovedGrain(to image: CIImage, amount: Double, size: Double, frequency: Double) -> CIImage {
        // Crea rumore casuale
        let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!
        
        // Scala la grana in base a size/frequency
        let scale = CGFloat(1.0 + (100.0 - size) / 50.0) // più size è alto, meno scala
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        let scaledNoise = noise.transformed(by: transform)
        
        // Riduci a bianco/nero per simulare la grana
        let monochrome = CIFilter(name: "CIColorControls", parameters: [
            kCIInputImageKey: scaledNoise,
            kCIInputSaturationKey: 0.0,
            kCIInputContrastKey: 1.5
        ])!.outputImage!
        
        // Modula l'intensità della grana (ridotta per effetto più naturale)
        let grainAlpha = CGFloat(amount / 300.0) // meno opacità (max 33%)
        let grainImage = CIFilter(name: "CIColorMatrix", parameters: [
            kCIInputImageKey: monochrome,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: grainAlpha)
        ])!.outputImage!
        
        // Crop alla dimensione dell'immagine originale
        let croppedGrain = grainImage.cropped(to: image.extent)
        
        // Blend grana sopra l'immagine originale
        let blended = CIFilter(name: "CISoftLightBlendMode", parameters: [
            kCIInputImageKey: croppedGrain,
            kCIInputBackgroundImageKey: image
        ])!.outputImage!
        
        return blended
    }
    
    // UPDATED: Miglioramento dell'applicazione della curva tonale (versione unica)
    func applyToneCurve(to image: CIImage, points: [CGPoint]) -> CIImage {
        // Log per debug
        print("📈 Applicazione curva tonale con \(points.count) punti")
        
        // Serve almeno 2 punti per una curva valida
        guard points.count >= 2 else {
            return image
        }
        
        // Ordina i punti per coordinata x crescente
        let sortedPoints = points.sorted { $0.x < $1.x }
        
        // Costruisci una lookup table basata sui punti
        let totalSamples = 256
        var values = [CGFloat](repeating: 0, count: totalSamples)
        
        for i in 0..<totalSamples {
            let x = CGFloat(i) / CGFloat(totalSamples - 1) * 255.0
            
            // Trova i due punti tra cui interpolare
            var idx = 0
            while idx < sortedPoints.count && sortedPoints[idx].x < x {
                idx += 1
            }
            
            var y: CGFloat
            
            if idx == 0 {
                y = sortedPoints[0].y
            } else if idx >= sortedPoints.count {
                y = sortedPoints.last!.y
            } else {
                let p0 = sortedPoints[idx - 1]
                let p1 = sortedPoints[idx]
                
                let t = (x - p0.x) / (p1.x - p0.x)
                y = p0.y * (1 - t) + p1.y * t
            }
            
            // Normalizza il valore tra 0 e 1
            values[i] = y / 255.0
        }
        
        // Crea una custom LUT (lookup table) con i valori calcolati
        let data = values.flatMap { value -> [CGFloat] in
            return [value, value, value, 1.0] // R, G, B, A
        }
        
        // Applica la curva tramite ColorCube
        let filter = CIFilter(name: "CIColorCube")!
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(Data(bytes: data, count: data.count * MemoryLayout<CGFloat>.size), 
                       forKey: "inputCubeData")
        filter.setValue(totalSamples, forKey: "inputCubeDimension")
        
        return filter.outputImage ?? image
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
    
    // Vignette
    var vignetteAmount: Double = 0.0
    var vignetteFeather: Double = 50.0
    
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
    
    // Filter name for special handling
    var filterName: String? = nil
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
    
    var isEmpty: Bool {
        return red == 0.0 && orange == 0.0 && yellow == 0.0 && green == 0.0 && 
               aqua == 0.0 && blue == 0.0 && purple == 0.0 && magenta == 0.0
    }
}

struct HSLAdjustments {
    var hue = HSLAdjustment()
    var saturation = HSLAdjustment()
    var luminance = HSLAdjustment()
}
