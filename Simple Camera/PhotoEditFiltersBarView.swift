import SwiftUI
import UIKit

struct PhotoEditFiltersBarView: View {
    @Binding var selectedIndex: Int
    @Binding var filterIntensity: CGFloat
    let onFilterSelected: (Int) -> Void
    let onIntensityChanged: (CGFloat) -> Void
    let onDoubleTap: (() -> Void)?
    
    // Usa FilterManager per i dati
    private let filterManager = FilterManager.shared
    private var filters: [String] { filterManager.filters }
    private var filterThumbnailNames: [String] { filterManager.filterThumbnailNames }
    
    @State private var currentView: ViewMode = .normal
    @State private var animationTrigger: Int = 0 // Trigger per forzare l'animazione
    
    enum ViewMode {
        case normal      // Mostra filtri normali + cartelle
        case cinematic   // Mostra solo filtri cinematici
        case expired     // Mostra solo filtri expired
        case analogSunlight // Mostra solo filtri analog sunlight
        case sicilianMood // Mostra solo filtri Sicilian Mood
    }
    
    // Struttura per rappresentare gli elementi della barra (filtri + cartelle)
    struct BarItem {
        let id: String
        let displayName: String
        let thumbnailName: String
        let filterIndex: Int?  // nil per le cartelle
        let isFolder: Bool
        let folderType: ViewMode?
    }
    
    // Ottiene gli elementi da mostrare nella barra in base al view mode
    private func getBarItems() -> [BarItem] {
        print("🔍 DEBUG: getBarItems() chiamato con currentView: \(currentView)")
        
        switch currentView {
        case .normal:
            // Filtri normali fino a Fuji Velvia + cartelle
            var items: [BarItem] = []
            // Aggiungi i filtri normali fino a Fuji Velvia (index 7)
            for (index, filter) in filters.enumerated() {
                if index <= 7 { // Da "Normale" a "Fuji Velvia"
                    items.append(BarItem(
                        id: filter,
                        displayName: filter,
                        thumbnailName: filterThumbnailNames[index],
                        filterIndex: index,
                        isFolder: false,
                        folderType: nil
                    ))
                }
            }
            // Aggiungi le cartelle
            items.append(BarItem(
                id: "sicilianMoodFolder",
                displayName: "Sicilian Mood",
                thumbnailName: "sicilianmood", // Usa l'asset personalizzato 'sicilianmood'
                filterIndex: nil,
                isFolder: true,
                folderType: .sicilianMood
            ))
            items.append(BarItem(
                id: "analogsunlightFolder",
                displayName: "Analog Sunlight",
                thumbnailName: "analogsunlight",
                filterIndex: nil,
                isFolder: true,
                folderType: .analogSunlight
            ))
            items.append(BarItem(
                id: "cinematicFolder",
                displayName: "Cinematic",
                thumbnailName: "cinematic",
                filterIndex: nil,
                isFolder: true,
                folderType: .cinematic
            ))
            items.append(BarItem(
                id: "expiredFolder",
                displayName: "Expired",
                thumbnailName: "expired",
                filterIndex: nil,
                isFolder: true,
                folderType: .expired
            ))
            return items
            
        case .sicilianMood:
            // Bottone "Indietro" + filtri Sicilian Mood
            var items: [BarItem] = []
            items.append(BarItem(
                id: "backButton",
                displayName: "Indietro",
                thumbnailName: "arrow.left.circle.fill",
                filterIndex: nil,
                isFolder: true,
                folderType: .normal
            ))
            // Aggiungi tutti i filtri Sicilian Mood
            items.append(contentsOf: filters.enumerated().compactMap { index, filter in
                if filter.hasPrefix("Sicilian Mood") {
                    return BarItem(
                        id: filter,
                        displayName: filter,
                        thumbnailName: filterThumbnailNames[index],
                        filterIndex: index,
                        isFolder: false,
                        folderType: nil
                    )
                }
                return nil
            })
            return items
        case .cinematic:
            // Bottone "Indietro" + filtri cinematici
            var items: [BarItem] = []
            
            // Aggiungi bottone per tornare indietro
            items.append(BarItem(
                id: "backButton",
                displayName: "Indietro",
                thumbnailName: "arrow.left.circle.fill", // Usa un'icona di sistema
                filterIndex: nil,
                isFolder: true,
                folderType: .normal
            ))
            
            // Aggiungi i filtri cinematici
            items.append(contentsOf: filters.enumerated().compactMap { index, filter in
                if filter.hasPrefix("Cinematic") {
                    return BarItem(
                        id: filter,
                        displayName: filter,
                        thumbnailName: filterThumbnailNames[index],
                        filterIndex: index,
                        isFolder: false,
                        folderType: nil
                    )
                }
                return nil
            })
            
            return items
            
        case .expired:
            // Bottone "Indietro" + filtri expired
            var items: [BarItem] = []
            
            // Aggiungi bottone per tornare indietro
            items.append(BarItem(
                id: "backButton",
                displayName: "Indietro",
                thumbnailName: "arrow.left.circle.fill", // Usa un'icona di sistema
                filterIndex: nil,
                isFolder: true,
                folderType: .normal
            ))
            
            // Aggiungi i filtri expired
            items.append(contentsOf: filters.enumerated().compactMap { index, filter in
                if filter.hasPrefix("Expired") {
                    return BarItem(
                        id: filter,
                        displayName: filter,
                        thumbnailName: filterThumbnailNames[index],
                        filterIndex: index,
                        isFolder: false,
                        folderType: nil
                    )
                }
                return nil
            })
            
            return items
            
        case .analogSunlight:
            // Bottone "Indietro" + filtri analog sunlight
            print("🔍 DEBUG: Creando vista analogSunlight")
            var items: [BarItem] = []
            
            // Aggiungi bottone per tornare indietro
            items.append(BarItem(
                id: "backButton",
                displayName: "Indietro",
                thumbnailName: "arrow.left.circle.fill", // Usa un'icona di sistema
                filterIndex: nil,
                isFolder: true,
                folderType: .normal
            ))
            
            // Aggiungi i filtri analog sunlight (da "Warm Breeze" a "Muted Teal")
            let analogSunlightFilters = ["Warm Breeze", "Cinetal", "Analog Blue", "Golden Drift", "Cali Haze", "Neon Palm", "Muted Teal"]
            items.append(contentsOf: filters.enumerated().compactMap { index, filter in
                if analogSunlightFilters.contains(filter) {
                    return BarItem(
                        id: filter,
                        displayName: filter,
                        thumbnailName: filterThumbnailNames[index],
                        filterIndex: index,
                        isFolder: false,
                        folderType: nil
                    )
                }
                return nil
            })
            
            return items
        }
    }
    
