import SwiftUI

/// Filtro selezionato nell'editor foto, osservabile dalla barra filtri.
///
/// Prima a ogni tocco l'editor ricreava l'intera barra (`rootView = AnyView(...)`) per farle
/// vedere il nuovo indice. Ora la barra resta la stessa e SwiftUI ridisegna solo ciò che cambia.
final class PhotoEditFilterSelection: ObservableObject {
    @Published var selectedIndex: Int = 0
}

/// La barra filtri (condivisa con l'editor video) legata a `PhotoEditFilterSelection`.
struct ObservedPhotoEditFiltersBar: View {
    @ObservedObject var selection: PhotoEditFilterSelection
    let onFilterSelected: (Int) -> Void

    var body: some View {
        PhotoEditFiltersBarView(
            selectedIndex: $selection.selectedIndex,
            onFilterSelected: onFilterSelected,
            // Tutto sbloccato: i parametri premium della barra non servono nell'editor foto
            onPremiumRequired: nil,
            isCurrentPhotoUnlocked: false
        )
    }
}
