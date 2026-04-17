import SwiftUI

struct PhotoEditFiltersBarView: View {
    @Binding var selectedIndex: Int
    let onFilterSelected: (Int) -> Void
    let onPremiumRequired: (() -> Void)? // Callback per quando serve premium
    let isCurrentPhotoUnlocked: Bool // Indica se la foto corrente è stata sbloccata tramite pubblicità
    
    // Usa dati hardcoded per evitare problemi di scope
    // var filterManager: FilterManager { FilterManager.shared }
    
    private let filters = [
        "Normale",
        "Kodak Ektar",
        "KodakGold200",
        "KodakPortra400",
        "KodakPortra800",
        "CineStill800T",
        "Ilford HP5",
        "Fuji Velvia",
        "Warm Breeze",
        "Cinetal",
        // Analog Sunlight Filters (10-14)
        "Analog Blue",
        "Golden Drift",
        "Cali Haze",
        "Neon Palm",
        "Muted Teal",
        // Sicilian Mood Filters (15-24)
        "Sicilian Mood 1",
        "Sicilian Mood 2", 
        "Sicilian Mood 3",
        "Sicilian Mood 4",
        "Sicilian Mood 5",
        "Sicilian Mood 6",
        "Sicilian Mood 7",
        "Sicilian Mood 8",
        "Sicilian Mood 9",
        "Sicilian Mood 10",
        // Film Filters (25-34)
        "Film 1",
        "Film 2",
        "Film 3",
        "Film 4",
        "Film 5",
        "Film 6",
        "Film 7",
        "Film 8",
        "Film 9",
        "Film 10",
        // Expired Filters (35-53)
        "Expired 1",
        "Expired 2",
        "Expired 3",
        "Expired 4",
        "Expired 5",
        "Expired 6",
        "Expired 7",
        "Expired 8",
        "Expired 9",
        "Expired 10",
        "Expired 11",
        "Expired 12",
        "Expired 13",
        "Expired 14",
        "Expired 15",
        "Expired 16",
        "Expired 17",
        "Expired BW",
        "Expired Sepia",
        // Cinematic Filters (54-70)
        "Cinematic 1",
        "Cinematic 2",
        "Cinematic 3",
        "Cinematic 4",
        "Cinematic 5",
        "Cinematic 6",
        "Cinematic 7",
        "Cinematic 8",
        "Cinematic 9",
        "Cinematic 10",
        "Cinematic 11",
        "Cinematic 12",
        "Cinematic 13",
        "Cinematic 14",
        "Cinematic 15",
        "Cinematic 16",
        "Cinematic 17"
    ]
    
    private let filterThumbnailNames = [
        "normale",
        "kodakektar",
        "kodakgold200",
        "kodakportra400",
        "kodakportra800",
        "cinestill800t",
        "ilfordhp5",
        "fujivelvia",
        "warmbreeze",
        "cinetal",
        // Analog Sunlight Thumbnails (10-14)
        "analogblue",
        "goldendrift",
        "calihaze",
        "neonpalm",
        "mutedteal",
        // Sicilian Mood Thumbnails (15-24)
        "sicilianmood1",
        "sicilianmood2",
        "sicilianmood3",
        "sicilianmood4",
        "sicilianmood5",
        "sicilianmood6",
        "sicilianmood7",
        "sicilianmood8",
        "sicilianmood9",
        "sicilianmood10",
        // Film Thumbnails (25-34)
        "film1",
        "film2",
        "film3",
        "film4",
        "film5",
        "film6",
        "film7",
        "film8",
        "film9",
        "film10",
        // Expired Thumbnails (35-53)
        "expired1",
        "expired2",
        "expired3",
        "expired4",
        "expired5",
        "expired6",
        "expired7",
        "expired8",
        "expired9",
        "expired10",
        "expired11",
        "expired12",
        "expired13",
        "expired14",
        "expired15",
        "expired16",
        "expired17",
        "expiredbw",
        "expiredsepia",
        // Cinematic Thumbnails (54-70)
        "cinematic1",
        "cinematic2",
        "cinematic3",
        "cinematic4",
        "cinematic5",
        "cinematic6",
        "cinematic7",
        "cinematic8",
        "cinematic9",
        "cinematic10",
        "cinematic11",
        "cinematic12",
        "cinematic13",
        "cinematic14",
        "cinematic15",
        "cinematic16",
        "cinematic17"
    ]
    
    @State private var currentView: ViewMode = .normal
    
    enum ViewMode {
        case normal      // Mostra filtri normali + cartelle
        case cinematic   // Mostra solo filtri cinematici
        case expired     // Mostra solo filtri expired
        case analogSunlight // Mostra solo filtri analog sunlight
        case sicilianMood // Mostra solo filtri Sicilian Mood
        case film        // Mostra solo filtri Film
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
                id: "filmFolder",
                displayName: "Film",
                thumbnailName: "film",
                filterIndex: nil,
                isFolder: true,
                folderType: .film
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
            
