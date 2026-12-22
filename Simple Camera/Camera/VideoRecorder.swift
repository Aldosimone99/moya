import AVFoundation
import CoreImage
import UIKit

/// Registratore video unico: scrive i frame già elaborati (filtro, grana, specchio) e
/// l'audio nello stesso file con `AVAssetWriter`. I timestamp sono quelli reali della
/// sessione, così audio e video restano sincronizzati.
///
/// Si può chiamare da qualunque coda: il lavoro avviene su una coda seriale interna.
final class VideoRecorder {
    enum RecorderError: Error {
        case noFrames
        case writerFailed(String)
    }

    // MARK: Dimensioni

    /// Dimensione del file per un frame sorgente: ritaglio centrato nel formato scelto
    /// (`aspect` = larghezza/altezza), senza ingrandire oltre la sorgente, con il lato
    /// corto al massimo `maxShortSide` e lati multipli di 16.
    static func outputSize(frame: CGSize, aspect: CGFloat, maxShortSide: CGFloat) -> CGSize {
        guard frame.width > 0, frame.height > 0, aspect > 0 else { return .zero }

        // Ritaglio più grande possibile nel formato richiesto
        var cropWidth = frame.width
        var cropHeight = frame.width / aspect
        if cropHeight > frame.height {
            cropHeight = frame.height
            cropWidth = frame.height * aspect
        }

        // Riduzione (mai ingrandimento) fino al lato corto massimo
        let scale = min(1, maxShortSide / min(cropWidth, cropHeight))
        func floor16(_ value: CGFloat) -> CGFloat { max(16, (value / 16).rounded(.down) * 16) }
        return CGSize(width: floor16(cropWidth * scale), height: floor16(cropHeight * scale))
    }

    // MARK: Stato

    let outputURL: URL
    let size: CGSize

    private let queue = DispatchQueue(label: "moya.video.recorder", qos: .userInitiated)
    private let writer: AVAssetWriter
    private let videoInput: AVAssetWriterInput
    private let audioInput: AVAssetWriterInput?
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let ciContext = CIContext(options: [
        .workingColorSpace: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpace(name: CGColorSpace.sRGB)!,
        .cacheIntermediates: false
    ])

    // Solo sulla `queue`
    private var sessionStarted = false
    private var startTime: CMTime = .invalid
    private var lastVideoTime: CMTime = .invalid
    private var isFinishing = false

    /// Frame video in attesa di essere scritti: oltre il limite si scartano.
    private let pendingLock = NSLock()
    private var pendingFrames = 0
    private let maxPendingFrames = 3

    // MARK: Init

    init(outputURL: URL, size: CGSize, withAudio: Bool) throws {
        self.outputURL = outputURL
        self.size = size
        try? FileManager.default.removeItem(at: outputURL)

        writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)

