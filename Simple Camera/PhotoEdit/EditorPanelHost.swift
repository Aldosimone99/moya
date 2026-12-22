import UIKit

/// I pannelli in basso degli editor foto e video: uno alla volta, con una sola dissolvenza.
/// La barra dei filtri resta sempre caricata (tiene posizione e miniature); gli altri si creano
/// quando servono, così partono sempre dai valori correnti.
final class EditorPanelHost {
    private unowned let parent: UIViewController
    private let filtersBar: UIViewController
    private var panel: UIViewController?

    init(parent: UIViewController, filtersBar: UIViewController, height: CGFloat, bottom: CGFloat) {
        self.parent = parent
        self.filtersBar = filtersBar
        embed(filtersBar, height: height, bottom: bottom)
    }

    /// - Parameter controller: `nil` = torna alla barra dei filtri
    func show(_ controller: UIViewController?, animated: Bool = true) {
        let old = panel
        panel = controller
        if let controller {
            embed(controller, height: PhotoEditLayout.bottomBarHeight, bottom: -PhotoEditLayout.selectionBarBottomInset)
            controller.view.alpha = 0
        }
        filtersBar.view.isUserInteractionEnabled = controller == nil
        filtersBar.view.accessibilityElementsHidden = controller != nil
        old?.view.isUserInteractionEnabled = false
        old?.willMove(toParent: nil)

        UIView.animate(withDuration: animated ? 0.2 : 0, delay: 0, options: .allowUserInteraction) {
            old?.view.alpha = 0
            controller?.view.alpha = 1
            self.filtersBar.view.alpha = controller == nil ? 1 : 0
        } completion: { _ in
            old?.view.removeFromSuperview()
            old?.removeFromParent()
        }
    }

    private func embed(_ controller: UIViewController, height: CGFloat, bottom: CGFloat) {
        parent.addChild(controller)
        let view: UIView = controller.view
        view.backgroundColor = .clear
        view.translatesAutoresizingMaskIntoConstraints = false
        parent.view.addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: parent.view.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: parent.view.trailingAnchor),
            view.bottomAnchor.constraint(equalTo: parent.view.safeAreaLayoutGuide.bottomAnchor, constant: -bottom),
            view.heightAnchor.constraint(equalToConstant: height)
        ])
        controller.didMove(toParent: parent)
    }
}
