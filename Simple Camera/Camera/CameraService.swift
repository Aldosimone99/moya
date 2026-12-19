import AVFoundation
import UIKit

/// Stato di un permesso (fotocamera o microfono).
enum CameraAuthorization {
    case notDetermined
    case denied      // negato dall'utente o limitato (restricted)
    case authorized

    init(_ status: AVAuthorizationStatus) {
        switch status {
        case .authorized: self = .authorized
        case .notDetermined: self = .notDetermined
        default: self = .denied
        }
    }
}

/// Perché la sessione è stata interrotta (vedi `AVCaptureSession.InterruptionReason`).
enum CameraInterruption {
    case inUseByAnotherApp
    case multipleForegroundApps
    case systemPressure
    case unavailable
}

/// Sorgente di frame e stato per `CameraViewController`. Tutte le chiamate arrivano sul main,
/// tranne `didOutputFrame`, che arriva sulla coda dei frame.
protocol CameraServiceDelegate: AnyObject {
    func cameraService(_ service: CameraServiceProtocol, didOutputFrame pixelBuffer: CVPixelBuffer, at time: CMTime)
    /// Buffer audio (solo con il microfono attivo, cioè in modalità Video), sulla coda audio.
    func cameraService(_ service: CameraServiceProtocol, didOutputAudio sampleBuffer: CMSampleBuffer)
    func cameraService(_ service: CameraServiceProtocol, wasInterrupted reason: CameraInterruption)
    func cameraServiceInterruptionEnded(_ service: CameraServiceProtocol)
    /// Errore runtime della sessione: `recovered` dice se il riavvio automatico è riuscito.
    func cameraService(_ service: CameraServiceProtocol, runtimeErrorRecovered recovered: Bool)
}

/// Quello che il controller usa di un servizio fotocamera. Lo implementano
/// `CameraService` (fotocamera reale) e `SimulatorCameraService` (immagine di prova).
protocol CameraServiceProtocol: AnyObject {
    var delegate: CameraServiceDelegate? { get set }
    var isRunning: Bool { get }
}

// MARK: - CameraService

/// Possiede la `AVCaptureSession`, i suoi input/output e il dispositivo video corrente.
/// Ogni modifica alla sessione e ai parametri del dispositivo (zoom, fuoco, esposizione)
/// avviene su `sessionQueue`, una coda seriale: il controller non tocca più AVFoundation.
final class CameraService: NSObject, CameraServiceProtocol {

    weak var delegate: CameraServiceDelegate?

    let session = AVCaptureSession()
    let sessionQueue = DispatchQueue(label: "moya.camera.session", qos: .userInitiated)
    private let frameQueue = DispatchQueue(label: "moya.camera.frames", qos: .userInitiated)
    private let audioQueue = DispatchQueue(label: "moya.camera.audio", qos: .userInitiated)

    private(set) var videoOutput: AVCaptureVideoDataOutput?
    private(set) var photoOutput: AVCapturePhotoOutput?

    /// Dispositivo video attualmente nella sessione (scritto sulla `sessionQueue`, letto ovunque).
    private let deviceLock = NSLock()
    private var _videoDevice: AVCaptureDevice?
    var videoDevice: AVCaptureDevice? {
        deviceLock.lock(); defer { deviceLock.unlock() }
        return _videoDevice
    }

    /// Letto e scritto solo su `sessionQueue`.
    private var audioInput: AVCaptureDeviceInput?
    private var audioOutput: AVCaptureAudioDataOutput?
    private var stoppedForDisappearance = false
    private var runtimeErrorRestarts: [Date] = []   // solo sulla sessionQueue

    var isRunning: Bool { session.isRunning }

    /// Il microfono è nella sessione (si legge dopo `setAudioEnabled`).
    var hasAudioInput: Bool { sessionQueue.sync { audioInput != nil } }

