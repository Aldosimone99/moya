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
         tint: CGFloat) {
        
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
    
    // Performance tracking
    private var lastFilterName: String?
    private var lastLoggedFilterIndex: Int = -1
    
    // Reusable context for better performance
    private var renderContext: CIContext?
    
    // Smart caching for video performance
    private var cachedFilterResult: CIImage?
    private var cachedFilterName: String?
    private var frameCount: Int = 0
    private let frameSkipInterval: Int = 3 // Apply filter every 3rd frame for better performance
    
    // Additional performance tracking
    private var lastProcessTime: CFAbsoluteTime = 0
    private var consecutiveSlowFrames: Int = 0
    private var adaptiveSkipInterval: Int = 3
    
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
        
        // Render to output buffer
        ciContext.render(filteredImage, to: outputPixelBuffer)
        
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
        
        return workingImage
    }
    
    private func applyColorFilter(to image: CIImage, filterName: String) -> CIImage? {
        // Prima prova con FilterManager per filtri reali, poi fallback a filtri ottimizzati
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
        
        // Check if we can reuse cached result for smooth playback
        let currentTime = CFAbsoluteTimeGetCurrent()
        let timeSinceLastProcess = currentTime - lastProcessTime
        
        if let cached = cachedFilterResult, 
           cachedFilterName == filterName,
           (frameCount % adaptiveSkipInterval != 0 || timeSinceLastProcess < 0.06) { // Adaptive processing rate
            // Use cached result for intermediate frames to maintain smoothness
            return cached
        }
        
        #if DEBUG
        if lastFilterName != filterName {
            print("🔧 VideoFilterCompositor: Processing FilterManager filter: '\(filterName)'")
        }
        #endif
        
        // Create reusable CIContext if not exists
        if renderContext == nil {
            renderContext = CIContext(options: [
                CIContextOption.useSoftwareRenderer: false,
                CIContextOption.cacheIntermediates: true,
                CIContextOption.priorityRequestLow: true, // Use low priority for smoother playback
                CIContextOption.allowLowPower: true,
                CIContextOption.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                CIContextOption.outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
            ])
        }
        
        guard let context = renderContext else {
            return applyOptimizedColorFilter(to: image, filterName: filterName)
        }
        
        // Reduce image size for FilterManager processing to improve performance
        let scaledImage = scaleImageForProcessing(image)
        
        // Converti CIImage -> CGImage -> UIImage in modo ottimizzato
        guard let cgImage = context.createCGImage(scaledImage, from: scaledImage.extent) else {
            print("❌ VideoFilterCompositor: Failed to create CGImage")
            return applyOptimizedColorFilter(to: image, filterName: filterName)
        }
        
        let uiImage = UIImage(cgImage: cgImage)
        
        // Usa FilterManager per applicare il filtro reale
        if let filteredUIImage = filterManager.applyFilter(named: filterName, to: uiImage) {
            if let filteredCIImage = CIImage(image: filteredUIImage) {
                // Scale back to original size if we scaled down
                let finalResult = scaledImage.extent != image.extent ? 
                    scaleImageToOriginalSize(filteredCIImage, originalExtent: image.extent) : 
                    filteredCIImage
                
                // Cache the result for smooth playback
                cachedFilterResult = finalResult
                cachedFilterName = filterName
                lastFilterName = filterName
                
                // Adaptive performance monitoring
                let processingTime = CFAbsoluteTimeGetCurrent() - currentTime
                if processingTime > 0.04 { // More than 25 FPS processing time
                    consecutiveSlowFrames += 1
                    if consecutiveSlowFrames > 3 {
                        adaptiveSkipInterval = min(adaptiveSkipInterval + 1, 6) // Increase skip interval
                    }
                } else {
                    consecutiveSlowFrames = max(consecutiveSlowFrames - 1, 0)
                    if consecutiveSlowFrames == 0 {
                        adaptiveSkipInterval = max(adaptiveSkipInterval - 1, 3) // Decrease skip interval
                    }
                }
                
                lastProcessTime = CFAbsoluteTimeGetCurrent()
                
                #if DEBUG
                if lastFilterName != filterName {
                    print("✅ VideoFilterCompositor: FilterManager applied \(filterName) (skip interval: \(adaptiveSkipInterval))")
                }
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
        let imageSize = image.extent.size
        
        // Only downscale if the image is very large (> 2K resolution)
        // This helps with performance on older devices while maintaining quality
        let maxDimension: CGFloat = 1920 // Optimized for smooth preview
        
        if max(imageSize.width, imageSize.height) > maxDimension {
            let scale = maxDimension / max(imageSize.width, imageSize.height)
            let transform = CGAffineTransform(scaleX: scale, y: scale)
            return image.transformed(by: transform)
        }
        
        return image
    }
    
    // MARK: - Performance Optimization Helpers
    
    private func scaleImageForProcessing(_ image: CIImage) -> CIImage {
        let imageSize = image.extent.size
        
        // Aggressively scale down for FilterManager processing to prioritize smoothness
        let maxDimension: CGFloat = 960 // Even smaller for better performance
        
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
    
    // MARK: - Cache Management
    
    private func clearFilterCache() {
        lastFilterName = nil
        renderContext = nil
        cachedFilterResult = nil
        cachedFilterName = nil
        frameCount = 0
        print("🧹 VideoFilterCompositor: Filter context and cache cleared")
    }
}