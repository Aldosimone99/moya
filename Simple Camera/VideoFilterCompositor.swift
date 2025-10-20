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
        CIContextOption.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        CIContextOption.outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
    ])
    
    private let filterManager = FilterManager.shared
    
    // Cache for performance optimization
    private var lastFilterName: String?
    private var cachedFilters: [String: CIImage] = [:]
    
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
        
        // 1. Apply color filter if specified
        if let filterName = instruction.filterName, instruction.filterIndex > 0 {
            workingImage = applyColorFilter(to: workingImage, filterName: filterName) ?? workingImage
        }
        
        // 2. Apply adjustments (brightness, contrast, etc.)
        workingImage = applyAdjustments(to: workingImage, instruction: instruction)
        
        return workingImage
    }
    
    private func applyColorFilter(to image: CIImage, filterName: String) -> CIImage? {
        // Use Core Image filters directly for better performance
        return applyCoreImageFilter(to: image, filterName: filterName)
    }
    
    private func applyCoreImageFilter(to image: CIImage, filterName: String) -> CIImage? {
        // Map filter names to Core Image filters for better performance
        switch filterName.lowercased() {
        case "kodak ektar":
            return applyKodakEktarFilter(to: image)
        case "ilford hp5":
            return applyIlfordHP5Filter(to: image)
        case "fuji pro 400h":
            return applyFujiPro400HFilter(to: image)
        case "agfa vista":
            return applyAgfaVistaFilter(to: image)
        case "cinestill 800t":
            return applyCinestill800TFilter(to: image)
        default:
            // Fall back to FilterManager for other filters, but cache the result
            return applyFilterManagerFilter(to: image, filterName: filterName)
        }
    }
    
    private func applyFilterManagerFilter(to image: CIImage, filterName: String) -> CIImage? {
        // Only use FilterManager as fallback and optimize the conversion using shared context
        guard let cgImage = ciContext.createCGImage(image, from: image.extent) else {
            return nil
        }
        
        let uiImage = UIImage(cgImage: cgImage)
        guard let filteredUIImage = filterManager.applyFilter(named: filterName, to: uiImage),
              let filteredCIImage = CIImage(image: filteredUIImage) else {
            return nil
        }
        
        return filteredCIImage
    }
    
    // Optimized Core Image filter implementations
    private func applyKodakEktarFilter(to image: CIImage) -> CIImage {
        var workingImage = image
        
        // Kodak Ektar characteristics: warm tones, enhanced contrast
        let colorMatrix = CIFilter.colorMatrix()
        colorMatrix.inputImage = workingImage
        colorMatrix.rVector = CIVector(x: 1.1, y: 0.05, z: 0.0, w: 0.0)
        colorMatrix.gVector = CIVector(x: 0.0, y: 1.05, z: 0.05, w: 0.0)
        colorMatrix.bVector = CIVector(x: 0.0, y: 0.0, z: 0.95, w: 0.0)
        
        if let output = colorMatrix.outputImage {
            workingImage = output
        }
        
        // Add warmth
        let temperatureFilter = CIFilter.temperatureAndTint()
        temperatureFilter.inputImage = workingImage
        temperatureFilter.neutral = CIVector(x: 6800, y: 10)
        temperatureFilter.targetNeutral = CIVector(x: 6500, y: 0)
        
        return temperatureFilter.outputImage ?? workingImage
    }
    
    private func applyIlfordHP5Filter(to image: CIImage) -> CIImage {
        var workingImage = image
        
        // Ilford HP5: black and white with high contrast
        let monoFilter = CIFilter.photoEffectMono()
        monoFilter.inputImage = workingImage
        
        if let monoOutput = monoFilter.outputImage {
            workingImage = monoOutput
        }
        
        // Add contrast
        let contrastFilter = CIFilter.colorControls()
        contrastFilter.inputImage = workingImage
        contrastFilter.contrast = 1.2
        
        return contrastFilter.outputImage ?? workingImage
    }
    
    private func applyFujiPro400HFilter(to image: CIImage) -> CIImage {
        var workingImage = image
        
        // Fuji Pro 400H: soft pastels, reduced contrast
        let colorMatrix = CIFilter.colorMatrix()
        colorMatrix.inputImage = workingImage
        colorMatrix.rVector = CIVector(x: 1.02, y: 0.02, z: 0.0, w: 0.0)
        colorMatrix.gVector = CIVector(x: 0.01, y: 1.03, z: 0.02, w: 0.0)
        colorMatrix.bVector = CIVector(x: 0.0, y: 0.01, z: 1.01, w: 0.0)
        
        if let output = colorMatrix.outputImage {
            workingImage = output
        }
        
        // Reduce contrast slightly
        let contrastFilter = CIFilter.colorControls()
        contrastFilter.inputImage = workingImage
        contrastFilter.contrast = 0.92
        
        return contrastFilter.outputImage ?? workingImage
    }
    
    private func applyAgfaVistaFilter(to image: CIImage) -> CIImage {
        var workingImage = image
        
        // Agfa Vista: vibrant colors, enhanced saturation
        let saturationFilter = CIFilter.colorControls()
        saturationFilter.inputImage = workingImage
        saturationFilter.saturation = 1.15
        saturationFilter.contrast = 1.05
        
        return saturationFilter.outputImage ?? workingImage
    }
    
    private func applyCinestill800TFilter(to image: CIImage) -> CIImage {
        var workingImage = image
        
        // Cinestill 800T: cinematic look with warm highlights
        let colorMatrix = CIFilter.colorMatrix()
        colorMatrix.inputImage = workingImage
        colorMatrix.rVector = CIVector(x: 1.08, y: 0.03, z: 0.0, w: 0.0)
        colorMatrix.gVector = CIVector(x: 0.02, y: 1.02, z: 0.0, w: 0.0)
        colorMatrix.bVector = CIVector(x: 0.0, y: 0.0, z: 0.98, w: 0.0)
        
        if let output = colorMatrix.outputImage {
            workingImage = output
        }
        
        // Add slight vignette effect
        let vignetteFilter = CIFilter.vignette()
        vignetteFilter.inputImage = workingImage
        vignetteFilter.intensity = 0.3
        
        return vignetteFilter.outputImage ?? workingImage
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