import CoreImage

/// I look dei filtri disponibili in fotocamera, come grafo `CIImage` puro.
///
/// Ogni ricetta riproduce quello che fa oggi la classe del filtro (in `Freefilters/`),
/// compreso il ramo che viene davvero eseguito: Ektar, Portra 400, Ilford HP5 e Velvia
/// provano una dimensione della LUT che non corrisponde al file, `CIColorCube` rifiuta i
/// dati e finiscono nel loro filtro di riserva. Quel look è quello che gli utenti vedono,
/// quindi è quello riprodotto qui (scelta confermata, dicembre 2026).
///
/// Le ricette lavorano su valori sRGB non lineari, come le classi originali
/// (che rendevano con working space sRGB): la conversione la fa `FramePipeline`.
enum CameraFilmLook: String, CaseIterable {
    case kodakEktar = "Kodak Ektar"
    case kodakGold200 = "KodakGold200"
    case kodakPortra400 = "KodakPortra400"
    case kodakPortra800 = "KodakPortra800"
    case cineStill800T = "CineStill800T"
    case ilfordHP5 = "Ilford HP5"
    case fujiVelvia = "Fuji Velvia"

    /// Il nome usato in `FilterManager` e nella barra filtri della fotocamera.
    var filterName: String { rawValue }

    init?(filterName: String) {
        self.init(rawValue: filterName)
    }

    /// La LUT davvero usata (Ektar, Portra 400, HP5 e Velvia non la usano: vedi sopra)
    var lutFile: String? {
        switch self {
        case .kodakGold200: return "KodakGold200"
        case .kodakPortra800: return "KodakPortra800"
        case .cineStill800T: return "CineStill800T"
        case .kodakEktar, .kodakPortra400, .ilfordHP5, .fujiVelvia: return nil
        }
    }

    /// Applica il look. Se la LUT necessaria manca restituisce l'immagine invariata,
    /// come faceva il vecchio percorso quando il filtro falliva.
    func apply(to image: CIImage, luts: LUTFilterCache, grain options: FilmGrainOptions = .standard) -> CIImage {
        switch self {
        case .kodakEktar:
            // KodakEktarFilter.applyEktarFallbackFilter
            return image
                .colorControls(saturation: 1.15, contrast: 1.05, brightness: 0.03)
                .temperature(targetNeutral: 6000)

        case .kodakGold200:
            // KodakGoldFilter.applyKodakGold: LUT 32³ + grana 0.12
            guard let lut = image.colorCube(named: "KodakGold200", luts: luts) else { return image }
            return lut.filmGrain(amount: 0.12, options: options)

        case .kodakPortra400:
            // KodakPortra400Filter.applyPortra400FallbackFilter
            return image
                .colorControls(saturation: 1.08, contrast: 0.95, brightness: 0.02)
                .temperature(targetNeutral: 6200)

        case .kodakPortra800:
            // KodakPortra800Filter.applyKodakPortra800: LUT 64³ + grana 0.22
            guard let lut = image.colorCube(named: "KodakPortra800", luts: luts) else { return image }
            return lut.filmGrain(amount: 0.22, options: options)

        case .cineStill800T:
            // CineStill800TFilter.apply: LUT 64³, render intermedio a 8 bit, poi grana 0.18
            guard let lut = image.colorCube(named: "CineStill800T", luts: luts) else { return image }
            return lut.clampedToUnitRange().filmGrain(amount: 0.18, options: options)

        case .ilfordHP5:
            // IlfordHP5Filter.applyBWFallbackFilter
            return image
                .colorManagedFilter("CIPhotoEffectMono", valuesIn: FilmLook.sRGB)
                .colorControls(saturation: 0.0, contrast: 0.95, brightness: 0.05)
                .applyingFilter("CISepiaTone", parameters: [kCIInputIntensityKey: 0.1])
                .vignette(intensity: 0.2, radius: 1.0)

        case .fujiVelvia:
            // FujiVelviaFilter.applyVelviaFallbackFilter
            return image
                .colorControls(saturation: 1.25, contrast: 1.08, brightness: 0.02)
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 1.1, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: 1.05, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: 0.95, w: 0)
                ])
                .temperature(targetNeutral: 6200)
        }
    }
}

// MARK: - Mattoni comuni

