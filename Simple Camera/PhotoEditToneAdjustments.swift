import CoreImage

/// Regolazioni di tono dell'editor foto che dipendono da convenzioni di Core Image.
enum PhotoEditToneAdjustments {

    /// Converte i valori degli slider nei parametri di `CIHighlightShadowAdjust`.
    ///
    /// - `highlights`: 0 = nessun effetto, 1 = massimo recupero delle alte luci (lo slider va da 0 a 1).
    ///   Il filtro usa la scala opposta (`inputHighlightAmount`: 1 = nessun effetto, 0 = massimo
    ///   recupero), quindi qui si inverte. Con il valore a 0 ignorato, qualsiasi ombra ≠ 0
    ///   schiacciava le alte luci al massimo.
    /// - `shadows`: 0 = nessun effetto, positivo = schiarisce le ombre (stessa scala del filtro).
    static func highlightShadowAmounts(highlights: CGFloat, shadows: CGFloat) -> (highlight: CGFloat, shadow: CGFloat) {
        let clampedHighlights = max(0.0, min(1.0, highlights))
        let clampedShadows = max(-1.0, min(1.0, shadows))
        return (1.0 - clampedHighlights, clampedShadows)
    }

    /// Applica alte luci e ombre. Se entrambe sono a zero restituisce l'immagine invariata.
    static func applyHighlightsAndShadows(to image: CIImage, highlights: CGFloat, shadows: CGFloat) -> CIImage {
        guard highlights != 0.0 || shadows != 0.0,
              let filter = CIFilter(name: "CIHighlightShadowAdjust") else {
            return image
        }
        let amounts = highlightShadowAmounts(highlights: highlights, shadows: shadows)
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(amounts.highlight, forKey: "inputHighlightAmount")
        filter.setValue(amounts.shadow, forKey: "inputShadowAmount")
        return filter.outputImage ?? image
    }
}
