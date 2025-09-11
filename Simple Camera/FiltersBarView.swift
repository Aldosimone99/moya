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
    var onPremiumRequired: (() -> Void)?
    
    @State private var currentView: ViewMode = .normal
    @State private var internalSelectedIndex: Int = 0
    @State private var selectedFolder: ViewMode? = nil
    @State private var showIntensitySlider: Bool = false
    
    // MARK: - View Modes & Folders
    enum ViewMode {
        case normal, cinematic, expired, analogSunlight, sicilianMood, film
    }
    
    struct FolderItem {
        let id: String
        let displayName: String
        let thumbnailName: String
        let viewMode: ViewMode
    }
    
    let folders: [FolderItem] = [
        FolderItem(id: "sicilianMoodFolder", displayName: "Sicilian Mood", thumbnailName: "sicilianmood", viewMode: .sicilianMood),
        FolderItem(id: "filmFolder", displayName: "Film", thumbnailName: "film", viewMode: .film),
        FolderItem(id: "analogsunlightFolder", displayName: "Analog Sunlight", thumbnailName: "analogsunlight", viewMode: .analogSunlight),
        FolderItem(id: "cinematicFolder", displayName: "Cinematic", thumbnailName: "cinematic", viewMode: .cinematic),
        FolderItem(id: "expiredFolder", displayName: "Expired", thumbnailName: "expired", viewMode: .expired)
    ]
    
    // MARK: - Layout Constants
    private var filterWidth: CGFloat {
        return UIScreen.main.bounds.width >= 428 ? 95 : 78  // Pro Max ridotte (≥428pt per includere tutti i Max)
    }
    
    private var filterHeight: CGFloat {
        return UIScreen.main.bounds.width >= 428 ? 80 : 65  // Pro Max ridotte (≥428pt per includere tutti i Max)
    }
    
    private var filterSpacing: CGFloat {
        return UIScreen.main.bounds.width >= 428 ? 14 : 10  // Pro Max più spazio (≥428pt per includere tutti i Max)
    }
    
    private var horizontalPadding: CGFloat {
        return UIScreen.main.bounds.width >= 428 ? 18 : 12  // Pro Max più padding (≥428pt per includere tutti i Max)
    }
    
    private var verticalPadding: CGFloat {
        if UIScreen.main.bounds.width <= 375 {
            return 10  // iPhone SE molto più compatto
        }
        return UIScreen.main.bounds.width >= 428 ? 18 : 15  // Pro Max più padding (≥428pt per includere tutti i Max)
    }
    
    // MARK: - Helper Functions
    private func getVerticalOffset() -> CGFloat {
        let w = UIScreen.main.bounds.width

        if w <= 375 { // iPhone SE molto in alto
            return -50
        } else if Int(w.rounded()) == 390 { // iPhone 16e: alza di poco
            return 5
        } else if Int(w.rounded()) == 393 { // iPhone 16
            return 0
        } else {
            return 20 // altri dispositivi
        }
    }
    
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
        case .film:
            return allFilters.enumerated().compactMap { idx, name in
                if name.hasPrefix("Film") {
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
        VStack(spacing: UIScreen.main.bounds.width <= 375 ? 4 : 8) { // iPhone SE spacing ridotto
            // Barra filtri principale
            filtersScrollView
            
            // Barra intensità (solo se c'è un filtro selezionato)
            if internalSelectedIndex > 0 {
                intensitySlider
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.9).combined(with: .opacity).combined(with: .move(edge: .bottom)),
                        removal: .scale(scale: 0.9).combined(with: .opacity).combined(with: .move(edge: .bottom))
                    ))
                    .animation(.spring(response: 0.4, dampingFraction: 0.8, blendDuration: 0), value: internalSelectedIndex > 0)
            }
            
            // Bottone chiudi sempre in basso
            closeButton
        }
        .padding(.bottom, UIScreen.main.bounds.width <= 375 ? 8 : 15) // iPhone SE padding ridotto
        .background(Color.black.edgesIgnoringSafeArea(.all))
        .offset(y: getVerticalOffset()) // Offset dinamico basato sul dispositivo
        .animation(.spring(response: 0.4, dampingFraction: 0.8, blendDuration: 0), value: internalSelectedIndex > 0)
    }
    
    // MARK: - Views
    private var filtersScrollView: some View {
        return ScrollViewReader { scrollProxy in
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
                            .id(0)
                        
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
        let circleSize: CGFloat = UIScreen.main.bounds.width >= 428 ? 72 : 48  // Pro Max più grande (≥428pt per includere tutti i Max)
        let iconSize: CGFloat = UIScreen.main.bounds.width >= 428 ? 20 : 13    // Pro Max più grande (≥428pt per includere tutti i Max)
        let spacing: CGFloat = UIScreen.main.bounds.width <= 375 ? 4 : 6 // iPhone SE spacing ridotto
        
        return Button(action: resetSelection) {
            VStack(spacing: spacing) {
                Circle()
                    .fill(Color(MOYAColors.uiElements).opacity(0.25))
                    .frame(width: circleSize, height: circleSize)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
                    .overlay(
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: iconSize, weight: .medium))
                            .foregroundColor(.white)
                    )
                
                Rectangle()
                    .fill(Color.clear)
                    .frame(width: 35, height: 3) // Manteniamo compatto
                    .cornerRadius(1.5)
            }
        }
        .frame(width: filterWidth, height: filterHeight + 25) // Segue le nuove dimensioni
    }
    
    private var normalFilters: some View {
        return ForEach(Array(currentFilters.enumerated()), id: \.offset) { index, item in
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
        return ForEach(Array(currentFilters.enumerated()), id: \.offset) { index, item in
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
        let cornerRadius: CGFloat = UIScreen.main.bounds.width >= 428 ? 12 : 8  // Pro Max più grande (≥428pt per includere tutti i Max)
        let spacing: CGFloat = UIScreen.main.bounds.width <= 375 ? 4 : 6 // iPhone SE spacing ridotto
        
        return Button(action: action) {
            VStack(spacing: spacing) {
                Image(thumbnailName)
                    .resizable()
                    .aspectRatio(1.2, contentMode: .fill)
                    .frame(width: filterWidth, height: filterHeight)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                
                Rectangle()
                    .fill(isSelected ? Color.yellow : Color.clear)
                    .frame(width: 35, height: 3) // Ridotta dimensione indicatore
                    .cornerRadius(1.5)
            }
        }
        .frame(width: filterWidth, height: filterHeight + 25) // Ridotto
    }
    
    private var divider: some View {
        let dividerWidth: CGFloat = UIScreen.main.bounds.width >= 428 ? 8 : 6  // ≥428pt per includere tutti i Max
        let dividerSpacing: CGFloat = UIScreen.main.bounds.width >= 428 ? 12 : 10  // ≥428pt per includere tutti i Max
        
        return RoundedRectangle(cornerRadius: 3)
            .fill(Color.yellow)
            .frame(width: dividerWidth, height: filterHeight) // Allineato esattamente con altezza immagini filtri
            .padding(.horizontal, dividerSpacing)
            .offset(y: -4) // Spostato verso l'alto per allineamento perfetto
    }
    
    private func folderButtons(scrollProxy: ScrollViewProxy) -> some View {
        let cornerRadius: CGFloat = UIScreen.main.bounds.width >= 428 ? 12 : 8  // Pro Max più grande (≥428pt per includere tutti i Max)
        
        return ForEach(folders, id: \.id) { folder in
            let isSelected = (selectedFolder == folder.viewMode)
            let isLocked = !UserDefaults.standard.bool(forKey: "isPremiumUser") // Cartella bloccata se non premium
            
            Button(action: {
                enterFolder(folder.viewMode, scrollProxy: scrollProxy)
            }) {
                VStack(spacing: 6) { // Ridotto spacing
                    ZStack {
                        Image(folder.thumbnailName)
                            .resizable()
                            .aspectRatio(1.2, contentMode: .fill)
                            .frame(width: filterWidth, height: filterHeight)
                            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                            .saturation(isLocked ? 0.3 : 1.0) // Desatura l'immagine se bloccata
                            .brightness(isLocked ? -0.4 : 0.0) // Scurisci l'immagine se bloccata
                        
                        // Overlay per cartelle bloccate
                        if isLocked {
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .fill(Color.black.opacity(0.2))
                                .frame(width: filterWidth, height: filterHeight)
                                .overlay(
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 20, weight: .medium))
                                        .foregroundColor(.white)
                                        .shadow(color: .black.opacity(0.5), radius: 1, x: 0, y: 1)
                                )
                        }
                    }
                    
                    Rectangle()
                        .fill(isSelected ? Color.yellow : Color.clear)
                        .frame(width: 35, height: 3) // Ridotta dimensione indicatore
                        .cornerRadius(1.5)
                }
            }
            .frame(width: filterWidth, height: filterHeight + 25) // Ridotto
        }
    }
    
    private var backButton: some View {
        let circleSize: CGFloat = UIScreen.main.bounds.width >= 428 ? 72 : 48  // Pro Max più grande (≥428pt per includere tutti i Max)
        let iconSize: CGFloat = UIScreen.main.bounds.width >= 428 ? 20 : 13    // Pro Max più grande (≥428pt per includere tutti i Max)
        let spacing: CGFloat = UIScreen.main.bounds.width <= 375 ? 4 : 6 // iPhone SE spacing ridotto
        
        return Button(action: { goBackToFolders() }) {
            VStack(spacing: spacing) {
                Circle()
                    .fill(Color(MOYAColors.uiElements).opacity(0.25))
                    .frame(width: circleSize, height: circleSize)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
                    .overlay(
                        Image(systemName: "arrow.left")
                            .font(.system(size: iconSize, weight: .medium))
                            .foregroundColor(.white)
                    )
                
                Rectangle()
                    .fill(Color.clear)
                    .frame(width: 35, height: 3) // Manteniamo compatto
                    .cornerRadius(1.5)
            }
        }
        .frame(width: filterWidth, height: filterHeight + 25) // Segue le nuove dimensioni
    }
    
    private var intensitySlider: some View {
        let verticalPadding: CGFloat = UIScreen.main.bounds.width <= 375 ? 5 : 8
        let horizontalPadding: CGFloat = UIScreen.main.bounds.width <= 375 ? 16 : 20
        
        return VStack {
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
        .padding(.horizontal, horizontalPadding)
        .padding(.vertical, verticalPadding)
        .background(
            Color(UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 0.6))
        )
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
        .padding(.horizontal, horizontalPadding)
    }
    
    private var closeButton: some View {
        let buttonSize: CGFloat = UIScreen.main.bounds.width >= 428 ? 56 : 38   // Pro Max più grande (≥428pt per includere tutti i Max)
        let iconSize: CGFloat = UIScreen.main.bounds.width >= 428 ? 24 : 16     // Pro Max più grande (≥428pt per includere tutti i Max)
        let frameSize: CGFloat = UIScreen.main.bounds.width >= 428 ? 80 : 60    // Pro Max più grande (≥428pt per includere tutti i Max)
        
        return HStack {
            Spacer()
            Button(action: {
                onCloseFilters?()
            }) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: iconSize))
                    .foregroundColor(.white)
                    .frame(width: buttonSize, height: buttonSize)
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
            .frame(width: frameSize, height: frameSize)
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
        // Controlla se l'utente è premium prima di aprire la cartella
        let isPremium = UserDefaults.standard.bool(forKey: "isPremiumUser")
        
        if !isPremium {
            // Mostra popup premium
            onPremiumRequired?()
            return
        }
        
        currentView = viewMode
        internalSelectedIndex = 0
        selectedIndex = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            withAnimation(.easeInOut(duration: 0.3)) {
                scrollProxy.scrollTo(0, anchor: .leading)
            }
        }
    }
    
    private func exitFolder() {
        currentView = .normal
        internalSelectedIndex = 0
    }
    
    private func goBackToFolders() {
        currentView = .normal
        internalSelectedIndex = 0
        selectedIndex = 0
        selectedFolder = nil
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
