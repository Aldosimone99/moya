import SwiftUI
import UIKit

struct FiltersBarView: View {
    let filters: [String]
    let filterThumbnailNames: [String]
    @Binding var selectedIndex: Int
    var onFilterSelected: ((Int) -> Void)?
    
    @State private var dragOffset: CGFloat = 0.0
    @State private var isDragging: Bool = false
    @State private var lastDragValue: DragGesture.Value? = nil

    var body: some View {
        GeometryReader { geo in
            let screenCenter = geo.size.width / 2
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(filters.indices, id: \.self) { index in
                            GeometryReader { itemGeo in
                                let itemCenter = itemGeo.frame(in: .named("scroll")).midX
                                let distance = abs(itemCenter - screenCenter)
                                let maxDistance: CGFloat = 250
                                let scale = max(0.85, 1.25 - (distance / maxDistance) * 0.4)
                                let glowOpacity = max(0.0, 0.4 - (distance / maxDistance) * 0.4)

                                Button(action: {
                                    withAnimation(.spring(response: 0.5, dampingFraction: 0.8, blendDuration: 0.6)) {
                                        selectedIndex = index
                                        onFilterSelected?(index)
                                        proxy.scrollTo(index, anchor: .center)
                                        // Haptic feedback
                                        let generator = UIImpactFeedbackGenerator(style: .light)
                                        generator.impactOccurred()
                                    }
                                }) {
                                    VStack(spacing: 4) {
                                        Image(filterThumbnailNames[index])
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 80, height: 80)
                                            .padding(.horizontal, 4)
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
                    .padding(.horizontal, (geo.size.width / 2) - (80 / 2))
                    .mask(
                        LinearGradient(
                            gradient: Gradient(stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .black, location: 0.1),
                                .init(color: .black, location: 0.9),
                                .init(color: .clear, location: 1)
                            ]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                }
                .coordinateSpace(name: "scroll")
                .scrollBounceBehavior(.always)
                .simultaneousGesture(
                    DragGesture()
                        .onChanged { value in
                            dragOffset = value.translation.width
                            isDragging = true
                            lastDragValue = value
                        }
                        .onEnded { value in
                            isDragging = false
                            let velocity = (lastDragValue != nil) ? (value.translation.width - lastDragValue!.translation.width) / CGFloat(value.time.timeIntervalSince(lastDragValue!.time)) : 0
                            let velocityFactor = Int(velocity / 500)
                            let estimatedIndexChange = Int(-value.predictedEndTranslation.width / 70) + velocityFactor
                            var newIndex = selectedIndex + estimatedIndexChange
                            newIndex = min(max(newIndex, 0), filters.count - 1)
                            
                            withAnimation(.spring(response: 0.5, dampingFraction: 0.8, blendDuration: 0.6)) {
                                selectedIndex = newIndex
                                onFilterSelected?(newIndex)
                                proxy.scrollTo(newIndex, anchor: .center)
                                // Haptic feedback
                                let generator = UIImpactFeedbackGenerator(style: .light)
                                generator.impactOccurred()
                            }
                        }
                )
                .onAppear {
                    // Centrare il filtro selezionato iniziale
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        withAnimation(.spring(response: 0.5, dampingFraction: 0.8, blendDuration: 0.6)) {
                            proxy.scrollTo(selectedIndex, anchor: .center)
                        }
                    }
                }
            }
        }
    }
}
