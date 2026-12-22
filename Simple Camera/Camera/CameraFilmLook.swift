import CoreImage

/// I look dei filtri disponibili in fotocamera, come grafo `CIImage` puro.
///
/// Sono tutti emulazioni costruite dai datasheet (Kodak, Fujifilm, Ilford) con
/// `Scripts/filmlab/filmlab.py` (21/12/2026): per ritoccarli si cambia `films.json` e si rigenera la LUT.
/// La grana segue i dati dei produttori (Print Grain Index, granularità RMS).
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

    /// La LUT della pellicola (negativo + carta da stampa, o diapositiva per Velvia).
    var lutFile: String {
        switch self {
        case .kodakEktar: return "KodakEktar100"
        case .kodakGold200: return "KodakGold200"
        case .kodakPortra400: return "KodakPortra400"
        case .kodakPortra800: return "KodakPortra800"
        case .cineStill800T: return "CineStill800T"
        case .ilfordHP5: return "IlfordHP5"
        case .fujiVelvia: return "FujiVelvia100"
        }
    }

    /// Quantità di grana. Print Grain Index (stampa 10×15 da 35 mm): Portra 400 37, Gold 200 44,
    /// Portra 800 48, Ektar sotto 25. Velvia: RMS 8. HP5 e Cine 800T: stima.
    private var grainAmount: Double {
        switch self {
        case .kodakEktar: return 0.05
        case .kodakGold200: return 0.12
        case .kodakPortra400: return 0.10
        case .kodakPortra800: return 0.14
        case .cineStill800T: return 0.18
        case .ilfordHP5: return 0.18
        case .fujiVelvia: return 0.04
        }
    }

    /// Applica il look. Se la LUT manca restituisce l'immagine invariata.
    func apply(to image: CIImage, luts: LUTFilterCache, grain options: FilmGrainOptions = .standard) -> CIImage {
        // Cine 800T non ha lo strato antialone: l'alone è luce in più sulla pellicola, quindi prima della LUT
        let exposed = self == .cineStill800T ? image.halation() : image
        guard let lut = exposed.colorCube(named: lutFile, luts: luts) else { return image }
        return lut.filmGrain(amount: grainAmount, options: options)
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

    /// Alone rosso-arancio attorno alle luci forti (halation): la luce che attraversa la pellicola
    /// rimbalza sul fondo e riespone lo strato rosso, in parte il verde. Lavora su valori sRGB in
    /// [0, 1]; il raggio segue la misura dell'immagine, così anteprima, export e video coincidono.
    /// Dentro le zone chiare estese non aggiunge nulla: si vede solo dove la luce confina col buio.
    func halation() -> CIImage {
        let e = extent
        guard !e.isInfinite, !e.isEmpty else { return self }
        let side = max(e.width, e.height)
        let linear = applyingFilter("CISRGBToneCurveToLinear")

        // Quanto ogni punto è una luce forte: 0 sotto il 55 %, 1 al bianco. Pesa poco il blu, che
        // gli strati superiori assorbono: il cielo non fa alone
        let gain = 1 / 0.45
        let row = CIVector(x: 0.50 * gain, y: 0.45 * gain, z: 0.05 * gain, w: 0)
        let lights = linear.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": row, "inputGVector": row, "inputBVector": row,
            "inputBiasVector": CIVector(x: -0.55 * gain, y: -0.55 * gain, z: -0.55 * gain, w: 0)
        ]).clampedToUnitRange()

        // Due raggi: il bordo intenso e la sfumatura larga
        var output = linear
        for (radius, amount) in [(0.004, 0.9), (0.014, 0.7)] {
            output = lights.clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: side * radius])
                .cropped(to: e)
                // Meno la luce stessa: resta solo quello che esce dai suoi bordi
                .subtracting(lights)
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: amount, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: amount * 0.22, y: 0, z: 0, w: 0),
                    "inputBVector": CIVector(x: amount * 0.03, y: 0, z: 0, w: 0)
                ])
                .applyingFilter("CILinearDodgeBlendMode", parameters: [kCIInputBackgroundImageKey: output])
        }
        return output.clampedToUnitRange().applyingFilter("CILinearToSRGBToneCurve").cropped(to: e)
    }

    /// `self − other`, mai sotto zero (immagini opache).
    private func subtracting(_ other: CIImage) -> CIImage {
        other.applyingFilter("CISubtractBlendMode", parameters: [kCIInputBackgroundImageKey: self])
            .clampedToUnitRange()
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
