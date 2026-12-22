import SwiftUI

/// Filtro selezionato nell'editor foto e la sua intensità, osservabili dalla barra filtri.
///
/// La barra resta la stessa e SwiftUI ridisegna solo ciò che cambia (prima a ogni tocco
/// l'editor la ricreava con `rootView = AnyView(...)`).
final class PhotoEditFilterSelection: ObservableObject {
    @Published var selectedID: String?
    @Published var intensity: CGFloat = 1.0
    /// Miniature dei filtri generate dalla foto
    let thumbnails = FilterThumbnailRenderer()
    private var hasThumbnailSource = false

    /// Imposta la foto delle miniature (una volta: la base dell'editor non cambia)
    func useThumbnailSource(_ image: UIImage) {
        guard !hasThumbnailSource else { return }
        hasThumbnailSource = true
        thumbnails.setSource(image)
    }
}

/// La barra filtri legata a `PhotoEditFilterSelection`.
struct ObservedPhotoEditFiltersBar: View {
    @ObservedObject var selection: PhotoEditFilterSelection
    let onFilterSelected: (String?) -> Void
    let onIntensityChanged: (CGFloat, Bool) -> Void

    var body: some View {
        PhotoEditFiltersBarView(
            selectedID: $selection.selectedID,
            intensity: $selection.intensity,
            thumbnails: selection.thumbnails,
            onFilterSelected: onFilterSelected,
            onIntensityChanged: onIntensityChanged
        )
    }
}
