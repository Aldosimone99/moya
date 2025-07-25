// ...existing code...
// enum ViewMode e @State sono ora dichiarati solo dentro la struct FiltersBarView
import SwiftUI
import UIKit
import CoreImage

struct FiltersBarView: View {
    // --- DICHIARAZIONI AGGIUNTIVE ---
    enum ViewMode {
        case normal
        case cinematic
        case expired
        case analogSunlight
        case sicilianMood
    }
    @State private var currentView: ViewMode = .normal
    struct FolderItem {
        let id: String
        let displayName: String
        let thumbnailName: String
        let viewMode: ViewMode
    }
    let folders: [FolderItem] = [
        FolderItem(id: "sicilianMoodFolder", displayName: "Sicilian Mood", thumbnailName: "sicilianmood", viewMode: .sicilianMood),
        FolderItem(id: "analogsunlightFolder", displayName: "Analog Sunlight", thumbnailName: "analogsunlight", viewMode: .analogSunlight),
        FolderItem(id: "cinematicFolder", displayName: "Cinematic", thumbnailName: "cinematic", viewMode: .cinematic),
        FolderItem(id: "expiredFolder", displayName: "Expired", thumbnailName: "expired", viewMode: .expired)
    ]
    var manager: FilterManager { FilterManager.shared }
    var allFilters: [String] { manager.filters }
    var allThumbnails: [String] { manager.filterThumbnailNames }
    var currentFilters: [(name: String, thumbnail: String)] {
        switch currentView {
        case .normal:
            // Rimuovi il filtro che precede Ektar100
            let filtered = allFilters.enumerated().compactMap { idx, name in
                if idx <= 7 {
                    return (name, allThumbnails[idx])
                }
                return nil
            }
            // Cerca l'indice di Ektar100 e rimuovi quello precedente
            if let ektarIndex = filtered.firstIndex(where: { $0.0.contains("Ektar") }) {
                if ektarIndex > 0 {
                    var result = filtered
                    result.remove(at: ektarIndex - 1)
                    return result
                }
            }
            return filtered
        case .sicilianMood:
            return allFilters.enumerated().compactMap { idx, name in
                if name.hasPrefix("Sicilian Mood") {
                    return (name, allThumbnails[idx])
                }
                return nil
            }
        case .cinematic:
            return allFilters.enumerated().compactMap { idx, name in
                if name.hasPrefix("Cinematic") {
                    return (name, allThumbnails[idx])
                }
                return nil
            }
        case .expired:
            return allFilters.enumerated().compactMap { idx, name in
                if name.hasPrefix("Expired") {
                    return (name, allThumbnails[idx])
                }
                return nil
            }
        case .analogSunlight:
            let analogSunlightFilters = ["Warm Breeze", "Cinetal", "Analog Blue", "Golden Drift", "Cali Haze", "Neon Palm", "Muted Teal"]
            return allFilters.enumerated().compactMap { idx, name in
                if analogSunlightFilters.contains(name) {
                    return (name, allThumbnails[idx])
                }
                return nil
            }
        }
    }
    let filters: [String]
    let filterThumbnailNames: [String]
    @Binding var selectedIndex: Int
    @Binding var filterIntensity: CGFloat
    var onFilterSelected: ((Int) -> Void)?
    var onIntensityChanged: ((CGFloat) -> Void)?
    var onCloseSlider: (() -> Void)?
    var onCloseFilters: (() -> Void)?
    
    @State private var internalSelectedIndex: Int = 0
    
    // AGGIUNGI: proprietà per l'immagine da filtrare e callback per immagine filtrata
    var inputImage: UIImage?
    var onFilteredImage: ((UIImage?) -> Void)?
    
