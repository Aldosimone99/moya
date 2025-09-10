import Foundation
import UIKit

class FilterManager {
    static let shared = FilterManager()
    
    private init() {
        print("🔍 DEBUG FilterManager: Initializing with \(filters.count) filters")
        print("📋 Filtri disponibili: \(filters)")
        print("✅ Cinetal è presente: \(filters.contains("Cinetal"))")
        print("✅ Analog Blue è presente: \(filters.contains("Analog Blue"))")
        print("✅ Golden Drift è presente: \(filters.contains("Golden Drift"))")
        print("✅ Cali Haze è presente: \(filters.contains("Cali Haze"))")
        print("✅ Neon Palm è presente: \(filters.contains("Neon Palm"))")
        print("✅ Muted Teal è presente: \(filters.contains("Muted Teal"))")
    }
    
    // MARK: - Filter Data
    
    let filters: [String] = [
        "Normale",
        "Kodak Ektar",
        "KodakGold200",
        "KodakPortra400",
        "KodakPortra800",
        "CineStill800T",
        "Ilford HP5",
        "Fuji Velvia",
        "Warm Breeze",
        "Cinetal",
        "Analog Blue",
        "Golden Drift",
        "Cali Haze",
        "Neon Palm",
        "Muted Teal",
        "Sicilian Mood 1",
        "Sicilian Mood 2",
        "Sicilian Mood 3",
        "Sicilian Mood 4",
        "Sicilian Mood 5",
        "Sicilian Mood 6",
        "Sicilian Mood 7",
        "Sicilian Mood 8",
        "Sicilian Mood 9",
        "Sicilian Mood 10",
        "Film 1",
        "Film 2",
        "Film 3",
        "Film 4",
        "Film 5",
        "Film 6",
        "Film 7",
        "Film 8",
        "Film 9",
        "Film 10",
        "Expired 1",
        "Expired 2",
        "Expired 3",
        "Expired 4",
        "Expired 5",
        "Expired 6",
        "Expired 7",
        "Expired 8",
        "Expired 9",
        "Expired 10",
        "Expired 11",
        "Expired 12",
        "Expired 13",
        "Expired 14",
        "Expired 15",
        "Expired 16",
        "Expired 17",
        "Expired BW",
        "Expired Sepia",
        "Cinematic 1",
        "Cinematic 2",
        "Cinematic 3",
        "Cinematic 4",
        "Cinematic 5",
        "Cinematic 6",
        "Cinematic 7",
        "Cinematic 8",
        "Cinematic 9",
        "Cinematic 10",
        "Cinematic 11",
        "Cinematic 12",
        "Cinematic 13",
        "Cinematic 14",
        "Cinematic 15",
        "Cinematic 16",
        "Cinematic 17"
    ]
    
    var filterThumbnailNames: [String] {
        return filters.map { filterName in
            switch filterName {
            case "Expired 1":
                return "expiredfilm1"
            case "Expired BW":
                return "expiredbw"
            case "Expired Sepia":
                return "expiredsepia"
            case "Sicilian Mood 1":
                return "sicilianmood1"
            case "Sicilian Mood 2":
                return "sicilianmood2"
            case "Sicilian Mood 3":
                return "sicilianmood3"
            case "Sicilian Mood 4":
                return "sicilianmood4"
            case "Sicilian Mood 5":
                return "sicilianmood5"
            case "Sicilian Mood 6":
                return "sicilianmood6"
            case "Sicilian Mood 7":
                return "sicilianmood7"
            case "Sicilian Mood 8":
                return "sicilianmood8"
            case "Sicilian Mood 9":
                return "sicilianmood9"
            case "Sicilian Mood 10":
                return "sicilianmood10"
            case "Film 1":
                return "film 1"
            case "Film 2":
                return "film 2"
            case "Film 3":
                return "film 3"
            case "Film 4":
                return "film 4"
            case "Film 5":
                return "film 5"
            case "Film 6":
                return "film 6"
            case "Film 7":
                return "film 7"
            case "Film 8":
                return "film 8"
            case "Film 9":
                return "film 9"
            case "Film 10":
                return "film 10"
            default:
                return filterName.replacingOccurrences(of: " ", with: "").lowercased()
            }
        }
    }
    
    // MARK: - Filter Categories
    
