import CoreImage

/// Grana della pellicola: quella dei filtri e quella dello strumento, in foto, fotocamera e video.
///
/// - Il disegno sono grumi morbidi e irregolari di due misure, non rumore a pixel.
/// - Si vede nei mezzi toni e sfuma verso il bianco e il nero, come in una stampa: prima era uguale
///   dappertutto, anche sul bianco.
/// - A colori ogni strato ha una parte di grana sua; sui grigi, e quindi in bianco e nero, resta neutra.
/// - Non cambia la luminosità media.
/// - La misura è una frazione dell'immagine: anteprima, file a piena risoluzione e video hanno la stessa
///   grana, nello stesso punto.
struct FilmGrain: Equatable {
    /// Ampiezza nei mezzi toni (deviazione standard, valori 0…1)
    var strength: Double
    /// Misura del granello, in pixel di un'immagine col lato lungo di `referenceSide`
    var size: Double
    /// Parte della grana diversa in ogni canale, 0…1
    var chroma = 0.06
    /// Disegno: nei video cambia a ogni fotogramma, o la grana resterebbe ferma come un vetro sporco
    var seed = 0

    static let referenceSide = 2048.0

    // MARK: - Strumento

    /// `toolSize` predefinito: il più fine
    static let defaultSize: CGFloat = 0.75
    static let sizeRange: ClosedRange<CGFloat> = 0.38...0.75

    /// La grana dello strumento dell'editor e della fotocamera.
    /// - Parameter toolSize: il valore salvato nelle modifiche: più è piccolo, più la grana è grossa.
    init(intensity: CGFloat, toolSize: CGFloat, seed: Int = 0) {
        let toolSize = min(max(toolSize, Self.sizeRange.lowerBound), Self.sizeRange.upperBound)
        self.init(strength: Self.toolStrength * Double(min(max(intensity, 0), 1)), size: 1 / Double(toolSize), seed: seed)
    }

    init(strength: Double, size: Double, chroma: Double = 0.06, seed: Int = 0) {
        self.strength = strength
        self.size = size
        self.chroma = chroma
        self.seed = seed
    }

    private static let toolStrength = 0.075

    /// Un disegno diverso 24 volte al secondo, come i fotogrammi di una pellicola. Dipende solo dal
    /// tempo: anteprima ed esportazione di un video hanno la stessa grana.
    static func seed(at seconds: Double) -> Int {
        guard seconds.isFinite, seconds >= 0 else { return 0 }
        return Int((seconds * 24 + 0.001).truncatingRemainder(dividingBy: 4096))
    }

    // MARK: - Kernel

    fileprivate static let kernel: CIColorKernel? = {
        do {
            return try CIKernel.kernels(withMetalString: source).first as? CIColorKernel
        } catch {
            camLog("❌ Kernel della grana non compilato: \(error)")
            return nil
        }
    }()

