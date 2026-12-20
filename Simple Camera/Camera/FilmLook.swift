import CoreImage

/// Come trattare la grana incorporata in un filtro (FC5).
struct FilmGrainOptions: Equatable {
    /// `false`: al posto del rumore si usa il suo valore medio, così il colore resta identico
    /// ma senza puntini fermi (video, miniature della barra)
    var enabled = true
    /// Dimensione del granello rispetto all'anteprima: nell'export dell'editor è il rapporto
    /// tra export e anteprima, così la grana ha la stessa misura relativa che si è vista
    var scale: CGFloat = 1

    static let standard = FilmGrainOptions()
    static let averaged = FilmGrainOptions(enabled: false)
}

/// Il look di ogni filtro come grafo `CIImage` puro: una ricetta per filtro, usata da
/// foto, fotocamera e video (vedi `FramePipeline`).
///
/// Le ricette riproducono quello che facevano le vecchie classi (una per filtro, ~320 righe
/// l'una, quasi identiche): stessa LUT, stessi render intermedi a 8 bit (qui `CIColorClamp`),
/// stessa grana. Le differenze reali tra le classi erano solo queste:
/// - **LUT standard** (Sicilian Mood, Expired, Cinematic): LUT → 8 bit → grana 0,18 → 8 bit,
///   su valori sRGB non lineari (contesto con working space sRGB).
/// - **Film**: come sopra, ma con il tone mapper "Film" applicato prima di ognuno dei due
///   render (quindi due volte).
/// - **Expired BW e Sepia**: grana un po' più contrastata. Le vecchie classi applicavano la LUT
///   a valori sRGB *lineari* (rendevano con `CIContext()` di default): il nero diventava grigio
///   158/255 e la foto slavata. Dalla fase filtri (20/12/2026) lavorano in sRGB come gli altri
///   Expired, per cui le LUT sono fatte.
/// - **Pellicole base** (Ektar, Gold, Portra, CineStill, HP5, Velvia): ricette in `CameraFilmLook`.
struct FilmLook: Equatable {

    enum Recipe: Equatable {
        /// Pellicole base, ricette già scritte per la fotocamera
        case classic(CameraFilmLook)
        /// LUT su sRGB non lineare + grana
        case lut(file: String, grain: Double)
        /// LUT + tone mapper Film (due volte) + grana
        case filmLUT(file: String, grain: Double)
        /// LUT + grana con contrasto e luminosità propri (Expired BW/Sepia)
        case gradedGrainLUT(file: String, grain: Double, grainContrast: Double, grainBrightness: Double)
    }

    /// Nome del filtro come in `FilterManager.filters`
    let name: String
    let recipe: Recipe

    /// File LUT usato (senza estensione), se c'è
    var lutFile: String? {
        switch recipe {
        case .classic(let look): return look.lutFile
        case .lut(let file, _), .filmLUT(let file, _), .gradedGrainLUT(let file, _, _, _): return file
        }
    }

    /// Lo spazio colore in cui lavora la ricetta (i valori sono limitati a [0, 1])
    var colorSpace: CGColorSpace { FilmLook.sRGB }

    static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Applica la ricetta a un'immagine già in `colorSpace` e limitata a [0, 1].
    /// - Parameter grain: grana del filtro (vedi `FilmGrainOptions`).
    func apply(to image: CIImage, luts: LUTFilterCache, grain options: FilmGrainOptions = .standard) -> CIImage {
        switch recipe {
        case .classic(let look):
            return look.apply(to: image, luts: luts, grain: options)

        case .lut(let file, let grain):
            guard let lut = image.colorCube(named: file, luts: luts) else { return image }
            return lut.clampedToUnitRange().filmGrain(amount: grain, options: options)

        case .filmLUT(let file, let grain):
            guard let lut = image.colorCube(named: file, luts: luts) else { return image }
            return lut.filmToneMapped().clampedToUnitRange()
                .filmGrain(amount: grain, options: options)
                .filmToneMapped()

        case .gradedGrainLUT(let file, let grain, let contrast, let brightness):
            guard let lut = image.colorCube(named: file, luts: luts) else { return image }
            return lut.clampedToUnitRange()
                .filmGrain(amount: grain, contrast: contrast, brightness: brightness, options: options)
        }
    }

    // MARK: - Catalogo

    static let all: [FilmLook] = {
        var looks = CameraFilmLook.allCases.map { FilmLook(name: $0.filterName, recipe: .classic($0)) }
        looks += FilterCatalog.sicilianMoodNumbers.map { FilmLook(name: "Sicilian Mood \($0)", recipe: .lut(file: "sicilianmood\($0)", grain: 0.18)) }
        looks += FilterCatalog.filmNumbers.map { FilmLook(name: "Film \($0)", recipe: .filmLUT(file: "FILM \($0)", grain: 0.18)) }
        looks += FilterCatalog.expiredNumbers.map { FilmLook(name: "Expired \($0)", recipe: .lut(file: "EXPIRED \($0)", grain: 0.18)) }
        looks.append(FilmLook(name: "Expired BW", recipe: .gradedGrainLUT(file: "EXPIRED 18 BW", grain: 0.22,
                                                                      grainContrast: 1.2, grainBrightness: -0.03)))
        looks.append(FilmLook(name: "Expired Sepia", recipe: .gradedGrainLUT(file: "EXPIRED 19 SEPIA", grain: 0.19,
                                                                         grainContrast: 1.1, grainBrightness: -0.02)))
        looks += FilterCatalog.cinematicNumbers.map { FilmLook(name: "Cinematic \($0)", recipe: .lut(file: "CINEMATIC \($0)", grain: 0.18)) }
        return looks
    }()

    private static let byName: [String: FilmLook] = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })

    /// La ricetta per un nome salvato (i filtri tolti usano quella del sostituto)
    static func named(_ name: String) -> FilmLook? { byName[FilterCatalog.currentID(for: name)] }
}

// MARK: - Tone mapper dei filtri Film

extension CIImage {

    /// Ex `FilmPremiumToneMapper.normalizeBrightness`: tiene a bada le LUT "Film" senza
    /// affondare i mezzitoni.
    func filmToneMapped() -> CIImage {
        let extent = self.extent
        return self
            .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: -0.06])
            .applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputHighlightAmount": 0.82,
                "inputShadowAmount": 0.08
            ])
            .applyingFilter("CIToneCurve", parameters: [
                "inputPoint0": CIVector(x: 0.0, y: 0.0),
                "inputPoint1": CIVector(x: 0.25, y: 0.26),
                "inputPoint2": CIVector(x: 0.5, y: 0.53),
                "inputPoint3": CIVector(x: 0.75, y: 0.77),
                "inputPoint4": CIVector(x: 1.0, y: 0.97)
            ])
            .cropped(to: extent)
    }
}