    var normalFilters: [(name: String, index: Int)] {
        return filters.enumerated().compactMap { index, filter in
            if filter != "Normale" && !filter.hasPrefix("Cinematic") {
                return (filter, index)
            }
            return nil
        }
    }
    
    var cinematicFilters: [(name: String, index: Int)] {
        return filters.enumerated().compactMap { index, filter in
            if filter.hasPrefix("Cinematic") {
                return (filter, index)
            }
            return nil
        }
    }
    
    // MARK: - Filter Application
    
    func applyFilter(named filterName: String, to image: UIImage) -> UIImage? {
        return autoreleasepool { () -> UIImage? in
            var result: UIImage?
            
            switch filterName {
            case "MonoChrome" where MonoChromeFilter.shared.isCUBEFileAvailable:
                result = autoreleasepool {
                    MonoChromeFilter.shared.applyMonoChrome(to: image)
                }
            case "Kodak Ektar" where KodakEktarFilter.shared.isCUBEFileAvailable:
                result = autoreleasepool {
                    KodakEktarFilter.shared.applyKodakEktar(to: image)
                }
            case "KodakGold200" where KodakGoldFilter.shared.isCUBEFileAvailable:
                result = autoreleasepool {
                    KodakGoldFilter.shared.applyKodakGold(to: image)
                }
            case "KodakPortra400" where KodakPortra400Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool {
                    KodakPortra400Filter.shared.applyKodakPortra400(to: image)
                }
            case "KodakPortra800" where KodakPortra800Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool {
                    KodakPortra800Filter.shared.applyKodakPortra800(to: image)
                }
            case "CineStill800T" where CineStill800TFilter.shared.isCUBEFileAvailable:
                result = autoreleasepool {
                    CineStill800TFilter.shared.apply(to: image)
                }
            case "Ilford HP5" where IlfordHP5Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool {
                    IlfordHP5Filter.shared.applyIlfordHP5(to: image)
                }
            case "Fuji Velvia" where FujiVelviaFilter.shared.isCUBEFileAvailable:
                result = autoreleasepool {
                    FujiVelviaFilter.shared.applyFujiVelvia(to: image)
                }
            case "Warm Breeze":
                result = autoreleasepool {
                    WarmBreezeFilter.shared.apply(to: image)
                }
            case "Cinetal":
                result = autoreleasepool {
                    CinetalFilter.shared.apply(to: image)
                }
            case "Analog Blue":
                result = autoreleasepool {
                    AnalogBlueFilter.shared.apply(to: image)
                }
            case "Golden Drift":
                result = autoreleasepool {
                    GoldenDriftFilter.shared.apply(to: image)
                }
            case "Cali Haze":
                result = autoreleasepool {
                    CaliHazeFilter.shared.apply(to: image)
                }
            case "Neon Palm":
                result = autoreleasepool {
                    NeonPalmFilter.shared.apply(to: image)
                }
            case "Muted Teal":
                result = autoreleasepool {
                    MutedTealFilter.shared.apply(to: image)
                }
            case "Sicilian Mood 1" where SicilianMood1Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool { SicilianMood1Filter.shared.apply(to: image) }
            case "Sicilian Mood 2" where SicilianMood2Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool { SicilianMood2Filter.shared.apply(to: image) }
            case "Sicilian Mood 3" where SicilianMood3Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool { SicilianMood3Filter.shared.apply(to: image) }
            case "Sicilian Mood 4" where SicilianMood4Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool { SicilianMood4Filter.shared.apply(to: image) }
            case "Sicilian Mood 5" where SicilianMood5Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool { SicilianMood5Filter.shared.apply(to: image) }
            case "Sicilian Mood 6" where SicilianMood6Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool { SicilianMood6Filter.shared.apply(to: image) }
            case "Sicilian Mood 7" where SicilianMood7Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool { SicilianMood7Filter.shared.apply(to: image) }
            case "Sicilian Mood 8" where SicilianMood8Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool { SicilianMood8Filter.shared.apply(to: image) }
            case "Sicilian Mood 9" where SicilianMood9Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool { SicilianMood9Filter.shared.apply(to: image) }
            case "Sicilian Mood 10" where SicilianMood10Filter.shared.isCUBEFileAvailable:
                result = autoreleasepool { SicilianMood10Filter.shared.apply(to: image) }
            case "Cinematic 1":
                result = autoreleasepool { Cinematic1Filter.shared.apply(to: image) }
            case "Cinematic 2":
                result = autoreleasepool { Cinematic2Filter.shared.apply(to: image) }
            case "Cinematic 3":
                result = autoreleasepool { Cinematic3Filter.shared.apply(to: image) }
            case "Cinematic 4":
                result = autoreleasepool { Cinematic4Filter.shared.apply(to: image) }
            case "Cinematic 5":
                result = autoreleasepool { Cinematic5Filter.shared.apply(to: image) }
            case "Cinematic 6":
                result = autoreleasepool { Cinematic6Filter.shared.apply(to: image) }
            case "Cinematic 7":
                result = autoreleasepool { Cinematic7Filter.shared.apply(to: image) }
            case "Cinematic 8":
                result = autoreleasepool { Cinematic8Filter.shared.apply(to: image) }
            case "Cinematic 9":
                result = autoreleasepool { Cinematic9Filter.shared.apply(to: image) }
            case "Cinematic 10":
                result = autoreleasepool { Cinematic10Filter.shared.apply(to: image) }
            case "Cinematic 11":
                result = autoreleasepool { Cinematic11Filter.shared.apply(to: image) }
            case "Cinematic 12":
                result = autoreleasepool { Cinematic12Filter.shared.apply(to: image) }
            case "Cinematic 13":
                result = autoreleasepool { Cinematic13Filter.shared.apply(to: image) }
            case "Cinematic 14":
                result = autoreleasepool { Cinematic14Filter.shared.apply(to: image) }
            case "Cinematic 15":
                result = autoreleasepool { Cinematic15Filter.shared.apply(to: image) }
            case "Cinematic 16":
                result = autoreleasepool { Cinematic16Filter.shared.apply(to: image) }
            case "Cinematic 17":
                result = autoreleasepool { Cinematic17Filter.shared.apply(to: image) }
            case "Film 1":
                result = autoreleasepool { Film1Filter.shared.apply(to: image) }
            case "Film 2":
                result = autoreleasepool { Film2Filter.shared.apply(to: image) }
            case "Film 3":
                result = autoreleasepool { Film3Filter.shared.apply(to: image) }
            case "Film 4":
                result = autoreleasepool { Film4Filter.shared.apply(to: image) }
            case "Film 5":
                result = autoreleasepool { Film5Filter.shared.apply(to: image) }
            case "Film 6":
                result = autoreleasepool { Film6Filter.shared.apply(to: image) }
            case "Film 7":
                result = autoreleasepool { Film7Filter.shared.apply(to: image) }
            case "Film 8":
                result = autoreleasepool { Film8Filter.shared.apply(to: image) }
            case "Film 9":
                result = autoreleasepool { Film9Filter.shared.apply(to: image) }
            case "Film 10":
                result = autoreleasepool { Film10Filter.shared.apply(to: image) }
            case "Expired 1":
                result = autoreleasepool { Expired1Filter.shared.apply(to: image) }
            case "Expired 2":
                result = autoreleasepool { Expired2Filter.shared.apply(to: image) }
            case "Expired 3":
                result = autoreleasepool { Expired3Filter.shared.apply(to: image) }
            case "Expired 4":
                result = autoreleasepool { Expired4Filter.shared.apply(to: image) }
            case "Expired 5":
                result = autoreleasepool { Expired5Filter.shared.apply(to: image) }
            case "Expired 6":
                result = autoreleasepool { Expired6Filter.shared.apply(to: image) }
            case "Expired 7":
                result = autoreleasepool { Expired7Filter.shared.apply(to: image) }
            case "Expired 8":
                result = autoreleasepool { Expired8Filter.shared.apply(to: image) }
            case "Expired 9":
                result = autoreleasepool { Expired9Filter.shared.apply(to: image) }
            case "Expired 10":
                result = autoreleasepool { Expired10Filter.shared.apply(to: image) }
            case "Expired 11":
                result = autoreleasepool { Expired11Filter.shared.apply(to: image) }
            case "Expired 12":
                result = autoreleasepool { Expired12Filter.shared.apply(to: image) }
            case "Expired 13":
                result = autoreleasepool { Expired13Filter.shared.apply(to: image) }
            case "Expired 14":
                result = autoreleasepool { Expired14Filter.shared.apply(to: image) }
            case "Expired 15":
                result = autoreleasepool { Expired15Filter.shared.apply(to: image) }
            case "Expired 16":
                result = autoreleasepool { Expired16Filter.shared.apply(to: image) }
            case "Expired 17":
                result = autoreleasepool { Expired17Filter.shared.apply(to: image) }
            case "Expired BW":
                result = autoreleasepool { ExpiredBWFilter.shared.apply(to: image) }
            case "Expired Sepia":
                result = autoreleasepool { ExpiredSepiaFilter.shared.apply(to: image) }
            default:
                print("❌ Filtro \(filterName) non disponibile o non riconosciuto")
                result = nil
            }
            
            return result
        }
    }
    