        let bitRate = size.height >= 1900 || size.width >= 1900 ? 15_000_000 : 8_000_000
        videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoColorPropertiesKey: VideoColor.properties,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitRate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: 30,
                AVVideoMaxKeyFrameIntervalKey: 30
            ]
        ])
        videoInput.expectsMediaDataInRealTime = true

        adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(size.width),
                kCVPixelBufferHeightKey as String: Int(size.height)
            ])

        if withAudio {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 1,
                AVSampleRateKey: 44_100,
                AVEncoderBitRateKey: 96_000
            ])
            input.expectsMediaDataInRealTime = true
            audioInput = input
        } else {
            audioInput = nil
        }

        guard writer.canAdd(videoInput) else { throw RecorderError.writerFailed("input video non aggiungibile") }
        writer.add(videoInput)
        if let audioInput = audioInput {
            guard writer.canAdd(audioInput) else { throw RecorderError.writerFailed("input audio non aggiungibile") }
            writer.add(audioInput)
        }
        guard writer.startWriting() else {
            throw RecorderError.writerFailed(writer.error?.localizedDescription ?? "startWriting fallito")
        }
    }

    // MARK: Frame

    /// Scrive un frame già elaborato. Il primo frame fissa l'inizio del file.
    func appendVideoFrame(_ image: CIImage, at time: CMTime) {
        pendingLock.lock()
        guard pendingFrames < maxPendingFrames else {
            pendingLock.unlock()
            return // il disco/GPU non sta al passo: meglio saltare un frame che accumulare memoria
        }
        pendingFrames += 1
        pendingLock.unlock()

        queue.async { [self] in
            defer {
                pendingLock.lock(); pendingFrames -= 1; pendingLock.unlock()
            }
            guard !isFinishing, writer.status == .writing else { return }
            // I timestamp devono crescere
            if lastVideoTime.isValid, time <= lastVideoTime { return }
            guard videoInput.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool else { return }

            var buffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let pixelBuffer = buffer else { return }
            render(image, into: pixelBuffer)

            if !sessionStarted {
                writer.startSession(atSourceTime: time)
                sessionStarted = true
                startTime = time
            }
            if adaptor.append(pixelBuffer, withPresentationTime: time) {
                lastVideoTime = time
            } else {
                camLog("❌ Errore scrittura frame video: \(writer.error?.localizedDescription ?? "?")")
            }
        }
    }

    /// Scrive un buffer audio. Quelli precedenti al primo frame video si scartano.
    func appendAudio(_ sampleBuffer: CMSampleBuffer) {
        guard audioInput != nil else { return }
        queue.async { [self] in
            guard !isFinishing, sessionStarted, writer.status == .writing,
                  let audioInput = audioInput, audioInput.isReadyForMoreMediaData else { return }
            let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            guard time >= startTime else { return }
            audioInput.append(sampleBuffer)
        }
    }

    /// Chiude il file. `completion` arriva sul main: l'URL se il file è valido.
    func finish(completion: @escaping (Result<URL, Error>) -> Void) {
        // Se l'app va in background durante la chiusura, il sistema ci lascia finire
        var task = UIBackgroundTaskIdentifier.invalid
        task = UIApplication.shared.beginBackgroundTask(withName: "moya.video.finish") {
            UIApplication.shared.endBackgroundTask(task)
            task = .invalid
        }
        let done: (Result<URL, Error>) -> Void = { result in
            DispatchQueue.main.async {
                completion(result)
                if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
            }
        }

        queue.async { [self] in
            guard !isFinishing else { return }
            isFinishing = true

            guard sessionStarted, writer.status == .writing else {
                writer.cancelWriting()
                try? FileManager.default.removeItem(at: outputURL)
                done(.failure(RecorderError.noFrames))
                return
            }

            videoInput.markAsFinished()
            audioInput?.markAsFinished()
            writer.endSession(atSourceTime: lastVideoTime)
            writer.finishWriting { [self] in
                if writer.status == .completed {
                    done(.success(outputURL))
                } else {
                    done(.failure(writer.error ?? RecorderError.writerFailed("finishWriting")))
                }
            }
        }
    }

    // MARK: Render

    /// Ritaglia al centro nel formato del file e scala a `size`.
    private func render(_ image: CIImage, into pixelBuffer: CVPixelBuffer) {
        let extent = image.extent
        let targetAspect = size.width / size.height

        var crop = extent
        if extent.width / extent.height > targetAspect {
            crop.size.width = extent.height * targetAspect
            crop.origin.x = extent.minX + (extent.width - crop.width) / 2
        } else {
            crop.size.height = extent.width / targetAspect
            crop.origin.y = extent.minY + (extent.height - crop.height) / 2
        }

        let scale = max(size.width / crop.width, size.height / crop.height)
        let fitted = image
            .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))

        ciContext.render(fitted,
                         to: pixelBuffer,
                         bounds: CGRect(origin: .zero, size: size),
                         colorSpace: VideoColor.space)
    }
}
