import SwiftUI
import UIKit

struct FiltersBarView: View {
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
    @State private var activeFilterName: String? = nil

    enum ViewMode {
        case normal
        case sicilianMood
        case film
        case cinematic
        case expired
    }

    struct BarItem {
        let id: String
        let displayName: String
        let thumbnailName: String
        let filterName: String?
        let filterIndex: Int?
        let isFolder: Bool
        let folderType: ViewMode?
    }

    struct FolderItem {
        let id: String
        let displayName: String
        let thumbnailName: String
        let viewMode: ViewMode
    }

    private let folders: [FolderItem] = [
        FolderItem(id: "sicilianMoodFolder", displayName: "Sicilian Mood", thumbnailName: "sicilianmood", viewMode: .sicilianMood),
        FolderItem(id: "filmFolder", displayName: "Film", thumbnailName: "film", viewMode: .film),
        FolderItem(id: "cinematicFolder", displayName: "Cinematic", thumbnailName: "cinematic", viewMode: .cinematic),
        FolderItem(id: "expiredFolder", displayName: "Expired", thumbnailName: "expired", viewMode: .expired)
    ]

    private var barItems: [BarItem] {
        switch currentView {
        case .normal:
            var items: [BarItem] = [
                BarItem(
                    id: "normalReset",
                    displayName: "Normale",
                    thumbnailName: "normale",
                    filterName: nil,
                    filterIndex: 0,
                    isFolder: false,
                    folderType: nil
                )
            ]

            let baseFilters = manager.filters.enumerated().compactMap { index, filterName -> BarItem? in
                guard (1...7).contains(index) else { return nil }
                return BarItem(
                    id: filterName,
                    displayName: filterName,
                    thumbnailName: manager.thumbnailName(for: filterName),
                    filterName: filterName,
                    filterIndex: index,
                    isFolder: false,
                    folderType: nil
                )
            }

            items.append(contentsOf: baseFilters)
            items.append(contentsOf: folders.map { folder in
                BarItem(
                    id: folder.id,
                    displayName: folder.displayName,
                    thumbnailName: folder.thumbnailName,
                    filterName: nil,
                    filterIndex: nil,
                    isFolder: true,
                    folderType: folder.viewMode
                )
            })

            return items

        case .sicilianMood:
            return folderItems(
                for: .sicilianMood,
                matching: { $0.hasPrefix("Sicilian Mood") }
            )
        case .film:
            return folderItems(
                for: .film,
                matching: { $0.hasPrefix("Film") }
            )
        case .cinematic:
            return folderItems(
                for: .cinematic,
                matching: { $0.hasPrefix("Cinematic") }
            )
        case .expired:
            return folderItems(
                for: .expired,
                matching: { $0.hasPrefix("Expired") }
            )
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            let focusedItemID = focusedBarItemID(in: barItems)

            VStack(spacing: 6) {
                // Intestazione: filtro attivo (o "Filtri") e chiusura
                HStack(spacing: 12) {
                    Text(headerTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(activeFilterName == nil ? .white.opacity(0.7) : selectionAccent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    closeFiltersButton
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(barItems, id: \.id) { item in
                            CameraFilterThumbnailCardView(
                                filterName: item.displayName,
                                caption: cleanedDisplayName(for: item.displayName),
                                thumbnailName: item.thumbnailName,
                                isSelected: isItemSelected(item),
                                isFolder: item.isFolder,
                                isLocked: item.isFolder ? folderRequiresPremium(item.folderType) : false
                            )
                            .id(item.id)
                            .onTapGesture {
                                handleTap(on: item)
                            }
                            .accessibilityLabel(item.displayName)
                            .accessibilityAddTraits(isItemSelected(item) ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 10)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Color.black.opacity(0.28))
                    .background(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(.ultraThinMaterial)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .stroke(Color.white.opacity(0.12), lineWidth: 1)
                    )
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .onAppear {
                syncFromExternalSelection()
                scrollToFocusedItem(with: proxy, itemID: focusedItemID, animated: false)
            }
            .onChange(of: selectedIndex) { _ in
                syncFromExternalSelection()
            }
            .onChange(of: currentView) { _ in
                scrollToFocusedItem(with: proxy, itemID: focusedBarItemID(in: barItems), animated: true)
            }
            .onChange(of: activeFilterName) { _ in
                scrollToFocusedItem(with: proxy, itemID: focusedBarItemID(in: barItems), animated: true)
            }
        }
    }

    private var selectionAccent: Color { Color(red: 0.95, green: 0.78, blue: 0.28) }

    private var headerTitle: String {
        if let name = activeFilterName { return cleanedDisplayName(for: name) }
        return "Filtri".loc
    }

    private func folderItems(for folder: ViewMode, matching predicate: (String) -> Bool) -> [BarItem] {
        var items: [BarItem] = [
            BarItem(
                id: "backButton",
                displayName: "Indietro",
                thumbnailName: "arrow.left.circle.fill",
                filterName: nil,
                filterIndex: nil,
                isFolder: true,
                folderType: .normal
            )
        ]

        let filters = manager.filters.enumerated().compactMap { index, filterName -> BarItem? in
            guard predicate(filterName) else { return nil }
            return BarItem(
                id: filterName,
                displayName: filterName,
                thumbnailName: manager.thumbnailName(for: filterName),
                filterName: filterName,
                filterIndex: index,
                isFolder: false,
                folderType: nil
            )
        }

        items.append(contentsOf: filters)
        return items
    }

    private func isItemSelected(_ item: BarItem) -> Bool {
        if item.isFolder {
            guard item.id != "backButton" else { return false }
            return isFilterInFolder(item.folderType)
        }

        if let filterName = item.filterName {
            return activeFilterName == filterName
        }

        return activeFilterName == nil && item.filterIndex == 0
    }

    private func folderRequiresPremium(_ folderType: ViewMode?) -> Bool {
        guard let folderType else { return false }
        guard folderType != .normal else { return false }
        return false
    }

    private func isFilterInFolder(_ folderType: ViewMode?) -> Bool {
        guard let folderType, let activeFilterName else { return false }

        switch folderType {
        case .sicilianMood:
            return activeFilterName.hasPrefix("Sicilian Mood")
        case .film:
            return activeFilterName.hasPrefix("Film")
        case .cinematic:
            return activeFilterName.hasPrefix("Cinematic")
        case .expired:
            return activeFilterName.hasPrefix("Expired")
        case .normal:
            return false
        }
    }

    private func folderType(for filterName: String) -> ViewMode? {
        if filterName.hasPrefix("Sicilian Mood") {
            return .sicilianMood
        }
        if filterName.hasPrefix("Film") {
            return .film
        }
        if filterName.hasPrefix("Cinematic") {
            return .cinematic
        }
        if filterName.hasPrefix("Expired") {
            return .expired
        }
        return nil
    }

    private func focusedBarItemID(in items: [BarItem]) -> String? {
        if let activeFilterName,
           let selectedItem = items.first(where: { $0.filterName == activeFilterName }) {
            return selectedItem.id
        }

        if currentView == .normal,
           let activeFolder = items.first(where: { $0.isFolder && isFilterInFolder($0.folderType) }) {
            return activeFolder.id
        }

        if currentView != .normal {
            return "backButton"
        }

        return items.first?.id
    }

    private func scrollAnchor(for itemID: String?) -> UnitPoint {
        itemID == "backButton" ? .leading : .center
    }

    private func scrollToFocusedItem(with proxy: ScrollViewProxy, itemID: String?, animated: Bool) {
        guard let itemID else { return }

        DispatchQueue.main.async {
            let action = {
                proxy.scrollTo(itemID, anchor: scrollAnchor(for: itemID))
            }

            if animated {
                withAnimation(.easeInOut(duration: 0.26)) {
                    action()
                }
            } else {
                action()
            }
        }
    }

    private func handleTap(on item: BarItem) {
        if item.id == "backButton" {
            currentView = .normal
            return
        }

        if item.isFolder {
            if folderRequiresPremium(item.folderType) {
                onPremiumRequired?()
                return
            }

            if let folderType = item.folderType {
                currentView = folderType
            }
            return
        }

        if item.filterIndex == 0 || item.filterName == nil {
            resetToNormal(keepingCurrentView: false)
            return
        }

        guard let filterName = item.filterName else { return }

        if activeFilterName == filterName {
            resetToNormal(keepingCurrentView: true)
            return
        }

        applySelection(for: filterName, filterIndex: item.filterIndex)
    }

    private func applySelection(for filterName: String, filterIndex: Int?) {
        activeFilterName = filterName

        if let realIndex = filterIndex ?? manager.filterIndex(for: filterName) {
            selectedIndex = realIndex
            onFilterSelected?(realIndex, filterName)
        } else {
            onFilterSelected?(0, filterName)
        }

        if let inputImage {
            let filteredUIImage = manager.applyFilter(named: filterName, to: inputImage)
            onFilteredImage?(filteredUIImage)
        }
    }

    private func resetToNormal(keepingCurrentView: Bool) {
        activeFilterName = nil
        selectedIndex = 0
        filterIntensity = 1.0
        onIntensityChanged?(1.0)
        onFilteredImage?(inputImage)
        onFilterSelected?(0, nil)

        if !keepingCurrentView {
            currentView = .normal
        }
    }

    private func syncFromExternalSelection() {
        guard selectedIndex > 0,
              let externalFilter = manager.filterName(at: selectedIndex),
              manager.isFilterAvailable(externalFilter) else {
            if activeFilterName == nil { return }
            activeFilterName = nil
            currentView = .normal
            return
        }

        activeFilterName = externalFilter
        currentView = folderType(for: externalFilter) ?? .normal
    }

    private func cleanedDisplayName(for filterName: String) -> String {
        if filterName == "KodakGold200" {
            return "Gold 200"
        }
        if filterName == "KodakPortra400" {
            return "Portra 400"
        }
        if filterName == "KodakPortra800" {
            return "Portra 800"
        }
        if filterName == "CineStill800T" {
            return "CineStill 800T"
        }
        return filterName
    }

    private var closeFiltersButton: some View {
        Button(action: {
            onCloseFilters?()
        }) {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.white.opacity(0.12)))
                .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
        }
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityLabel("Chiudi".loc)
    }
}

private struct CameraFilterThumbnailCardView: View {
    let filterName: String
    let caption: String
    let thumbnailName: String
    let isSelected: Bool
    let isFolder: Bool
    let isLocked: Bool

    private var isUtilityButton: Bool {
        filterName == "Normale" || filterName == "Indietro"
    }

    private var selectionColor: Color {
        Color(red: 0.95, green: 0.78, blue: 0.28)
    }

    private var analogHighlightColor: Color {
        Color(red: 0.82, green: 0.61, blue: 0.33)
    }

    private var cardSize: CGSize {
        CGSize(width: 84, height: 68)
    }

    private var displayLabel: String {
        switch filterName {
        case "Normale": return "Normale".loc
        case "Indietro": return "Indietro".loc
        default: return caption
        }
    }

    private var cardOffset: CGFloat {
        isSelected && !isUtilityButton ? -5 : 0
    }

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                if isUtilityButton {
                    utilityButtonView
                } else {
                    mediaCardView
                }
            }

            Text(displayLabel)
                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                .foregroundColor(isSelected && !isUtilityButton ? selectionColor : .white.opacity(0.78))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: cardSize.width)
        }
        .frame(width: cardSize.width)
    }

    private var mediaCardView: some View {
        ZStack {
            Image(thumbnailName)
                .resizable()
                .aspectRatio(1.2, contentMode: .fill)
                .frame(width: cardSize.width, height: cardSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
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
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(cardBorderColor, lineWidth: isSelected ? 1.8 : 1.0)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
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
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.black.opacity(0.22))
                    .frame(width: cardSize.width, height: cardSize.height)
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
                .frame(width: cardSize.width, height: cardSize.height)
                .offset(y: cardOffset)
                .animation(.spring(response: 0.25, dampingFraction: 0.78), value: isSelected)
            }
        }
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
            .frame(width: 56, height: 56)
            .frame(height: cardSize.height)
            .overlay(
                Circle()
                    .stroke(
                        isSelected ? selectionColor.opacity(0.7) : Color(red: 0.76, green: 0.72, blue: 0.66).opacity(0.24),
                        lineWidth: 1.2
                    )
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

#if DEBUG
struct FiltersBarView_Previews: PreviewProvider {
    @State static var selectedIndex: Int = 0
    @State static var filterIntensity: CGFloat = 1.0

    static var previews: some View {
        FiltersBarView(
            filters: FilterManager.shared.filters,
            filterThumbnailNames: FilterManager.shared.filterThumbnailNames,
            selectedIndex: $selectedIndex,
            filterIntensity: $filterIntensity
        )
        .background(Color.black)
        .previewLayout(.sizeThatFits)
    }
}
#endif
