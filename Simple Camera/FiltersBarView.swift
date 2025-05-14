import SwiftUI
import UIKit

// MARK: - FiltersBarView
struct FiltersBarView: View {
    let filters: [String]
    let abbreviations: [String: String]
    let filterPreviews: [UIImage]
    @Binding var selectedIndex: Int
    let onFilterSelected: (Int) -> Void
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 15) {
                ForEach(0..<filters.count, id: \.self) { index in
                    FilterItemView(
                        name: abbreviations[filters[index]] ?? filters[index],
                        preview: filterPreviews[index],
                        isSelected: selectedIndex == index
                    )
                    .onTapGesture {
                        selectedIndex = index
                        onFilterSelected(index)
                    }
                    // Aggiunta di un identificatore dinamico per forzare l'aggiornamento della vista
                    .id("filter_\(index)_\(selectedIndex == index)")
                }
            }
            .padding(.horizontal, 20)
        }
        .frame(height: 100)
        .background(Color(MOYAColors.texture.withAlphaComponent(0.85)))
        .cornerRadius(15)
    }
}

struct FilterItemView: View {
    let name: String
    let preview: UIImage
    let isSelected: Bool
    
    var body: some View {
        VStack {
            // Miniatura del filtro con la preview effettiva
            Image(uiImage: preview)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? Color(MOYAColors.uiElements) : Color.clear, lineWidth: 3)
                )
                // Aggiunta di un'ombra per enfatizzare la selezione
                .shadow(color: isSelected ? Color(MOYAColors.uiElements.withAlphaComponent(0.5)) : Color.clear, radius: 3)
            
            // Nome del filtro
            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isSelected ? Color(MOYAColors.uiElements) : Color(MOYAColors.mainText))
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}