    var body: some View {
        ZStack {
            VStack(spacing: 12) {
                // Barra filtri principale
                buildFiltersScrollView()
                
                // OVERLAY: Barra intensità sempre visibile quando c'è un filtro selezionato
                if selectedIndex > 0 {
                    VStack(spacing: 8) {
                        // Barra slider per intensità
                        VStack {
                            Slider(value: Binding(
                                get: { filterIntensity },
                                set: { newValue in
                                    filterIntensity = newValue
                                    onIntensityChanged?(newValue)
                                    
                                    // Feedback haptico ridotto
                                    let impactFeedback = UIImpactFeedbackGenerator(style: .rigid)
                                    impactFeedback.impactOccurred()
                                }
                            ), in: 0...1)
                            .accentColor(Color(MOYAColors.uiElements))
                            .frame(height: 16)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(
                            Color(UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 0.6))
                        )
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                        .padding(.horizontal, 16)
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                
                // NUOVO: Bottone per uscire dalla barra filtri
                HStack {
                    Spacer()
                    
                    Button(action: {
                        onCloseFilters?()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.white)
                            .frame(width: 50, height: 50)
                            .background(
                                Circle()
                                    .fill(Color(MOYAColors.uiElements).opacity(0.25))
                                    .overlay(
                                        Circle()
                                            .stroke(Color.white.opacity(0.25), lineWidth: 1)
                                    )
                            )
                            .shadow(color: Color.black.opacity(0.25), radius: 4, x: 0, y: 2)
                    }
                    Spacer()
                }
                .padding(.top, 4)
            }
        }
        .background(Color.black)
        .onAppear {
            print("🔍 DEBUG FiltersBarView onAppear: selectedIndex = \(selectedIndex), filters.count = \(filters.count)")
            print("🔍 DEBUG FiltersBarView filtri: \(filters)")
            print("🔍 DEBUG FiltersBarView thumbnails: \(filterThumbnailNames)")
        }
        .onChange(of: selectedIndex) { newValue in
            print("🔍 DEBUG FiltersBarView onChange: selectedIndex = \(newValue)")
        }
    }
    
    func handleFilterTap(index: Int) {
        print("🔍 DEBUG handleFilterTap: index = \(index)")
        
        selectedIndex = index
        if index == 0 {
            filterIntensity = 1.0 // Reset intensità quando si rimuove il filtro
            // AGGIUNGI: ripristina immagine originale
            onFilteredImage?(inputImage)
        } else if filters.indices.contains(index - 1), filters[index - 1] == "Cinematic 1" {
            // Applica Cinematic1Filter
            if let inputImage = inputImage {
                let filteredUIImage = Cinematic1Filter.shared.apply(to: inputImage)
                onFilteredImage?(filteredUIImage)
            } else {
                onFilteredImage?(nil)
            }
        } else {
            // ...eventuale logica per altri filtri...
            onFilteredImage?(inputImage) // fallback
        }
        
        print("🔍 DEBUG handleFilterTap: selectedIndex impostato a = \(selectedIndex)")
        onFilterSelected?(index)
    }
    
    func buildFiltersScrollView() -> some View {
        return ScrollViewReader { scrollProxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    // Filtri
                    HStack(spacing: 18) {
                        // Bottone per rimuovere filtro (solo in vista normale)
                        if currentView == .normal {
                            Button(action: {
                                selectedIndex = 0
                                internalSelectedIndex = 0
                                filterIntensity = 1.0
                                onFilteredImage?(inputImage)
                                onFilterSelected?(0)
                            }) {
                                ZStack {
                                    Circle()
                                        .fill(Color(MOYAColors.uiElements).opacity(0.25))
                                        .frame(width: 70, height: 70)
                                    Image(systemName: "arrow.uturn.backward.circle.fill")
                                        .font(.system(size: 28))
                                        .foregroundColor(.white)
                                }
                            }
                            .frame(width:105, height:105)
                            .padding(.bottom, 16)
                        }
                        
                        // Bottone indietro stile MOYA (solo in cartella)
                        if currentView != .normal {
                            Button(action: {
                                currentView = .normal
                            }) {
                                ZStack {
                                    Circle()
                                        .fill(Color(MOYAColors.uiElements).opacity(0.25))
                                        .frame(width: 70, height: 70)
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 22, weight: .bold))
                                        .foregroundColor(.white)
                                }
                            }
                            .frame(width:105, height:105)
                            .padding(.bottom, 16)
                        }
                        
                        // Mostra i filtri della vista corrente
                        ForEach(Array(currentFilters.enumerated()), id: \ .offset) { index, item in
                            let uiIndex = index + 1
                            Button(action: {
                                selectedIndex = uiIndex
                                internalSelectedIndex = uiIndex
                                handleFilterTap(index: uiIndex)
                            }) {
                                VStack(spacing: 0) {
                                    Image(item.thumbnail)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 95, height: 75)
                                        .cornerRadius(8)
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black, lineWidth: 1))
                                    Circle()
                                        .fill(internalSelectedIndex == uiIndex ? Color.yellow : Color.clear)
                                        .frame(width: 12, height: 12)
                                        .padding(.top, 8)
                                }
                                .frame(width: 105, height: 120)
                            }
                            .id(uiIndex)
                        }
                    }
                    
                    // Divider giallo verticale
                    if currentView == .normal {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.yellow)
                            .frame(width: 10, height: 90)
                            .padding(.vertical, 15)
                    }
                    
                    // Cartelle
                    if currentView == .normal {
                        HStack(spacing: 18) {
                            ForEach(folders, id: \ .id) { folder in
                                Button(action: {
                                    currentView = folder.viewMode
                                    internalSelectedIndex = 1
                                    selectedIndex = 1
                                    withAnimation {
                                        scrollProxy.scrollTo(1, anchor: .center)
                                    }
                                }) {
                                    VStack(spacing: 0) {
                                        Image(folder.thumbnailName)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 95, height: 75)
                                            .cornerRadius(8)
                                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black, lineWidth: 1))
                                        // Spazio per allineamento verticale con il cerchio dei filtri
                                        Spacer().frame(height: 20)
                                    }
                                    .frame(width: 105, height: 120)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 120)
            .background(Color.black)
        }
        
        func friendlyFilterName(for filter: String) -> String {
            switch filter {
            case "Kodak Ektar":
                return "Analog Ektar"
            case "KodakGold200":
                return "Analog Gold 200"
            case "KodakPortra400":
                return "Analog Portra 400"
            case "KodakPortra800":
                return "Analog Portra 800"
            case "CineStill800T":
                return "Analog Cine 800T"
            case "Ilford HP5":
                return "Analog Mono HP5"
            case "Fuji Velvia":
                return "Analog Velvia 100"
            default:
                return filter
            }
        }
    }
    
