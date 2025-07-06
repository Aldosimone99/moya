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
        // Se esiste "Normale" lo usiamo come valore iniziale centrato
        let defaultIndex = filters.firstIndex(of: "Normale") ?? selectedIndex.wrappedValue
        self._localSelectedIndex = State(initialValue: defaultIndex)
    }

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ZStack {
                    // SFONDO NERO OLED per eliminare completamente le linee bianche
                    Color.black
                        .ignoresSafeArea(.all)
                    
                    // —— Horizontal picker —— //
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 20) {
                            ForEach(0..<filters.count, id: \.self) { index in
                                CameraFilterItemView(
                                    name: abbreviations[filters[index]] ?? filters[index],
                                    imageName: filterThumbnailNames[filters[index]] ?? "placeholder",
                                    isSelected: localSelectedIndex == index
                                )
                                .id(index) // <‑‑ for scrollTo
                                .onTapGesture {
                                    withAnimation(.easeInOut(duration: 0.25)) {
                                        localSelectedIndex = index
                                        selectedIndex = index
                                        proxy.scrollTo(index, anchor: .center)
                                    }
                                    onFilterSelected(index)
                                    let gen = UIImpactFeedbackGenerator(style: .light)
                                    gen.impactOccurred()
                                }
                            }
                        }
                        .padding(.horizontal, 40) // extra padding so first/last can center
                        .background(Color.black) // NERO OLED esplicito per HStack
                    }
                    .frame(height: 100)
                    .background(Color.black) // NERO OLED esplicito per ScrollView
                }
                .onAppear {
                    // Snap initial selection to center (after layout pass)
                    DispatchQueue.main.async {
                        proxy.scrollTo(localSelectedIndex, anchor: .center)
                    }
                }
                .onChange(of: selectedIndex) { idx in
                    localSelectedIndex = idx
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo(idx, anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(height: 120) // Aumentato da 100 a 120
        .background(Color.black)   // NERO OLED per eliminare linee bianche
        .clipped() // AGGIUNTO: evita overflow e linee bianche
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
                .frame(width: 100, height: 68) // CAMBIATO: da 105x68 a 100x68
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? Color(MOYAColors.uiElements) : Color.clear, lineWidth: 2)
                )
                .opacity(isSelected ? 1.0 : 0.35)

            Text(name)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(isSelected ? Color(MOYAColors.uiElements) : Color.white)
                .fixedSize(horizontal: true, vertical: false)

            Circle()
                .fill(Color(MOYAColors.uiElements))
                .frame(width: 6, height: 6)
                .opacity(isSelected ? 1 : 0)
        }
        .frame(width: 95) // CAMBIATO: da 105 a 100
    }
}
