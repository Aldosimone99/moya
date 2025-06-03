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
    
    // NUOVO: Callback per chiudere la barra
    let onDismiss: (() -> Void)?
    
    // Inizializzatore aggiornato con supporto per dismiss
    init(filters: [String], abbreviations: [String: String], filterThumbnailNames: [String: String], 
         selectedIndex: Binding<Int>, onFilterSelected: @escaping (Int) -> Void, 
         useDarkBackground: Bool = false, useWhiteText: Bool = false, onDismiss: (() -> Void)? = nil) {
        self.filters = filters
        self.abbreviations = abbreviations
        self.filterThumbnailNames = filterThumbnailNames
        self._selectedIndex = selectedIndex
        self.onFilterSelected = onFilterSelected
        self._localSelectedIndex = State(initialValue: selectedIndex.wrappedValue)
        self.useDarkBackground = useDarkBackground
        self.useWhiteText = useWhiteText
        self.onDismiss = onDismiss
    }

    var body: some View {
        if useDarkBackground {
            // Layout che copre solo i controlli inferiori
            VStack(spacing: 0) {
                // Barra filtri con sfondo OLED nero puro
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
                .background(Color.black) // OLED nero puro
                .padding(.top, 10)
                
                // Area che copre i controlli inferiori con OLED nero
                Rectangle()
                    .fill(Color.black) // OLED nero puro
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(
                        VStack {
                            Spacer()
                            
                            // Bottone di chiusura
                            if let dismiss = onDismiss {
                                Button(action: dismiss) {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 20, weight: .semibold))
                                        .foregroundColor(.white)
                                        .frame(width: 50, height: 50)
                                        .background(
                                            Circle()
                                                .fill(Color(MOYAColors.uiElements))
                                                .overlay(
                                                    Circle()
                                                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                                                )
                                        )
                                        .shadow(color: Color.black.opacity(0.3), radius: 8, x: 0, y: 4)
                                }
                                .padding(.bottom, 20)
                            }
                        }
                    )
            }
            .background(Color.black) // AGGIUNTO: Sfondo OLED per tutta la vista
        } else {
            // Vista normale per altri view controller con sfondo OLED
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
            .background(Color.black) // CAMBIATO: Sfondo OLED nero invece di texture
        }
    }
}

// MARK: - FilterItemView Unificata  
struct FilterItemView: View {
    let name: String
    let imageName: String
    let isSelected: Bool
    let useWhiteText: Bool

    // Inizializzatore semplificato come prima
    init(name: String, imageName: String, isSelected: Bool, useWhiteText: Bool = false) {
        self.name = name
        self.imageName = imageName
        self.isSelected = isSelected
        self.useWhiteText = useWhiteText
    }

    var body: some View {
        VStack(spacing: 4) {
            // MODIFICATO: Rimosso bordi arrotondati dalle thumbnail
            let image = UIImage(named: imageName) ?? UIImage(named: "placeholder") ?? UIImage()
            
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 100, height: 68)
                .overlay(
                    Rectangle() // CAMBIATO: Usa Rectangle invece di RoundedRectangle
                        .stroke(isSelected ? Color.yellow : Color.clear, lineWidth: 3) // CAMBIATO: Usa giallo per selezione su sfondo OLED
                )

            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(
                    useWhiteText ? 
                        (isSelected ? Color.yellow : Color.white) : 
                        (isSelected ? Color.yellow : Color.white) // CAMBIATO: Testo sempre bianco su OLED con giallo per selezione
                )
                .fixedSize(horizontal: true, vertical: false)

            Circle()
                .fill(Color.yellow) // CAMBIATO: Sempre giallo su sfondo OLED
                .frame(width: 6, height: 6)
                .opacity(isSelected ? 1 : 0)
        }
    }
}

// MARK: - FiltersBarManager per centralizzare la logica
// NOTA: Questa classe è già presente nel file, non ridichiarare