    // MARK: - Filter Names
    
    func friendlyFilterName(for filter: String) -> String {
        switch filter {
        case "Kodak Ektar":
            return "Analog Ektar"
        case "KodakGold200":
            return "Analog Gold 200"
        case "KodakPortra400":
            return "Analog Portra 400"
        case "KodakPortra800":
            return "Analog Portra 800"
        case "CineStill800T":
            return "Analog Cine 800T"
        case "Ilford HP5":
            return "Analog Mono HP5"
        case "Fuji Velvia":
            return "Analog Velvia 100"
        case "Warm Breeze":
            return "Warm Breeze"
        case "Cinetal":
            return "Cinetal"
        case "Analog Blue":
            return "Analog Blue"
        case "Golden Drift":
            return "Golden Drift"
        case "Cali Haze":
            return "Cali Haze"
        case "Neon Palm":
            return "Neon Palm"
        case "Muted Teal":
            return "Muted Teal"
        default:
            return filter
        }
    }
    
    // MARK: - Filter Display Names
    
    func displayName(for filterName: String) -> String {
        switch filterName {
        case "Normale":
            return "Normale"
        case "Kodak Ektar":
            return "Ektar"
        case "KodakGold200":
            return "Gold 200"
        case "KodakPortra400":
            return "Portra 400"
        case "KodakPortra800":
            return "Portra 800"
        case "CineStill800T":
            return "CineStill"
        case "Ilford HP5":
            return "HP5"
        case "Fuji Velvia":
            return "Velvia"
        case "Warm Breeze":
            return "Warm Breeze"
        case "Cinetal":
            return "Cinetal"
        case "Analog Blue":
            return "Analog Blue"
        case "Golden Drift":
            return "Golden Drift"
        case "Cali Haze":
            return "Cali Haze"
        case "Neon Palm":
            return "Neon Palm"
        case "Muted Teal":
            return "Muted Teal"
        case let name where name.hasPrefix("Expired"):
            return name
        case let name where name.hasPrefix("Cinematic"):
            return name
        default:
            return filterName
        }
    }
    
