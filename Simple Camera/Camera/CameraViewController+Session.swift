import AVFoundation
import UIKit

// MARK: - Avvio e ciclo di vita della sessione

extension CameraViewController {
    func startCamera() {
        CameraService.requestVideoAccess { [weak self] state in
            guard let self else { return }
            state == .authorized ? self.setupSession() : self.showPermissionAlert()
        }
    }

    private func setupSession() {
        lenses.devices = CameraService.discoverCameras(position: .back)

        #if targetEnvironment(simulator)
        if lenses.devices.isEmpty { return setupSimulatorCamera() }
        #endif

        // Sul retro la virtuale (cambio lente fluido), altrimenti la grandangolare
        guard let device = CameraService.preferredDevice(in: lenses.devices, position: .back) ?? lenses.devices.first else {
            return showInterruption(message: "Fotocamera non disponibile".loc)
        }
        lenses.active = device
        zoomLevels = lenses.zoomLevels
        zoom = 1
        layoutZoomPill()

        // Lo zoom iniziale è impostato prima dello start: nessun salto dall'ultra-grandangolo all'1×
        cameraService.configure(device: device, preset: sessionPreset, initialZoom: lenses.wideZoomFactor) { [weak self] error in
            guard let self else { return }
            if let error {
                camLog("⚠️ Errore avvio fotocamera: \(error.localizedDescription)")
                return self.retryAfterStartupFailure()
            }
            self.updateMegapixelOptions()
        }
    }

    #if targetEnvironment(simulator)
    /// Lenti fittizie e frame animati di prova, così preview, filtri e grana funzionano senza fotocamera.
    private func setupSimulatorCamera() {
        zoomLevels = lenses.isFront ? .front(maxZoom: 1)
            : .back(hasUltraWide: true, wideMaxZoom: 2, teleNative: 5, maxZoom: 10)
        zoom = 1
        layoutZoomPill()
        megapixelOptions = ["12MP", "48MP"] // solo per provare il menu: gli scatti restano quelli della scena
        simulatorService.delegate = self
        simulatorService.start()
    }
    #endif

