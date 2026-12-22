import UIKit

/// Geometria e scorrimento della vista a schermo intero, senza viste: si prova con i test.
enum GalleryViewerLayout {

    /// Il rettangolo del contenuto intero (`aspectRatio` = larghezza / altezza), centrato nello spazio disponibile.
    static func fittedFrame(aspectRatio: CGFloat, in rect: CGRect) -> CGRect {
        guard aspectRatio > 0, aspectRatio.isFinite, rect.width > 0, rect.height > 0 else { return rect }
        let width = min(rect.width, rect.height * aspectRatio)
        let height = width / aspectRatio
        return CGRect(x: rect.midX - width / 2, y: rect.midY - height / 2, width: width, height: height)
    }

    /// Margini che tengono centrato in `available` un contenuto più piccolo dello spazio; quando è più grande
    /// resta raggiungibile fino ai bordi.
    static func insets(contentSize: CGSize, available: CGRect, bounds: CGRect) -> UIEdgeInsets {
        let x = max(0, (available.width - contentSize.width) / 2)
        let y = max(0, (available.height - contentSize.height) / 2)
        return UIEdgeInsets(top: available.minY - bounds.minY + y, left: available.minX - bounds.minX + x,
                            bottom: bounds.maxY - available.maxY + y, right: bounds.maxX - available.maxX + x)
    }

    /// Cosa mostrare quando la galleria cambia: la stessa voce, o quella che ne ha preso il posto se è stata eliminata.
    /// `nil` se non resta niente.
    static func indexAfterChange(currentID: String, oldIndex: Int, newIDs: [String]) -> Int? {
        if let index = newIDs.firstIndex(of: currentID) { return index }
        return newIDs.isEmpty ? nil : min(max(oldIndex, 0), newIDs.count - 1)
    }

    /// Lasciando la foto trascinata in basso: chiude se è scesa abbastanza o se il gesto era veloce.
    static func shouldDismiss(translation: CGFloat, velocity: CGFloat) -> Bool {
        translation > 0 && velocity > -200 && (translation > 110 || velocity > 900)
    }
}
