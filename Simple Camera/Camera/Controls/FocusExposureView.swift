import UIKit

/// Riquadro di messa a fuoco e cursore dell'esposizione, sopra l'anteprima.
/// Dopo un tocco, trascinando in verticale si schiarisce o scurisce da −2 a +2 EV.
final class FocusExposureView: UIView {
    static let range: ClosedRange<Float> = -2...2

    private let focusSquare = UIView(frame: CGRect(x: 0, y: 0, width: 70, height: 70))
    private let bar = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 150))
    private let thumb = UIView(frame: CGRect(x: 0, y: 0, width: 22, height: 22))
    private var hideWork: DispatchWorkItem?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        let accent = MOYAColors.cameraAccent

        focusSquare.layer.borderColor = accent.cgColor
        focusSquare.layer.borderWidth = 2
        focusSquare.layer.cornerRadius = 8
        focusSquare.alpha = 0
        addSubview(focusSquare)

        bar.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.9)
        bar.layer.cornerRadius = 25
        bar.layer.borderColor = accent.withAlphaComponent(0.4).cgColor
        bar.layer.borderWidth = 1.5
        bar.applyCameraShadow()
        bar.alpha = 0
        addSubview(bar)

        let track = UIView(frame: CGRect(x: 24, y: 35, width: 2, height: 80))
        track.backgroundColor = accent.withAlphaComponent(0.6)
        bar.addSubview(track)
        for (symbol, y) in [("sun.max.fill", CGFloat(8)), ("moon.fill", 124)] {
            let icon = UIImageView(image: UIImage(systemName: symbol))
            icon.frame = CGRect(x: 0, y: y, width: 50, height: 18)
            icon.tintColor = accent
            icon.contentMode = .scaleAspectFit
            bar.addSubview(icon)
        }
        thumb.backgroundColor = accent
        thumb.layer.cornerRadius = 11
        bar.addSubview(thumb)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    func showFocus(at point: CGPoint) {
        focusSquare.layer.removeAllAnimations()
        focusSquare.center = point
        focusSquare.alpha = 1
        focusSquare.transform = CGAffineTransform(scaleX: 1.12, y: 1.12)
        UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseOut) { self.focusSquare.transform = .identity }
        UIView.animate(withDuration: 0.25, delay: 0.8, options: .curveEaseOut) { self.focusSquare.alpha = 0 }
    }

    /// - Parameter previewFrame: la barra sta sul bordo destro dell'anteprima.
    func showExposure(_ bias: Float, previewFrame: CGRect) {
        hideWork?.cancel()
        bar.center = CGPoint(x: previewFrame.maxX - 25, y: previewFrame.midY)
        // In alto il sole: più luce
        let fraction = CGFloat((bias - Self.range.lowerBound) / (Self.range.upperBound - Self.range.lowerBound))
        thumb.center = CGPoint(x: 25, y: 115 - 80 * fraction)
        if bar.alpha < 1 { UIView.animate(withDuration: 0.25) { self.bar.alpha = 1 } }
    }

    func hideExposure(after delay: TimeInterval = 1.5) {
        let work = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.3) { self?.bar.alpha = 0 }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}