    private func showPermissionAlert() {
        let alert = UIAlertController(
            title: "Accesso alla fotocamera richiesto".loc,
            message: "L'app ha bisogno dell'accesso alla fotocamera per funzionare. Puoi abilitarlo nelle Impostazioni.".loc,
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Impostazioni".loc, style: .default) { _ in
            URL(string: UIApplication.openSettingsURLString).map { UIApplication.shared.open($0) }
        })
        alert.addAction(UIAlertAction(title: "Annulla".loc, style: .cancel) { [weak self] _ in self?.dismiss(animated: true) })
        present(alert, animated: true)
    }

    /// Riprova con un preset più leggero; se dopo due secondi non è partita avvisa.
    private func retryAfterStartupFailure() {
        cameraService.retryWithLowerPreset()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, !self.cameraService.isRunning, self.view.window != nil else { return }
            let alert = UIAlertController(
                title: "Errore fotocamera".loc,
                message: "Impossibile avviare la fotocamera. Potrebbe essere dovuto alla memoria limitata del dispositivo. Prova a chiudere altre app.".loc,
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Riprova".loc, style: .default) { _ in self.startCamera() })
            alert.addAction(UIAlertAction(title: "Chiudi".loc, style: .cancel) { _ in self.dismiss(animated: true) })
            self.present(alert, animated: true)
        }
    }

    /// Ferma la fotocamera quando la schermata non è più visibile.
    func pauseSession() {
        stopRecording()
        cameraService.pauseForDisappearance()
        #if targetEnvironment(simulator)
        simulatorService.stop()
        #endif
    }

    /// Riavvia la sessione fermata da `pauseSession()`. Al primo avvio la fa partire `setupSession()`.
    func resumeSession() {
        cameraService.resumeIfPausedForDisappearance()
        #if targetEnvironment(simulator)
        if simulatorService.delegate != nil { simulatorService.start() }
        #endif
    }

    @objc func appDidEnterBackground() { stopRecording() }

    /// Le dimensioni di scatto del dispositivo attivo. Default 12MP, poi l'ultima scelta (48MP solo dal menu).
    /// Dipendono dal formato attivo: si rileggono dopo ogni cambio di fotocamera o di preset.
    func updateMegapixelOptions() {
        guard let device = cameraService.videoDevice else { return }
        megapixelOptions = CameraService.megapixelOptions(supported: device.activeFormat.supportedMaxPhotoDimensions)
        // Per una versione il default era 48MP e veniva salvato come se fosse una scelta: lo azzera una volta
        if !UserDefaults.standard.bool(forKey: "camera.megapixelDefaultReset1") {
            CameraSettings.megapixel = nil
            UserDefaults.standard.set(true, forKey: "camera.megapixelDefaultReset1")
        }
        megapixelIndex = CameraSettings.megapixel.flatMap { megapixelOptions.firstIndex(of: $0) } ?? 0
        cameraService.setPhotoDimensions(megapixel: megapixel)
    }

    // MARK: - Frontale / posteriore

    @objc func switchCameraTapped() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        // Solo l'anteprima mostra l'ultimo frame sfocato; i comandi restano nitidi e attivi
        if let preview {
            preview.beginTransition()
            // Piccolo "giro", come nella fotocamera di sistema
            UIView.animate(withDuration: 0.14, delay: 0, options: .curveEaseIn, animations: {
                preview.transform = CGAffineTransform(scaleX: 0.96, y: 0.96)
            }, completion: { _ in
                UIView.animate(withDuration: 0.28, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0) {
                    preview.transform = .identity
                }
            })
        }

        let isFront = !lenses.isFront
        #if targetEnvironment(simulator)
        if lenses.active == nil {
            lenses.isFront = isFront
            frameEffects.value.isMirrored = isFront
            setupSimulatorCamera()
            preview?.endTransitionAfterNewFrames()
            return
        }
        #endif
        let position: AVCaptureDevice.Position = isFront ? .front : .back
        let devices = CameraService.discoverCameras(position: position)
        guard let device = CameraService.preferredDevice(in: devices, position: position) else {
            camLog("❌ Impossibile trovare la fotocamera \(position.rawValue)")
            preview?.endTransitionAfterNewFrames()
            return
        }
        lenses = CameraLenses(devices: devices, active: device, isFront: isFront)
        frameEffects.value.isMirrored = isFront
        zoomLevels = lenses.zoomLevels
        zoom = 1
        layoutZoomPill()
        switchDevice(to: device, zoom: lenses.wideZoomFactor)
    }

    /// Sostituisce l'input video senza fermare la sessione.
    private func switchDevice(to device: AVCaptureDevice, zoom: CGFloat) {
        lenses.active = device
        cameraService.switchVideoDevice(to: device, initialZoom: zoom) { [weak self] success in
            // Con o senza successo la copertura va tolta quando arrivano i frame
            self?.preview?.endTransitionAfterNewFrames()
            if success { self?.updateMegapixelOptions() }
        }
    }

    // MARK: - Zoom

    func switchZoom(to newZoom: CGFloat) {
        zoom = newZoom
        zoomPill.setZoom(newZoom)

        // Virtuale, frontale o lente unica: iOS cambia lente da solo, il flusso non si ferma
        guard !lenses.usesSingleDevice, let target = lenses.physicalLens(for: newZoom) else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            cameraService.setZoom(newZoom * lenses.wideZoomFactor, style: .smooth)
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if target.device.uniqueID == lenses.active?.uniqueID {
            cameraService.setZoom(target.zoom, style: .smooth)
        } else {
            // Lenti fisiche separate: l'anteprima resta coperta finché la nuova manda frame
            preview?.beginTransition()
            switchDevice(to: target.device, zoom: target.zoom)
        }
    }

    @objc private func pinched(_ gesture: UIPinchGestureRecognizer) {
        guard let device = cameraService.videoDevice ?? lenses.active else { return }
        let wide = lenses.wideZoomFactor

        switch gesture.state {
        case .began:
            pinchStartZoom = device.videoZoomFactor / wide

        case .changed:
            // Tra il minimo del dispositivo (0,5× con ultra-grandangolo) e 10× (o 2× il tele)
            let cap = max(10, (lenses.teleNativeZoom ?? 1) * 2)
            let maxZoom = min(device.maxAvailableVideoZoomFactor / wide, cap)
            let newZoom = max(device.minAvailableVideoZoomFactor / wide, min(pinchStartZoom * gesture.scale, maxZoom))
            // Al massimo 60 aggiornamenti al secondo
            let now = CACurrentMediaTime()
            if abs(newZoom * wide - device.videoZoomFactor) > 0.005, now - lastPinchTime > 0.016 {
                cameraService.setZoom(newZoom * wide, style: .instant)
                lastPinchTime = now
            }

        case .ended, .cancelled:
            // Aggancio al livello più vicino
            if let snapped = zoomLevels.snap(device.videoZoomFactor / wide) {
                cameraService.rampZoom(to: snapped * wide, rate: 8)
                zoom = snapped
                zoomPill.setZoom(snapped)
            }

        default:
            break
        }
    }

    // MARK: - Fuoco ed esposizione

    func addGestures(to preview: UIView) {
        preview.isUserInteractionEnabled = true
        preview.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tappedToFocus(_:))))
        preview.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pannedExposure(_:))))
        preview.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:))))
    }

    @objc private func tappedToFocus(_ gesture: UITapGestureRecognizer) {
        guard let preview else { return }
        let point = gesture.location(in: preview)
        focusView.showFocus(at: preview.convert(point, to: focusView))
        exposureEnabledUntil = Date().addingTimeInterval(3)
        exposureBias = 0
        cameraService.focusAndExpose(at: Self.sensorPoint(point, bounds: preview.bounds.size,
                                                         content: preview.contentSize, isMirrored: lenses.isFront))
    }

    /// Il punto toccato nelle coordinate del dispositivo (0…1), che iOS vuole sempre rispetto al sensore in
    /// orizzontale: il frame verticale va ruotato indietro di 90°. L'anteprima riempie la vista ritagliando.
    static func sensorPoint(_ point: CGPoint, bounds: CGSize, content: CGSize, isMirrored: Bool) -> CGPoint {
        guard bounds.width > 0, bounds.height > 0 else { return CGPoint(x: 0.5, y: 0.5) }
        let content = content.width > 0 && content.height > 0 ? content : bounds
        let scale = max(bounds.width / content.width, bounds.height / content.height)
        let size = CGSize(width: content.width * scale, height: content.height * scale)
        let x = (point.x + (size.width - bounds.width) / 2) / size.width
        let y = (point.y + (size.height - bounds.height) / 2) / size.height
        let upright = isMirrored ? 1 - x : x
        return CGPoint(x: min(max(y, 0), 1), y: min(max(1 - upright, 0), 1))
    }

    @objc private func pannedExposure(_ gesture: UIPanGestureRecognizer) {
        guard let preview else { return }
        switch gesture.state {
        case .began:
            // Solo dopo un tocco di messa a fuoco e per movimenti verticali
            let velocity = gesture.velocity(in: preview)
            guard Date() < exposureEnabledUntil, abs(velocity.y) > abs(velocity.x) * 1.5 else {
                gesture.state = .cancelled
                return
            }
            exposureStartBias = lenses.active?.exposureTargetBias ?? exposureBias
            focusView.showExposure(exposureStartBias, previewFrame: preview.frame)

        case .changed:
            // 25 punti = 1 EV; verso l'alto si schiarisce
            let bias = exposureStartBias - Float(gesture.translation(in: preview).y / 25)
            exposureBias = min(max(bias, FocusExposureView.range.lowerBound), FocusExposureView.range.upperBound)
            cameraService.setExposureBias(exposureBias)
            focusView.showExposure(exposureBias, previewFrame: preview.frame)

        case .ended, .cancelled, .failed:
            exposureEnabledUntil = Date().addingTimeInterval(3)
            focusView.hideExposure()

        default:
            break
        }
    }
}

