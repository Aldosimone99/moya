import SwiftUI
import UIKit
import CoreImage

struct FiltersBarView: View {
    // MARK: - Properties
    var manager: FilterManager { FilterManager.shared }
    let filters: [String]
    let filterThumbnailNames: [String]
    @Binding var selectedIndex: Int
    @Binding var filterIntensity: CGFloat
    var onFilterSelected: ((Int, String?) -> Void)?
    var onIntensityChanged: ((CGFloat) -> Void)?
    var onCloseSlider: (() -> Void)?
    var onCloseFilters: (() -> Void)?
    var inputImage: UIImage?
    var onFilteredImage: ((UIImage?) -> Void)?
    
    @State private var currentView: ViewMode = .normal
    @State private var internalSelectedIndex: Int = 0
    @State private var selectedFolder: ViewMode? = nil
    
    // MARK: - View Modes & Folders
    enum ViewMode {
        case normal, cinematic, expired, analogSunlight, sicilianMood
    }
    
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
    
    // MARK: - Layout Constants
    private let filterWidth: CGFloat = 80
    private let filterHeight: CGFloat = 67
    private let filterSpacing: CGFloat = 12
    private let horizontalPadding: CGFloat = 16
    private let verticalPadding: CGFloat = 20
    
    // MARK: - Computed Properties
    private var currentFilters: [(name: String, thumbnail: String)] {
        let allFilters = manager.filters
        let allThumbnails = manager.filterThumbnailNames
        
        switch currentView {
        case .normal:
            let filtered = allFilters.enumerated().compactMap { idx, name in
                if idx <= 7 {
                    return (name, allThumbnails[idx])
                }
                return nil
            }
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
            let analogFilters = ["Warm Breeze", "Cinetal", "Analog Blue", "Golden Drift", "Cali Haze", "Neon Palm", "Muted Teal"]
            return allFilters.enumerated().compactMap { idx, name in
                if analogFilters.contains(name) {
                    return (name, allThumbnails[idx])
                }
                return nil
            }
        }
    }
    
    // MARK: - Main Body
    var body: some View {
        VStack(spacing: 16) {
            // Barra filtri principale
            filtersScrollView
            
            // Barra intensità (solo se c'è un filtro selezionato)
            if internalSelectedIndex > 0 {
                intensitySlider
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .animation(.easeInOut(duration: 0.3), value: internalSelectedIndex)
            }
            
            // Bottone chiudi
            closeButton
        }
        .padding(.bottom, 30)
        .background(Color.black.edgesIgnoringSafeArea(.all))
    }
    
