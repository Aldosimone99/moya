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

    var body: some View {
        VStack(spacing: 0) {
            // New capsule-style divider above filters
            HStack {
                Spacer()
                Capsule()
                    .fill(Color(red: 0.99, green: 0.46, blue: 0.13))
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
                                selectedIndex: selectedIndex,
                                isLocked: item.isFolder ? folderRequiresPremium(item.folderType) : false
                            )
                            .id("\(item.id)-\(selectedIndex)") // ID dinamico per forzare l'aggiornamento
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
    let isLocked: Bool // Nuovo parametro per indicare se la cartella è bloccata
    
    @State private var animationOffset: CGFloat = 0.0
    
    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if filterName == "Normale" {
                    // Cerchio con freccia indietro per il filtro "Normale" 
                    Circle()
                        .fill(Color(red: 0.75, green: 0.75, blue: 0.75).opacity(0.25))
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
                        .fill(Color(red: 0.75, green: 0.75, blue: 0.75).opacity(0.25))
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
                    ZStack {
                        Image(thumbnailName)
                            .resizable()
                            .aspectRatio(1.2, contentMode: .fill)
                            .frame(width: 96, height: 80)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .saturation(isLocked ? 0.3 : 1.0) // Desatura l'immagine se bloccata
                            .brightness(isLocked ? -0.4 : 0.0) // Scurisci l'immagine se bloccata
                            .offset(y: animationOffset)
                            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: animationOffset)
                            .onAppear {
                                updateAnimation()
                            }
                        
                        // Overlay per cartelle bloccate
                        if isLocked {
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.black.opacity(0.2))
                                .frame(width: 96, height: 80)
                                .overlay(
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 20, weight: .medium))
                                        .foregroundColor(.white)
                                        .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                                )
                                .offset(y: animationOffset)
                                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: animationOffset)
                        }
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
            onFilterSelected: { _ in },
            onPremiumRequired: { },
            isCurrentPhotoUnlocked: false
        )
        .background(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
        .previewLayout(.sizeThatFits)
    }
}
