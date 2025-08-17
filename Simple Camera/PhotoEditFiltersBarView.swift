import SwiftUI
import UIKit

struct PhotoEditFiltersBarView: View {
    @Binding var selectedIndex: Int
    let onFilterSelected: (Int) -> Void
    
    // Usa FilterManager per i dati
    private let filterManager = FilterManager.shared
    private var filters: [String] { filterManager.filters }
    private var filterThumbnailNames: [String] { filterManager.filterThumbnailNames }
    
    @State private var currentView: ViewMode = .normal
    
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
        VStack(spacing: 0) {
            // New capsule-style divider above filters
            HStack {
                Spacer()
                Capsule()
                    .fill(Color(MOYAColors.buttons))
                    .frame(width: 60, height: 3)
                Spacer()
            }
            .padding(.vertical, 6)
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
                                // Divisore giallo tra sezioni, allineato alle icone
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(Color.yellow)
                                    .frame(width: 6, height: 80)
                                    .offset(y: -4)
                                    .padding(.horizontal, 10)
                            }
                            
                            FilterThumbnailView(
                                filterName: item.displayName,
                                thumbnailName: item.thumbnailName,
                                isSelected: item.isFolder ? isFilterInFolder(item.folderType) : (selectedIndex == item.filterIndex),
                                isFolder: item.isFolder,
                                selectedIndex: selectedIndex
                            )
                            .id("\(item.id)-\(selectedIndex)") // ID dinamico per forzare l'aggiornamento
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
                                    // Implementa logica di toggle come VSCO:
                                    // - Se clicchi sullo stesso filtro attivo, lo resetti a "Normale" (index 0)
                                    // - Se clicchi su un filtro diverso, lo applichi normalmente
                                    if selectedIndex == filterIndex && filterIndex > 0 {
                                        // Reset al filtro "Normale"
                                        selectedIndex = 0
                                        onFilterSelected(0)
                                        print("🔄 VSCO-style toggle: filtro \(filterIndex) resettato a Normale")
                                    } else {
                                        // Selezione normale
                                        selectedIndex = filterIndex
                                        onFilterSelected(filterIndex)
                                        print("✅ Filtro selezionato: \(filterIndex)")
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 2) // Padding superiore ridotto per alzare la filterbar
                }
                .padding(.vertical, 10)
            }
        }
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    Color.clear,
                    Color(red: 0.08, green: 0.08, blue: 0.09)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

struct FilterThumbnailView: View {
    let filterName: String
    let thumbnailName: String
    let isSelected: Bool
    let isFolder: Bool
    let selectedIndex: Int // Parametro per triggare l'animazione
    
    @State private var animationOffset: CGFloat = 0.0
    
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if filterName == "Normale" {
                    // Cerchio con freccia indietro per il filtro "Normale" 
                    Circle()
                        .fill(Color(MOYAColors.uiElements).opacity(0.25))
                        .frame(width: 60, height: 60)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                        )
                        .overlay(
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(.white)
                        )
                        .offset(y: 2) // Sempre un po' più in basso, posizione fissa senza animazione
                        .onAppear {
                            updateAnimation()
                        }
                } else if filterName == "Indietro" {
                    // Cerchio con freccia sinistra per il bottone "Indietro"
                    Circle()
                        .fill(Color(MOYAColors.uiElements).opacity(0.25))
                        .frame(width: 60, height: 60)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                        )
                        .overlay(
                            Image(systemName: "chevron.left")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(.white)
                        )
                        .offset(y: 2) // Sempre un po' più in basso e posizione fissa
                        .onAppear {
                            updateAnimation()
                        }
                } else {
                    // Immagine in miniatura rettangolare
                    Image(thumbnailName)
                        .resizable()
                        .aspectRatio(1.2, contentMode: .fill)
                        .frame(width: 96, height: 80)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        // RIMOSSO: overlay bordo selezione
                        .offset(y: animationOffset)
                        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: animationOffset)
                        .onAppear {
                            updateAnimation()
                        }
                }
            }
            
            // Barra dorata sottile sotto la thumbnail selezionata (solo per filtri selezionati, esclusi "Normale" e cartelle)
            Rectangle()
                .fill(isSelected && filterName != "Normale" && filterName != "Indietro" ? Color.yellow : Color.clear)
                .frame(width: 40, height: 4)
                .cornerRadius(2)
        }
        .frame(height: 125) // Aumentato da 110 a 125 per compensare il padding
    }
    
    private func updateAnimation() {
        // Calcola immediatamente se questo filtro dovrebbe essere alzato
        let shouldMove = isSelected && filterName != "Normale" && filterName != "Indietro"
        
        // Imposta direttamente l'offset senza animazione wrapper
        animationOffset = shouldMove ? -6 : 0.0
    }
}

struct PhotoEditFiltersBarView_Previews: PreviewProvider {
    static var previews: some View {
        PhotoEditFiltersBarView(
            selectedIndex: .constant(0),
            onFilterSelected: { _ in }
        )
        .background(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
        .previewLayout(.sizeThatFits)
    }
}