extension CIImage {

    func colorControls(saturation: Double = 1, contrast: Double = 1, brightness: Double = 0) -> CIImage {
        applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: saturation,
            kCIInputContrastKey: contrast,
            kCIInputBrightnessKey: brightness
        ])
    }

    /// Bilanciamento del bianco da 6500 K verso `targetNeutral`, come nei filtri originali.
    func temperature(targetNeutral: Double) -> CIImage {
        applyingFilter("CITemperatureAndTint", parameters: [
            "inputNeutral": CIVector(x: 6500, y: 0),
            "inputTargetNeutral": CIVector(x: targetNeutral, y: 0)
        ])
    }

    /// Per i filtri che convertono i colori dal working space del contesto (come
    /// `CIPhotoEffectMono`): i valori della ricetta sono codificati in `space`, quindi li
    /// porta nel working space, applica il filtro e li riporta in `space`. Così il risultato
    /// non dipende dal contesto che rende (editor lineare, fotocamera P3).
    func colorManagedFilter(_ name: String, valuesIn space: CGColorSpace) -> CIImage {
        guard let working = matchedToWorkingSpace(from: space) else { return applyingFilter(name) }
        let output = working.applyingFilter(name)
        return output.matchedFromWorkingSpace(to: space) ?? output
    }

    /// `CIVignette` senza archi neri: il filtro è nero pieno oltre una distanza pari al lato
    /// corto dell'immagine (il raggio non la cambia), quindi sulle immagini più strette di
    /// ~1,73:1 (video 9:16, foto 9:19,5) gli angoli diventavano neri. Lì si calcola su un
    /// quadrato col lato lungo (bordi estesi) e si ritaglia; fino a 1,6:1 resta identica.
    func vignette(intensity: Double, radius: Double) -> CIImage {
        let e = extent
        let aspect = max(e.width, e.height) / max(min(e.width, e.height), 1)
        var input = self
        if aspect > 1.6 {
            let side = max(e.width, e.height)
            input = clampedToExtent()
                .cropped(to: CGRect(x: e.midX - side / 2, y: e.midY - side / 2, width: side, height: side))
        }
        return input.applyingFilter("CIVignette", parameters: [kCIInputRadiusKey: radius,
                                                               kCIInputIntensityKey: intensity])
            .cropped(to: e)
    }

    /// Limita i valori a [0, 1], come un render intermedio in un'immagine a 8 bit.
    func clampedToUnitRange() -> CIImage {
        applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1)
        ])
    }

    /// Applica una LUT dalla cache. `nil` se la LUT non è disponibile.
    func colorCube(named name: String, luts: LUTFilterCache) -> CIImage? {
        guard let cube = luts.cube(named: name) else { return nil }
        return applyingFilter("CIColorCube", parameters: [
            "inputCubeDimension": cube.dimension,
            "inputCubeData": cube.data
        ])
    }

    /// Grana incorporata nei filtri (`applyGrainToCIImage` delle vecchie classi):
    /// rumore grigio con alpha = `amount`, fuso in soft light sopra l'immagine.
    /// - Parameter options: `enabled == false` usa al posto del rumore il suo valore medio
    ///   (colore e alpha medi del generatore): stesso effetto sul tono, senza puntini.
    ///   `scale` ingrandisce il granello (export più grande dell'anteprima).
    func filmGrain(amount: Double, contrast: Double = 1.1, brightness: Double = -0.02,
                   options: FilmGrainOptions = .standard) -> CIImage {
        guard let random = CIFilter(name: "CIRandomGenerator")?.outputImage else { return self }
        let noise = options.enabled
            ? random
            : random.applyingFilter("CIAreaAverage", parameters: [
                kCIInputExtentKey: CIVector(cgRect: CGRect(x: 0, y: 0, width: 256, height: 256))
              ]).clampedToExtent()
        let grainAmount = max(0.0, min(0.5, amount))
        let scale = 1.2 * max(1, options.scale)
        let grain = noise
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .cropped(to: extent)
            .colorControls(saturation: 0.0, contrast: contrast, brightness: brightness)
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 1, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 1, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: grainAmount)
            ])
        return grain.applyingFilter("CISoftLightBlendMode", parameters: [
            kCIInputBackgroundImageKey: self
        ])
    }
}
