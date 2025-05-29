import SwiftUI
import UIKit

// MARK: - CameraFiltersBarView (specifica per CameraViewController)
struct CameraFiltersBarView: View {
    let filters: [String]
    let abbreviations: [String: String]
    let filterThumbnailNames: [String: String]
    @Binding var selectedIndex: Int
    let onFilterSelected: (Int) -> Void
    
    @State private var localSelectedIndex: Int
    
    init(filters: [String], abbreviations: [String: String], filterThumbnailNames: [String: String], 
         selectedIndex: Binding<Int>, onFilterSelected: @escaping (Int) -> Void) {
        self.filters = filters
        self.abbreviations = abbreviations
        self.filterThumbnailNames = filterThumbnailNames
        self._selectedIndex = selectedIndex
        self.onFilterSelected = onFilterSelected
        self._localSelectedIndex = State(initialValue: selectedIndex.wrappedValue)
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 20) {
                ForEach(0..<filters.count, id: \.self) { index in
                    CameraFilterItemView(
                        name: abbreviations[filters[index]] ?? filters[index],
                        imageName: filterThumbnailNames[filters[index]] ?? "placeholder",
                        isSelected: localSelectedIndex == index
                    )
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            localSelectedIndex = index
                            selectedIndex = index
                        }
                        onFilterSelected(index)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .frame(height: 100)
        .background(Color(MOYAColors.texture.withAlphaComponent(0.85)))
        .cornerRadius(15)
        .onChange(of: selectedIndex) { newValue in
            localSelectedIndex = newValue
        }
    }
}

// MARK: - CameraFilterItemView (specifica per CameraViewController)
struct CameraFilterItemView: View {
    let name: String
    let imageName: String
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 4) {
            let image = UIImage(named: imageName) ?? UIImage(named: "placeholder") ?? UIImage()
            
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? Color(MOYAColors.uiElements) : Color.clear, lineWidth: 3)
                )

            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isSelected ? Color(MOYAColors.uiElements) : Color(MOYAColors.mainText))
                .fixedSize(horizontal: true, vertical: false)

            Circle()
                .fill(Color(MOYAColors.uiElements))
                .frame(width: 6, height: 6)
                .opacity(isSelected ? 1 : 0)
        }
    }
}
