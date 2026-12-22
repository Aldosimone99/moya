#if targetEnvironment(simulator)
import AVFoundation
import CoreImage
import UIKit

/// Fotocamera finta per il simulatore: invia frame animati (paesaggio sintetico con un
/// sole che si muove) alla stessa pipeline della fotocamera reale, così filtri, grana e
/// layout si possono provare senza dispositivo. Non scatta foto e non registra audio.
final class SimulatorCameraService: CameraServiceProtocol {

    weak var delegate: CameraServiceDelegate?

    private let queue = DispatchQueue(label: "moya.camera.simulator", qos: .userInitiated)
    private var timer: DispatchSourceTimer?
    private let context = CIContext()
    private let size = CGSize(width: 1080, height: 1440)  // 3:4, come il formato foto
    private var pixelBufferPool: CVPixelBufferPool?
    private var frameIndex = 0

    var isRunning: Bool { timer != nil }

    func start() {
        queue.async { [self] in
            guard timer == nil else { return }
            let attributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: Int(size.width),
                kCVPixelBufferHeightKey as String: Int(size.height),
                kCVPixelBufferIOSurfacePropertiesKey as String: [:]
            ]
            CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pixelBufferPool)

            let source = DispatchSource.makeTimerSource(queue: queue)
            source.schedule(deadline: .now(), repeating: .milliseconds(33))
            source.setEventHandler { [weak self] in self?.emitFrame() }
            timer = source
            source.resume()
        }
    }

    func stop() {
        queue.async { [self] in
            timer?.cancel()
            timer = nil
        }
    }

    deinit { timer?.cancel() }

    // MARK: Frame

    private func emitFrame() {
        guard let pool = pixelBufferPool else { return }
        var buffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let pixelBuffer = buffer else { return }

        context.render(scene(frame: frameIndex), to: pixelBuffer)
        let time = CMTime(value: Int64(frameIndex), timescale: 30)
        frameIndex += 1
        delegate?.cameraService(self, didOutputFrame: pixelBuffer, at: time)
    }

    /// Cielo sfumato, mare, colline e un sole che attraversa la scena.
    private func scene(frame: Int) -> CIImage {
        let rect = CGRect(origin: .zero, size: size)
        let horizon = size.height * 0.42

        let sky = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: size.height), "inputPoint1": CIVector(x: 0, y: horizon),
            "inputColor0": CIColor(red: 0.25, green: 0.45, blue: 0.85),
            "inputColor1": CIColor(red: 0.98, green: 0.80, blue: 0.60)
        ])!.outputImage!.cropped(to: rect)

        let sea = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: horizon), "inputPoint1": CIVector(x: 0, y: 0),
            "inputColor0": CIColor(red: 0.20, green: 0.55, blue: 0.70),
            "inputColor1": CIColor(red: 0.04, green: 0.15, blue: 0.30)
        ])!.outputImage!.cropped(to: CGRect(x: 0, y: 0, width: size.width, height: horizon))

        let t = CGFloat(frame % 300) / 300
        let sunCenter = CIVector(x: size.width * (0.15 + 0.7 * t), y: horizon + size.height * 0.18)
        let sun = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": sunCenter, "inputRadius0": 40, "inputRadius1": 170,
            "inputColor0": CIColor(red: 1, green: 0.95, blue: 0.75, alpha: 1),
            "inputColor1": CIColor(red: 1, green: 0.8, blue: 0.4, alpha: 0)
        ])!.outputImage!.cropped(to: rect)

        let hills = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: size.width * 0.2, y: horizon - 380), "inputRadius0": 600, "inputRadius1": 601,
            "inputColor0": CIColor(red: 0.45, green: 0.32, blue: 0.20),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0)
        ])!.outputImage!.cropped(to: CGRect(x: 0, y: 0, width: size.width, height: horizon + 200))

        let flowers = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: size.width * 0.85, y: 120), "inputRadius0": 330, "inputRadius1": 331,
            "inputColor0": CIColor(red: 0.85, green: 0.15, blue: 0.35),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0)
        ])!.outputImage!.cropped(to: rect)

        return flowers.composited(over: hills.composited(over: sun.composited(over: sea.composited(over: sky))))
    }

    /// Scatto simulato: il frame di prova viene portato a 12 MP (3024×4032) per esercitare
    /// la pipeline di scatto a una dimensione realistica. È solo un ingrandimento della scena.
    static func stillJPEG(from frame: CVPixelBuffer) -> Data? {
        let source = CIImage(cvPixelBuffer: frame)
        let target = CGSize(width: 3024, height: 4032)
        let scale = target.width / source.extent.width
        let scaled = source.applyingFilter("CILanczosScaleTransform", parameters: [
            kCIInputScaleKey: scale,
            kCIInputAspectRatioKey: (target.height / source.extent.height) / scale
        ])
        return CIContext().jpegRepresentation(of: scaled, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
    }
}

#endif
