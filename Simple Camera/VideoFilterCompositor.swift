import AVFoundation
import CoreImage
import CoreVideo
import UIKit

// MARK: - Custom Video Composition Instruction

class VideoFilterInstruction: NSObject, AVVideoCompositionInstructionProtocol {
    var timeRange: CMTimeRange
    var enablePostProcessing: Bool = true
    var containsTweening: Bool = false
    var requiredSourceTrackIDs: [NSValue]?
    var passthroughTrackID: CMPersistentTrackID = kCMPersistentTrackID_Invalid
    
    // Store the actual track ID for easier access
    let sourceTrackID: CMPersistentTrackID
    let videoTransform: CGAffineTransform
    
    // Filter parameters
    let filterName: String?
    let filterIndex: Int
    let brightness: CGFloat
    let contrast: CGFloat
    let saturation: CGFloat
    let blurIntensity: CGFloat
    let exposure: CGFloat
    let shadows: CGFloat
    let highlights: CGFloat
    let temperature: CGFloat
    let tint: CGFloat
    
    // Old grain system parameters removed
    
    // Film Grain parameters (new VSCO-style system)
    let filmGrainIntensity: CGFloat
    let filmGrainSize: CGFloat
    
    init(timeRange: CMTimeRange,
         sourceTrackID: CMPersistentTrackID,
         videoTransform: CGAffineTransform,
         filterName: String?,
         filterIndex: Int,
         brightness: CGFloat,
         contrast: CGFloat,
         saturation: CGFloat,
         blurIntensity: CGFloat = 0.0,
         exposure: CGFloat,
         shadows: CGFloat,
         highlights: CGFloat,
         temperature: CGFloat,
         tint: CGFloat,
         // Old grain parameters removed
         filmGrainIntensity: CGFloat = 0.0,
         filmGrainSize: CGFloat = 1.0) {
        
        self.timeRange = timeRange
        self.sourceTrackID = sourceTrackID
        self.videoTransform = videoTransform
        self.requiredSourceTrackIDs = [NSNumber(value: Int32(sourceTrackID))]
        self.filterName = filterName
        self.filterIndex = filterIndex
        self.brightness = brightness
        self.contrast = contrast
        self.saturation = saturation
        self.blurIntensity = blurIntensity
        self.exposure = exposure
        self.shadows = shadows
        self.highlights = highlights
        self.temperature = temperature
        self.tint = tint
        // Old grain assignments removed
        self.filmGrainIntensity = filmGrainIntensity
        self.filmGrainSize = filmGrainSize
        
        super.init()
    }
}

class VideoFilterCompositor: NSObject, AVVideoCompositing {
    
    // MARK: - AVVideoCompositing Protocol Properties
    
    var sourcePixelBufferAttributes: [String : Any]? {
        return [
            kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_32BGRA, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
        ]
    }
    
