import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins

/// Filtro e regolazioni di tutto il video, per `VideoFilterCompositor`.
final class VideoFilterInstruction: NSObject, AVVideoCompositionInstructionProtocol {
    let timeRange: CMTimeRange
    let enablePostProcessing = true
    /// La grana cambia nel tempo: il fotogramma va ricalcolato anche se la sorgente è la stessa
    let containsTweening = true
    let requiredSourceTrackIDs: [NSValue]?
    let passthroughTrackID = kCMPersistentTrackID_Invalid

    let sourceTrackID: CMPersistentTrackID
    let videoTransform: CGAffineTransform
    let parameters: VideoEditParameters

    init(timeRange: CMTimeRange, sourceTrackID: CMPersistentTrackID, videoTransform: CGAffineTransform,
         parameters: VideoEditParameters) {
        self.timeRange = timeRange
        self.sourceTrackID = sourceTrackID
        self.videoTransform = videoTransform
        self.parameters = parameters
        requiredSourceTrackIDs = [NSNumber(value: sourceTrackID)]
        super.init()
    }
}

/// Applica filtro, regolazioni e grana a ogni fotogramma: lo usano sia l'anteprima sia l'esportazione.
final class VideoFilterCompositor: NSObject, AVVideoCompositing {
    enum CompositorError: Error {
        case missingSourceFrame, missingOutputBuffer
    }

    let sourcePixelBufferAttributes: [String: Any]? = [
        kCVPixelBufferPixelFormatTypeKey as String: [kCVPixelFormatType_32BGRA, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
    ]
    let requiredPixelBufferAttributesForRenderContext: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
    ]

    private let renderingQueue = DispatchQueue(label: "com.simplecamera.videoFilterCompositor", qos: .userInteractive)

    /// Senza risultati intermedi in cache: in un video non servono due volte e occupano memoria
    private let ciContext = CIContext(options: [
        .cacheIntermediates: false,
        .priorityRequestLow: true,
        .allowLowPower: true,
        .workingColorSpace: workingSpace
    ])

    /// Stesse ricette di foto e fotocamera (`FilmLook`)
    private let pipeline = FramePipeline.shared

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        renderingQueue.async { [self] in
            autoreleasepool { process(request) }
        }
    }

    private func process(_ request: AVAsynchronousVideoCompositionRequest) {
        guard let instruction = request.videoCompositionInstruction as? VideoFilterInstruction,
              let source = request.sourceFrame(byTrackID: instruction.sourceTrackID) else {
            request.finish(with: CompositorError.missingSourceFrame)
            return
        }
        guard let output = request.renderContext.newPixelBuffer() else {
            request.finish(with: CompositorError.missingOutputBuffer)
            return
        }
        let size = request.renderContext.size
        let upright = Self.uprightImage(CIImage(cvPixelBuffer: source), transform: instruction.videoTransform, size: size)
        let edited = edit(upright, instruction.parameters, time: request.compositionTime)
        ciContext.render(edited, to: output, bounds: CGRect(origin: .zero, size: size), colorSpace: VideoColor.space)
        request.finish(withComposedVideoFrame: output)
    }

    private func edit(_ image: CIImage, _ parameters: VideoEditParameters, time: CMTime) -> CIImage {
        var result = image
        let seed = FilmGrain.seed(at: time.seconds)
        if let name = parameters.filterName, let look = FilmLook.named(name) {
            result = pipeline.filtered(result, look: look, grain: FilmGrainOptions(seed: seed))
        }
        result = applyAdjustments(to: result, parameters)
        if parameters.filmGrainIntensity > 0 {
            // Il working space è già non lineare
            result = result.addingFilmGrain(FilmGrain(intensity: parameters.filmGrainIntensity,
                                                      toolSize: parameters.filmGrainSize, seed: seed))
        }
        return result
    }

    private static let workingSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    // MARK: - Regolazioni

    private func applyAdjustments(to image: CIImage, _ p: VideoEditParameters) -> CIImage {
        var adjustedImage = image

        let (brightness, contrast, saturation) = (p.brightness, p.contrast, p.saturation)
        let (exposure, shadows, highlights) = (p.exposure, p.shadows, p.highlights)
        let (temperature, tint, blurIntensity) = (p.temperature, p.tint, p.blurIntensity)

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

        if exposure != 0.0 {
            let exposureFilter = CIFilter.exposureAdjust()
            exposureFilter.inputImage = adjustedImage
            exposureFilter.ev = Float(exposure)

            if let output = exposureFilter.outputImage {
                adjustedImage = output
            }
        }

        // Come nella foto: prima bastava un tocco allo slider per avere il recupero massimo
        adjustedImage = PhotoEditToneAdjustments.applyHighlightsAndShadows(to: adjustedImage, highlights: highlights, shadows: shadows)

        if temperature != 0.0 || tint != 0.0 {
            let temperatureFilter = CIFilter.temperatureAndTint()
            temperatureFilter.inputImage = adjustedImage

            let neutralTemperature: Float = 6500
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
}
