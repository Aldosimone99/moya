import CoreGraphics
import UIKit

/// Geometria dell'anteprima dell'editor foto, senza UIKit: dove sta la foto sullo schermo
/// e come si disegna la `CIImage` nella drawable Metal, a qualunque zoom.
/// Testata con le misure degli iPhone di `CameraLayoutTests`.
enum PhotoEditLayout {

    // MARK: Barre in basso (U2)

    /// Altezza della barra dei filtri, della fila degli strumenti e dei pannelli a slider
    static let bottomBarHeight: CGFloat = 168
    /// Distanza dal bordo della safe area: barra filtri / strumenti
    static let selectionBarBottomInset: CGFloat = -2
    /// Distanza dal bordo della safe area: pannelli a slider (grana, blur, regolazioni),
    /// uguale alla fila degli strumenti così il pulsante indietro non si sposta
    static let adjustmentPanelBottomInset: CGFloat = selectionBarBottomInset

    // MARK: Anteprima

    /// Barra in alto (46) + fila di annulla/ripeti, prima e dopo, condividi (38)
    static func topReserved(safeTop: CGFloat) -> CGFloat {
        safeTop + 4 + 46 + 12 + 38 + 10
    }

    static func bottomReserved(safeBottom: CGFloat, overlayHeight: CGFloat) -> CGFloat {
        safeBottom + 10 + overlayHeight
    }

    /// Cornice dell'anteprima (lo scroll view dello zoom): la foto in aspect fit nello spazio
    /// tra le barre, 12 pt di margine ai lati. Le foto orizzontali hanno una cornice più alta
    /// (4:3 o 3:2) se ci sta, così lo zoom ha spazio sopra e sotto.
    static func previewFrame(
        viewSize: CGSize,
        safeTop: CGFloat,
        safeBottom: CGFloat,
        bottomOverlayHeight: CGFloat,
        imageAspect aspect: CGFloat
    ) -> CGRect {
        let top = topReserved(safeTop: safeTop)
        let availableH = max(0, viewSize.height - top - bottomReserved(safeBottom: safeBottom,
                                                                       overlayHeight: bottomOverlayHeight))
        let availableW = max(0, viewSize.width - 24)
        let aspect = max(aspect, 0.01)

        var width: CGFloat
        var height: CGFloat
        if availableW / aspect <= availableH {
            width = availableW
            height = availableW / aspect
        } else {
            height = availableH
            width = availableH * aspect
        }
        var frame = CGRect(x: (viewSize.width - width) / 2, y: top + (availableH - height) / 2,
                           width: width, height: height)

        if aspect > 1.0 {
            let targetAspect: CGFloat = aspect > 1.4 ? 4.0 / 3.0 : 3.0 / 2.0
            let simulatedWidth = availableH * targetAspect
            if simulatedWidth <= availableW {
                frame = CGRect(x: (viewSize.width - simulatedWidth) / 2, y: top,
                               width: simulatedWidth, height: availableH)
            }
        }
        return frame
    }

    /// Rettangolo occupato dalla foto (aspect fit) dentro `container`.
    static func aspectFit(_ size: CGSize, in container: CGRect) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        let scale = min(container.width / size.width, container.height / size.height)
        let fitted = CGSize(width: size.width * scale, height: size.height * scale)
        return CGRect(x: container.midX - fitted.width / 2, y: container.midY - fitted.height / 2,
                      width: fitted.width, height: fitted.height)
    }

    /// Trasformazione che porta la `CIImage` (coordinate Core Image, y verso l'alto) nei pixel
    /// della drawable.
    /// - Parameters:
    ///   - imageExtent: estensione della `CIImage`.
    ///   - contentRect: dove sta la vista zoomata (in punti della vista Metal, y verso il basso):
    ///     contiene già zoom, scorrimento e centratura dello scroll view.
    ///   - viewHeight: altezza della vista Metal in punti.
    ///   - pixelScale: pixel per punto della drawable.
    static func drawableTransform(
        imageExtent: CGRect,
        contentRect: CGRect,
        viewHeight: CGFloat,
        pixelScale: CGFloat
    ) -> CGAffineTransform {
        let fit = aspectFit(imageExtent.size, in: contentRect)
        guard imageExtent.width > 0 else { return .identity }
        let s = fit.width / imageExtent.width          // punti per pixel dell'immagine
        let k = s * pixelScale                          // pixel della drawable per pixel dell'immagine
        // x: fit.minX + (u - minX)·s   →  pixel
        // y: (dall'alto) fit.minY + (maxY - v)·s  →  dal basso: H − …
        let tx = pixelScale * (fit.minX - imageExtent.minX * s)
        let ty = pixelScale * (viewHeight - fit.minY - imageExtent.maxY * s)
        return CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: tx, ty: ty)
    }
}
