import UIKit

/// Copre la schermata durante l'import: quanti file, avanzamento e "Annulla".
final class ImportProgressView: UIView {
    private let label = UILabel()
    private let progressView = UIProgressView(progressViewStyle: .default)

    static func show(in view: UIView, onCancel: @escaping () -> Void) -> ImportProgressView {
        let overlay = ImportProgressView(onCancel: onCancel)
        overlay.frame = view.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.alpha = 0
        view.addSubview(overlay)
        UIView.animate(withDuration: 0.3) { overlay.alpha = 1 }
        return overlay
    }

    private init(onCancel: @escaping () -> Void) {
        super.init(frame: .zero)
        accessibilityViewIsModal = true
        backgroundColor = UIColor.black.withAlphaComponent(0.7)

        let spinner = UIActivityIndicatorView(style: .large)
        spinner.color = MOYAColors.background
        spinner.startAnimating()

        label.textColor = MOYAColors.background
        label.font = .systemFont(ofSize: 16, weight: .medium)
        label.textAlignment = .center

        progressView.progressTintColor = MOYAColors.buttons
        progressView.trackTintColor = MOYAColors.background.withAlphaComponent(0.3)

        let cancel = UIButton(type: .system)
        cancel.setTitle("Annulla".loc, for: .normal)
        cancel.setTitleColor(MOYAColors.background, for: .normal)
        cancel.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        cancel.addAction(UIAction { _ in onCancel() }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [spinner, label, progressView, cancel])
        stack.axis = .vertical
        stack.spacing = 12
        stack.setCustomSpacing(8, after: progressView)
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = .init(top: 20, leading: 20, bottom: 4, trailing: 20)
        stack.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.95)
        stack.layer.cornerRadius = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            stack.widthAnchor.constraint(equalToConstant: 280),
            cancel.heightAnchor.constraint(equalToConstant: 44)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) non usato") }

    func update(_ progress: GalleryImporter.Progress) {
        label.text = String(format: "Importazione %d di %d".loc, progress.current, progress.total)
        progressView.setProgress(Float(progress.overall), animated: true)
    }

    func close() {
        UIView.animate(withDuration: 0.3, animations: { self.alpha = 0 }) { _ in self.removeFromSuperview() }
    }
}