#if DEBUG
    struct FiltersBarView_Previews: PreviewProvider {
        @State static var selectedIndex: Int = 0
        @State static var filterIntensity: CGFloat = 1.0
        
        static var previews: some View {
            let manager = FilterManager.shared
            let normalFilters = manager.normalFilters.map { $0.name }
            let cinematicFilters = manager.cinematicFilters.map { $0.name }
            let expiredFilters = manager.filters.filter { $0.hasPrefix("Expired") }
            let sicilianFilters = manager.filters.filter { $0.hasPrefix("Sicilian Mood") }
            
            VStack(spacing: 32) {
                Text("Filtri Normali")
                    .font(.headline)
                    .foregroundColor(.white)
                FiltersBarView(
                    filters: normalFilters,
                    filterThumbnailNames: normalFilters.compactMap { manager.thumbnailName(for: $0) },
                    selectedIndex: $selectedIndex,
                    filterIntensity: $filterIntensity
                )
                .background(Color.black)
                .previewLayout(.sizeThatFits)
                
                Text("Filtri Cinematic")
                    .font(.headline)
                    .foregroundColor(.white)
                FiltersBarView(
                    filters: cinematicFilters,
                    filterThumbnailNames: cinematicFilters.compactMap { manager.thumbnailName(for: $0) },
                    selectedIndex: $selectedIndex,
                    filterIntensity: $filterIntensity
                )
                .background(Color.black)
                .previewLayout(.sizeThatFits)
                
                Text("Filtri Expired")
                    .font(.headline)
                    .foregroundColor(.white)
                FiltersBarView(
                    filters: expiredFilters,
                    filterThumbnailNames: expiredFilters.compactMap { manager.thumbnailName(for: $0) },
                    selectedIndex: $selectedIndex,
                    filterIntensity: $filterIntensity
                )
                .background(Color.black)
                .previewLayout(.sizeThatFits)
                
                Text("Filtri Sicilian Mood")
                    .font(.headline)
                    .foregroundColor(.white)
                FiltersBarView(
                    filters: sicilianFilters,
                    filterThumbnailNames: sicilianFilters.compactMap { manager.thumbnailName(for: $0) },
                    selectedIndex: $selectedIndex,
                    filterIntensity: $filterIntensity
                )
                .background(Color.black)
                .previewLayout(.sizeThatFits)
            }
            .background(Color.black)
        }
    }
#endif
    
}