    private static let source = """
    #include <CoreImage/CoreImage.h>
    using namespace metal;

    // Tre numeri casuali indipendenti in [-1, 1] per ogni punto della griglia
    static float3 grainHash(int2 cell, uint seed) {
        uint3 v = uint3(uint(cell.x), uint(cell.y), seed) * 1664525u + 1013904223u;
        v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
        v ^= v >> 16u;
        v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
        return float3(v >> 8u) * (2.0 / 16777215.0) - 1.0;
    }

    // Grumi morbidi: la griglia casuale interpolata con una B-spline quadratica (varianza 1)
    static float3 grainLayer(float2 p, uint seed) {
        float2 cell = floor(p);
        float2 f = p - cell - 0.5;
        float2 w[3] = { 0.5 * (0.5 - f) * (0.5 - f), 0.75 - f * f, 0.5 * (0.5 + f) * (0.5 + f) };
        float3 sum = float3(0.0);
        for (int y = 0; y < 3; y++) {
            for (int x = 0; x < 3; x++) {
                sum += w[x].x * w[y].y * grainHash(int2(cell) + int2(x - 1, y - 1), seed);
            }
        }
        return sum * 3.15;
    }

    // Quanta grana si vede a ogni tono: massima a un terzo della scala, quasi nulla nel nero e nel bianco
    static float3 grainResponse(float3 v) {
        return 0.12 + 0.88 * pow(v, 0.6) * pow(1.0 - v, 1.2) / 0.318;
    }

    [[stitchable]] float4 filmGrain(coreimage::sample_t s, float2 origin, float cell, float strength,
                                    float chroma, float seed, coreimage::destination dest) {
        float3 color = clamp(s.rgb, 0.0, 1.0);
        float2 p = (dest.coord() - origin) / cell;
        // Il secondo strato è più largo e ruotato: nasconde la griglia e raggruppa i granelli
        float2 q = float2(0.788 * p.x - 0.616 * p.y, 0.616 * p.x + 0.788 * p.y) / 2.6;
        uint k = uint(seed) * 2u;
        float3 noise = 0.85 * grainLayer(p, k) + 0.53 * grainLayer(q + 1000.0, k + 1u);

        float saturation = max3(color.r, color.g, color.b) - min3(color.r, color.g, color.b);
        float own = chroma * smoothstep(0.0, 0.10, saturation);
        // Il disegno comune è il primo canale più il secondo: indipendente da ogni canale non si può,
        // ma la varianza resta 1
        float common = (noise.r + noise.g + noise.b) * 0.57735;
        float3 mixed = common * sqrt(1.0 - own) + (noise - common * 0.57735) * sqrt(own * 1.5);

        float luma = dot(color, float3(0.2126, 0.7152, 0.0722));
        float3 response = grainResponse(mix(float3(luma), color, 0.5));
        return float4(clamp(color + mixed * response * strength, 0.0, 1.0), s.a);
    }
    """
}

/// La grana incorporata in un filtro.
struct FilmGrainOptions: Equatable {
    /// `false`: solo il colore del filtro, senza granelli (miniature, confronti)
    var enabled = true
    /// Disegno, vedi `FilmGrain.seed`
    var seed = 0

    static let standard = FilmGrainOptions()
    static let averaged = FilmGrainOptions(enabled: false)
}

extension CIImage {
    /// La grana di un filtro. `amount` è la quantità della ricetta: le pellicole più sensibili ne hanno
    /// di più e con granelli un po' più grossi.
    func filterGrain(amount: Double, contrast: Double = 1.1, brightness: Double = -0.02,
                     options: FilmGrainOptions = .standard) -> CIImage {
        let toned = grainVeil(amount: amount, contrast: contrast, brightness: brightness)
        guard options.enabled else { return toned }
        // Un disegno diverso da quello dello strumento: lo stesso a due misure, sovrapposto, forma striature
        return toned.addingFilmGrain(FilmGrain(strength: amount * 0.12, size: 1 + amount * 2, seed: options.seed + 5000))
    }

    /// Il velo della grana dei filtri originali (rumore grigio in soft light) ridotto al suo colore medio:
    /// fa parte del look, la grana vera si aggiunge dopo senza toccare i toni.
    /// I numeri sono la media di `CIRandomGenerator`, che le vecchie ricette usavano come rumore.
    private func grainVeil(amount: Double, contrast: Double = 1.1, brightness: Double = -0.02) -> CIImage {
        let zero = CIVector(x: 0, y: 0, z: 0, w: 0)
        return applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": zero, "inputGVector": zero, "inputBVector": zero, "inputAVector": zero,
            "inputBiasVector": CIVector(x: 0.99603, y: 0.99620, z: 0.99819, w: 0.50104)
        ])
        .colorControls(saturation: 0, contrast: contrast, brightness: brightness)
        .applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: amount)])
        .applyingFilter("CISoftLightBlendMode", parameters: [kCIInputBackgroundImageKey: self])
        // La costante aggiunta all'alpha rende l'immagine infinita
        .cropped(to: extent)
    }

    /// Aggiunge la grana. I valori devono essere non lineari (sRGB o Display P3) e in [0, 1].
    func addingFilmGrain(_ grain: FilmGrain) -> CIImage {
        guard grain.strength > 0, !extent.isInfinite, !extent.isEmpty, let kernel = FilmGrain.kernel else { return self }
        let cell = grain.size * Double(max(extent.width, extent.height)) / FilmGrain.referenceSide
        return kernel.apply(extent: extent, arguments: [
            self, CIVector(x: extent.minX, y: extent.minY), max(cell, 0.5), grain.strength, grain.chroma, Double(grain.seed)
        ]) ?? self
    }
}