    // MARK: - Views
    private var filtersScrollView: some View {
        ScrollViewReader { scrollProxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: filterSpacing) {
                    if currentView == .normal {
                        // Bottone reset
                        resetButton
                        
                        // Filtri normali
                        normalFilters
                        
                        // Divider giallo
                        divider
                        
                        // Cartelle
                        folderButtons(scrollProxy: scrollProxy)
                    } else {
                        // Bottone indietro
                        backButton
                        
                        // Filtri della cartella selezionata
                        folderFilters
                    }
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
            }
        }
    }
    
    private var resetButton: some View {
        Button(action: resetSelection) {
            VStack(spacing: 8) {
                Circle()
                    .fill(Color(MOYAColors.uiElements).opacity(0.25))
                    .frame(width: 50, height: 50)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
                    .overlay(
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                    )
                
                Rectangle()
                    .fill(Color.clear)
                    .frame(width: 40, height: 4)
                    .cornerRadius(2)
            }
        }
        .frame(width: filterWidth, height: filterHeight + 30)
    }
    
    private var normalFilters: some View {
        ForEach(Array(currentFilters.enumerated()), id: \.offset) { index, item in
            let uiIndex = index + 1
            let isSelected = internalSelectedIndex == uiIndex
            
            filterButtonView(
                thumbnailName: item.thumbnail,
                isSelected: isSelected
            ) {
                selectFilter(at: uiIndex)
            }
        }
    }
    
    private var folderFilters: some View {
        ForEach(Array(currentFilters.enumerated()), id: \.offset) { index, item in
            let uiIndex = index + 1
            let isSelected = internalSelectedIndex == uiIndex
            
            filterButtonView(
                thumbnailName: item.thumbnail,
                isSelected: isSelected
            ) {
                selectFolderFilter(at: uiIndex)
            }
        }
    }
    
    private func filterButtonView(thumbnailName: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(thumbnailName)
                    .resizable()
                    .aspectRatio(1.2, contentMode: .fill)
                    .frame(width: filterWidth, height: filterHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                
                Rectangle()
                    .fill(isSelected ? Color.yellow : Color.clear)
                    .frame(width: 40, height: 4)
                    .cornerRadius(2)
            }
        }
        .frame(width: filterWidth, height: filterHeight + 30)
    }
    
    private var divider: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(Color.yellow)
            .frame(width: 6, height: filterHeight)
            .padding(.horizontal, 10)
    }
    
    private func folderButtons(scrollProxy: ScrollViewProxy) -> some View {
        ForEach(folders, id: \.id) { folder in
            let isSelected = (selectedFolder == folder.viewMode)
            
            Button(action: {
                enterFolder(folder.viewMode, scrollProxy: scrollProxy)
            }) {
                VStack(spacing: 8) {
                    Image(folder.thumbnailName)
                        .resizable()
                        .aspectRatio(1.2, contentMode: .fill)
                        .frame(width: filterWidth, height: filterHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    
                    Rectangle()
                        .fill(isSelected ? Color.yellow : Color.clear)
                        .frame(width: 40, height: 4)
                        .cornerRadius(2)
                }
            }
            .frame(width: filterWidth, height: filterHeight + 30)
        }
    }
    
    private var backButton: some View {
        Button(action: exitFolder) {
            VStack(spacing: 8) {
                Circle()
                    .fill(Color(MOYAColors.uiElements).opacity(0.25))
                    .frame(width: 50, height: 50)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
                    .overlay(
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.white)
                    )
                
                Rectangle()
                    .fill(Color.clear)
                    .frame(width: 40, height: 4)
                    .cornerRadius(2)
            }
        }
        .frame(width: filterWidth, height: filterHeight + 30)
    }
    
    private var intensitySlider: some View {
        VStack {
            Slider(value: Binding(
                get: { filterIntensity },
                set: { newValue in
                    filterIntensity = newValue
                    onIntensityChanged?(newValue)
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
        .padding(.horizontal, 20)
    }
    
    private var closeButton: some View {
        HStack {
            Spacer()
            Button(action: {
                onCloseFilters?()
            }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.white)
                    .frame(width: 38, height: 38)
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
            .frame(width: 60, height: 60)
            Spacer()
        }
    }
    
    // MARK: - Actions
    private func resetSelection() {
        selectedIndex = 0
        internalSelectedIndex = 0
        selectedFolder = nil
        filterIntensity = 1.0
        onFilteredImage?(inputImage)
        onFilterSelected?(0, nil)
    }
    
    private func selectFilter(at index: Int) {
        selectedIndex = index
        internalSelectedIndex = index
        handleFilterTap(index: index)
    }
    
    private func selectFolderFilter(at index: Int) {
        internalSelectedIndex = index
        selectedIndex = 0
        handleFilterTap(index: index)
    }
    
    private func enterFolder(_ viewMode: ViewMode, scrollProxy: ScrollViewProxy) {
        currentView = viewMode
        internalSelectedIndex = 0
        selectedIndex = 0
        withAnimation {
            scrollProxy.scrollTo(1, anchor: UnitPoint.center)
        }
    }
    
    private func exitFolder() {
        currentView = .normal
        internalSelectedIndex = 0
    }
    
    private func handleFilterTap(index: Int) {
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
}

#if DEBUG
struct FiltersBarView_Previews: PreviewProvider {
    @State static var selectedIndex: Int = 0
    @State static var filterIntensity: CGFloat = 1.0

    static var previews: some View {
        let manager = FilterManager.shared
        let normalFilters = manager.normalFilters.map { $0.name }

        return FiltersBarView(
            filters: normalFilters,
            filterThumbnailNames: normalFilters.compactMap { manager.thumbnailName(for: $0) },
            selectedIndex: $selectedIndex,
            filterIntensity: $filterIntensity
        )
        .background(Color.black)
        .previewLayout(.sizeThatFits)
    }
}
#endif
