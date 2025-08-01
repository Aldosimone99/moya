// ...existing code...
// enum ViewMode e @State sono ora dichiarati solo dentro la struct FiltersBarView
import SwiftUI
import UIKit
import CoreImage

struct FiltersBarView: View {
    // Device check
    private var isMax: Bool { UIDevice.isMaxDevice }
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
    var onFilterSelected: ((Int, String?) -> Void)?
    var onIntensityChanged: ((CGFloat) -> Void)?
    var onCloseSlider: (() -> Void)?
    var onCloseFilters: (() -> Void)?
    
    @State private var internalSelectedIndex: Int = 0
    @State private var selectedFolder: ViewMode? = nil
    
    // AGGIUNGI: proprietà per l'immagine da filtrare e callback per immagine filtrata
    var inputImage: UIImage?
    var onFilteredImage: ((UIImage?) -> Void)?
    
    var body: some View {
        ZStack {
            VStack(spacing: 12) {
                // Barra filtri principale
                buildFiltersScrollView()
                
                // OVERLAY: Barra intensità sempre visibile quando c'è un filtro selezionato
                if internalSelectedIndex > 0 {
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
                
                // Bottone per uscire dalla barra filtri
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
                    .frame(width: 80, height: 80)
                    .contentShape(Rectangle())
                    .offset(y: -18)
                    Spacer()
                }
                .padding(.top, 4)
            }
        }
        .offset(y: isMax ? -20 : -20)
        .background(Color.black)
        // ...nessun log di debug...
    }
    
    func handleFilterTap(index: Int) {
        guard index >= 0 && index <= currentFilters.count else { return }
        let selectedName = (index == 0) ? nil : currentFilters[safe: index-1]?.name
        if currentView == .normal {
            selectedIndex = index
            internalSelectedIndex = index
            selectedFolder = nil
        } else {
            internalSelectedIndex = index
            selectedFolder = currentView
            selectedIndex = 0
        }
        onFilterSelected?(index, selectedName)
        if let filterName = selectedName, let inputImage = inputImage {
            let filteredUIImage = manager.applyFilter(named: filterName, to: inputImage)
            onFilteredImage?(filteredUIImage)
        } else {
            filterIntensity = 1.0
            onFilteredImage?(inputImage)
        }
    }
    
