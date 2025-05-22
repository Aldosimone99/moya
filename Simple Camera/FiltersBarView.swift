import SwiftUI
import UIKit

struct FiltersBarView: View {
    let filters: [String]
    let abbreviations: [String: String]
    let filterPreviews: [UIImage]
    @Binding var selectedIndex: Int
    let onFilterSelected: (Int) -> Void
    
    // Stato interno per forzare aggiornamenti UI
    @State private var localSelectedIndex: Int
    
    // Inizializzatore personalizzato per impostare lo stato interno
    init(filters: [String], abbreviations: [String: String], filterPreviews: [UIImage], 
         selectedIndex: Binding<Int>, onFilterSelected: @escaping (Int) -> Void) {
        self.filters = filters
        self.abbreviations = abbreviations
        self.filterPreviews = filterPreviews
        self._selectedIndex = selectedIndex
        self.onFilterSelected = onFilterSelected
        self._localSelectedIndex = State(initialValue: selectedIndex.wrappedValue)
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 15) {
                ForEach(0..<filters.count, id: \.self) { index in
                    VStack(spacing: 4) {
                        // Preview immagine
                        Image(uiImage: filterPreviews[index])
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 60, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(localSelectedIndex == index ? Color(MOYAColors.uiElements) : Color.clear, lineWidth: 3)
                            )
                        
                        // Nome filtro
                        Text(abbreviations[filters[index]] ?? filters[index])
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(localSelectedIndex == index ? Color(MOYAColors.uiElements) : Color(MOYAColors.mainText))
                            .fixedSize(horizontal: true, vertical: false)
                        
                        // Indicatore selezionato
                        Circle()
                            .fill(Color(MOYAColors.uiElements))
                            .frame(width: 6, height: 6)
                            .opacity(localSelectedIndex == index ? 1 : 0)
                    }
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            // Aggiorna entrambi gli stati
                            localSelectedIndex = index
                            selectedIndex = index
                        }
                        onFilterSelected(index)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .frame(height: 100)
        .background(Color(MOYAColors.texture.withAlphaComponent(0.85)))
        .cornerRadius(15)
        // Osserva cambiamenti esterni del binding
        .onChange(of: selectedIndex) { newValue in
            localSelectedIndex = newValue
        }
    }
}

// FilterItemView senza animazioni che potrebbero interferire
struct FilterItemView: View {
    let name: String
    let preview: UIImage
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 4) {
            Image(uiImage: preview)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? Color(MOYAColors.uiElements) : Color.clear, lineWidth: 3)
                )

            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isSelected ? Color(MOYAColors.uiElements) : Color(MOYAColors.mainText))
                .fixedSize(horizontal: true, vertical: false)

            // Indicatore visibile solo quando selezionato
            Circle()
                .fill(Color(MOYAColors.uiElements))
                .frame(width: 6, height: 6)
                .opacity(isSelected ? 1 : 0)
        }
    }
}