    var requiredPixelBufferAttributesForRenderContext: [String : Any] {
        return [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
    }
    
    // MARK: - Private Properties
    
    private let renderingQueue = DispatchQueue(label: "com.simplecamera.videoFilterCompositor", qos: .userInteractive)
    
    // 🚀 MEMORY FIX: Single unified context to prevent memory fragmentation
    private let ciContext: CIContext = {
        let options: [CIContextOption: Any] = [
            CIContextOption.useSoftwareRenderer: false,
            CIContextOption.cacheIntermediates: false, // ❌ Disable to prevent memory buildup
            CIContextOption.priorityRequestLow: true,
            CIContextOption.allowLowPower: true,
            CIContextOption.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
            CIContextOption.outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
        ]
        return CIContext(options: options)
    }()
    
    /// Stesse ricette di foto e fotocamera (`FilmLook`)
    private let pipeline = FramePipeline.shared
    
    // Performance tracking
    private var lastFilterName: String?
    private var lastLoggedFilterIndex: Int = -1
    
    // 🚀 MEMORY FIX: Remove duplicate render context - use unified ciContext
    
    
    // 🚀 MEMORY FIX: Smart result caching with memory limits
    private var cachedFilterResult: CIImage?
    private var cachedFilterName: String?
    private var frameCount: Int = 0
    private let maxCacheSize: Int = 50 * 1024 * 1024 // 50MB limit
    
    // Performance tracking
    private var lastProcessTime: CFAbsoluteTime = 0
    private var consecutiveSlowFrames: Int = 0
    private var isFilterPrecompiled: Bool = false
    
    // 🚀 MEMORY FIX: Memory monitoring
    private var currentMemoryUsage: Int = 0
    private let memoryWarningThreshold: Int = 100 * 1024 * 1024 // 100MB warning
    
    // MARK: - AVVideoCompositing Protocol Methods
    
    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {
        // Handle render context changes if needed
        print("🎬 VideoFilterCompositor: Render context changed")
        
        // Clear cache when render context changes to avoid stale results
        clearFilterCache()
    }
    
    func startRequest(_ asyncVideoCompositionRequest: AVAsynchronousVideoCompositionRequest) {
        renderingQueue.async { [weak self] in
            self?.processVideoCompositionRequest(asyncVideoCompositionRequest)
        }
    }
    
    // MARK: - Video Processing
    
    /// Carica in anticipo la LUT del filtro, per non decodificarla sul primo frame.
    func preWarmFilter(named filterName: String) {
        LUTFilterCache.shared.preload(filterNamed: filterName)
    }
    
    private func processVideoCompositionRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        guard let instruction = request.videoCompositionInstruction as? VideoFilterInstruction else {
            print("❌ VideoFilterCompositor: Not a VideoFilterInstruction")
            request.finish(with: NSError(domain: "VideoFilterCompositor", code: -1, userInfo: [NSLocalizedDescriptionKey: "Not a VideoFilterInstruction"]))
            return
        }
        
        // Reduced logging for performance
        guard let sourcePixelBuffer = request.sourceFrame(byTrackID: instruction.sourceTrackID) else {
            print("❌ VideoFilterCompositor: No source frame for trackID: \(instruction.sourceTrackID)")
            
            // Try to get any available source frame
            if let availableTrackIDs = instruction.requiredSourceTrackIDs {
                print("🔍 Available track IDs: \(availableTrackIDs)")
                for trackIDValue in availableTrackIDs {
                    if let trackIDNumber = trackIDValue as? NSNumber {
                        let trackID = CMPersistentTrackID(trackIDNumber.int32Value)
                        print("🔍 Trying trackID: \(trackID)")
                        if let buffer = request.sourceFrame(byTrackID: trackID) {
                            print("✅ Found source frame with alternative trackID: \(trackID)")
                            processFrame(buffer, instruction: instruction, request: request)
                            return
                        }
                    }
                }
            }
            
            request.finish(with: NSError(domain: "VideoFilterCompositor", code: -2, userInfo: [NSLocalizedDescriptionKey: "No source frame available"]))
            return
        }
        
        // Process frame without excessive logging for better performance
        processFrame(sourcePixelBuffer, instruction: instruction, request: request)
    }
    
    private func processFrame(_ sourcePixelBuffer: CVPixelBuffer, instruction: VideoFilterInstruction, request: AVAsynchronousVideoCompositionRequest) {
        // 🚀 MEMORY FIX: Use autoreleasepool for each frame to prevent memory buildup
        autoreleasepool {
            let outputSize = request.renderContext.size
            let sourceImage = Self.uprightImage(CIImage(cvPixelBuffer: sourcePixelBuffer),
                                                transform: instruction.videoTransform, size: outputSize)
            let filteredImage = applyFiltersToImage(sourceImage, instruction: instruction, time: request.compositionTime)
            
            // Render filtered image back to pixel buffer
            guard let outputPixelBuffer = request.renderContext.newPixelBuffer() else {
                print("❌ VideoFilterCompositor: Failed to create output pixel buffer")
                request.finish(with: NSError(domain: "VideoFilterCompositor", code: -3, userInfo: [NSLocalizedDescriptionKey: "Failed to create output pixel buffer"]))
                return
            }
            
            let renderRect = CGRect(origin: .zero, size: outputSize)
            
            // 🚀 MEMORY FIX: Clear cache if memory usage is too high before rendering
            if shouldClearCacheForMemory() {
                clearMemoryCache()
            }
            
            // Removed excessive logging for export performance
            ciContext.render(filteredImage, to: outputPixelBuffer, bounds: renderRect, colorSpace: nil)
            
            // Finish the request
            request.finish(withComposedVideoFrame: outputPixelBuffer)
        }
    }
    