    // MARK: - Filter Utilities
    
    func isFilterAvailable(_ filterName: String) -> Bool {
        return filters.contains(filterName)
    }
    
    /// Deprecated: non usare più l'indice globale per applicare filtri, solo per compatibilità con salvataggio stato
    func filterIndex(for filterName: String) -> Int? {
        return filters.firstIndex(where: { $0 == filterName })
    }
    
    func filterName(at index: Int) -> String? {
        guard index >= 0 && index < filters.count else { return nil }
        return filters[index]
    }
    
    func thumbnailName(for filterName: String) -> String {
        if let index = filterIndex(for: filterName), index < filterThumbnailNames.count {
            return filterThumbnailNames[index]
        }
        return "normale"
    }
    
    func thumbnailName(at index: Int) -> String {
        guard index >= 0 && index < filterThumbnailNames.count else { return "normale" }
        return filterThumbnailNames[index]
    }
    
    // MARK: - Filter Blending
    
    func applyFilterWithIntensity(named filterName: String, to image: UIImage, intensity: CGFloat, grain: CGFloat = 0.0, fade: CGFloat = 0.0) -> UIImage? {
        // Se intensità è 0, ritorna l'originale (ma può ancora avere grana/fade)
        var workingImage = image
        // Applica il filtro base se l'intensità è maggiore di 0
        if intensity > 0 {
            if intensity >= 1.0 {
                // Applica il filtro completamente
                workingImage = applyFilter(named: filterName, to: workingImage) ?? workingImage
            } else {
                // Applica il filtro e poi fai il blend con l'originale
                guard let filteredImage = applyFilter(named: filterName, to: workingImage) else {
                    return workingImage
                }
                workingImage = blendImages(base: workingImage, overlay: filteredImage, alpha: intensity) ?? workingImage
            }
        }
        // Applica la grana se richiesto
        if grain > 0.0 {
            workingImage = applyGrainEffect(to: workingImage, intensity: grain) ?? workingImage
        }
        // Applica il fade se richiesto
        if fade > 0.0 {
            workingImage = applyFadeEffect(to: workingImage, intensity: fade) ?? workingImage
        }
        return workingImage
    }

