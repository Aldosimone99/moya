// ...existing code...
// enum ViewMode e @State sono ora dichiarati solo dentro la struct FiltersBarView
import SwiftUI
import UIKit
import CoreImage

struct FiltersBarView: View {
    // Device check
    private var isMax: Bool { UIDevice.isMaxDevice }
    
    // MARK: - Dynamic Layout Properties
    /// Determina il device type per ottimizzazioni specifiche
    private var deviceType: DeviceType {
        let screenHeight = UIScreen.main.bounds.height
        let screenWidth = UIScreen.main.bounds.width
        
        if screenHeight <= 667 { // iPhone 8, SE
            return .compact
        } else if screenHeight <= 736 { // iPhone 8 Plus
            return .regular
        } else if screenHeight <= 812 { // iPhone 11, 12 mini, 13 mini
            return .large
        } else if screenWidth >= 430 { // iPhone Pro Max, iPhone 16 Plus, iPhone 16 Pro Max
            return .max
        } else { // iPhone 11, 12, 13, 14, 15 Pro, iPhone 16, iPhone 16 Pro
            return .proLarge
        }
    }
    
    private enum DeviceType {
        case compact    // iPhone 8, SE (height ≤ 667)
        case regular    // iPhone 8 Plus (height ≤ 736)
        case large      // iPhone 11, 12 mini, 13 mini (height ≤ 812)
        case proLarge   // iPhone 12, 13, 14, 15 Pro (height > 812, width < 430)
        case max        // iPhone Pro Max (width ≥ 430)
    }
    
    // Dimensioni adattive per filtri
    private var filterImageSize: CGSize {
        switch deviceType {
        case .compact:
            return CGSize(width: 66, height: 55)
        case .regular:
            return CGSize(width: 74, height: 62)
        case .large:
            return CGSize(width: 82, height: 68)
        case .proLarge:
            return CGSize(width: 86, height: 72)
        case .max:
            return CGSize(width: 90, height: 75)
        }
    }
    
    // Corner radius adattivo
    private var filterCornerRadius: CGFloat {
        switch deviceType {
        case .compact: return 8
        case .regular: return 9
        case .large: return 10
        case .proLarge: return 11
        case .max: return 12
        }
    }
    
    // Spaziatura tra filtri
    private var filterSpacing: CGFloat {
        switch deviceType {
        case .compact: 
            return 8
        case .regular: 
            return 10
        case .large: 
            return 12
        case .proLarge: 
            return 13
        case .max: 
            return 14
        }
    }
    
    // Altezza del container dei filtri
    private var filterContainerHeight: CGFloat {
        switch deviceType {
        case .compact:
            return 85
        case .regular:
            return 95
        case .large:
            return 100
        case .proLarge:
            return 105
        case .max:
            return 110
        }
    }
    
    // Dimensioni per i bottoni circolari (remove, back)
    private var circleButtonSize: CGFloat {
        switch deviceType {
        case .compact: 
            return 42
        case .regular: 
            return 46
        case .large: 
            return 50
        case .proLarge: 
            return 52
        case .max: 
            return 54
        }
    }
    
    // Padding orizzontale
    private var horizontalPadding: CGFloat {
        switch deviceType {
        case .compact: 
            return 10
        case .regular: 
            return 12
        case .large: 
            return 14
        case .proLarge: 
            return 16
        case .max: 
            return 18
        }
    }
    
    // Offset per filtri selezionati
    private var selectedFilterOffset: CGFloat {
        switch deviceType {
        case .compact: return -4
        case .regular: return -4.5
        case .large: return -5
        case .proLarge: return -5.5
        case .max: return -6
        }
    }
    
    // Offset generale per allineare l'area di touch con le icone
    private var generalFilterOffset: CGFloat {
        switch deviceType {
        case .compact: return -15
        case .regular: return -18
        case .large: return -20
        case .proLarge: return 25 // Positivo per iPhone 16 - sposta l'area di touch verso il basso
        case .max: return -10
        }
    }
    
    // Offset verticale per l'intera barra
    private var barVerticalOffset: CGFloat {
        // Se la barra intensità è visibile, riduci l'offset per far entrare tutto
        let intensityBarVisible = internalSelectedIndex > 0
        
        switch deviceType {
        case .compact: 
            return intensityBarVisible ? -25 : -40
        case .regular: 
            return intensityBarVisible ? -28 : -43
        case .large: 
            return intensityBarVisible ? -30 : -45
        case .proLarge: 
            return intensityBarVisible ? -25 : -35 // Aumentati per iPhone 16
        case .max: 
            return intensityBarVisible ? -15 : -25 // Mantieni come prima per Max
        }
    }
    
