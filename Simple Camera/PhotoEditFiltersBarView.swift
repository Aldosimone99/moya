import SwiftUI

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
                id: "cinematicFolder",
                displayName: "Cinematic",
                thumbnailName: "cinematic", // Usa l'asset cinematic come icona
                filterIndex: nil,
                isFolder: true,
                folderType: .cinematic
            ))
            
            items.append(BarItem(
                id: "expiredFolder",
                displayName: "Expired",
                thumbnailName: "expired", // Usa l'asset expired come icona
                filterIndex: nil,
                isFolder: true,
                folderType: .expired
            ))
            
            return items
            
        case .cinematic:
            // Solo filtri cinematici
            return filters.enumerated().compactMap { index, filter in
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
            }
            
        case .expired:
            // Solo filtri expired
            return filters.enumerated().compactMap { index, filter in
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
            }
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            // Header solo per le viste filtri (non per la vista normale)
            if currentView != .normal {
                HStack {
                    Button(action: {
                        currentView = .normal
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 14, weight: .medium))
                            Text("Indietro")
                                .font(.system(size: 14, weight: .medium))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(Color.white.opacity(0.15))
                        )
                    }
                    
                    Spacer()
                    
                    Text(currentView == .cinematic ? "Filtri Cinematici" : "Filtri Expired")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                    
                    Spacer()
                    
                    // Placeholder per bilanciare il layout
                    Color.clear
                        .frame(width: 80, height: 32)
                }
                .padding(.horizontal, 20)
            }
            
            // Miniature filtri o cartelle in base al view mode
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    let barItems = getBarItems()
                    
                    ForEach(barItems.indices, id: \.self) { index in
                        let item = barItems[index]
                        
                        // Se siamo nella vista normale e questo è il primo elemento cartella, aggiungi il divisore
                        if currentView == .normal && item.isFolder && 
                           index > 0 && !barItems[index - 1].isFolder {
                            // Divisore giallo verticale più grosso e alto
                            Rectangle()
                                .fill(Color.yellow)
                                .frame(width: 4, height: 80)
                                .padding(.horizontal, 12)
                        }
                        
                        FilterThumbnailView(
                            filterName: item.displayName,
                            thumbnailName: item.thumbnailName,
                            isSelected: item.isFolder ? false : (selectedIndex == item.filterIndex),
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
                                }
                            } else if let filterIndex = item.filterIndex {
                                // Seleziona il filtro con trigger esplicito
                                print("🎯 Filtro toccato: \(item.displayName), index: \(filterIndex)")
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                                    selectedIndex = filterIndex
                                    animationTrigger += 1 // Incrementa il trigger per forzare l'animazione
                                }
                                onFilterSelected(filterIndex)
                            }
                        }
                        .onTapGesture(count: 2) {
                            // Doppio tap: mostra schermata intensità solo per i filtri (non cartelle)
                            if !item.isFolder, let filterIndex = item.filterIndex, filterIndex > 0 {
                                onDoubleTap?()
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10) // Padding superiore per evitare che l'animazione venga tagliata
            }
        }
        .background(Color.black)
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
                        .fill(Color.white.opacity(0.15))
                        .frame(width: 60, height: 60)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                        )
                        .overlay(
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                        )
                        .scaleEffect(animationScale)
                        .offset(y: animationOffset + 4) // Sempre un po' più in basso
                        .onAppear {
                            print("🎭 FilterThumbnailView (Normale) appeared - isSelected: \(isSelected)")
                            updateAnimation()
                        }
                        .onChange(of: isSelected) { newValue in
                            print("🎭 isSelected changed (Normale): \(newValue)")
                            updateAnimation()
                        }
                        .onChange(of: selectedIndex) { newValue in
                            print("🎭 selectedIndex changed (Normale): \(newValue)")
                            updateAnimation()
                        }
                        .onChange(of: animationTrigger) { newValue in
                            print("🎭 animationTrigger changed (Normale): \(newValue)")
                            updateAnimation()
                        }
                } else {
                    // Immagine in miniatura rettangolare
                    Image(thumbnailName)
                        .resizable()
                        .aspectRatio(1.2, contentMode: .fill)
                        .frame(width: 85, height: 70)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .scaleEffect(animationScale)
                        .offset(y: animationOffset)
                        .onAppear {
                            print("🎭 FilterThumbnailView (\(filterName)) appeared - isSelected: \(isSelected)")
                            updateAnimation()
                        }
                        .onChange(of: isSelected) { newValue in
                            print("🎭 isSelected changed (\(filterName)): \(newValue)")
                            updateAnimation()
                        }
                        .onChange(of: selectedIndex) { newValue in
                            print("🎭 selectedIndex changed (\(filterName)): \(newValue)")
                            updateAnimation()
                        }
                        .onChange(of: animationTrigger) { newValue in
                            print("🎭 animationTrigger changed (\(filterName)): \(newValue)")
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
                    print("🟡 YellowDot appeared for \(filterName)")
                    updateYellowDot()
                }
                .onChange(of: isSelected) { newValue in
                    print("🟡 isSelected changed for \(filterName): \(newValue)")
                    updateYellowDot()
                }
                .onChange(of: selectedIndex) { newValue in
                    print("🟡 selectedIndex changed for \(filterName): \(newValue)")
                    updateYellowDot()
                }
                .onChange(of: animationTrigger) { newValue in
                    print("🟡 animationTrigger changed for \(filterName): \(newValue)")
                    updateYellowDot()
                }
        }
        .frame(height: 100) // Aumentato da 90 a 100 per compensare il padding
    }
    
    private func updateAnimation() {
        print("🎬 updateAnimation chiamato - isSelected: \(isSelected), filterName: \(filterName)")
        
        // Animazione solo con movimento verticale (senza zoom)
        withAnimation(.spring(response: 0.2, dampingFraction: 0.8, blendDuration: 0)) {
            if isSelected {
                animationScale = 1.0  // Nessun zoom, dimensione normale
                animationOffset = -8  // Movimento verso l'alto (aumentato da -5 a -8px)
                print("🎬 Animazione attivata - scale: 1.0, offset: -8")
            } else {
                animationScale = 1.0
                animationOffset = 0.0
                print("🎬 Animazione disattivata - scale: 1.0, offset: 0")
            }
        }
    }
    
    private func updateYellowDot() {
        let shouldShow = isSelected && !isFolder && filterName != "Normale"
        print("🟡 updateYellowDot chiamato - shouldShow: \(shouldShow), filterName: \(filterName)")
        
        // Animazione più veloce e immediata
        withAnimation(.spring(response: 0.2, dampingFraction: 0.8, blendDuration: 0)) {
            if shouldShow {
                yellowDotOpacity = 1.0
                yellowDotScale = 1.2
                print("🟡 Pallino giallo mostrato")
            } else {
                yellowDotOpacity = 0.0
                yellowDotScale = 0.1
                print("🟡 Pallino giallo nascosto")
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
    .background(Color.black)
    .previewLayout(.sizeThatFits)
}
