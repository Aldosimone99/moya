import UIKit

/// Unico punto in cui si decide dove sta ogni cosa nella schermata della fotocamera.
/// È una struttura pura (dimensione schermo + safe area → rettangoli): niente `UIScreen`,
/// niente soglie per modello, e si può testare con le misure di tutti gli iPhone.
///
/// Schema (portrait, dall'alto):
///   barra: chiudi · Foto/Video · menu
///   preview 3:4 (sotto la barra) oppure 9:16 (a tutto schermo, controlli sovrapposti)
///   pillola zoom (sopra l'otturatore)
///   riga: effetti · filtri · OTTURATORE · cambia camera
struct CameraLayout {

    enum Format { case threeFour, nineSixteen }

    let size: CGSize
    let safeInsets: UIEdgeInsets

    // MARK: Misure base

    /// Margine laterale minimo.
    static let margin: CGFloat = 16
    /// Lato dei pulsanti della barra alta (chiudi, menu).
    static let topButton: CGFloat = 50
    /// Altezza della pillola Foto/Video.
    static let modePillHeight: CGFloat = 52

    /// Telefoni bassi (SE, 8): si guadagna spazio sovrapponendo lo zoom alla preview.
    var isCompactHeight: Bool { size.height <= 700 }

    /// Interpola tra misure "compatte" (fino a 402 pt di larghezza) e "grandi" (da 428 pt).
    func scaled(_ compact: CGFloat, large: CGFloat) -> CGFloat {
        let t = max(0, min(1, (size.width - 402) / 26))
        return compact + (large - compact) * t
    }

    var shutterDiameter: CGFloat { scaled(80, large: 100) }
    var sideButtonSize: CGFloat { scaled(56, large: 64) }
    /// Spazio tra otturatore e pulsanti laterali.
    var sideGap: CGFloat { scaled(14, large: 20) }
    var effectsButtonSize: CGFloat { 50 }
    /// Pillola zoom: il pulsante selezionato è alto quanto la pillola, gli altri 82% (≥ 44 pt).
    var zoomPillHeight: CGFloat { 54 }
    var zoomGap: CGFloat { 14 }

    // MARK: Barra alta

    var topBarTop: CGFloat { safeInsets.top + 12 }
    var topBarBottom: CGFloat { topBarTop + Self.modePillHeight }

    // MARK: Zona comandi

    /// Distanza dell'otturatore dal bordo basso (dentro la safe area).
    private var bottomPadding: CGFloat { max(safeInsets.bottom, 0) + (isCompactHeight ? 14 : 18) }

    var shutterFrame: CGRect {
        let d = shutterDiameter
        return CGRect(x: (size.width - d) / 2,
                      y: size.height - bottomPadding - d,
                      width: d, height: d)
    }

    var zoomPillY: CGFloat { shutterFrame.minY - zoomGap - zoomPillHeight }

    // MARK: Pannelli sopra la riga comandi

    /// Menu impostazioni (flash, griglia, formato, qualità): 2×2, appoggiato sopra l'otturatore.
    var menuTileHeight: CGFloat { 60 }
    var menuFrame: CGRect {
        let w = min(size.width - 2 * Self.margin, 360)
        let h = menuTileHeight * 2 + 8 + 20
        return CGRect(x: (size.width - w) / 2, y: shutterFrame.minY - zoomGap - h, width: w, height: h)
    }

    /// Pannello grana: occupa la zona dei comandi, con il fondo allineato all'otturatore.
    var grainPanelHeight: CGFloat { 140 }
    var grainPanelFrame: CGRect {
        let w = min(size.width - 2 * Self.margin, 420)
        return CGRect(x: (size.width - w) / 2, y: shutterFrame.maxY - grainPanelHeight, width: w, height: grainPanelHeight)
    }

    /// Barra filtri: pannello a vetro con intestazione e carte con nome, fondo allineato all'otturatore.
    var filtersBarHeight: CGFloat { 168 }
    var filtersBarFrame: CGRect {
        let w = min(size.width - 2 * Self.margin, 560)
        return CGRect(x: (size.width - w) / 2, y: shutterFrame.maxY - filtersBarHeight, width: w, height: filtersBarHeight)
    }

    /// Bordo sinistro del pulsante più a sinistra della riga comandi (effetti).
    var leftmostControlEdge: CGFloat {
        let filtersCenter = shutterFrame.minX - sideGap - sideButtonSize / 2
        let effectsCenter = filtersCenter - sideButtonSize / 2 - 12 - effectsButtonSize / 2
        return effectsCenter - effectsButtonSize / 2
    }

    /// Bordo destro del pulsante di cambio camera.
    var rightmostControlEdge: CGFloat { shutterFrame.maxX + sideGap + sideButtonSize }

    // MARK: Preview

    func previewFrame(for format: Format) -> CGRect {
        switch format {
        case .nineSixteen:
            // A tutto schermo (sotto la barra di stato): si riempie la larghezza e, se non ci sta, l'altezza
            var w = size.width
            var h = w * 16 / 9
            if h > size.height { h = size.height; w = h * 9 / 16 }
            // Sotto la barra di stato; se avanza spazio resta in fondo, dove i comandi stanno su nero
            let y = min(safeInsets.top, max(0, size.height - h))
            return CGRect(x: (size.width - w) / 2, y: y, width: w, height: h)

        case .threeFour:
            // Spazio tra la barra e la zona comandi. Sui telefoni alti la preview finisce sopra la
            // pillola zoom; sui bassi lo zoom si appoggia sul fondo della preview.
            let top = topBarBottom + 8
            let bottomLimit = isCompactHeight ? shutterFrame.minY - 12 : zoomPillY - 10
            let availableHeight = max(0, bottomLimit - top)
            let availableWidth = size.width - 2 * Self.margin / 2   // 8 pt per lato
            var w = availableWidth
            var h = w * 4 / 3
            if h > availableHeight { h = availableHeight; w = h * 3 / 4 }
            let y = top + (availableHeight - h) / 2
            return CGRect(x: ((size.width - w) / 2).rounded(), y: y.rounded(), width: w.rounded(), height: h.rounded())
        }
    }
}