    // Funzione per verificare se il filtro selezionato appartiene a una cartella specifica
    private func isFilterInFolder(_ folderType: ViewMode?) -> Bool {
        guard let folderType = folderType, selectedIndex < filters.count else { return false }
        
        let selectedFilter = filters[selectedIndex]
        
        switch folderType {
        case .sicilianMood:
            return selectedFilter.hasPrefix("Sicilian Mood")
        case .cinematic:
            return selectedFilter.hasPrefix("Cinematic")
        case .expired:
            return selectedFilter.hasPrefix("Expired")
        case .analogSunlight:
            let analogSunlightFilters = ["Warm Breeze", "Cinetal", "Analog Blue", "Golden Drift", "Cali Haze", "Neon Palm", "Muted Teal"]
            return analogSunlightFilters.contains(selectedFilter)
        case .normal:
            return false
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            // Miniature filtri o cartelle in base al view mode
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        let barItems = getBarItems()
                        
                        ForEach(barItems.indices, id: \.self) { index in
                            let item = barItems[index]
                            
                            // Se siamo nella vista normale e questo è il primo elemento cartella, aggiungi il divisore
                            if currentView == .normal && item.isFolder && 
                               index > 0 && !barItems[index - 1].isFolder {
                                // Divisore giallo verticale arrotondato alle estremità
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(Color.yellow)
                                    .frame(width: 6, height: 77)
                                    .padding(.horizontal, 10)
                                    .offset(y: -8)
                            }
                            
                            FilterThumbnailView(
                                filterName: item.displayName,
                                thumbnailName: item.thumbnailName,
                                isSelected: item.isFolder ? isFilterInFolder(item.folderType) : (selectedIndex == item.filterIndex),
                                isFolder: item.isFolder,
                                selectedIndex: selectedIndex,
                                animationTrigger: animationTrigger
                            )
                            .id("\(item.id)_\(selectedIndex)_\(animationTrigger)") // ID con trigger per forzare l'animazione
                            .onTapGesture {
                                if item.isFolder {
                                    // Cambia vista per mostrare i filtri della cartella
                                    if let folderType = item.folderType {
                                        currentView = folderType
                                        
                                        // Scorri all'inizio della riga quando si cambia vista
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                            withAnimation(.easeInOut(duration: 0.3)) {
                                                proxy.scrollTo(0, anchor: .leading)
                                            }
                                        }
                                    }
                                } else if let filterIndex = item.filterIndex {
                                    // Controlla se il filtro è già selezionato
                                    if selectedIndex == filterIndex && filterIndex > 0 {
                                        // Filtro già selezionato - apri schermata intensità
                                        onDoubleTap?()
                                    } else {
                                        // Seleziona il nuovo filtro
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                                            selectedIndex = filterIndex
                                            animationTrigger += 1 // Incrementa il trigger per forzare l'animazione
                                        }
                                        onFilterSelected(filterIndex)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10) // Padding superiore per evitare che l'animazione venga tagliata
                }
            }
        }
        .background(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
    }
}

