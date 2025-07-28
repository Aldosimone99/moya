import SwiftUI

func createFiltersBarView(
    filters: [String],
    filterThumbnailNames: [String],
    selectedIndex: Binding<Int>,
    filterIntensity: Binding<CGFloat>,
    onFilterSelected: ((Int, String?) -> Void)? = nil,
    onIntensityChanged: ((CGFloat) -> Void)? = nil,
    onCloseFilters: (() -> Void)? = nil
) -> some View {
    FiltersBarView(
        filters: filters,
        filterThumbnailNames: filterThumbnailNames,
        selectedIndex: selectedIndex,
        filterIntensity: filterIntensity,
        onFilterSelected: onFilterSelected,
        onIntensityChanged: onIntensityChanged,
        onCloseFilters: onCloseFilters
    )
}