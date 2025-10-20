import AVFoundation
import CoreImage
import CoreVideo
import UIKit

class VideoFilterCompositor: NSObject, AVVideoCompositing {
    
    // MARK: - AVVideoCompositing Protocol Properties
    
    var sourcePixelBufferAttributes: [String : Any]? {
        return [
            kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_32BGRA, kCVPixelFormatType_32ARGB, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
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
        CIContextOption.cacheIntermediates: true
    ])
    
    private let filterManager = FilterManager.shared
    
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
        guard let instruction = request.videoCompositionInstruction as? AVMutableVideoCompositionInstruction,
              let filterInfo = instruction.value(forKey: "filterInfo") as? [String: Any],
              let sourcePixelBuffer = request.sourceFrame(byTrackID: instruction.layerInstructions.first?.trackID ?? 0) else {
            
            print("❌ VideoFilterCompositor: Missing instruction or source frame")
            request.finish(with: NSError(domain: "VideoFilterCompositor", code: -1, userInfo: [NSLocalizedDescriptionKey: "Missing instruction or source frame"]))
            return
        }
        
        // Create CIImage from source pixel buffer
        let sourceImage = CIImage(cvPixelBuffer: sourcePixelBuffer)
        
        // Apply filters based on filter info
        let filteredImage = applyFiltersToImage(sourceImage, filterInfo: filterInfo)
        
        // Render filtered image back to pixel buffer
        guard let outputPixelBuffer = request.renderContext.newPixelBuffer() else {
            print("❌ VideoFilterCompositor: Failed to create output pixel buffer")
            request.finish(with: NSError(domain: "VideoFilterCompositor", code: -2, userInfo: [NSLocalizedDescriptionKey: "Failed to create output pixel buffer"]))
            return
        }
        
        // Render to output buffer
        ciContext.render(filteredImage, to: outputPixelBuffer)
        
        // Finish the request
        request.finish(withComposedVideoFrame: outputPixelBuffer)
    }
    
    private func applyFiltersToImage(_ sourceImage: CIImage, filterInfo: [String: Any]) -> CIImage {
        var workingImage = sourceImage
        
        // 1. Apply color filter if specified
        if let filterName = filterInfo["filterName"] as? String,
           let filterIndex = filterInfo["filterIndex"] as? Int,
           filterIndex > 0 {
            workingImage = applyColorFilter(to: workingImage, filterName: filterName) ?? workingImage
        }
        
        // 2. Apply adjustments (brightness, contrast, etc.)
        workingImage = applyAdjustments(to: workingImage, filterInfo: filterInfo)
        
        // 3. Apply grain if specified
        if let grainTypeRaw = filterInfo["selectedGrainType"] as? String,
           let grainType = FilmGrainType(rawValue: grainTypeRaw),
           grainType != .none,
           let grainIntensity = filterInfo["grainIntensity"] as? CGFloat,
           grainIntensity > 0.005 {
            
            // Convert CIImage to UIImage temporarily for grain processing
            let context = CIContext()
            if let cgImage = context.createCGImage(workingImage, from: workingImage.extent) {
                let uiImage = UIImage(cgImage: cgImage)
                if let grainedImage = FilmGrainManager.shared.applyGrain(
                    to: uiImage,
                    type: grainType,
                    globalIntensity: grainIntensity
                ) {
                    workingImage = CIImage(image: grainedImage) ?? workingImage
                }
            }
        }
        
        // 4. Apply blur if specified
        if let blurIntensity = filterInfo["blurIntensity"] as? CGFloat, blurIntensity > 0.0 {
            workingImage = applyBlur(to: workingImage, intensity: blurIntensity)
        }
        
        return workingImage
    }
    
    private func applyColorFilter(to image: CIImage, filterName: String) -> CIImage? {
        // Use the existing FilterManager to apply the filter
        guard let filteredUIImage = filterManager.applyFilter(named: filterName, to: UIImage(ciImage: image)),
              let filteredCIImage = CIImage(image: filteredUIImage) else {
            print("❌ VideoFilterCompositor: Failed to apply filter: \(filterName)")
            return nil
        }
        
        return filteredCIImage
    }
    
    private func applyAdjustments(to image: CIImage, filterInfo: [String: Any]) -> CIImage {
        var adjustedImage = image
        
        let brightness = filterInfo["brightness"] as? CGFloat ?? 0.0
        let contrast = filterInfo["contrast"] as? CGFloat ?? 1.0
        let saturation = filterInfo["saturation"] as? CGFloat ?? 1.0
        let exposure = filterInfo["exposure"] as? CGFloat ?? 0.0
        let shadows = filterInfo["shadows"] as? CGFloat ?? 0.0
        let highlights = filterInfo["highlights"] as? CGFloat ?? 0.0
        let temperature = filterInfo["temperature"] as? CGFloat ?? 0.0
        let tint = filterInfo["tint"] as? CGFloat ?? 0.0
        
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
    
    private func applyBlur(to image: CIImage, intensity: CGFloat) -> CIImage {
        let blurFilter = CIFilter.gaussianBlur()
        blurFilter.inputImage = image
        blurFilter.radius = Float(intensity * 10.0) // Scale intensity to reasonable blur radius
        
        if let blurredImage = blurFilter.outputImage {
            // Crop to original size to avoid edge artifacts
            return blurredImage.cropped(to: image.extent)
        }
        
        return image
    }
}