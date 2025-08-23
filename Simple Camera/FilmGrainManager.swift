import Foundation
import CoreImage
import CoreGraphics
import Foundation
import CoreImage
import CoreGraphics

#if canImport(UIKit)
import UIKit
import MetalKit
#endif

// MARK: - Film Grain Types and Configuration

enum FilmGrainType: String, CaseIterable {
case none = "Nessuna"
case ex1  = "EX 1"
case ex2  = "EX 2"
case og1  = "OG 1"
case og2  = "OG 2"

var displayName: String {
    return self.rawValue
}

var description: String {
    switch self {
    case .none:
        return "Nessuna grana"
    case .ex1:
        return "Grana personalizzata EX 1"
    case .ex2:
        return "Grana personalizzata EX 2"
    case .og1:
        return "Grana personalizzata OG 1"
    case .og2:
        return "Grana personalizzata OG 2"
    }
}

// Parametri per il tipo di grana
var parameters: GrainParameters {
    switch self {
    case .none:
        return GrainParameters(intensity: 0.0, uvScale: 1.0)
    case .ex1, .ex2, .og1, .og2:
        return GrainParameters(intensity: 1.0, uvScale: 2.0)
    }
}

// Icone per rappresentare i tipi
var iconName: String {
    switch self {
    case .none:
        return "nosign"
    case .ex1, .ex2, .og1, .og2:
        return "sparkles"
    }
}

// Nome del file PNG per la texture negli Assets
var textureFileName: String {
    switch self {
    case .none:
        return ""
    case .ex1:
        return "grain_ex1"
    case .ex2:
        return "grain_ex2"
    case .og1:
        return "grain_og1"
    case .og2:
        return "grain_og2"
    }
}
}

struct GrainParameters {
let intensity: CGFloat     // Intensità dell'effetto (0.0-2.0+)
let uvScale: CGFloat       // Scala della texture UV
}


private struct GrainCacheKey: Hashable {
let type: FilmGrainType
let w: Int
let h: Int
}

// MARK: - Film Grain Manager

class FilmGrainManager {
static let shared = FilmGrainManager()

// Context GPU condiviso per performance ottimali
private let gpuContext = CIContext(options: [
    CIContextOption.useSoftwareRenderer: false,
    CIContextOption.priorityRequestLow: false,
    CIContextOption.cacheIntermediates: true
])

// Coda di render dedicata per coalesciare gli aggiornamenti dello slider senza bloccare la main
private let renderQueue = DispatchQueue(label: "filmgrain.render.queue", qos: .userInitiated)

// Context "veloce" per preview (8-bit) per ridurre il costo per frame
private lazy var previewContext: CIContext = {
    let options: [CIContextOption: Any] = [
        .useSoftwareRenderer: false,
        .cacheIntermediates: true,
        .priorityRequestLow: false,
        .workingFormat: CIFormat.RGBA8,
        .outputColorSpace: CGColorSpaceCreateDeviceRGB(),
        .workingColorSpace: CGColorSpaceCreateDeviceRGB()
    ]
    return CIContext(options: options)
}()

#if canImport(MetalKit)
    // Dispositivo Metal condiviso
    let metalDevice: MTLDevice? = MTLCreateSystemDefaultDevice()
#endif

