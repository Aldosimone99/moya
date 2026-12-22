import UIKit

/// Il pulsante di scatto: anello giallo per la foto, cerchio rosso per il video, quadrato rosso
/// mentre registra.
final class ShutterButton: UIButton {
    enum Mode { case photo, video, recording }

    private(set) var mode: Mode = .photo
    private let layout: CameraLayout
    private let outerRing = CAShapeLayer()
    private let inner = CAShapeLayer()
    /// Durante l'elaborazione dello scatto il pulsante non reagisce.
    var isBusy = false { didSet { isUserInteractionEnabled = !isBusy } }

    init(layout: CameraLayout) {
        self.layout = layout
        super.init(frame: layout.shutterFrame)
        let radius = layout.shutterDiameter / 2
        backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.15)
        layer.cornerRadius = radius
        layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        layer.borderWidth = 1
        applyCameraShadow()
        insertCameraBlur(radius: radius)

        outerRing.fillColor = UIColor.clear.cgColor
        outerRing.lineWidth = layout.scaled(3, large: 4)
        outerRing.lineDashPattern = [2, 4]
        layer.addSublayer(outerRing)
        layer.addSublayer(inner)
        draw()

        addTarget(self, action: #selector(pressDown), for: .touchDown)
        addTarget(self, action: #selector(pressUp), for: [.touchUpInside, .touchDragExit, .touchCancel])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    func setMode(_ newMode: Mode) {
        guard newMode != mode else { return }
        let isRecordingChange = newMode == .recording || mode == .recording
        mode = newMode
        guard !isRecordingChange else { return draw() }
        // Foto ↔ video: il pulsante si stringe, cambia disegno e torna
        UIView.animate(withDuration: 0.15, animations: {
            self.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
            self.alpha = 0.7
        }, completion: { _ in
            self.draw()
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0) {
                self.transform = .identity
                self.alpha = 1
            }
        })
    }

    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let center = CGPoint(x: layout.shutterDiameter / 2, y: layout.shutterDiameter / 2)
        func circle(_ radius: CGFloat) -> CGPath {
            UIBezierPath(arcCenter: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: true).cgPath
        }
        let ringRadius = layout.shutterDiameter / 2 - layout.scaled(8, large: 10)

        outerRing.strokeColor = (mode == .recording ? UIColor.red.withAlphaComponent(0.8) : UIColor(white: 1, alpha: 0.35)).cgColor
        outerRing.path = circle(mode == .photo ? ringRadius + layout.scaled(6, large: 8) : ringRadius)

        switch mode {
        case .photo:
            inner.path = circle(ringRadius)
            inner.fillColor = UIColor.clear.cgColor
            inner.strokeColor = MOYAColors.cameraAccent.cgColor
            inner.lineWidth = layout.scaled(4, large: 6)
        case .video:
            inner.path = circle(layout.scaled(24, large: 30))
            inner.fillColor = UIColor.red.cgColor
            inner.strokeColor = nil
        case .recording:
            let side = layout.scaled(26, large: 32)
            inner.path = UIBezierPath(roundedRect: CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side),
                                      cornerRadius: 4).cgPath
            inner.fillColor = UIColor.red.cgColor
            inner.strokeColor = nil
        }
    }

    @objc private func pressDown() { transform = CGAffineTransform(scaleX: 0.9, y: 0.9) }

    @objc private func pressUp() { UIView.animate(withDuration: 0.15) { self.transform = .identity } }
}
