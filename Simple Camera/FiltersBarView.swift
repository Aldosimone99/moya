import SwiftUI
import UIKit

struct FiltersBarView: View {
    let filters: [String]
    let filterThumbnailNames: [String]
    @Binding var selectedIndex: Int
    var onFilterSelected: ((Int) -> Void)?
    
    @State private var dragOffset: CGFloat = 0.0
    @State private var isDragging: Bool = false

    var body: some View {
        GeometryReader { geo in
            let screenCenter = geo.size.width / 2
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(filters.indices, id: \.self) { index in
                            GeometryReader { itemGeo in
                                let itemCenter = itemGeo.frame(in: .global).midX
                                let distance = abs(itemCenter - screenCenter)
                                let maxDistance: CGFloat = 150
                                let scale = max(0.9, 1.1 - (distance / maxDistance) * 0.2)
                                let glowOpacity = max(0.0, 0.5 - (distance / maxDistance) * 0.5)

                                Button(action: {
                                    withAnimation(.easeInOut) {
                                        selectedIndex = index
                                        onFilterSelected?(index)
                                        proxy.scrollTo(index, anchor: .center)
                                        // Haptic feedback
                                        let generator = UIImpactFeedbackGenerator(style: .light)
                                        generator.impactOccurred()
                                    }
                                }) {
                                    VStack {
                                        Image(filterThumbnailNames[index])
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                            .frame(height: 70) // Altezza 70 come nella reference
                                            .padding(.horizontal, 8) // Spaziatura tra le icone
                                            .shadow(color: Color.yellow.opacity(glowOpacity), radius: selectedIndex == index ? 10 : 0)
                                    }
                                    .scaleEffect(scale)
                                    .id(index)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            .frame(width: 80, height: 100)
                        }
                    }
                    .padding(.horizontal)
                    .simultaneousGesture(
                        DragGesture()
                            .onChanged { value in
                                dragOffset = value.translation.width
                                isDragging = true
                            }
                            .onEnded { value in
                                isDragging = false
                                let estimatedIndexChange = Int(-value.predictedEndTranslation.width / 70)
                                var newIndex = selectedIndex + estimatedIndexChange
                                newIndex = min(max(newIndex, 0), filters.count - 1)
                                
                                withAnimation(.easeOut) {
                                    selectedIndex = newIndex
                                    onFilterSelected?(newIndex)
                                    proxy.scrollTo(newIndex, anchor: .center)
                                    // Haptic feedback
                                    let generator = UIImpactFeedbackGenerator(style: .light)
                                    generator.impactOccurred()
                                }
                            }
                    )
                }
                .onAppear {
                    // Centrare il filtro selezionato iniziale
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        proxy.scrollTo(selectedIndex, anchor: .center)
                    }
                }
            }
        }
    }
}