    override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(sessionWasInterrupted(_:)),
                           name: AVCaptureSession.wasInterruptedNotification, object: session)
        center.addObserver(self, selector: #selector(sessionInterruptionEnded(_:)),
                           name: AVCaptureSession.interruptionEndedNotification, object: session)
        center.addObserver(self, selector: #selector(sessionRuntimeError(_:)),
                           name: AVCaptureSession.runtimeErrorNotification, object: session)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        let session = self.session
        sessionQueue.async {
            if session.isRunning { session.stopRunning() }
        }
    }

    // MARK: Permessi

    static var videoAuthorization: CameraAuthorization {
        CameraAuthorization(AVCaptureDevice.authorizationStatus(for: .video))
    }

    static var audioAuthorization: CameraAuthorization {
        CameraAuthorization(AVCaptureDevice.authorizationStatus(for: .audio))
    }

    /// Chiede il permesso della fotocamera se non è mai stato chiesto. Callback sul main.
    static func requestVideoAccess(_ completion: @escaping (CameraAuthorization) -> Void) {
        switch videoAuthorization {
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async { completion(granted ? .authorized : .denied) }
            }
        case let state:
            completion(state)
        }
    }

    /// Chiede il permesso del microfono se non è mai stato chiesto. Callback sul main.
    static func requestAudioAccess(_ completion: @escaping (CameraAuthorization) -> Void) {
        switch audioAuthorization {
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async { completion(granted ? .authorized : .denied) }
            }
        case let state:
            completion(state)
        }
    }

    // MARK: Dispositivi

    /// Le fotocamere utilizzabili in questa posizione (virtuali, grandangolo, ultra-wide, tele).
    static func discoverCameras(position: AVCaptureDevice.Position) -> [AVCaptureDevice] {
        let deviceTypes: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera,
            .builtInWideAngleCamera, .builtInUltraWideCamera, .builtInTelephotoCamera
        ]
        // Solo la scoperta: creare un AVCaptureDeviceInput per ogni lente apriva tutte le
        // fotocamere sul main thread e bloccava l'avvio. Gli errori arrivano comunque da configure.
        return AVCaptureDevice.DiscoverySession(deviceTypes: deviceTypes,
                                                mediaType: .video,
                                                position: position).devices
    }

    /// La fotocamera da usare: sul retro quella virtuale (tripla/doppia) se c'è, così il cambio
    /// lente è solo un cambio di zoom e lo fa iOS senza fermare il flusso; altrimenti la grandangolare.
    static func preferredDevice(in devices: [AVCaptureDevice], position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        let order: [AVCaptureDevice.DeviceType] = position == .back
            ? [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
            : [.builtInWideAngleCamera]
        for type in order {
            if let device = devices.first(where: { $0.deviceType == type }) { return device }
        }
        return devices.first
    }

    // MARK: Configurazione e ciclo di vita

    /// Prepara la sessione con `device` e la avvia. `completion` arriva sul main:
    /// `nil` se la sessione è partita, altrimenti l'errore.
    func configure(device: AVCaptureDevice,
                   preset: AVCaptureSession.Preset,
                   initialZoom: CGFloat = 1,
                   completion: @escaping (Error?) -> Void) {
        sessionQueue.async { [self] in
            do {
                session.beginConfiguration()

                session.inputs.forEach { session.removeInput($0) }
                session.outputs.forEach { session.removeOutput($0) }
                audioInput = nil
                audioOutput = nil

                if session.canSetSessionPreset(preset) {
                    session.sessionPreset = preset
                } else if session.canSetSessionPreset(.high) {
                    session.sessionPreset = .high
                }

                let input = try AVCaptureDeviceInput(device: device)
                if session.canAddInput(input) { session.addInput(input) }
                setVideoDevice(device)

                let video = AVCaptureVideoDataOutput()
                video.setSampleBufferDelegate(self, queue: frameQueue)
                if session.canAddOutput(video) { session.addOutput(video) }
                videoOutput = video

                let photo = AVCapturePhotoOutput()
                if session.canAddOutput(photo) { session.addOutput(photo) }
                photoOutput = photo

                session.commitConfiguration()

                // Dopo il commit: il formato attivo dipende dal preset
                Self.configure30FPS(device)
                applyMaxPhotoSettings(for: device)
                setPortraitOrientation()
                Self.setZoomNow(initialZoom, on: device)
            } catch {
                session.commitConfiguration()
                DispatchQueue.main.async { completion(error) }
                return
            }

            stoppedForDisappearance = false
            session.startRunning()
            if !session.isRunning {
                // Secondo tentativo con configurazione ridotta
                session.sessionPreset = .medium
                session.startRunning()
            }
            let running = session.isRunning
            DispatchQueue.main.async {
                completion(running ? nil : NSError(domain: "moya.camera", code: 1,
                                                   userInfo: [NSLocalizedDescriptionKey: "La sessione non si è avviata"]))
            }
        }
    }

    /// Sostituisce l'input video senza fermare la sessione. `completion` sul main.
    func switchVideoDevice(to device: AVCaptureDevice, initialZoom: CGFloat? = nil,
                           completion: ((Bool) -> Void)? = nil) {
        sessionQueue.async { [self] in
            var success = false
            do {
                let newInput = try AVCaptureDeviceInput(device: device)
                session.beginConfiguration()
                for input in session.inputs where (input as? AVCaptureDeviceInput)?.device.hasMediaType(.video) == true {
                    session.removeInput(input)
                }
                if session.canAddInput(newInput) {
                    session.addInput(newInput)
                    setVideoDevice(device)
                    success = true
                } else {
                    camLog("❌ Impossibile aggiungere il nuovo input video")
                }
                session.commitConfiguration()

                if success {
                    Self.configure30FPS(device)
                    applyMaxPhotoSettings(for: device)
                    setPortraitOrientation()
                    if let initialZoom { Self.setZoomNow(initialZoom, on: device) }
                }
            } catch {
                camLog("❌ Errore switch input camera: \(error)")
            }
            DispatchQueue.main.async { completion?(success) }
        }
    }

    /// Esegue `block` sul main dopo tutte le configurazioni già accodate (es. un cambio preset).
    func afterPendingConfiguration(_ block: @escaping () -> Void) {
        sessionQueue.async { DispatchQueue.main.async(execute: block) }
    }

    /// Zoom immediato, senza ramp (sulla sessionQueue, prima che i frame arrivino alla preview).
    private static func setZoomNow(_ zoom: CGFloat, on device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = min(max(zoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
            device.unlockForConfiguration()
        } catch {
            camLog("⚠️ Zoom iniziale non impostato: \(error.localizedDescription)")
        }
    }

    func setSessionPreset(_ preset: AVCaptureSession.Preset) {
        sessionQueue.async { [self] in
            guard _videoDevice != nil else { return } // sessione non configurata (es. simulatore)
            session.beginConfiguration()
            if session.canSetSessionPreset(preset) { session.sessionPreset = preset }
            session.commitConfiguration()
        }
    }

    /// Dopo un avvio fallito: prova preset via via più bassi e riavvia.
    func retryWithLowerPreset() {
        sessionQueue.async { [self] in
            session.beginConfiguration()
            for preset in [AVCaptureSession.Preset.high, .medium, .low, .cif352x288]
            where session.canSetSessionPreset(preset) {
                session.sessionPreset = preset
                camLog("⚠️ Fallback a preset: \(preset.rawValue)")
                break
            }
            session.commitConfiguration()
            if !session.isRunning { session.startRunning() }
        }
    }

    /// Ferma la sessione perché la schermata non è più visibile.
    func pauseForDisappearance() {
        sessionQueue.async { [self] in
            guard session.isRunning else { return }
            stoppedForDisappearance = true
            session.stopRunning()
        }
    }

    /// Riavvia la sessione fermata da `pauseForDisappearance()`. Altrimenti non fa nulla.
    func resumeIfPausedForDisappearance() {
        sessionQueue.async { [self] in
            guard stoppedForDisappearance else { return }
            stoppedForDisappearance = false
            if !session.isRunning { session.startRunning() }
        }
    }

    /// Dopo una chiusura la sessione non va riavviata da un errore runtime.
    var isPausedForDisappearance: Bool {
        sessionQueue.sync { stoppedForDisappearance }
    }

    // MARK: Microfono

    /// Il microfono sta nella sessione solo in modalità Video, così in Foto l'indicatore
    /// del microfono non compare. Senza permesso già concesso non fa nulla. `completion` sul main.
    func setAudioEnabled(_ enabled: Bool, completion: (() -> Void)? = nil) {
        sessionQueue.async { [self] in
            // Senza video non ha senso avviare la sessione solo con il microfono
            let wantsAudio = enabled && Self.audioAuthorization == .authorized && _videoDevice != nil
            let hasAudio = audioInput.map { session.inputs.contains($0) } ?? false

            if wantsAudio && !hasAudio, let device = AVCaptureDevice.default(for: .audio) {
                session.beginConfiguration()
                if let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
                    session.addInput(input)
                    audioInput = input
                    let output = AVCaptureAudioDataOutput()
                    output.setSampleBufferDelegate(self, queue: audioQueue)
                    if session.canAddOutput(output) {
                        session.addOutput(output)
                        audioOutput = output
                    }
                }
                session.commitConfiguration()
            } else if !wantsAudio, hasAudio, let input = audioInput {
                session.beginConfiguration()
                if let output = audioOutput { session.removeOutput(output) }
                session.removeInput(input)
                session.commitConfiguration()
                audioInput = nil
                audioOutput = nil
            }
            if let completion = completion { DispatchQueue.main.async(execute: completion) }
        }
    }

    // MARK: Foto

    /// Dimensione di scatto per il formato scelto ("12MP", "48MP"): la più piccola ≥ 10 MP
    /// per 12MP, la massima per 48MP.
    @available(iOS 16.0, *)
    static func photoDimensions(for megapixel: String, device: AVCaptureDevice) -> CMVideoDimensions? {
        let supported = device.activeFormat.supportedMaxPhotoDimensions
        guard !supported.isEmpty else { return nil }
        func mp(_ d: CMVideoDimensions) -> Double { Double(d.width) * Double(d.height) / 1_000_000 }

        switch megapixel {
        case "12MP":
            return supported.filter { mp($0) >= 10.0 }.min { mp($0) < mp($1) } ?? supported.first
        case "48MP":
            return supported.max { mp($0) < mp($1) }
        default:
            return supported.first
        }
    }

    /// Le opzioni di megapixel offerte da questo dispositivo.
    static func availableMegapixelOptions(for device: AVCaptureDevice?) -> [String] {
        guard #available(iOS 16.0, *), let device = device else { return ["12MP"] }
        let maxMP = device.activeFormat.supportedMaxPhotoDimensions
            .map { Double($0.width) * Double($0.height) / 1_000_000 }
            .max() ?? 0
        return maxMP >= 48 ? ["12MP", "48MP"] : ["12MP"]
    }

    /// Imposta sul `photoOutput` la dimensione scelta e la qualità massima.
    func setPhotoDimensions(megapixel: String) {
        sessionQueue.async { [self] in
            guard #available(iOS 16.0, *), let device = videoDevice, let photoOutput = photoOutput,
                  let target = Self.photoDimensions(for: megapixel, device: device) else { return }
            session.beginConfiguration()
            photoOutput.maxPhotoDimensions = target
            photoOutput.maxPhotoQualityPrioritization = .quality
            session.commitConfiguration()
        }
    }

    /// Scatta con le impostazioni date.
    func capturePhoto(with settings: AVCapturePhotoSettings, delegate: AVCapturePhotoCaptureDelegate) {
        sessionQueue.async { [self] in
            guard let photoOutput = photoOutput else { return }
            photoOutput.capturePhoto(with: settings, delegate: delegate)
        }
    }

    /// Alla massima dimensione supportata dal dispositivo (poi `setPhotoDimensions` la riduce).
    private func applyMaxPhotoSettings(for device: AVCaptureDevice) {
        guard let photoOutput = photoOutput else { return }
        photoOutput.maxPhotoQualityPrioritization = .quality
        if #available(iOS 16.0, *) {
            let supported = device.activeFormat.supportedMaxPhotoDimensions
            if let max = supported.max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }),
               max.width > 0, max.height > 0 {
                photoOutput.maxPhotoDimensions = max
            }
        }
    }

    // MARK: Parametri del dispositivo (sessionQueue)

    /// Esegue `body` con il dispositivo bloccato per la configurazione, sulla `sessionQueue`.
    func withDevice(_ body: @escaping (AVCaptureDevice) -> Void) {
        sessionQueue.async { [self] in
            guard let device = videoDevice else { return }
            do {
                try device.lockForConfiguration()
                body(device)
                device.unlockForConfiguration()
            } catch {
                // Configurazione non riuscita: l'operazione viene ignorata
            }
        }
    }

    enum ZoomStyle {
        case instant      // assegnazione diretta, per il pinch
        case jump         // ramp veloce sui grandi salti (cambio lente)
        case smooth       // ramp morbido (tap sui pulsanti)
    }

    func setZoom(_ zoom: CGFloat, style: ZoomStyle) {
        withDevice { device in
            let valid = min(max(zoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
            switch style {
            case .instant:
                device.videoZoomFactor = valid
            case .jump:
                if abs(valid - device.videoZoomFactor) < 1.5 {
                    device.videoZoomFactor = valid
                } else {
                    device.ramp(toVideoZoomFactor: valid, withRate: 40.0)
                }
            case .smooth:
                device.cancelVideoZoomRamp()
                let difference = abs(valid - device.videoZoomFactor)
                if difference < 0.08 {
                    device.videoZoomFactor = valid
                } else {
                    device.ramp(toVideoZoomFactor: valid, withRate: difference > 1.2 ? 10.0 : 16.0)
                }
            }
        }
    }

    func rampZoom(to zoom: CGFloat, rate: Float) {
        withDevice { $0.ramp(toVideoZoomFactor: zoom, withRate: rate) }
    }

    func focusAndExpose(at point: CGPoint) {
        withDevice { device in
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = point
                if device.isFocusModeSupported(.autoFocus) {
                    device.focusMode = .autoFocus
                } else if device.isFocusModeSupported(.continuousAutoFocus) {
                    device.focusMode = .continuousAutoFocus
                }
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = point
                if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                } else if device.isExposureModeSupported(.autoExpose) {
                    device.exposureMode = .autoExpose
                }
            }
            device.isSubjectAreaChangeMonitoringEnabled = true
        }
    }

    func setExposureBias(_ bias: Float) {
        withDevice { $0.setExposureTargetBias(bias, completionHandler: nil) }
    }

    // MARK: Interni

    private func setVideoDevice(_ device: AVCaptureDevice) {
        deviceLock.lock()
        _videoDevice = device
        deviceLock.unlock()
    }

    private func setPortraitOrientation() {
        if let connection = videoOutput?.connection(with: .video), connection.isVideoOrientationSupported {
            connection.videoOrientation = .portrait
        }
    }

    /// 30 fps stabili: cerca un formato ≥ 1080p che li supporti, altrimenti il massimo ≤ 30.
    private static func configure30FPS(_ device: AVCaptureDevice) {
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            for format in device.formats {
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                guard dimensions.width >= 1920, dimensions.height >= 1080 else { continue }
                if format.videoSupportedFrameRateRanges.contains(where: { $0.maxFrameRate >= 30 }) {
                    device.activeFormat = format
                    device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
                    device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
                    return
                }
            }

            if let range = device.activeFormat.videoSupportedFrameRateRanges.first {
                let fps = Int32(min(range.maxFrameRate, 30.0))
                device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: fps)
                device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: fps)
            }
        } catch {
            camLog("❌ Errore configurazione camera 30fps: \(error.localizedDescription)")
        }
    }

    // MARK: Interruzioni ed errori

    @objc private func sessionWasInterrupted(_ notification: Notification) {
        let raw = notification.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int
        let reason = raw.flatMap(AVCaptureSession.InterruptionReason.init(rawValue:))

        let mapped: CameraInterruption
        switch reason {
        case .videoDeviceNotAvailableInBackground:
            return // app in background: la sessione riprende da sola al ritorno
        case .videoDeviceInUseByAnotherClient, .audioDeviceInUseByAnotherClient:
            mapped = .inUseByAnotherApp
        case .videoDeviceNotAvailableWithMultipleForegroundApps:
            mapped = .multipleForegroundApps
        case .videoDeviceNotAvailableDueToSystemPressure:
            mapped = .systemPressure
        default:
            mapped = .unavailable
        }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.delegate?.cameraService(self, wasInterrupted: mapped)
        }
    }

    @objc private func sessionInterruptionEnded(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.delegate?.cameraServiceInterruptionEnded(self)
        }
    }

    @objc private func sessionRuntimeError(_ notification: Notification) {
        let error = notification.userInfo?[AVCaptureSessionErrorKey] as? AVError
        camLog("❌ Errore sessione fotocamera: \(String(describing: error))")

        // Riprova ad avviare (es. dopo il reset dei media services), tranne se la
        // schermata non è visibile: ci pensa il ritorno in primo piano.
        sessionQueue.async { [self] in
            guard !stoppedForDisappearance, _videoDevice != nil else { return }

            // Al massimo 3 riavvii in 10 secondi: se l'errore si ripete, ci si ferma
            // invece di entrare in un ciclo errore → riavvio → errore.
            let now = Date()
            runtimeErrorRestarts = runtimeErrorRestarts.filter { now.timeIntervalSince($0) < 10 }
            let canRestart = runtimeErrorRestarts.count < 3
            if canRestart, !session.isRunning {
                runtimeErrorRestarts.append(now)
                session.startRunning()
            }
            let recovered = canRestart && session.isRunning
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.delegate?.cameraService(self, runtimeErrorRecovered: recovered)
            }
        }
    }
}

// MARK: - Frame

extension CameraService: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output is AVCaptureAudioDataOutput {
            delegate?.cameraService(self, didOutputAudio: sampleBuffer)
            return
        }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        delegate?.cameraService(self, didOutputFrame: pixelBuffer, at: time)
    }
}
