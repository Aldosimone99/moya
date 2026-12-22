import UIKit

/// Conferme brevi mostrate sopra la galleria.
extension UIView {
    func showToast(message: String) {
        let toastLabel = UILabel()
        toastLabel.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        toastLabel.textColor = UIColor.white
        toastLabel.textAlignment = .center
        toastLabel.font = UIFont.systemFont(ofSize: 16)
        toastLabel.text = message
        toastLabel.alpha = 0.0
        toastLabel.layer.cornerRadius = 10
        toastLabel.clipsToBounds = true
        
        let toastWidth: CGFloat = 250
        let toastHeight: CGFloat = 40
        let toastX = (bounds.size.width - toastWidth) / 2
        let toastY = bounds.size.height - 150
        
        toastLabel.frame = CGRect(x: toastX, y: toastY, width: toastWidth, height: toastHeight)
        addSubview(toastLabel)
        
        UIView.animate(withDuration: 0.5, delay: 0.0, options: .curveEaseOut, animations: {
            toastLabel.alpha = 1.0
        }, completion: { _ in
            UIView.animate(withDuration: 0.5, delay: 1.5, options: .curveEaseIn, animations: {
                toastLabel.alpha = 0.0
            }, completion: { _ in
                toastLabel.removeFromSuperview()
            })
        })
    }

    // Mostra un popup centrale con checkmark per conferma salvataggio
    func showSuccessPopup() {
        let popupSize: CGFloat = 120
        let popupView = UIView(frame: CGRect(x: 0, y: 0, width: popupSize, height: popupSize))
        popupView.backgroundColor = MOYAColors.buttons
        popupView.layer.cornerRadius = popupSize / 2
        popupView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        popupView.alpha = 0.0
        popupView.clipsToBounds = true

        // Icona checkmark
        let checkmark = UIImageView(image: UIImage(systemName: "checkmark"))
        checkmark.tintColor = UIColor.white
        checkmark.contentMode = .scaleAspectFit
        checkmark.frame = CGRect(x: 0, y: 0, width: 60, height: 60)
        checkmark.center = CGPoint(x: popupSize/2, y: popupSize/2)
        popupView.addSubview(checkmark)

        addSubview(popupView)

        // Animazione di apparizione
        UIView.animate(withDuration: 0.3, animations: {
            popupView.alpha = 1.0
        }) { _ in
            UIView.animate(withDuration: 0.3, delay: 1.2, options: .curveEaseIn, animations: {
                popupView.alpha = 0.0
            }, completion: { _ in
                popupView.removeFromSuperview()
            })
        }
    }
}
