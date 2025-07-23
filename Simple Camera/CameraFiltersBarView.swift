// Helper per rilevare se il dispositivo è un iPhone Max (es: 14 Pro Max, 15 Pro Max, ecc.)
extension UIDevice {
    static var isMaxDevice: Bool {
        let maxModels = ["iPhone14,3", "iPhone14,4", "iPhone15,2", "iPhone15,3", "iPhone16,2", "iPhone16,3"]
        let model = UIDevice.current.modelIdentifier
        return maxModels.contains(where: { model.contains($0) })
    }
    // Recupera l'identificatore del modello (es: iPhone15,3)
    var modelIdentifier: String {
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafePointer(to: &systemInfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(validatingUTF8: $0) ?? ""
            }
        }
    }
}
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
        // Forza dimensioni minime su tutti i device per test visivo
        // Dimensioni compatte solo su dispositivi non Max
        let isMax = UIDevice.isMaxDevice
    let imageW: CGFloat = isMax ? 54 : 6
    let imageH: CGFloat = isMax ? 30 : 2
    let itemW: CGFloat = isMax ? 44 : 4
    let fontSize: CGFloat = isMax ? 12 : 1.5
    let dotSize: CGFloat = isMax ? 4 : 0.3
    let barH: CGFloat = isMax ? 32 : 2
    let spacing: CGFloat = isMax ? 8 : 0.05
    let padding: CGFloat = isMax ? 8 : 0.05
    let frameH: CGFloat = isMax ? 28 : 2
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ZStack {
                    Color.black.ignoresSafeArea(.all)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: spacing) {
                            ForEach(0..<filters.count, id: \.self) { index in
                                CameraFilterItemView(
                                    name: abbreviations[filters[index]] ?? filters[index],
                                    imageName: filterThumbnailNames[filters[index]] ?? "placeholder",
                                    isSelected: localSelectedIndex == index,
                                    imageWidth: imageW,
                                    imageHeight: imageH,
                                    itemWidth: itemW,
                                    fontSize: fontSize,
                                    dotSize: dotSize
                                )
                                .id(index)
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
                        .padding(.horizontal, 1)
                        .background(Color.black)
                    }
                    .frame(height: 12)
                    .background(Color.black)
                }
                .onAppear {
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
        .frame(height: barH)
        .background(Color.black)
        .clipped()
    }
}

// MARK: - CameraFilterItemView (specifica per CameraViewController)
struct CameraFilterItemView: View {
    let name: String
    let imageName: String
    let isSelected: Bool
    var imageWidth: CGFloat = 100
    var imageHeight: CGFloat = 68
    var itemWidth: CGFloat = 95
    var fontSize: CGFloat = 13
    var dotSize: CGFloat = 6

    var body: some View {
        VStack(spacing: 4) {
            let image = UIImage(named: imageName) ?? UIImage(named: "placeholder") ?? UIImage()

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: imageWidth, height: imageHeight)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? Color(MOYAColors.uiElements) : Color.clear, lineWidth: 2)
                )
                .opacity(isSelected ? 1.0 : 0.35)

            Text(name)
                .font(.system(size: fontSize, weight: .medium))
                .foregroundColor(isSelected ? Color(MOYAColors.uiElements) : Color.white)
                .fixedSize(horizontal: true, vertical: false)

            Circle()
                .fill(Color(MOYAColors.uiElements))
                .frame(width: dotSize, height: dotSize)
                .opacity(isSelected ? 1 : 0)
        }
        .frame(width: itemWidth)
    }
}