    /// Scala una CIImage mantenendo qualità (Lanczos). scale = 1 mantiene la dimensione.
    private func scaledImage(_ ci: CIImage, scale: CGFloat) -> CIImage {
        guard scale > 0, scale != 1 else { return ci }
        let s = CIFilter(name: "CILanczosScaleTransform")!
        s.setValue(ci, forKey: kCIInputImageKey)
        s.setValue(scale, forKey: kCIInputScaleKey)
        s.setValue(1.0, forKey: kCIInputAspectRatioKey)
        return s.outputImage ?? ci.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    }

// Cache delle texture di grana pre-convertite in CIImage per GPU
private var grainTextureCache: [FilmGrainType: CIImage] = [:]

// Cache della grana già scalata/croppata alla dimensione dell'immagine
private var scaledGrainCache: [GrainCacheKey: CIImage] = [:]

// Filtri riutilizzabili per evitare continue allocazioni quando cambia l'intensità
private lazy var softLightFilter = CIFilter(name: "CISoftLightBlendMode")
private lazy var opacityFilter = CIFilter(name: "CIColorMatrix")

private init() {
    #if canImport(UIKit)
    // Pre-carica tutte le texture di grana all'inizializzazione
    preloadGrainTextures()
    #endif
}

#if canImport(UIKit)
/// Pre-carica tutte le texture di grana in formato CIImage per massimizzare le performance GPU
private func preloadGrainTextures() {
    for grainType in FilmGrainType.allCases {
        if grainType != .none, let texture = loadGrainTexture(for: grainType) {
            grainTextureCache[grainType] = CIImage(image: texture)
            print("🎥 GPU: Texture pre-caricata per \(grainType.displayName)")
        }
    }
}

/// Restituisce la grana già scalata e croppata sull'extent dell'immagine base (con cache)
private func scaledGrain(for extent: CGRect, type: FilmGrainType, parameters: GrainParameters) -> CIImage? {
    let key = GrainCacheKey(type: type, w: Int(extent.width.rounded()), h: Int(extent.height.rounded()))
    if let cached = scaledGrainCache[key] {
        return cached
    }
    guard let baseGrain = grainTextureCache[type] else { return nil }

    let scaleX = extent.width  / baseGrain.extent.width  * parameters.uvScale
    let scaleY = extent.height / baseGrain.extent.height * parameters.uvScale
    let scaled = baseGrain.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
    let cropped = scaled.cropped(to: extent)
    scaledGrainCache[key] = cropped
    return cropped
}

// Carica una texture di grana da file PNG negli Assets
private func loadGrainTexture(for type: FilmGrainType) -> UIImage? {
    guard type != .none else { return nil }
    
    let fileName = type.textureFileName
    print("🎥 loadGrainTexture: Loading texture \(fileName) from Assets")
    
    // Carica direttamente dagli Assets.xcassets
    if let bundleImage = UIImage(named: fileName) {
        print("🎥 loadGrainTexture: ✅ Loaded from Assets: \(fileName)")
        return bundleImage
    }
    
    // Nessun PNG trovato negli Assets - usa un'immagine grigia semplice
    print("🎥 loadGrainTexture: ⚠️ PNG not found in Assets, using simple gray texture")
    return createSimpleGrayTexture()
}

// Crea una texture grigia semplice come fallback
private func createSimpleGrayTexture() -> UIImage? {
    let size = CGSize(width: 512, height: 512)
    
    UIGraphicsBeginImageContextWithOptions(size, false, 1.0)
    guard let context = UIGraphicsGetCurrentContext() else { return nil }
    
    // Riempi con grigio medio
    context.setFillColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1.0))
    context.fill(CGRect(origin: .zero, size: size))
    
    let image = UIGraphicsGetImageFromCurrentImageContext()
    UIGraphicsEndImageContext()
    
    return image
}

/// Versione GPU-ottimizzata che lavora direttamente con CIImage (RACCOMANDATO)
func applyGrainGPUOptimized(
    to ciImage: CIImage,
    type: FilmGrainType,
    globalIntensity: CGFloat = 1.0,
    sharedContext: CIContext? = nil
) -> CIImage? {
    guard type != .none, globalIntensity > 0.0 else {
        return ciImage
    }

    let _ = sharedContext ?? gpuContext // manteniamo la firma, ma riutilizziamo il context interno

    // Ottieni i parametri e la grana già scalata/croppata all'extent dell'immagine
    let params = type.parameters
    guard let scaledGrain = scaledGrain(for: ciImage.extent, type: type, parameters: params) else {
        return ciImage
    }

    // Intensità finale (clamp per evitare valori eccessivi)
    let finalAlpha = max(0.0, min(1.0, params.intensity * globalIntensity))

    // Applica Soft Light con alpha regolabile (riutilizzando filtri)
    return applyGrainSoftLightGPU(baseImage: ciImage, grain: scaledGrain, alpha: finalAlpha)
}

