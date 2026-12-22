import UIKit

/// Play/pausa, posizione e durata del video aperto a schermo intero.
/// Sta fuori dalle pagine, così trascinare il cursore non cambia pagina.
final class VideoScrubberView: UIView {
    private let playButton = UIButton(type: .system)
    private let slider = UISlider()
    private let timeLabel = UILabel()
    private var wasPlaying = false

    weak var page: GalleryVideoPage? {
        didSet {
            oldValue?.onUpdate = nil
            page?.onUpdate = { [weak self] in self?.refresh() }
            isHidden = page == nil
            refresh()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        playButton.addAction(UIAction { [weak self] _ in self?.page?.togglePlayback() }, for: .touchUpInside)
        slider.addTarget(self, action: #selector(beginSeeking), for: .touchDown)
        slider.addTarget(self, action: #selector(seek), for: .valueChanged)
        slider.addTarget(self, action: #selector(endSeeking), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        slider.accessibilityLabel = "Posizione nel video".loc
        slider.setThumbImage(UIImage(systemName: "circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 14)), for: .normal)
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        timeLabel.isAccessibilityElement = false
        timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        timeLabel.setContentHuggingPriority(.required, for: .horizontal)

        for color in [playButton, slider] { color.tintColor = MOYAColors.uiElements }
        // Il grigio di sistema sparisce sullo sfondo scuro dell'app, che non segue il tema dell'iPhone
        slider.maximumTrackTintColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        timeLabel.textColor = MOYAColors.uiElements

        let stack = UIStackView(arrangedSubviews: [playButton, slider, timeLabel])
        stack.spacing = 10
        stack.alignment = .center
        stack.frame = bounds
        stack.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(stack)
        playButton.widthAnchor.constraint(equalToConstant: 44).isActive = true
        playButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    private func refresh() {
        guard let page = page else { return }
        let isPlaying = page.isPlaying
        playButton.setImage(UIImage(systemName: isPlaying ? "pause.fill" : "play.fill"), for: .normal)
        playButton.accessibilityLabel = isPlaying ? "Pausa".loc : "Riproduci".loc
        slider.maximumValue = Float(max(page.duration, 0.1))
        if !slider.isTracking { slider.value = Float(page.currentTime) }
        showTime(slider.value, of: page.duration)
    }

    private func showTime(_ time: Float, of duration: Double) {
        timeLabel.text = Self.text(Double(time)) + " / " + Self.text(duration)
        slider.accessibilityValue = timeLabel.text
    }

    static func text(_ seconds: Double) -> String {
        let total = Int(max(0, seconds))
        return total >= 3600
            ? String(format: "%d:%02d:%02d", total / 3600, total / 60 % 60, total % 60)
            : String(format: "%d:%02d", total / 60, total % 60)
    }

    @objc private func beginSeeking() {
        wasPlaying = page?.isPlaying ?? false
        page?.pause()
    }

    @objc private func seek() {
        page?.seek(to: Double(slider.value))
        showTime(slider.value, of: page?.duration ?? 0)
    }

    @objc private func endSeeking() {
        if wasPlaying { page?.togglePlayback() }
        wasPlaying = false
    }
}
