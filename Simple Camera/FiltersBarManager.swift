import SwiftUI

func createFiltersBarView(filters: [String], filterThumbnailNames: [String], selectedIndex: Binding<Int>, onFilterSelected: ((Int) -> Void)? = nil) -> some View {
    FiltersBarView(filters: filters, filterThumbnailNames: filterThumbnailNames, selectedIndex: selectedIndex, onFilterSelected: onFilterSelected)
}