/// Soft Light con alpha variabile (riutilizza i filtri per aggiornamenti super fluidi dell'intensità)
private func applyGrainSoftLightGPU(baseImage: CIImage, grain: CIImage, alpha: CGFloat) -> CIImage {
    guard let opacityFilter = self.opacityFilter, let softLightFilter = self.softLightFilter else {
        return baseImage
    }
    // 1) Imposta alpha della grana via CIColorMatrix (molto economico e senza CPU round-trip)
    opacityFilter.setValue(grain, forKey: kCIInputImageKey)
    opacityFilter.setValue(CIVector(x: 1, y: 0, z: 0, w: 0), forKey: "inputRVector")
    opacityFilter.setValue(CIVector(x: 0, y: 1, z: 0, w: 0), forKey: "inputGVector")
    opacityFilter.setValue(CIVector(x: 0, y: 0, z: 1, w: 0), forKey: "inputBVector")
    // Usa una curva leggermente più dolce per alpha (evita salti al minimo)
    let easedAlpha = max(0, min(1, alpha))
    opacityFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: easedAlpha), forKey: "inputAVector")
    opacityFilter.setValue(CIVector(x: 0, y: 0, z: 0, w: 0), forKey: "inputBiasVector")
    guard let grainWithAlpha = opacityFilter.outputImage else { return baseImage }

    // 2) Applica Soft Light (GPU) con la grana alpha-modulata
    softLightFilter.setValue(baseImage, forKey: kCIInputImageKey)
    softLightFilter.setValue(grainWithAlpha, forKey: kCIInputBackgroundImageKey)
    return softLightFilter.outputImage ?? baseImage
}


// Applica la grana all'immagine usando i parametri del tipo selezionato
func applyGrain(
    to image: UIImage,
    type: FilmGrainType,
    globalIntensity: CGFloat = 1.0
) -> UIImage? {
    print("🎥 FilmGrainManager: Applying \(type.displayName)")
    
    guard type != .none else { 
        print("🎥 FilmGrainManager: Type is none, returning original")
        return image 
    }
    
    guard let ciImage = CIImage(image: image) else { 
        print("🎥 FilmGrainManager: ❌ Failed to create CIImage")
        return image 
    }
    
    // Usa il context condiviso se fornito, altrimenti quello interno
    let context = gpuContext
    
    // Usa la versione GPU ottimizzata se disponibile
    if let grainedCIImage = applyGrainGPUOptimized(to: ciImage, type: type, globalIntensity: globalIntensity, sharedContext: context) {
        if let cgImage = context.createCGImage(grainedCIImage, from: grainedCIImage.extent) {
            return UIImage(cgImage: cgImage, scale: image.scale, orientation: image.imageOrientation)
        }
    }
    // Fallback al metodo legacy se necessario
    return image
}

/// Svuota le cache quando cambia drasticamente la dimensione dell'immagine (es. rotazione)
func clearGrainCaches() {
    scaledGrainCache.removeAll()
}
// MARK: - Live Session (anteprima ultra‑fluida)
final class GrainRenderSession {
    private let manager: FilmGrainManager
    private let baseCI: CIImage
    private let scaledGrain: CIImage
    private let context: CIContext
    private let originalScale: CGFloat
    private let originalOrientation: UIImage.Orientation
#if canImport(MetalKit)
    private let commandQueue: MTLCommandQueue?
#endif

    /// Inizializzatore con scala (per anteprime leggere durante il drag dello slider)
    convenience init?(manager: FilmGrainManager, baseImage: CIImage, type: FilmGrainType, scale: CGFloat, originalScale: CGFloat = 1.0, originalOrientation: UIImage.Orientation = .up) {
        let s = max(0.25, min(1.0, scale))
        let scaledBase = manager.scaledImage(baseImage, scale: s)
        let ctx = (s < 1.0) ? manager.previewContext : manager.gpuContext
        self.init(manager: manager, baseImage: scaledBase, type: type, context: ctx, originalScale: originalScale, originalOrientation: originalOrientation)
    }