            // Raccogli i filtri Sicilian Mood con i loro indici originali
            let sicilianMoodFilters = filters.enumerated().compactMap { index, filter in
                filter.hasPrefix("Sicilian Mood") ? (index, filter) : nil
            }
            
            // Trova l'indice di partenza delle thumbnail Sicilian Mood
            let sicilianMoodThumbnailStartIndex = 15 // Posizione di "sicilianmood1" nell'array filterThumbnailNames
            
            // Aggiungi tutti i filtri Sicilian Mood con mapping corretto
            items.append(contentsOf: sicilianMoodFilters.enumerated().map { (thumbnailIndex, filterInfo) in
                let (filterIndex, filter) = filterInfo
                return BarItem(
                    id: filter,
                    displayName: filter,
                    thumbnailName: filterThumbnailNames[sicilianMoodThumbnailStartIndex + thumbnailIndex],
                    filterIndex: filterIndex,
                    isFolder: false,
                    folderType: nil
                )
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
            
            // Mappatura corretta per i filtri Cinematic
            let cinematicFilters = filters.enumerated().compactMap { index, filter -> (Int, String)? in
                if filter.hasPrefix("Cinematic") {
                    return (index, filter)
                }
                return nil
            }
            
            // Trova l'indice di inizio delle thumbnail Cinematic nell'array filterThumbnailNames
            let cinematicThumbnailStartIndex = 54 // Posizione di "cinematic1" nell'array filterThumbnailNames
            
            items.append(contentsOf: cinematicFilters.enumerated().map { (thumbnailIndex, tuple) in
                let (realIndex, filter) = tuple
                let thumbnailName: String
                if thumbnailIndex < 17 { // Cinematic ha 17 filtri
                    thumbnailName = filterThumbnailNames[cinematicThumbnailStartIndex + thumbnailIndex]
                } else {
                    thumbnailName = "cinematic1" // Fallback
                }
                
                return BarItem(
                    id: filter,
                    displayName: filter,
                    thumbnailName: thumbnailName,
                    filterIndex: realIndex,
                    isFolder: false,
                    folderType: nil
                )
            })
            return items
        case .film:
            // Bottone "Indietro" + filtri Film
            var items: [BarItem] = []
            items.append(BarItem(
                id: "backButton",
                displayName: "Indietro",
                thumbnailName: "arrow.left.circle.fill",
                filterIndex: nil,
                isFolder: true,
                folderType: .normal
            ))
            
            // Mappatura corretta per i filtri Film
            let filmFilters = filters.enumerated().compactMap { index, filter -> (Int, String)? in
                if filter.hasPrefix("Film") {
                    return (index, filter)
                }
                return nil
            }
            
            // Trova l'indice di inizio delle thumbnail Film nell'array filterThumbnailNames
            let filmThumbnailStartIndex = 25 // Posizione di "film1" nell'array filterThumbnailNames
            
            items.append(contentsOf: filmFilters.enumerated().map { (thumbnailIndex, tuple) in
                let (realIndex, filter) = tuple
                let thumbnailName: String
                if thumbnailIndex < 10 { // Assicuriamoci di non andare oltre
                    thumbnailName = filterThumbnailNames[filmThumbnailStartIndex + thumbnailIndex]
                } else {
                    thumbnailName = "film1" // Fallback
                }
                
                return BarItem(
                    id: filter,
                    displayName: filter,
                    thumbnailName: thumbnailName,
                    filterIndex: realIndex,
                    isFolder: false,
                    folderType: nil
                )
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
            
            // Raccogli prima tutti i filtri expired con i loro indici originali
            let expiredFilters = filters.enumerated().compactMap { index, filter in
                filter.hasPrefix("Expired") ? (index, filter) : nil
            }
            
            // Trova l'indice di partenza delle thumbnail expired
            let expiredThumbnailStartIndex = 35 // Dopo film (25-34)
            
            // Aggiungi i filtri expired con mapping corretto
            items.append(contentsOf: expiredFilters.enumerated().map { (thumbnailIndex, filterInfo) in
                let (filterIndex, filter) = filterInfo
                return BarItem(
                    id: filter,
                    displayName: filter,
                    thumbnailName: filterThumbnailNames[expiredThumbnailStartIndex + thumbnailIndex],
                    filterIndex: filterIndex,
                    isFolder: false,
                    folderType: nil
                )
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
            
            // Raccogli i filtri analog sunlight con i loro indici originali
            let analogSunlightFilters = ["Analog Blue", "Golden Drift", "Cali Haze", "Neon Palm", "Muted Teal"]
            let foundAnalogSunlightFilters = filters.enumerated().compactMap { index, filter in
                analogSunlightFilters.contains(filter) ? (index, filter) : nil
            }
            
            // Trova l'indice di partenza delle thumbnail analog sunlight
            let analogSunlightThumbnailStartIndex = 10 // Posizioni 10-14 nell'array filterThumbnailNames
            
            // Aggiungi i filtri analog sunlight con mapping corretto
            items.append(contentsOf: foundAnalogSunlightFilters.enumerated().map { (thumbnailIndex, filterInfo) in
                let (filterIndex, filter) = filterInfo
                return BarItem(
                    id: filter,
                    displayName: filter,
                    thumbnailName: filterThumbnailNames[analogSunlightThumbnailStartIndex + thumbnailIndex],
                    filterIndex: filterIndex,
                    isFolder: false,
                    folderType: nil
                )
            })
            
            return items
        }
    }
    
    // Verifica se una cartella richiede premium per essere aperta
    private func folderRequiresPremium(_ folderType: ViewMode?) -> Bool {
        guard let folderType = folderType else { return false }
        
        switch folderType {
        case .sicilianMood, .cinematic, .expired, .analogSunlight, .film:
            // Controlla prima se l'utente è premium
            if UserDefaults.standard.bool(forKey: "isPremiumUser") {
                return false
            }
            
            // Se non è premium, controlla se questa specifica foto è stata sbloccata tramite pubblicità
            if isCurrentPhotoUnlocked {
                print("🔓 Foto corrente sbloccata tramite pubblicità")
                return false
            }
            
            return true // Richiede premium o pubblicità
        case .normal:
            return false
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
            let analogSunlightFilters = ["Analog Blue", "Golden Drift", "Cali Haze", "Neon Palm", "Muted Teal"]
            return analogSunlightFilters.contains(selectedFilter)
        case .film:
            return selectedFilter.hasPrefix("Film")
        case .normal:
            return false
        }
    }

    private func focusedBarItemID(in items: [BarItem]) -> String? {
        if let selectedFilter = items.first(where: { !$0.isFolder && $0.filterIndex == selectedIndex }) {
            return selectedFilter.id
        }

        if let activeFolder = items.first(where: { $0.isFolder && isFilterInFolder($0.folderType) }) {
            return activeFolder.id
        }

        if currentView != .normal, items.contains(where: { $0.id == "backButton" }) {
            return "backButton"
        }

        return items.first?.id
    }

    private func scrollAnchor(for itemID: String?) -> UnitPoint {
        itemID == "backButton" ? .leading : .center
    }

    var body: some View {
        ScrollViewReader { proxy in
            let barItems = getBarItems()
            let focusedItemID = focusedBarItemID(in: barItems)

            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(barItems, id: \.id) { item in
                            FilterThumbnailView(
                                filterName: item.displayName,
                                thumbnailName: item.thumbnailName,
                                isSelected: item.isFolder ? isFilterInFolder(item.folderType) : (selectedIndex == item.filterIndex),
                                isFolder: item.isFolder,
                                isLocked: item.isFolder ? folderRequiresPremium(item.folderType) : false
                            )
                            .id(item.id)
                            .onTapGesture {
                                if item.isFolder {
                                    // Verifica se la cartella richiede premium
                                    if folderRequiresPremium(item.folderType) {
                                        // Chiama il callback per mostrare il popup premium
                                        onPremiumRequired?()
                                        return
                                    }
                                    
                                    // Cambia vista per mostrare i filtri della cartella
                                    if let folderType = item.folderType {
                                        currentView = folderType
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
                    .padding(.horizontal, 16)
                    .padding(.top, 2)
                }
                .padding(.vertical, 6)
            }
            .onAppear {
                guard let focusedItemID else { return }
                DispatchQueue.main.async {
                    withAnimation(.easeInOut(duration: 0.26)) {
                        proxy.scrollTo(focusedItemID, anchor: scrollAnchor(for: focusedItemID))
                    }
                }
            }
            .onChange(of: selectedIndex) { _ in
                let updatedItems = getBarItems()
                let updatedFocusID = focusedBarItemID(in: updatedItems)
                guard let updatedFocusID else { return }

                DispatchQueue.main.async {
                    withAnimation(.easeInOut(duration: 0.26)) {
                        proxy.scrollTo(updatedFocusID, anchor: scrollAnchor(for: updatedFocusID))
                    }
                }
            }
            .onChange(of: currentView) { _ in
                let updatedItems = getBarItems()
                let updatedFocusID = focusedBarItemID(in: updatedItems)
                guard let updatedFocusID else { return }

                DispatchQueue.main.async {
                    withAnimation(.easeInOut(duration: 0.26)) {
                        proxy.scrollTo(updatedFocusID, anchor: scrollAnchor(for: updatedFocusID))
                    }
                }
            }
        }
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    Color.clear,
                    Color.black.opacity(0.08),
                    Color.clear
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
    let isLocked: Bool // Nuovo parametro per indicare se la cartella è bloccata

    private var isUtilityButton: Bool {
        filterName == "Normale" || filterName == "Indietro"
    }

    private var selectionColor: Color {
        Color(red: 0.95, green: 0.78, blue: 0.28)
    }

    private var analogHighlightColor: Color {
        Color(red: 0.82, green: 0.61, blue: 0.33)
    }

    private var cardOffset: CGFloat {
        isSelected && !isUtilityButton ? -5 : 0
    }
    
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                if isUtilityButton {
                    utilityButtonView
                } else {
                    ZStack {
                        Image(thumbnailName)
                            .resizable()
                            .aspectRatio(1.2, contentMode: .fill)
                            .frame(width: 90, height: 74)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                Color.white.opacity(isSelected ? 0.06 : 0.015),
                                                Color.clear,
                                                Color.black.opacity(isSelected ? 0.12 : 0.08)
                                            ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(cardBorderColor, lineWidth: isSelected ? 1.8 : 1.0)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(
                                        isSelected ? analogHighlightColor.opacity(0.45) : Color.clear,
                                        lineWidth: 0.8
                                    )
                                    .padding(1.3)
                            )
                            .shadow(
                                color: isSelected ? Color(red: 0.65, green: 0.49, blue: 0.22).opacity(0.22) : .black.opacity(0.16),
                                radius: isSelected ? 14 : 5,
                                x: 0,
                                y: isSelected ? 7 : 2
                            )
                            .saturation(isLocked ? 0.3 : 1.0)
                            .brightness(isLocked ? -0.4 : 0.0)
                            .scaleEffect(isSelected ? 1.025 : 1.0)
                            .offset(y: cardOffset)
                            .animation(.spring(response: 0.25, dampingFraction: 0.78), value: isSelected)
                        
                        if isLocked {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.black.opacity(0.22))
                                .frame(width: 90, height: 74)
                                .overlay(
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 20, weight: .medium))
                                        .foregroundColor(.white)
                                        .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                                )
                                .offset(y: cardOffset)
                                .animation(.spring(response: 0.25, dampingFraction: 0.78), value: isSelected)
                        }

                        if isFolder {
                            VStack {
                                HStack {
                                    Text("PACK")
                                        .font(.system(size: 9, weight: .bold, design: .rounded))
                                        .foregroundColor(Color(red: 0.98, green: 0.92, blue: 0.78))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 4)
                                        .background(
                                            Capsule()
                                                .fill(
                                                    LinearGradient(
                                                        colors: [
                                                            Color(red: 0.23, green: 0.18, blue: 0.11).opacity(0.92),
                                                            Color.black.opacity(0.62)
                                                        ],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                )
                                        )
                                        .overlay(
                                            Capsule()
                                                .stroke(Color.white.opacity(0.08), lineWidth: 0.8)
                                        )
                                    Spacer()
                                }
                                Spacer()
                            }
                            .padding(8)
                            .frame(width: 90, height: 74)
                            .offset(y: cardOffset)
                            .animation(.spring(response: 0.25, dampingFraction: 0.78), value: isSelected)
                        }
                    }
                }
            }
            
            Capsule()
                .fill(isSelected && !isUtilityButton ? selectionColor : Color.clear)
                .frame(width: isSelected ? 30 : 18, height: 3.5)
                .animation(.easeInOut(duration: 0.2), value: isSelected)
        }
        .frame(height: 108)
    }