    func buildFiltersScrollView() -> some View {
        // Reset dell'indice locale se fuori range
        if currentView != .normal && (internalSelectedIndex > currentFilters.count) {
            internalSelectedIndex = 0
        }
        return ScrollViewReader { scrollProxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 14) {
                    // --- FILTRI ---
                    if currentView == .normal {
                        // Bottone per rimuovere filtro (stile PhotoEditFiltersBarView)
                        Button(action: {
                            selectedIndex = 0
                            internalSelectedIndex = 0
                            selectedFolder = nil
                            filterIntensity = 1.0
                            onFilteredImage?(inputImage)
                            onFilterSelected?(0, nil)
                        }) {
                            VStack(spacing: 6) {
                                ZStack {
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
                                        .offset(y: 2)
                                }
                                Rectangle()
                                    .fill(Color.clear)
                                    .frame(width: 40, height: 4)
                                    .cornerRadius(2)
                            }
                            .frame(height: 125)
                        }
                        .frame(width: 96, height: 80, alignment: .bottom)
                        .contentShape(Rectangle())
                        .offset(y: 0)
                        // --- FILTRI normali ---
                        ForEach(Array(currentFilters.enumerated()), id: \ .offset) { index, item in
                            let uiIndex = index + 1
                            let isSelected = internalSelectedIndex == uiIndex
                            Button(action: {
                                selectedIndex = uiIndex
                                internalSelectedIndex = uiIndex
                                handleFilterTap(index: uiIndex)
                            }) {
                                VStack(spacing: 6) {
                                    Image(item.thumbnail)
                                        .resizable()
                                        .aspectRatio(1.2, contentMode: .fill)
                                        .frame(width: 96, height: 80)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                        .scaleEffect(1.0)
                                        .offset(y: isSelected ? -6 : 0.0)
                                    Rectangle()
                                        .fill(isSelected ? Color.yellow : Color.clear)
                                        .frame(width: 40, height: 4)
                                        .cornerRadius(2)
                                }
                                .frame(height: 125)
                            }
                            .contentShape(Rectangle())
                            .background(Color.black)
                        }
                        // --- DIVIDER E CARTELLE ---
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.yellow)
                            .frame(width: 6, height: 80)
                            .offset(y: -28)
                            .padding(.horizontal, 10)
                        ForEach(folders, id: \.id) { folder in
                            let isSelected = (selectedFolder == folder.viewMode)
                            Button(action: {
                                currentView = folder.viewMode
                                internalSelectedIndex = 0
                                selectedIndex = 0
                                withAnimation {
                                    scrollProxy.scrollTo(1, anchor: .center)
                                }
                            }) {
                                VStack(spacing: 6) {
                                    Image(folder.thumbnailName)
                                        .resizable()
                                        .aspectRatio(1.2, contentMode: .fill)
                                        .frame(width: 96, height: 80)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                    Rectangle()
                                        .fill(isSelected ? Color.yellow : Color.clear)
                                        .frame(width: 40, height: 4)
                                        .cornerRadius(2)
                                }
                                .frame(height: 125)
                            }
                            .contentShape(Rectangle())
                        }
                    } else {
                        // Siamo dentro una cartella: mostra prima il bottone indietro, poi i filtri della cartella
                        Button(action: {
                            currentView = .normal
                            internalSelectedIndex = 0
                        }) {
                            VStack(spacing: 6) {
                                ZStack {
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
                                        .offset(y: 2)
                                }
                                Rectangle()
                                    .fill(Color.clear)
                                    .frame(width: 40, height: 4)
                                    .cornerRadius(2)
                            }
                            .frame(height: 125)
                        }
                        .frame(width: 96, height: 80)
                        .contentShape(Rectangle())
                        .offset(y: -24)
                        // Filtri della cartella
                        ForEach(Array(currentFilters.enumerated()), id: \ .offset) { index, item in
                            let uiIndex = index + 1
                            let isSelected = internalSelectedIndex == uiIndex
                            Button(action: {
                                internalSelectedIndex = uiIndex
                                selectedIndex = 0
                                handleFilterTap(index: uiIndex)
                            }) {
                                VStack(spacing: 6) {
                                    Image(item.thumbnail)
                                        .resizable()
                                        .aspectRatio(1.2, contentMode: .fill)
                                        .frame(width: 96, height: 80)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                        .scaleEffect(1.0)
                                        .offset(y: isSelected ? -6 : 0.0)
                                    Rectangle()
                                        .fill(isSelected ? Color.yellow : Color.clear)
                                        .frame(width: 40, height: 4)
                                        .cornerRadius(2)
                                }
                                .frame(height: 125)
                            }
                            .contentShape(Rectangle())
                            .background(Color.black)
                        }
                    }
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 20)
            }
        }
    }
    // MARK: - Helper
    private func friendlyFilterName(for filter: String) -> String {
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

        return Group {
            VStack(spacing: 32) {
                Text("Filtri Normali").font(.headline).foregroundColor(.white)
                FiltersBarView(
                    filters: normalFilters,
                    filterThumbnailNames: normalFilters.compactMap { manager.thumbnailName(for: $0) },
                    selectedIndex: $selectedIndex,
                    filterIntensity: $filterIntensity
                )
                .background(Color.black)
                .previewLayout(.sizeThatFits)

                Text("Filtri Cinematic").font(.headline).foregroundColor(.white)
                FiltersBarView(
                    filters: cinematicFilters,
                    filterThumbnailNames: cinematicFilters.compactMap { manager.thumbnailName(for: $0) },
                    selectedIndex: $selectedIndex,
                    filterIntensity: $filterIntensity
                )
                .background(Color.black)
                .previewLayout(.sizeThatFits)

                Text("Filtri Expired").font(.headline).foregroundColor(.white)
                FiltersBarView(
                    filters: expiredFilters,
                    filterThumbnailNames: expiredFilters.compactMap { manager.thumbnailName(for: $0) },
                    selectedIndex: $selectedIndex,
                    filterIntensity: $filterIntensity
                )
                .background(Color.black)
                .previewLayout(.sizeThatFits)

                Text("Filtri Sicilian Mood").font(.headline).foregroundColor(.white)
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
}
#endif