    // Offset specifico per il bottone X
    private var closeButtonOffset: CGFloat {
        let intensityBarVisible = internalSelectedIndex > 0
        
        switch deviceType {
        case .compact: 
            return intensityBarVisible ? -25 : -30
        case .regular: 
            return intensityBarVisible ? -28 : -35
        case .large: 
            return intensityBarVisible ? -30 : -38
        case .proLarge: 
            return intensityBarVisible ? -23 : -27 // Aumentati per iPhone 16
        case .max: 
            return intensityBarVisible ? -12 : -20 // Mantieni come prima per Max
        }
    }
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
            VStack(spacing: deviceType == .compact ? 8 : 10) {
                // Barra filtri principale
                buildFiltersScrollView()
                    .onAppear {
                        debugDeviceInfo()
                    }
                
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
                        .padding(.horizontal, horizontalPadding)
                        .padding(.vertical, deviceType == .compact ? 4 : 6)
                        .background(
                            Color(UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 0.6))
                        )
                        .cornerRadius(deviceType == .compact ? 10 : 12)
                        .overlay(
                            RoundedRectangle(cornerRadius: deviceType == .compact ? 10 : 12)
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                        .padding(.horizontal, horizontalPadding * 0.8)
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
                            .font(.system(size: deviceType == .compact ? 14 : (deviceType == .max ? 18 : 16)))
                            .foregroundColor(.white)
                            .frame(
                                width: deviceType == .compact ? 32 : (deviceType == .max ? 42 : 38), 
                                height: deviceType == .compact ? 32 : (deviceType == .max ? 42 : 38)
                            )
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
                    .frame(
                        width: deviceType == .compact ? 50 : (deviceType == .max ? 70 : 60), 
                        height: deviceType == .compact ? 50 : (deviceType == .max ? 70 : 60)
                    )
                    .contentShape(Rectangle())
                    .offset(y: closeButtonOffset)
                    Spacer()
                }
                .padding(.top, 3)
            }
        }
        .offset(y: barVerticalOffset)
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
                HStack(alignment: .bottom, spacing: filterSpacing) {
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
                                        .frame(width: circleButtonSize, height: circleButtonSize)
                                        .overlay(
                                            Circle()
                                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                                        )
                                        .overlay(
                                            Image(systemName: "arrow.uturn.backward")
                                                .font(.system(size: circleButtonSize * 0.28, weight: .medium))
                                                .foregroundColor(.white)
                                        )
                                        .offset(y: 2)
                                }
                                Rectangle()
                                    .fill(Color.clear)
                                    .frame(width: 40, height: 4)
                                    .cornerRadius(2)
                            }
                        }
                        .frame(width: filterImageSize.width, height: filterContainerHeight)
                        .padding(.vertical, 20)
                        .contentShape(Rectangle())
                        .offset(y: generalFilterOffset)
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
                                        .frame(width: filterImageSize.width, height: filterImageSize.height)
                                        .clipShape(RoundedRectangle(cornerRadius: filterCornerRadius))
                                        .scaleEffect(1.0)
                                    Rectangle()
                                        .fill(isSelected ? Color.yellow : Color.clear)
                                        .frame(width: 40, height: 4)
                                        .cornerRadius(2)
                                }
                            }
                            .frame(width: filterImageSize.width, height: filterContainerHeight)
                            .padding(.vertical, 20)
                            .contentShape(Rectangle())
                            .offset(y: generalFilterOffset + (isSelected ? selectedFilterOffset : 0.0))
                            .background(Color.black)
                        }
                        // --- DIVIDER E CARTELLE ---
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color.yellow)
                            .frame(width: 6, height: filterImageSize.height)
                            .offset(y: -(filterContainerHeight - filterImageSize.height) / 2 - 8)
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
                                        .frame(width: filterImageSize.width, height: filterImageSize.height)
                                        .clipShape(RoundedRectangle(cornerRadius: filterCornerRadius))
                                    Rectangle()
                                        .fill(isSelected ? Color.yellow : Color.clear)
                                        .frame(width: 40, height: 4)
                                        .cornerRadius(2)
                                }
                            }
                            .frame(width: filterImageSize.width, height: filterContainerHeight)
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
                                        .frame(width: circleButtonSize, height: circleButtonSize)
                                        .overlay(
                                            Circle()
                                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                                        )
                                        .overlay(
                                            Image(systemName: "chevron.left")
                                                .font(.system(size: circleButtonSize * 0.28, weight: .medium))
                                                .foregroundColor(.white)
                                        )
                                        .offset(y: 2)
                                }
                                Rectangle()
                                    .fill(Color.clear)
                                    .frame(width: 40, height: 4)
                                    .cornerRadius(2)
                            }
                        }
                        .frame(width: filterImageSize.width, height: filterContainerHeight)
                        .padding(.vertical, 20)
                        .contentShape(Rectangle())
                        .offset(y: generalFilterOffset)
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
                                        .frame(width: filterImageSize.width, height: filterImageSize.height)
                                        .clipShape(RoundedRectangle(cornerRadius: filterCornerRadius))
                                        .scaleEffect(1.0)
                                    Rectangle()
                                        .fill(isSelected ? Color.yellow : Color.clear)
                                        .frame(width: 40, height: 4)
                                        .cornerRadius(2)
                                }
                            }
                            .frame(width: filterImageSize.width, height: filterContainerHeight)
                            .padding(.vertical, 20)
                            .contentShape(Rectangle())
                            .offset(y: generalFilterOffset + (isSelected ? selectedFilterOffset : 0.0))
                            .background(Color.black)
                        }
                    }
                }
                .padding(.vertical, 10)
                .padding(.horizontal, horizontalPadding)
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
    
    // MARK: - Debug Helper
    private func debugDeviceInfo() {
        #if DEBUG
        let screenHeight = UIScreen.main.bounds.height
        let screenWidth = UIScreen.main.bounds.width
        let intensityBarVisible = internalSelectedIndex > 0
        
        print("🔧 FiltersBarView Debug:")
        print("   Screen: \(screenWidth)×\(screenHeight)")
        print("   Device Type: \(deviceType)")
        print("   Intensity Bar Visible: \(intensityBarVisible)")
        print("   Filter Size: \(filterImageSize) (constant)")
        print("   Container Height: \(filterContainerHeight) (constant)")
        print("   Spacing: \(filterSpacing) (constant)")
        print("   Padding: \(horizontalPadding) (constant)")
        print("   Vertical Offset: \(barVerticalOffset)")
        print("   Close Button Offset: \(closeButtonOffset)")
        
        // Controllo specifico per iPhone 16 serie
        if screenHeight >= 852 && screenWidth >= 393 {
            print("   📱 Detected iPhone 16 series or similar large device")
            print("   🔧 Using constant filter sizes with dynamic positioning")
        }
        #endif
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
