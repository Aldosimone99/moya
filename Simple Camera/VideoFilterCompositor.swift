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
    
    // Cache for performance optimization
    private var lastFilterName: String?
    private var cachedFilter: CIFilter?
    private let maxCachedFilters = 3
    
    // MARK: - AVVideoCompositing Protocol Methods
    
    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {
        // Handle render context changes if needed
        print("🎬 VideoFilterCompositor: Render context changed")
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
        
        // Apply filters based on instruction parameters
        let filteredImage = applyFiltersToImage(sourceImage, instruction: instruction)
        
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
        
        NSLog("🎨 [VideoCompositor] Applying filters")
        NSLog("🎨 [VideoCompositor]    🎯 Filter name: \(instruction.filterName ?? "nil")")
        NSLog("🎨 [VideoCompositor]    🎯 Filter index: \(instruction.filterIndex)")
        
        // 1. Apply color filter if specified
        if let filterName = instruction.filterName, instruction.filterIndex > 0 {
            NSLog("🎨 [VideoCompositor]    🔄 Applying color filter: \(filterName)")
            if let filteredImage = applyColorFilter(to: workingImage, filterName: filterName) {
                workingImage = filteredImage
                NSLog("🎨 [VideoCompositor]    ✅ Color filter applied successfully")
            } else {
                NSLog("🎨 [VideoCompositor]    ❌ Color filter failed to apply")
            }
        } else {
            NSLog("🎨 [VideoCompositor]    ⚪ No color filter to apply (index 0 or nil filter name)")
        }
        
        // 2. Apply adjustments (brightness, contrast, etc.)
        workingImage = applyAdjustments(to: workingImage, instruction: instruction)
        
        return workingImage
    }
    
    private func applyColorFilter(to image: CIImage, filterName: String) -> CIImage? {
        // Usa il FilterManager per ottenere l'implementazione corretta del filtro
        return applyFilterUsingFilterManager(to: image, filterName: filterName)
    }
    
    private func applyFilterUsingFilterManager(to image: CIImage, filterName: String) -> CIImage? {
        print("🔧 VideoFilterCompositor: Using FilterManager for filter: '\(filterName)'")
        
        // Converti CIImage -> UIImage -> Applica filtro -> CIImage
        let context = CIContext()
        guard let cgImage = context.createCGImage(image, from: image.extent) else {
            print("❌ VideoFilterCompositor: Failed to create CGImage")
            return image
        }
        
        let uiImage = UIImage(cgImage: cgImage)
        
        // Usa FilterManager per applicare il filtro
        if let filteredUIImage = filterManager.applyFilter(named: filterName, to: uiImage) {
            print("✅ VideoFilterCompositor: FilterManager applied filter successfully")
            return CIImage(image: filteredUIImage) ?? image
        } else {
            print("❌ VideoFilterCompositor: FilterManager failed to apply filter")
            // Fallback a filtro generico
            return applyGenericColorFilter(to: image, filterName: filterName)
        }
    }
    
    private func applyGenericColorFilter(to image: CIImage, filterName: String) -> CIImage? {
        // Apply a generic color enhancement instead of using FilterManager for unknown filters
        // This avoids the expensive CIImage -> UIImage -> CIImage conversion
        var workingImage = image
        
        print("   📸 Applying generic color filter for: '\(filterName)'")
        
        // Apply subtle color enhancement based on filter name patterns
        if filterName.lowercased().contains("warm") {
            // Warm filter
            let temperatureFilter = CIFilter.temperatureAndTint()
            temperatureFilter.inputImage = workingImage
            temperatureFilter.neutral = CIVector(x: 6800, y: 5)
            temperatureFilter.targetNeutral = CIVector(x: 6500, y: 0)
            workingImage = temperatureFilter.outputImage ?? workingImage
        } else if filterName.lowercased().contains("cool") {
            // Cool filter
            let temperatureFilter = CIFilter.temperatureAndTint()
            temperatureFilter.inputImage = workingImage
            temperatureFilter.neutral = CIVector(x: 6200, y: -5)
            temperatureFilter.targetNeutral = CIVector(x: 6500, y: 0)
            workingImage = temperatureFilter.outputImage ?? workingImage
        } else {
            // Default: slight saturation boost
            let colorFilter = CIFilter.colorControls()
            colorFilter.inputImage = workingImage
            colorFilter.saturation = 1.1
            colorFilter.contrast = 1.05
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
}