    private var cardBorderColor: Color {
        if isSelected {
            return selectionColor
        }

        if isFolder {
            return Color(red: 0.74, green: 0.66, blue: 0.54).opacity(0.24)
        }

        return Color(red: 0.72, green: 0.67, blue: 0.58).opacity(0.14)
    }

    private var utilityButtonView: some View {
        Circle()
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.24, green: 0.21, blue: 0.18).opacity(isSelected ? 0.98 : 0.88),
                        Color(red: 0.12, green: 0.12, blue: 0.13).opacity(0.92)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 50, height: 50)
            .overlay(
                Circle()
                    .stroke(isSelected ? selectionColor.opacity(0.7) : Color(red: 0.76, green: 0.72, blue: 0.66).opacity(0.24), lineWidth: 1.2)
            )
            .overlay(
                Image(systemName: filterName == "Normale" ? "arrow.uturn.backward" : "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
            )
            .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 3)
            .offset(y: 2)
    }
}

struct PhotoEditFiltersBarView_Previews: PreviewProvider {
    static var previews: some View {
        PhotoEditFiltersBarView(
            selectedIndex: .constant(0),
            onFilterSelected: { _ in },
            onPremiumRequired: { },
            isCurrentPhotoUnlocked: false
        )
        .background(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
        .previewLayout(.sizeThatFits)
    }
}
