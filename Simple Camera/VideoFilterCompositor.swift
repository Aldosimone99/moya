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
    let exposure: CGFloat
    let shadows: CGFloat
    let highlights: CGFloat
    let temperature: CGFloat
    let tint: CGFloat
    
    // Grain parameters
    let grainType: FilmGrainType
    let grainIntensity: CGFloat
    
    init(timeRange: CMTimeRange,
         sourceTrackID: CMPersistentTrackID,
         videoTransform: CGAffineTransform,
         filterName: String?,
         filterIndex: Int,
         brightness: CGFloat,
         contrast: CGFloat,
         saturation: CGFloat,
         exposure: CGFloat,
         shadows: CGFloat,
         highlights: CGFloat,
         temperature: CGFloat,
         tint: CGFloat,
         grainType: FilmGrainType = .none,
         grainIntensity: CGFloat = 0.0) {
        
        self.timeRange = timeRange
        self.sourceTrackID = sourceTrackID
        self.videoTransform = videoTransform
        self.requiredSourceTrackIDs = [NSNumber(value: Int32(sourceTrackID))]
        self.filterName = filterName
        self.filterIndex = filterIndex
        self.brightness = brightness
        self.contrast = contrast
        self.saturation = saturation
        self.exposure = exposure
        self.shadows = shadows
        self.highlights = highlights
        self.temperature = temperature
        self.tint = tint
        self.grainType = grainType
        self.grainIntensity = grainIntensity
        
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
    private let ciContext = CIContext(options: [
        CIContextOption.useSoftwareRenderer: false,
        CIContextOption.cacheIntermediates: true,
        CIContextOption.priorityRequestLow: false,
        CIContextOption.allowLowPower: false,
        CIContextOption.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        CIContextOption.outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
    ])
    
    private let filterManager = FilterManager.shared
    private let filterCache = VideoFilterCache.shared
    
    // Performance tracking
    private var lastFilterName: String?
    private var lastLoggedFilterIndex: Int = -1
    
    // Reusable context for better performance
    private var renderContext: CIContext?
    
    // Pre-compiled filter caching for video performance
    private var preCompiledFilters: [String: CIFilter] = [:] // Cache filters per name
    private var filterCubeData: [String: Data] = [:] // Cache CUBE data per filter
    private var filterDimensions: [String: Int] = [:] // Cache dimensions per filter
    
    // Smart result caching 
    private var cachedFilterResult: CIImage?
    private var cachedFilterName: String?
    private var frameCount: Int = 0
    
    // Performance tracking
    private var lastProcessTime: CFAbsoluteTime = 0
    private var consecutiveSlowFrames: Int = 0
    private var isFilterPrecompiled: Bool = false
    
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
    
    func preWarmFilter(named filterName: String) {
        // NON-BLOCKING pre-compilation for smooth framerate
        print("🔥 VideoFilterCompositor: Non-blocking pre-warming filter '\(filterName)'...")
        
        // Try to use cached filter first
        if filterCache.isFilterCompiled(named: filterName) {
            print("⚡ VideoFilterCompositor: Filter '\(filterName)' already compiled and ready!")
            return
        }
        
        // Pre-compile asynchronously to avoid blocking video frames
        filterCache.preCompileFilter(named: filterName) { success in
            if success {
                print("✅ VideoFilterCompositor: Filter '\(filterName)' pre-compiled successfully!")
            } else {
                print("⚠️ VideoFilterCompositor: Filter '\(filterName)' pre-compilation failed, will use fallback")
            }
        }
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
        // Create CIImage from source pixel buffer
        var sourceImage = CIImage(cvPixelBuffer: sourcePixelBuffer)
        
        // Apply video transform if necessary - optimized for performance
        if !instruction.videoTransform.isIdentity {
            let transform = instruction.videoTransform
            
            // Quick check for common 90-degree rotation (most common case)
            if abs(transform.a) < 0.01 && abs(transform.b - 1.0) < 0.01 && abs(transform.c + 1.0) < 0.01 && abs(transform.d) < 0.01 {
                // 90-degree clockwise rotation - apply right orientation to correct upside-down issue
                sourceImage = sourceImage.oriented(.right)
            } else {
                // For other transforms, apply directly (less common)
                sourceImage = sourceImage.transformed(by: transform)
            }
        }
        
        // Optimize image size for preview performance if needed
        let optimizedImage = optimizeImageForPreview(sourceImage)
        
        // Apply filters based on instruction parameters
        let filteredImage = applyFiltersToImage(optimizedImage, instruction: instruction)
        
        // Render filtered image back to pixel buffer
        guard let outputPixelBuffer = request.renderContext.newPixelBuffer() else {
            print("❌ VideoFilterCompositor: Failed to create output pixel buffer")
            request.finish(with: NSError(domain: "VideoFilterCompositor", code: -3, userInfo: [NSLocalizedDescriptionKey: "Failed to create output pixel buffer"]))
            return
        }
        
        // Render to output buffer with correct bounds for 4K videos
        let renderRect = filteredImage.extent
        print("🎬 [VideoCompositor] Rendering 4K frame - extent: \(renderRect)")
        ciContext.render(filteredImage, to: outputPixelBuffer, bounds: renderRect, colorSpace: nil)
        
        // Finish the request
        request.finish(withComposedVideoFrame: outputPixelBuffer)
    }
    
    private func applyFiltersToImage(_ sourceImage: CIImage, instruction: VideoFilterInstruction) -> CIImage {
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
        
        // 3. Apply grain if specified
        if instruction.grainType != .none && instruction.grainIntensity > 0.005 {
            workingImage = applyGrainToImage(workingImage, grainType: instruction.grainType, intensity: instruction.grainIntensity)
        }
        
        return workingImage
    }
    
    private func applyColorFilter(to image: CIImage, filterName: String) -> CIImage? {
        // 1. Try pre-compiled filter for video performance
        if let preCompiledResult = applyPreCompiledFilter(to: image, filterName: filterName) {
            return preCompiledResult
        }
        
        // 2. Fallback to FilterManager for other filters
        return applyFilterUsingFilterManager(to: image, filterName: filterName)
    }
    
    private func applyFilterUsingFilterManager(to image: CIImage, filterName: String) -> CIImage? {
        // Smart performance optimization for video filters
        frameCount += 1
        
        // Clear cache if filter changed
        if cachedFilterName != filterName {
            cachedFilterResult = nil
            cachedFilterName = nil
            frameCount = 0
        }
        
        // AGGRESSIVE caching for smooth video playback - extend cache duration
        let currentTime = CFAbsoluteTimeGetCurrent()
        let timeSinceLastProcess = currentTime - lastProcessTime
        
        // Use cache for same filter with very short duration for responsiveness 
        if let cached = cachedFilterResult, 
           cachedFilterName == filterName,
           timeSinceLastProcess < 0.033 { // 33ms cache window (~30 FPS) for fluid playback
            return cached
        }
        
        #if DEBUG
        if lastFilterName != filterName {
            print("🔧 VideoFilterCompositor: Processing FilterManager filter: '\(filterName)' (fallback mode)")
        }
        #endif
        
        // Create reusable CIContext if not exists
        if renderContext == nil {
            renderContext = CIContext(options: [
                CIContextOption.useSoftwareRenderer: false,
                CIContextOption.cacheIntermediates: true,
                CIContextOption.priorityRequestLow: false, // Use high priority for responsive playback
                CIContextOption.allowLowPower: false, // Use full power for smooth video
                CIContextOption.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                CIContextOption.outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
            ])
        }
        
        guard let context = renderContext else {
            return applyOptimizedColorFilter(to: image, filterName: filterName)
        }
        
        // Optimize image processing for smooth video playback
        let processImage = image.extent.size.width > 1080 ? scaleImageForProcessing(image) : image
        
        // Converti CIImage -> CGImage -> UIImage in modo ottimizzato
        guard let cgImage = context.createCGImage(processImage, from: processImage.extent) else {
            print("❌ VideoFilterCompositor: Failed to create CGImage")
            return applyOptimizedColorFilter(to: image, filterName: filterName)
        }
        
        let uiImage = UIImage(cgImage: cgImage)
        
        // Usa FilterManager per applicare il filtro reale
        if let filteredUIImage = filterManager.applyFilter(named: filterName, to: uiImage) {
            if let filteredCIImage = CIImage(image: filteredUIImage) {
                // Scale back to original size if we scaled down
                let finalResult = processImage.extent != image.extent ? 
                    scaleImageToOriginalSize(filteredCIImage, originalExtent: image.extent) : 
                    filteredCIImage
                
                // Cache the result for smooth playback
                cachedFilterResult = finalResult
                cachedFilterName = filterName
                lastFilterName = filterName
                
                // Performance monitoring and extended caching for FilterManager
                let processingTime = CFAbsoluteTimeGetCurrent() - currentTime
                
                // Cache result for longer duration if using FilterManager (slower)
                cachedFilterResult = finalResult
                cachedFilterName = filterName
                lastFilterName = filterName
                lastProcessTime = CFAbsoluteTimeGetCurrent()
                
                #if DEBUG
                print("✅ VideoFilterCompositor: FilterManager applied \(filterName) (cached)")
                #endif
                
                return finalResult
            } else {
                print("❌ VideoFilterCompositor: Failed to create CIImage from filtered UIImage")
            }
        } else {
            print("❌ VideoFilterCompositor: FilterManager returned nil for filter: \(filterName)")
            
            // Debug: Check if filter exists in FilterManager
            let filters = filterManager.filters
            if filters.contains(filterName) {
                print("🔍 VideoFilterCompositor: Filter '\(filterName)' exists in FilterManager filters list")
                print("🔍 VideoFilterCompositor: This might be a CUBE file availability issue")
            } else {
                print("🔍 VideoFilterCompositor: Filter '\(filterName)' NOT found in FilterManager filters.")
                print("🔍 VideoFilterCompositor: Available filters: \(filters)")
            }
        }
        
        print("❌ VideoFilterCompositor: FilterManager failed, using fallback")
        // Fallback a filtro generico solo se FilterManager fallisce
        return applyOptimizedColorFilter(to: image, filterName: filterName)
    }
    
    private func applyOptimizedColorFilter(to image: CIImage, filterName: String) -> CIImage? {
        // Fallback color filter application when FilterManager fails
        var workingImage = image
        
        let normalizedFilterName = filterName.lowercased()
        
        print("🔄 VideoFilterCompositor: Applying fallback filter for: \(filterName)")
        
        // Apply efficient Core Image filters based on filter name patterns
        switch normalizedFilterName {
        case let name where name.contains("warm"):
            let temperatureFilter = CIFilter.temperatureAndTint()
            temperatureFilter.inputImage = workingImage
            temperatureFilter.neutral = CIVector(x: 6800, y: 5)
            temperatureFilter.targetNeutral = CIVector(x: 6500, y: 0)
            workingImage = temperatureFilter.outputImage ?? workingImage
            
        case let name where name.contains("cool"):
            let temperatureFilter = CIFilter.temperatureAndTint()
            temperatureFilter.inputImage = workingImage
            temperatureFilter.neutral = CIVector(x: 6200, y: -5)
            temperatureFilter.targetNeutral = CIVector(x: 6500, y: 0)
            workingImage = temperatureFilter.outputImage ?? workingImage
            
        case let name where name.contains("vintage") || name.contains("sepia"):
            let sepiaFilter = CIFilter.sepiaTone()
            sepiaFilter.inputImage = workingImage
            sepiaFilter.intensity = 0.8
            workingImage = sepiaFilter.outputImage ?? workingImage
            
        case let name where name.contains("black") || name.contains("mono"):
            let monoFilter = CIFilter.colorMonochrome()
            monoFilter.inputImage = workingImage
            monoFilter.color = CIColor.gray
            monoFilter.intensity = 1.0
            workingImage = monoFilter.outputImage ?? workingImage
            
        default:
            // Default slight enhancement
            let colorFilter = CIFilter.colorControls()
            colorFilter.inputImage = workingImage
            colorFilter.saturation = 1.1
            colorFilter.contrast = 1.05
            colorFilter.brightness = 0.02
            workingImage = colorFilter.outputImage ?? workingImage
        }
        
        return workingImage
    }
    
    private func applyAdjustments(to image: CIImage, instruction: VideoFilterInstruction) -> CIImage {
        var adjustedImage = image
        
        let brightness = instruction.brightness
        let contrast = instruction.contrast
        let saturation = instruction.saturation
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
        
        return adjustedImage
    }
    
    // MARK: - Performance Optimization
    
    private func optimizeImageForPreview(_ image: CIImage) -> CIImage {
        // 🔧 FIX 4K: NON ridimensionare mai le immagini per preview
        // Mantieni sempre la risoluzione originale per evitare il "piccolo rettangolo"
        // Il problema del piccolo rettangolo è causato dal ridimensionamento qui
        return image
    }
    
    // MARK: - Performance Optimization Helpers
    
    private func scaleImageForProcessing(_ image: CIImage) -> CIImage {
        let imageSize = image.extent.size
        
        // Optimized scaling for smooth video playback - reduce resolution more aggressively for real-time processing
        let maxDimension: CGFloat = 1080 // Reduce from 1440 to 1080 for smoother playback
        
        if max(imageSize.width, imageSize.height) > maxDimension {
            let scale = maxDimension / max(imageSize.width, imageSize.height)
            let transform = CGAffineTransform(scaleX: scale, y: scale)
            return image.transformed(by: transform)
        }
        
        return image
    }
    
    private func scaleImageToOriginalSize(_ image: CIImage, originalExtent: CGRect) -> CIImage {
        let currentSize = image.extent.size
        let targetSize = originalExtent.size
        
        if currentSize != targetSize {
            let scaleX = targetSize.width / currentSize.width
            let scaleY = targetSize.height / currentSize.height
            let transform = CGAffineTransform(scaleX: scaleX, y: scaleY)
            return image.transformed(by: transform)
        }
        
        return image
    }
    
    // MARK: - Pre-Compiled Filter System (VSCO/Tezza Style)
    
    private func applyPreCompiledFilter(to image: CIImage, filterName: String) -> CIImage? {
        // Use the new VideoFilterCache system for maximum performance
        if let filteredImage = filterCache.applyFilter(named: filterName, to: image) {
            // Only log on filter change to reduce logging overhead
            if lastFilterName != filterName {
                print("⚡ VideoFilterCompositor: Using CACHED filter for '\(filterName)' (VSCO-style)")
                lastFilterName = filterName
            }
            return filteredImage
        }
        
        // Only log failure once per filter to avoid spam
        if lastFilterName != filterName {
            print("❌ VideoFilterCompositor: Pre-compiled filter '\(filterName)' not found, using FilterManager fallback")
            print("📝 Available cached filters: \(filterCache.debugAvailableFilters())")
        }
        return nil // Filter not cached, use FilterManager fallback
    }
    
    // MARK: - Grain Application
    
    private func applyGrainToImage(_ image: CIImage, grainType: FilmGrainType, intensity: CGFloat) -> CIImage {
        guard grainType != .none && intensity > 0.005 else { return image }
        
        #if DEBUG
        print("🎞️ [VideoCompositor] Applying grain: \(grainType.displayName) with intensity: \(intensity)")
        #endif
        
        // Use FilmGrainManager to apply grain optimally for video
        if let grainedImage = FilmGrainManager.shared.applyGrainGPUOptimized(
            to: image, 
            type: grainType, 
            globalIntensity: intensity,
            sharedContext: ciContext
        ) {
            return grainedImage
        }
        
        print("⚠️ [VideoCompositor] Failed to apply grain, returning original image")
        return image
    }
    
    // MARK: - Cache Management
    
    private func clearFilterCache() {
        lastFilterName = nil
        renderContext = nil
        cachedFilterResult = nil
        cachedFilterName = nil
        frameCount = 0
        isFilterPrecompiled = false
        
        // Keep pre-compiled filters - they're expensive to recreate
        // preCompiledFilters.removeAll() // Don't clear these!
        
        print("🧹 VideoFilterCompositor: Filter context and cache cleared")
    }
}