struct FilterThumbnailView: View {
    let filterName: String
    let thumbnailName: String
    let isSelected: Bool
    let isFolder: Bool
    let selectedIndex: Int // Parametro per triggare l'animazione
    let animationTrigger: Int // Nuovo trigger per forzare l'animazione
    
    @State private var animationScale: CGFloat = 1.0
    @State private var animationOffset: CGFloat = 0.0
    @State private var yellowDotOpacity: Double = 0.0
    @State private var yellowDotScale: CGFloat = 0.1
    
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if filterName == "Normale" {
                    // Cerchio con freccia indietro per il filtro "Normale" 
                    Circle()
                        .fill(Color(MOYAColors.uiElements).opacity(0.25))
                        .frame(width: 64, height: 64)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                        )
                        .overlay(
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(.white)
                        )
                        .scaleEffect(animationScale)
                        .offset(y: animationOffset + 4) // Sempre un po' più in basso
                        .onAppear {
                            updateAnimation()
                        }
                        .onChange(of: isSelected) { newValue in
                            updateAnimation()
                        }
                        .onChange(of: selectedIndex) { newValue in
                            updateAnimation()
                        }
                        .onChange(of: animationTrigger) { newValue in
                            updateAnimation()
                        }
                } else if filterName == "Indietro" {
                    // Cerchio con freccia sinistra per il bottone "Indietro"
                    Circle()
                        .fill(Color(MOYAColors.uiElements).opacity(0.25))
                        .frame(width: 64, height: 64)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                        )
                        .overlay(
                            Image(systemName: "chevron.left")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(.white)
                        )
                        .scaleEffect(animationScale)
                        .offset(y: animationOffset + 4) // Sempre un po' più in basso
                } else {
                    // Immagine in miniatura rettangolare
                    Image(thumbnailName)
                        .resizable()
                        .aspectRatio(1.2, contentMode: .fill)
                        .frame(width: 92, height: 77)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .scaleEffect(animationScale)
                        .offset(y: animationOffset)
                        .onAppear {
                            updateAnimation()
                        }
                        .onChange(of: isSelected) { newValue in
                            updateAnimation()
                        }
                        .onChange(of: selectedIndex) { newValue in
                            updateAnimation()
                        }
                        .onChange(of: animationTrigger) { newValue in
                            updateAnimation()
                        }
                }
            }
            
            // Pallino giallo di selezione (solo per i filtri selezionati, esclusi "Normale" e cartelle)
            Circle()
                .fill(Color.yellow)
                .frame(width: 8, height: 8)  // Ridotto da 12x12 a 8x8
                .opacity(yellowDotOpacity)
                .scaleEffect(yellowDotScale)
                .onAppear {
                    updateYellowDot()
                }
                .onChange(of: isSelected) { newValue in
                    updateYellowDot()
                }
                .onChange(of: selectedIndex) { newValue in
                    updateYellowDot()
                }
                .onChange(of: animationTrigger) { newValue in
                    updateYellowDot()
                }
        }
        .frame(height: 100) // Aumentato da 90 a 100 per compensare il padding
    }
    
    private func updateAnimation() {
        // Animazione solo con movimento verticale (senza zoom)
        withAnimation(.spring(response: 0.2, dampingFraction: 0.8, blendDuration: 0)) {
            if isSelected {
                animationScale = 1.0  // Nessun zoom, dimensione normale
                animationOffset = -8  // Movimento verso l'alto (aumentato da -5 a -8px)
            } else {
                animationScale = 1.0
                animationOffset = 0.0
            }
        }
    }
    
    private func updateYellowDot() {
        let shouldShow = isSelected && filterName != "Normale" && filterName != "Indietro"
        
        // Animazione più veloce e immediata
        withAnimation(.spring(response: 0.2, dampingFraction: 0.8, blendDuration: 0)) {
            if shouldShow {
                yellowDotOpacity = 1.0
                yellowDotScale = 1.2
            } else {
                yellowDotOpacity = 0.0
                yellowDotScale = 0.1
            }
        }
    }
}

#Preview {
    PhotoEditFiltersBarView(
        selectedIndex: .constant(0),
        filterIntensity: .constant(1.0),
        onFilterSelected: { _ in },
        onIntensityChanged: { _ in },
        onDoubleTap: { }
    )
    .background(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
    .previewLayout(.sizeThatFits)
}
