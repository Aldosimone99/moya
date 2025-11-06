import AVFoundation
import CoreImage
import CoreVideo
import UIKit

// MARK: - Film Grain Video Composition Instruction

class FilmGrainVideoInstruction: NSObject, AVVideoCompositionInstructionProtocol {
    var timeRange: CMTimeRange
    var enablePostProcessing: Bool = true
    var containsTweening: Bool = false
    var requiredSourceTrackIDs: [NSValue]?
    var passthroughTrackID: CMPersistentTrackID = kCMPersistentTrackID_Invalid
    
    // Store the actual track ID for easier access
    let sourceTrackID: CMPersistentTrackID
    let videoTransform: CGAffineTransform
    
    // Film grain parameters (VSCO-style)
    let filmGrainIntensity: CGFloat
    let filmGrainSize: CGFloat
    
    // Filter parameters (if combined with filter)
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
         filmGrainIntensity: CGFloat,
         filmGrainSize: CGFloat,
         filterName: String? = nil,
         filterIndex: Int = 0,
         brightness: CGFloat = 0.0,
         contrast: CGFloat = 1.0,
         saturation: CGFloat = 1.0,
         exposure: CGFloat = 0.0,
         shadows: CGFloat = 0.0,
         highlights: CGFloat = 0.0,
         temperature: CGFloat = 0.0,
         tint: CGFloat = 0.0) {
        
        self.timeRange = timeRange
        self.sourceTrackID = sourceTrackID
        self.videoTransform = videoTransform
        self.requiredSourceTrackIDs = [NSNumber(value: Int32(sourceTrackID))]
        self.filmGrainIntensity = filmGrainIntensity
        self.filmGrainSize = filmGrainSize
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

class FilmGrainVideoCompositor: NSObject, AVVideoCompositing {
    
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
    
    private let renderingQueue = DispatchQueue(label: "com.simplecamera.filmGrainVideoCompositor", qos: .userInteractive)
    private let ciContext = CIContext(options: [
        CIContextOption.useSoftwareRenderer: false,
        CIContextOption.cacheIntermediates: true,
        CIContextOption.priorityRequestLow: false,
        CIContextOption.allowLowPower: false,
        CIContextOption.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        CIContextOption.outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!
    ])
    
    // FilterManager and FilmGrainManager references removed for simplified implementation
    
    // Film grain cache for video performance
    private var cachedGrainTexture: CIImage?
    private var cachedGrainSize: CGFloat = -1
    private var cachedGrainIntensity: CGFloat = -1
    private var lastVideoSize: CGSize = .zero
    
    // Performance tracking
    private var frameCount: Int = 0
    private var lastLoggedIntensity: CGFloat = -1
    
    // MARK: - AVVideoCompositing Protocol Methods
    
    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {
        print("🎞️ FilmGrainVideoCompositor: Render context changed")
        clearGrainCache()
    }
    
    func startRequest(_ asyncVideoCompositionRequest: AVAsynchronousVideoCompositionRequest) {
        renderingQueue.async { [weak self] in
            self?.processVideoCompositionRequest(asyncVideoCompositionRequest)
        }
    }
    
    // MARK: - Video Processing
    
    private func processVideoCompositionRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        guard let instruction = request.videoCompositionInstruction as? FilmGrainVideoInstruction else {
            print("❌ FilmGrainVideoCompositor: Not a FilmGrainVideoInstruction")
            request.finish(with: NSError(domain: "FilmGrainVideoCompositor", code: -1, userInfo: [NSLocalizedDescriptionKey: "Not a FilmGrainVideoInstruction"]))
            return
        }
        
        guard let sourcePixelBuffer = request.sourceFrame(byTrackID: instruction.sourceTrackID) else {
            print("❌ FilmGrainVideoCompositor: No source frame for trackID: \(instruction.sourceTrackID)")
            request.finish(with: NSError(domain: "FilmGrainVideoCompositor", code: -2, userInfo: [NSLocalizedDescriptionKey: "No source frame available"]))
            return
        }
        
        processFrame(sourcePixelBuffer, instruction: instruction, request: request)
    }
    
    private func processFrame(_ sourcePixelBuffer: CVPixelBuffer, instruction: FilmGrainVideoInstruction, request: AVAsynchronousVideoCompositionRequest) {
        // Create CIImage from source pixel buffer
        var sourceImage = CIImage(cvPixelBuffer: sourcePixelBuffer)
        
        // Apply video transform if necessary
        if !instruction.videoTransform.isIdentity {
            let transform = instruction.videoTransform
            
            // Quick check for common 90-degree rotation
            if abs(transform.a) < 0.01 && abs(transform.b - 1.0) < 0.01 && abs(transform.c + 1.0) < 0.01 && abs(transform.d) < 0.01 {
                sourceImage = sourceImage.oriented(.right)
            } else {
                sourceImage = sourceImage.transformed(by: transform)
            }
        }
        
        // Apply filters and adjustments if specified
        var processedImage = sourceImage
        
        // 1. Apply color filter if specified
        if let filterName = instruction.filterName, instruction.filterIndex > 0 {
            if let filteredImage = applyColorFilter(to: processedImage, filterName: filterName) {
                processedImage = filteredImage
            }
        }
        
        // 2. Apply adjustments (brightness, contrast, etc.)
        processedImage = applyAdjustments(to: processedImage, instruction: instruction)
        
        // 3. Apply film grain (VSCO-style)
        if instruction.filmGrainIntensity > 0.0 {
            processedImage = applyFilmGrain(to: processedImage, intensity: instruction.filmGrainIntensity, size: instruction.filmGrainSize)
        }
        
        // Render filtered image back to pixel buffer
        guard let outputPixelBuffer = request.renderContext.newPixelBuffer() else {
            print("❌ FilmGrainVideoCompositor: Failed to create output pixel buffer")
            request.finish(with: NSError(domain: "FilmGrainVideoCompositor", code: -3, userInfo: [NSLocalizedDescriptionKey: "Failed to create output pixel buffer"]))
            return
        }
        
        // Render to output buffer
        let renderRect = processedImage.extent
        ciContext.render(processedImage, to: outputPixelBuffer, bounds: renderRect, colorSpace: nil)
        
        // Finish the request
        request.finish(withComposedVideoFrame: outputPixelBuffer)
    }
    
    // MARK: - Filter Application
    
    private func applyColorFilter(to image: CIImage, filterName: String) -> CIImage? {
        // For now, return the original image until we can properly integrate FilterManager
        // This is a simplified version that just returns the input image
        print("🎞️ [FilmGrainCompositor] Color filter '\(filterName)' - using passthrough for now")
        return image
    }
    
    private func applyAdjustments(to image: CIImage, instruction: FilmGrainVideoInstruction) -> CIImage {
        var adjustedImage = image
        
        // Apply color controls (brightness, contrast, saturation)
        if instruction.brightness != 0.0 || instruction.contrast != 1.0 || instruction.saturation != 1.0 {
            if let colorControlsFilter = CIFilter(name: "CIColorControls") {
                colorControlsFilter.setValue(adjustedImage, forKey: kCIInputImageKey)
                colorControlsFilter.setValue(instruction.brightness, forKey: kCIInputBrightnessKey)
                colorControlsFilter.setValue(instruction.contrast, forKey: kCIInputContrastKey)
                colorControlsFilter.setValue(instruction.saturation, forKey: kCIInputSaturationKey)
                
                if let output = colorControlsFilter.outputImage {
                    adjustedImage = output
                }
            }
        }
        
        // Apply exposure adjustment
        if instruction.exposure != 0.0 {
            if let exposureFilter = CIFilter(name: "CIExposureAdjust") {
                exposureFilter.setValue(adjustedImage, forKey: kCIInputImageKey)
                exposureFilter.setValue(instruction.exposure, forKey: kCIInputEVKey)
                
                if let output = exposureFilter.outputImage {
                    adjustedImage = output
                }
            }
        }
        
        // Apply highlight and shadow adjustments
        if instruction.shadows != 0.0 || instruction.highlights != 0.0 {
            if let highlightShadowFilter = CIFilter(name: "CIHighlightShadowAdjust") {
                highlightShadowFilter.setValue(adjustedImage, forKey: kCIInputImageKey)
                highlightShadowFilter.setValue(instruction.shadows, forKey: "inputShadowAmount")
                highlightShadowFilter.setValue(-instruction.highlights, forKey: "inputHighlightAmount")
                
                if let output = highlightShadowFilter.outputImage {
                    adjustedImage = output
                }
            }
        }
        
        // Apply temperature and tint adjustments
        if instruction.temperature != 0.0 || instruction.tint != 0.0 {
            if let temperatureFilter = CIFilter(name: "CITemperatureAndTint") {
                temperatureFilter.setValue(adjustedImage, forKey: kCIInputImageKey)
                
                let neutralTemperature: Float = 6500
                let neutralTint: Float = 0
                
                let neutral = CIVector(x: CGFloat(neutralTemperature + Float(instruction.temperature * 1000)), 
                                     y: CGFloat(neutralTint + Float(instruction.tint * 100)))
                let targetNeutral = CIVector(x: CGFloat(neutralTemperature), y: CGFloat(neutralTint))
                
                temperatureFilter.setValue(neutral, forKey: "inputNeutral")
                temperatureFilter.setValue(targetNeutral, forKey: "inputTargetNeutral")
                
                if let output = temperatureFilter.outputImage {
                    adjustedImage = output
                }
            }
        }
        
        return adjustedImage
    }
    
    // MARK: - Film Grain Application (VSCO-style)
    
    private func applyFilmGrain(to image: CIImage, intensity: CGFloat, size: CGFloat) -> CIImage {
        frameCount += 1
        
        // Log only occasionally to avoid spam
        if intensity != lastLoggedIntensity && frameCount % 30 == 0 {
            print("🎞️ [FilmGrainCompositor] Applying film grain - intensity: \(intensity), size: \(size)")
            lastLoggedIntensity = intensity
        }
        
        // For now, use basic grain until we can integrate with FilmGrainManager
        return applyBasicGrain(to: image, intensity: intensity)
    }
    
    private func applyBasicGrain(to image: CIImage, intensity: CGFloat) -> CIImage {
        // Create basic grain texture
        let grainSize = CGSize(width: 512, height: 512)
        
        // Check cache
        if cachedGrainTexture == nil || cachedGrainIntensity != intensity {
            cachedGrainTexture = createBasicGrainTexture(size: grainSize, intensity: intensity)
            cachedGrainIntensity = intensity
        }
        
        guard let grainTexture = cachedGrainTexture else {
            return image
        }
        
        // Scale grain to match image size
        let imageSize = image.extent.size
        let scaleX = imageSize.width / grainSize.width
        let scaleY = imageSize.height / grainSize.height
        let scaledGrain = grainTexture.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        
        // Blend grain with image
        if let blendFilter = CIFilter(name: "CIMultiplyBlendMode") {
            blendFilter.setValue(image, forKey: kCIInputImageKey)
            blendFilter.setValue(scaledGrain, forKey: kCIInputBackgroundImageKey)
            
            return blendFilter.outputImage ?? image
        }
        
        return image
    }
    
    private func createBasicGrainTexture(size: CGSize, intensity: CGFloat) -> CIImage? {
        // Create random noise texture
        guard let noiseFilter = CIFilter(name: "CIRandomGenerator") else { return nil }
        guard let noise = noiseFilter.outputImage else { return nil }
        
        // Crop to desired size
        let croppedNoise = noise.cropped(to: CGRect(origin: .zero, size: size))
        
        // Adjust intensity
        guard let colorMatrix = CIFilter(name: "CIColorMatrix") else { return croppedNoise }
        colorMatrix.setValue(croppedNoise, forKey: kCIInputImageKey)
        colorMatrix.setValue(CIVector(x: intensity, y: 0, z: 0, w: 0), forKey: "inputRVector")
        colorMatrix.setValue(CIVector(x: 0, y: intensity, z: 0, w: 0), forKey: "inputGVector")
        colorMatrix.setValue(CIVector(x: 0, y: 0, z: intensity, w: 0), forKey: "inputBVector")
        colorMatrix.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
        colorMatrix.setValue(CIVector(x: 1 - intensity, y: 1 - intensity, z: 1 - intensity, w: 0), forKey: "inputBiasVector")
        
        return colorMatrix.outputImage
    }
    
    // MARK: - Cache Management
    
    private func clearGrainCache() {
        cachedGrainTexture = nil
        cachedGrainSize = -1
        cachedGrainIntensity = -1
        lastVideoSize = .zero
        frameCount = 0
        lastLoggedIntensity = -1
        
        print("🧹 FilmGrainVideoCompositor: Cache cleared")
    }
}