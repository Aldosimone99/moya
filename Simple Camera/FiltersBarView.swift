import SwiftUI
import UIKit

// MARK: - FiltersBarView Unificata
struct FiltersBarView: View {
    let filters: [String]
    let abbreviations: [String: String]
    let filterThumbnailNames: [String: String]
    @Binding var selectedIndex: Int
    let onFilterSelected: (Int) -> Void
    
    // Stato interno per forzare aggiornamenti UI
    @State private var localSelectedIndex: Int
    
    // NUOVO: Proprietà per determinare il tipo di view controller
    let useDarkBackground: Bool
    
    // NUOVO: Proprietà per personalizzare i colori del testo
    let useWhiteText: Bool
    
    // Inizializzatore aggiornato con supporto per testo bianco
    init(filters: [String], abbreviations: [String: String], filterThumbnailNames: [String: String], 
         selectedIndex: Binding<Int>, onFilterSelected: @escaping (Int) -> Void, 
         useDarkBackground: Bool = false, useWhiteText: Bool = false) {
        self.filters = filters
        self.abbreviations = abbreviations
        self.filterThumbnailNames = filterThumbnailNames
        self._selectedIndex = selectedIndex
        self.onFilterSelected = onFilterSelected
        self._localSelectedIndex = State(initialValue: selectedIndex.wrappedValue)
        self.useDarkBackground = useDarkBackground
        self.useWhiteText = useWhiteText
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 20) {
                ForEach(0..<filters.count, id: \.self) { index in
                    FilterItemView(
                        name: abbreviations[filters[index]] ?? filters[index],
                        imageName: filterThumbnailNames[filters[index]] ?? "placeholder",
                        isSelected: localSelectedIndex == index,
                        useWhiteText: useWhiteText
                    )
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) {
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
        .background(useDarkBackground ? Color.black : Color(MOYAColors.texture.withAlphaComponent(0.85)))
        .cornerRadius(15)
        .onChange(of: selectedIndex) { newValue in
            localSelectedIndex = newValue
        }
    }
}

// MARK: - FilterItemView Unificata  
struct FilterItemView: View {
    let name: String
    let imageName: String
    let isSelected: Bool
    let useWhiteText: Bool

    // Inizializzatore con supporto per testo bianco
    init(name: String, imageName: String, isSelected: Bool, useWhiteText: Bool = false) {
        self.name = name
        self.imageName = imageName
        self.isSelected = isSelected
        self.useWhiteText = useWhiteText
    }

    var body: some View {
        VStack(spacing: 4) {
            let image = UIImage(named: imageName) ?? UIImage(named: "placeholder") ?? UIImage()
            
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? Color(MOYAColors.uiElements) : Color.clear, lineWidth: 3)
                )

            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(
                    useWhiteText ? 
                        (isSelected ? Color.yellow : Color.white) : 
                        (isSelected ? Color(MOYAColors.uiElements) : Color(MOYAColors.mainText))
                )
                .fixedSize(horizontal: true, vertical: false)

            Circle()
                .fill(useWhiteText ? Color.yellow : Color(MOYAColors.uiElements))
                .frame(width: 6, height: 6)
                .opacity(isSelected ? 1 : 0)
        }
    }
}

// MARK: - FiltersBarManager per centralizzare la logica
// NOTA: Questa classe è già presente nel file, non ridichiarare