    private func applyFiltersToImage(_ sourceImage: CIImage, instruction: VideoFilterInstruction, time: CMTime) -> CIImage {
        var workingImage = sourceImage
        
        // Reduced logging for better performance - only log when necessary
        #if DEBUG
        if instruction.filterIndex != lastLoggedFilterIndex {
            print("🎨 [VideoCompositor] Applying filter: \(instruction.filterName ?? "none") (index: \(instruction.filterIndex))")
            lastLoggedFilterIndex = instruction.filterIndex
        }
        #endif
        
        // 1. Apply color filter if specified
        if let filterName = instruction.filterName, instruction.filterIndex > 0 {
            if let filteredImage = applyColorFilter(to: workingImage, filterName: filterName) {
                workingImage = filteredImage
            }
        }
        
        // 2. Apply adjustments (brightness, contrast, etc.)
        workingImage = applyAdjustments(to: workingImage, instruction: instruction)
        
        // OLD GRAIN SYSTEM REMOVED
        
        // 3. Apply film grain if specified (new VSCO-style system)
        if instruction.filmGrainIntensity > 0.0 {
            workingImage = applyFilmGrainVSCO(to: workingImage, intensity: instruction.filmGrainIntensity,
                                              size: instruction.filmGrainSize, time: time)
        }
        
        return workingImage
    }
    
    /// Il filtro con la stessa ricetta della foto. Senza la grana del filtro: in video
    /// sarebbe un disegno fisso sopra le immagini (il video ha la sua grana animata).
    private func applyColorFilter(to image: CIImage, filterName: String) -> CIImage? {
        guard let look = FilmLook.named(filterName) else { return nil }
        return pipeline.filtered(image, look: look, grain: .averaged)
    }
    