// MARK: - CameraServiceDelegate

extension CameraViewController: CameraServiceDelegate {
    func cameraService(_ service: CameraServiceProtocol, didOutputFrame pixelBuffer: CVPixelBuffer, at time: CMTime) {
        #if targetEnvironment(simulator)
        lastSimulatorFrame.value = pixelBuffer
        #endif
        autoreleasepool {
            let image = frameEffects.value.apply(to: CIImage(cvPixelBuffer: pixelBuffer),
                                                     seed: FilmGrain.seed(at: time.seconds))
            // Il frame va diretto alla GPU, senza CGImage né main thread
            recorder.value?.appendVideoFrame(image, at: time)
            filterThumbnails.offer(CIImage(cvPixelBuffer: pixelBuffer), isMirrored: frameEffects.value.isMirrored)
            previewTarget.value?.display(image)
        }
    }

    func cameraService(_ service: CameraServiceProtocol, didOutputAudio sampleBuffer: CMSampleBuffer) {
        recorder.value?.appendAudio(sampleBuffer)
    }

    func cameraService(_ service: CameraServiceProtocol, wasInterrupted reason: CameraInterruption) {
        // Una registrazione interrotta va chiusa, altrimenti il file resta incompleto
        stopRecording()
        switch reason {
        case .inUseByAnotherApp: showInterruption(message: "Fotocamera in uso da un'altra app".loc)
        case .multipleForegroundApps: showInterruption(message: "Fotocamera non disponibile con più app aperte".loc)
        case .systemPressure: showInterruption(message: "Fotocamera in pausa: il dispositivo è troppo caldo".loc)
        case .unavailable: showInterruption(message: "Fotocamera non disponibile".loc)
        }
    }

    func cameraServiceInterruptionEnded(_ service: CameraServiceProtocol) { hideInterruption() }

    func cameraService(_ service: CameraServiceProtocol, runtimeErrorRecovered recovered: Bool) {
        stopRecording()
        recovered ? hideInterruption() : showInterruption(message: "Fotocamera non disponibile".loc)
    }

    // MARK: Avviso sopra l'anteprima

    private func showInterruption(message: String) {
        hideInterruption()
        let container = UIVisualEffectView(effect: UIBlurEffect(style: .dark))
        container.frame = preview?.frame ?? view.bounds
        container.layer.cornerRadius = 12
        container.clipsToBounds = true
        container.isUserInteractionEnabled = false

        let label = UILabel(frame: container.bounds.insetBy(dx: 24, dy: 24))
        label.text = message
        label.textColor = .white
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textAlignment = .center
        container.contentView.addSubview(label)

        container.alpha = 0
        // Sotto i comandi: chiudi resta raggiungibile
        if let preview { view.insertSubview(container, aboveSubview: preview) } else { view.insertSubview(container, at: 0) }
        interruptionView = container
        UIView.animate(withDuration: 0.25) { container.alpha = 1 }
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    private func hideInterruption() {
        guard let interruptionView else { return }
        self.interruptionView = nil
        UIView.animate(withDuration: 0.25, animations: { interruptionView.alpha = 0 },
                       completion: { _ in interruptionView.removeFromSuperview() })
    }
}