    init?(manager: FilmGrainManager, baseImage: CIImage, type: FilmGrainType, context: CIContext? = nil, originalScale: CGFloat = 1.0, originalOrientation: UIImage.Orientation = .up) {
        guard let grain = manager.scaledGrain(for: baseImage.extent, type: type, parameters: type.parameters) else { return nil }
        self.manager = manager
        self.baseCI = baseImage
        self.scaledGrain = grain
        self.context = context ?? manager.gpuContext
        self.originalScale = originalScale
        self.originalOrientation = originalOrientation
#if canImport(MetalKit)
        self.commandQueue = manager.metalDevice?.makeCommandQueue()
#endif
    }

    /// Render sincrono super rapido: varia solo l'alpha
    func render(alpha: CGFloat) -> CIImage {
        manager.applyGrainSoftLightGPU(baseImage: baseCI, grain: scaledGrain, alpha: max(0, min(1, alpha)))
    }

#if canImport(MetalKit)
    /// Render diretto su MTKView (massima fluidità): disegna la CIImage sul drawable della view
    func renderToMTKView(alpha: CGFloat, mtkView: MTKView) {
        let a = max(0, min(1, alpha))
        guard let queue = commandQueue, let drawable = mtkView.currentDrawable else { return }
        // Calcola immagine CI con la grana
        let ci = manager.applyGrainSoftLightGPU(baseImage: baseCI, grain: scaledGrain, alpha: a)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        // Adatta l'immagine alla drawableSize della view
        let ds = mtkView.drawableSize
        let sx = ds.width  / max(1, ci.extent.width)
        let sy = ds.height / max(1, ci.extent.height)
        let scaledCI = ci.transformed(by: CGAffineTransform(scaleX: sx, y: sy))

        let cmd = queue.makeCommandBuffer()
        context.render(
            scaledCI,
            to: drawable.texture,
            commandBuffer: cmd,
            bounds: CGRect(origin: .zero, size: CGSize(width: ds.width, height: ds.height)),
            colorSpace: colorSpace
        )
        cmd?.present(drawable)
        cmd?.commit()
    }
#endif

    /// Render asincrono su coda dedicata; ritorna su main con UIImage pronto
    func renderAsync(alpha: CGFloat, completion: @escaping (UIImage) -> Void) {
        let a = max(0, min(1, alpha))
        manager.renderQueue.async { [weak self] in
            guard let self = self else { return }
            let ci = self.manager.applyGrainSoftLightGPU(baseImage: self.baseCI, grain: self.scaledGrain, alpha: a)
            
            // CORREZIONE: Conserva l'orientamento e la scala originale
            if let cgImage = self.context.createCGImage(ci, from: ci.extent) {
                let ui = UIImage(cgImage: cgImage, scale: self.originalScale, orientation: self.originalOrientation)
                DispatchQueue.main.async { completion(ui) }
            } else {
                // Fallback senza orientamento (solo in caso di errore)
                let ui = UIImage(ciImage: ci)
                DispatchQueue.main.async { completion(ui) }
            }
        }
    }
}

/// Crea una sessione live per anteprime veloci (riusa grana scalata e contesto)
func makeSession(for baseImage: CIImage, type: FilmGrainType, originalScale: CGFloat = 1.0, originalOrientation: UIImage.Orientation = .up) -> GrainRenderSession? {
    return GrainRenderSession(manager: self, baseImage: baseImage, type: type, originalScale: originalScale, originalOrientation: originalOrientation)
}

/// Sessione ridotta per anteprime mentre l'utente trascina lo slider (es. scale 0.6)
func makeSession(for baseImage: CIImage, type: FilmGrainType, scale: CGFloat, originalScale: CGFloat = 1.0, originalOrientation: UIImage.Orientation = .up) -> GrainRenderSession? {
    return GrainRenderSession(manager: self, baseImage: baseImage, type: type, scale: scale, originalScale: originalScale, originalOrientation: originalOrientation)
}
#endif
}