    // Funzione di blending immagini
    func blendImages(base: UIImage, overlay: UIImage, alpha: CGFloat) -> UIImage? {
        guard let baseCI = CIImage(image: base), let overlayCI = CIImage(image: overlay) else { return base }
        // Crea una maschera bianca con opacità alpha
        let maskColor = CIColor(red: 1, green: 1, blue: 1, alpha: alpha)
        let maskImage = CIImage(color: maskColor).cropped(to: baseCI.extent)
        guard let blendFilter = CIFilter(name: "CIBlendWithAlphaMask") else { return base }
        blendFilter.setValue(overlayCI, forKey: kCIInputImageKey)
        blendFilter.setValue(baseCI, forKey: kCIInputBackgroundImageKey)
        blendFilter.setValue(maskImage, forKey: kCIInputMaskImageKey)
        guard let blendedOutput = blendFilter.outputImage else { return base }
        let context = CIContext()
        guard let cgImage = context.createCGImage(blendedOutput, from: blendedOutput.extent) else { return base }
        return UIImage(cgImage: cgImage, scale: base.scale, orientation: base.imageOrientation)
    }

    // Funzione di grana
    func applyGrainEffect(to image: UIImage, intensity: CGFloat) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return image }
        let grainFilter = CIFilter(name: "CIRandomGenerator")
        guard let grainImage = grainFilter?.outputImage else { return image }
        let scale = max(image.size.width, image.size.height) / 512.0
        let scaledGrain = grainImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).cropped(to: ciImage.extent)
        let blendFilter = CIFilter(name: "CIOverlayBlendMode")
        blendFilter?.setValue(ciImage, forKey: kCIInputImageKey)
        blendFilter?.setValue(scaledGrain, forKey: kCIInputBackgroundImageKey)
        guard let blendedImage = blendFilter?.outputImage else { return image }
        let opacityFilter = CIFilter(name: "CIColorMatrix")
        opacityFilter?.setValue(blendedImage, forKey: kCIInputImageKey)
        opacityFilter?.setValue(CIVector(x: 0, y: 0, z: 0, w: CGFloat(intensity * 0.3)), forKey: "inputAVector")
        guard let finalImage = opacityFilter?.outputImage else { return image }
        let context = CIContext()
        guard let cgImage = context.createCGImage(finalImage, from: finalImage.extent) else { return image }
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }
    
    private func applyFadeEffect(to image: UIImage, intensity: CGFloat) -> UIImage? {
        guard let ciImage = CIImage(image: image) else { return image }
        // Applica solo il fade, non toccare luminosità/contrasto/saturazione
        let colorFilter = CIFilter.colorMatrix()
        colorFilter.inputImage = ciImage
        // Matrice per un leggero tono caldo/vintage
        let fadeIntensity = CGFloat(intensity * 0.15)
        colorFilter.rVector = CIVector(x: 1.0 + fadeIntensity, y: fadeIntensity * 0.5, z: 0, w: 0)
        colorFilter.gVector = CIVector(x: fadeIntensity * 0.3, y: 1.0, z: fadeIntensity * 0.2, w: 0)
        colorFilter.bVector = CIVector(x: 0, y: fadeIntensity * 0.1, z: 1.0 - fadeIntensity * 0.1, w: 0)
        guard let fadedImage = colorFilter.outputImage else { return image }
        let context = CIContext()
        guard let cgImage = context.createCGImage(fadedImage, from: fadedImage.extent) else { return image }
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
    }
    
    // MARK: - Filter State Management
    
    func saveFilterState(identifier: String, filterName: String?, intensity: CGFloat, adjustments: [String: Any]?) {
        let defaults = UserDefaults.standard
        var editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] ?? [:]
        
        var photoEdits: [String: Any] = [:]
        
        // Salva il filtro selezionato se diverso da normale
        if let filterName = filterName, filterName != "Normale", let index = filterIndex(for: filterName), index > 0 {
            photoEdits["filter"] = filterName
            photoEdits["filterIntensity"] = intensity
        }
        
        // Salva le regolazioni se presenti
        if let adjustments = adjustments, !adjustments.isEmpty {
            photoEdits["adjustments"] = adjustments
        }
        
        // Salva timestamp dell'ultima modifica
        photoEdits["lastEdited"] = Date().timeIntervalSince1970
        
        // Se ci sono modifiche, salvale; altrimenti rimuovi l'entry
        if !photoEdits.isEmpty {
            editedPhotos[identifier] = photoEdits
            print("✅ FilterManager: Stato filtro salvato per foto \(identifier): \(photoEdits)")
        } else {
            editedPhotos.removeValue(forKey: identifier)
            print("🗑️ FilterManager: Nessuna modifica da salvare, rimossa entry per foto \(identifier)")
        }
        
        defaults.set(editedPhotos, forKey: "EditedPhotos")
        defaults.synchronize()
    }
    
    func loadFilterState(identifier: String) -> (filterIndex: Int, intensity: CGFloat, adjustments: [String: Any]?) {
        let defaults = UserDefaults.standard
        
        guard let editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]],
              let photoEdits = editedPhotos[identifier] else {
            print("ℹ️ FilterManager: Nessuna modifica salvata trovata per foto \(identifier)")
            return (0, 1.0, nil)
        }
        
        var filterIndex = 0
        var intensity: CGFloat = 1.0
        var adjustments: [String: Any]? = nil
        
        // Carica il filtro salvato
        if let savedFilter = photoEdits["filter"] as? String,
           let index = self.filterIndex(for: savedFilter) {
            filterIndex = index
            intensity = photoEdits["filterIntensity"] as? CGFloat ?? 1.0
            print("✅ FilterManager: Filtro \(savedFilter) caricato all'indice \(index) con intensità \(intensity)")
        }
        
        // Carica le regolazioni salvate
        if let savedAdjustments = photoEdits["adjustments"] as? [String: Any] {
            adjustments = savedAdjustments
            print("✅ FilterManager: Regolazioni caricate: \(savedAdjustments)")
        }
        
        return (filterIndex, intensity, adjustments)
    }
    
    func removeFilterState(identifier: String) {
        let defaults = UserDefaults.standard
        var editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] ?? [:]
        editedPhotos.removeValue(forKey: identifier)
        defaults.set(editedPhotos, forKey: "EditedPhotos")
        defaults.synchronize()
        print("🗑️ FilterManager: Stato filtro rimosso per foto \(identifier)")
    }
    
    // MARK: - Convenience Methods
    
    struct FilterInfo {
        let name: String
        let displayName: String
        let thumbnailName: String
        let index: Int
    }
    
    func getAllFiltersInfo() -> [FilterInfo] {
        return filters.enumerated().map { index, filterName in
            FilterInfo(
                name: filterName,
                displayName: displayName(for: filterName),
                thumbnailName: thumbnailName(at: index),
                index: index
            )
        }
    }
    
    func getFilterInfo(at index: Int) -> FilterInfo? {
        guard index >= 0 && index < filters.count else { return nil }
        let filterName = filters[index]
        return FilterInfo(
            name: filterName,
            displayName: displayName(for: filterName),
            thumbnailName: thumbnailName(at: index),
            index: index
        )
    }
    
    // MARK: - GPU Optimized Methods
    
    /// Applica un filtro direttamente su CIImage per performance GPU ottimali
    func applyCIFilter(named filterName: String, to ciImage: CIImage, context: CIContext) -> CIImage? {
        return autoreleasepool { () -> CIImage? in
            // Per ora convertiamo attraverso UIImage, ma in futuro possiamo ottimizzare
            // creando versioni CIImage native per ogni filtro
            guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent) else {
                return nil
            }
            
            // PRESERVA ORIENTAMENTO: Estrae l'orientamento dal CIImage metadata se disponibile
            let imageOrientation: UIImage.Orientation
            if let orientationProperty = ciImage.properties[kCGImagePropertyOrientation as String] as? NSNumber {
                imageOrientation = UIImage.Orientation(rawValue: orientationProperty.intValue) ?? .up
            } else {
                imageOrientation = .up
            }
            
            let uiImage = UIImage(cgImage: cgImage, scale: 1.0, orientation: imageOrientation)
            guard let filteredUIImage = applyFilter(named: filterName, to: uiImage),
                  let filteredCIImage = CIImage(image: filteredUIImage) else {
                return nil
            }
            return filteredCIImage
        }
    }
}
