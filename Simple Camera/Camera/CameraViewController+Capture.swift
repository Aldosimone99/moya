import AVFoundation
import UIKit

// MARK: - Scatto

extension CameraViewController: AVCapturePhotoCaptureDelegate {
    @objc func shutterTapped() {
        if mode == .video {
            isRecording ? stopRecording() : startRecording()
        } else {
            capturePhoto()
        }
    }

    private func capturePhoto() {
        guard !isCapturingPhoto else { return }
        isCapturingPhoto = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()

        guard let output = cameraService.photoOutput else {
            #if targetEnvironment(simulator)
            // Nessuna fotocamera: si "scatta" l'ultimo frame della scena di prova
            if let frame = lastSimulatorFrame.value, let jpeg = SimulatorCameraService.stillJPEG(from: frame) {
                return process(jpeg)
            }
            #endif
            isCapturingPhoto = false
            return
        }

        let settings = AVCapturePhotoSettings()
        // Il flash ricordato può non esistere su questa camera (frontale)
        if output.supportedFlashModes.contains(flashMode) { settings.flashMode = flashMode }
        if let device = cameraService.videoDevice,
           let dimensions = CameraService.photoDimensions(for: megapixel, device: device) {
            settings.maxPhotoDimensions = dimensions
        }
        // Qualità massima, senza superare quella supportata dall'output
        let maxQuality = output.maxPhotoQualityPrioritization
        settings.photoQualityPrioritization = maxQuality.rawValue < AVCapturePhotoOutput.QualityPrioritization.quality.rawValue
            ? maxQuality : .quality
        cameraService.capturePhoto(with: settings, delegate: self)
    }

    /// Fuori dal main: qui si legge solo il file dello scatto.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        if data == nil { camLog("❌ Scatto fallito: \(String(describing: error))") }
        DispatchQueue.main.async { [weak self] in
            if let data { self?.process(data) } else { self?.captureFailed() }
        }
    }

    /// Dai dati dello scatto alla foto finale (in background, a piena risoluzione) e alla revisione.
    private func process(_ data: Data) {
        let effects = frameEffects.value
        let request = PhotoCaptureRequest(
            data: data,
            mirror: effects.isMirrored,
            targetAspect: format == .nineSixteen ? 9.0 / 16.0 : 3.0 / 4.0,
            filter: effects.filterID == nil ? nil : { effects.filtered($0) },
            grain: effects.grain)

        setProcessing(true)
        PhotoCaptureProcessor.shared.process(request) { [weak self] result in
            guard let self else { return }
            self.setProcessing(false)
            self.isCapturingPhoto = false
            switch result {
            case .success(let captured):
                self.review(captured)
            case .failure(let error):
                camLog("❌ Elaborazione foto fallita: \(error)")
                self.captureFailed()
            }
        }
    }

    private func captureFailed() {
        isCapturingPhoto = false
        showError(title: nil, message: "Impossibile completare lo scatto.")
    }

    private func setProcessing(_ isProcessing: Bool) {
        shutter.isBusy = isProcessing
        if isProcessing {
            let spinner = UIActivityIndicatorView(style: .large)
            spinner.color = .white
            spinner.center = view.center
            spinner.startAnimating()
            view.addSubview(spinner)
            processingSpinner = spinner
        } else {
            processingSpinner?.removeFromSuperview()
        }
    }

    private func review(_ captured: CaptureResult) {
        guard presentedViewController == nil else { return }
        let review = PhotoReviewViewController(image: captured.image)
        review.onDiscard = { [weak self] in self?.dismiss(animated: true) }
        review.onSave = { [weak self] in
            self?.dismiss(animated: false) {
                self?.delegate?.didCapture(captured)
                self?.dismissCamera()   // dopo il salvataggio si torna alla Home
            }
        }
        present(review, animated: true)
    }

    // MARK: - Registrazione

    private func startRecording() {
        show(.none)
        guard isCameraRunning else { return showError(title: "Errore Video", message: "Sessione camera non attiva") }

        // L'audio fa parte del video: serve il permesso del microfono
        CameraService.requestAudioAccess { [weak self] state in
            guard let self else { return }
            guard state == .authorized else {
                return self.showError(title: "Errore Video", message: "Permessi microfono necessari per registrare video")
            }
            // Se il permesso è appena arrivato il microfono non è ancora nella sessione
            self.cameraService.setAudioEnabled(true) { [weak self] in self?.beginRecording() }
        }
    }

    private var isCameraRunning: Bool {
        #if targetEnvironment(simulator)
        if simulatorService.isRunning { return true }
        #endif
        return cameraService.isRunning
    }

    private func beginRecording() {
        guard !isRecording, mode == .video else { return }
        // Le dimensioni vengono dal frame reale e dal formato scelto
        let size = VideoRecorder.outputSize(frame: preview?.contentSize ?? .zero,
                                            aspect: format == .threeFour ? 3.0 / 4.0 : 9.0 / 16.0, maxShortSide: 1080)
        guard size != .zero else { return showError(title: "Errore Video", message: "Fotocamera non pronta, riprova") }
        do {
            recorder.value = try VideoRecorder(outputURL: CapturedVideo.newTemporaryURL(), size: size,
                                               withAudio: cameraService.hasAudioInput)
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            setRecordingAppearance(true)
        } catch {
            camLog("❌ Errore creazione registratore: \(error)")
            showError(title: "Errore Video", message: "Errore configurazione registrazione")
        }
    }

    /// Ferma la registrazione e chiude il file (anche in caso di interruzione).
    func stopRecording() {
        guard let finishing = recorder.value else { return }
        // Da qui in poi i frame non vanno più al registratore
        recorder.value = nil
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        setRecordingAppearance(false)

        let isLeaving = isBeingDismissed || presentingViewController?.isBeingDismissed == true
        finishing.finish { [weak self] result in
            guard case .success(let url) = result, let video = CapturedVideo(url: url) else {
                camLog("❌ Errore chiusura video: \(result)")
                self?.showError(title: "Errore", message: "Errore durante la registrazione")
                return
            }
            // Schermata chiusa mentre registrava: non si può più chiedere, il video va nella galleria dell'app
            if let self, !isLeaving, self.view.window != nil {
                self.review(video)
            } else {
                video.save(to: .app) { _ in }
            }
        }
    }

    private func review(_ video: CapturedVideo) {
        let review = VideoReviewViewController(video: video)
        review.onDiscard = { [weak self] in
            self?.dismiss(animated: true)
            video.discard()
        }
        review.onSave = { [weak self, weak review] destination in
            video.save(to: destination) { result in
                switch result {
                case .success:
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    self?.dismiss(animated: true) {
                        self?.view.showToast(message: destination == .app ? "Video salvato nell'app".loc : "Video salvato in Galleria".loc)
                    }
                // Non salvato: la revisione resta aperta, il video non si perde
                case .failure(.denied):
                    review?.showError(title: "Errore", message: "Permessi foto necessari per salvare il video")
                case .failure(.failed):
                    review?.showError(title: "Errore", message: "Errore nel salvare il video")
                }
            }
        }
        present(review, animated: true)
    }
}

private extension UIViewController {
    /// `title` e `message` sono chiavi di `Localizable.strings`.
    func showError(title: String?, message: String) {
        guard view.window != nil else { return }
        let alert = UIAlertController(title: title?.loc, message: message.loc, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        present(alert, animated: true)
    }
}