    private func applyAdjustments(to image: CIImage, instruction: VideoFilterInstruction) -> CIImage {
        var adjustedImage = image
        
        let brightness = instruction.brightness
        let contrast = instruction.contrast
        let saturation = instruction.saturation
        let blurIntensity = instruction.blurIntensity
        let exposure = instruction.exposure
        let shadows = instruction.shadows
        let highlights = instruction.highlights
        let temperature = instruction.temperature
        let tint = instruction.tint
        
        // Apply color controls (brightness, contrast, saturation)
        if brightness != 0.0 || contrast != 1.0 || saturation != 1.0 {
            let colorControlsFilter = CIFilter.colorControls()
            colorControlsFilter.inputImage = adjustedImage
            colorControlsFilter.brightness = Float(brightness)
            colorControlsFilter.contrast = Float(contrast)
            colorControlsFilter.saturation = Float(saturation)
            
            if let output = colorControlsFilter.outputImage {
                adjustedImage = output
            }
        }
        
        // Apply exposure adjustment
        if exposure != 0.0 {
            let exposureFilter = CIFilter.exposureAdjust()
            exposureFilter.inputImage = adjustedImage
            exposureFilter.ev = Float(exposure)
            
            if let output = exposureFilter.outputImage {
                adjustedImage = output
            }
        }
        
        // Apply highlight and shadow adjustments
        if shadows != 0.0 || highlights != 0.0 {
            let highlightShadowFilter = CIFilter.highlightShadowAdjust()
            highlightShadowFilter.inputImage = adjustedImage
            highlightShadowFilter.shadowAmount = Float(shadows)
            highlightShadowFilter.highlightAmount = Float(-highlights) // Inverted for UI consistency
            
            if let output = highlightShadowFilter.outputImage {
                adjustedImage = output
            }
        }
        
        // Apply temperature and tint adjustments
        if temperature != 0.0 || tint != 0.0 {
            let temperatureFilter = CIFilter.temperatureAndTint()
            temperatureFilter.inputImage = adjustedImage
            
            // Convert temperature/tint to neutral values
            let neutralTemperature: Float = 6500 // Daylight
            let neutralTint: Float = 0
            
            temperatureFilter.neutral = CIVector(x: CGFloat(neutralTemperature + Float(temperature * 1000)), y: CGFloat(neutralTint + Float(tint * 100)))
            temperatureFilter.targetNeutral = CIVector(x: CGFloat(neutralTemperature), y: CGFloat(neutralTint))
            
            if let output = temperatureFilter.outputImage {
                adjustedImage = output
            }
        }

        if blurIntensity > 0.0 {
            let blurRadius = min(max(blurIntensity, 0.0), 1.0) * 12.0
            let blurred = adjustedImage
                .clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: blurRadius])
                .cropped(to: image.extent)
            adjustedImage = blurred
        }
        
        return adjustedImage
    }
    
    // MARK: - Orientamento

    /// Il fotogramma dritto, con l'origine in (0, 0) e grande quanto il video in uscita.
    /// La trasformazione della traccia ha l'asse y verso il basso, Core Image verso l'alto: va
    /// ribaltata prima e dopo, altrimenti i video ruotati di 270° escono capovolti.
    static func uprightImage(_ image: CIImage, transform: CGAffineTransform, size: CGSize) -> CIImage {
        let flip = CGAffineTransform(scaleX: 1, y: -1)
        var upright = image.transformed(by: flip.concatenating(transform).concatenating(flip))
        upright = upright.transformed(by: CGAffineTransform(translationX: -upright.extent.minX, y: -upright.extent.minY))

        // Il pixel in più dei lati dispari si riempie col bordo; scalare tutto ammorbidirebbe l'immagine
        let extent = upright.extent
        if abs(extent.width - size.width) > 2 || abs(extent.height - size.height) > 2 {
            upright = upright.transformed(by: CGAffineTransform(scaleX: size.width / extent.width,
                                                                y: size.height / extent.height))
        }
        return upright.clampedToExtent().cropped(to: CGRect(origin: .zero, size: size))
    }

    // MARK: - Grana

    /// La grana dello strumento, dentro lo stesso grafo del filtro: l'immagine resta a piena
    /// risoluzione. Oltre 2048 px il granello cresce in proporzione, così sui 4K si vede uguale.
    private func applyFilmGrainVSCO(to image: CIImage, intensity: CGFloat, size: CGFloat, time: CMTime) -> CIImage {
        let extent = image.extent
        let config = CleanGrainConfig(intensity: intensity, size: size, shadowBias: 0.35, blend: .softLight,
                                      pixelScale: max(extent.width, extent.height) / 2048)
        // La grana è tarata in Display P3 (il contesto di CleanGrainProcessor)
        let unit = image.clampedToUnitRange()
        let input = unit.matchedFromWorkingSpace(to: Self.displayP3) ?? unit
        let grained = CleanGrainProcessor.shared
            .grainedImage(from: input, config: config, colorSpace: Self.workingSpace, noiseOffset: Self.grainOffset(at: time))
            .clampedToUnitRange()
        return (grained.matchedToWorkingSpace(from: Self.displayP3) ?? grained).cropped(to: extent)
    }

    private static let displayP3 = CGColorSpace(name: CGColorSpace.displayP3)!
    private static let workingSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Un disegno di grana diverso 24 volte al secondo, come i fotogrammi di una pellicola. Dipende
    /// solo dal tempo: anteprima ed esportazione hanno la stessa grana.
    static func grainOffset(at time: CMTime) -> CGPoint {
        let seconds = CMTimeGetSeconds(time)
        guard seconds.isFinite, seconds >= 0 else { return .zero }
        let frame = Int(seconds * 24 + 0.001)
        return CGPoint(x: (frame * 317) % 1021, y: (frame * 571) % 1019)
    }

    // MARK: - Cache Management
    
    private func clearFilterCache() {
        lastFilterName = nil
        cachedFilterResult = nil
        cachedFilterName = nil
        frameCount = 0
        isFilterPrecompiled = false
        currentMemoryUsage = 0
        
        
        print("🧹 VideoFilterCompositor: Filter context and cache cleared")
    }
    
    // 🚀 MEMORY FIX: New memory management methods
    private func clearMemoryCache() {
        cachedFilterResult = nil
        cachedFilterName = nil
        currentMemoryUsage = 0
        
        // Force garbage collection
        autoreleasepool {}
        
        print("🧹 VideoFilterCompositor: Memory cache cleared")
    }
    
    private func shouldClearCacheForMemory() -> Bool {
        return currentMemoryUsage > maxCacheSize
    }
}
