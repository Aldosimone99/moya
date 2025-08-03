import SwiftUI
import UIKit

struct FilterIntensityBarView: View {
    @Binding var intensity: CGFloat
    let filterName: String
    let onIntensityChanged: (CGFloat) -> Void
    let onBack: () -> Void
    let onDragChanged: ((Bool) -> Void)?
    
    @State private var localIntensity: CGFloat = 0.0
    @State private var isDragging: Bool = false
    
    init(intensity: Binding<CGFloat>, filterName: String, onIntensityChanged: @escaping (CGFloat) -> Void, onBack: @escaping () -> Void, onDragChanged: ((Bool) -> Void)? = nil) {
        self._intensity = intensity
        self.filterName = filterName
        self.onIntensityChanged = onIntensityChanged
        self.onBack = onBack
        self.onDragChanged = onDragChanged
        self._localIntensity = State(initialValue: intensity.wrappedValue)
    }
    
    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                            // Scritta perfettamente centrata
                            HStack {
                                Spacer()
                                Text("Intensità".loc)
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundColor(.white)
                                Spacer()
                            }
                            
                            // Bottone back allineato a sinistra
                            HStack {
                                Button(action: onBack) {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 18, weight: .medium))
                                        .foregroundColor(.white)
                                        .padding(12)
                                        .background(
                                            Circle()
                                                .fill(Color(MOYAColors.uiElements).opacity(0.25))
                                        )
                                }
                                .frame(width: 44, height: 44)
                                .contentShape(Circle())
                                Spacer()
                            }
                            .offset(x: -16)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                        
                        // Slider senza applicazione filtro durante il movimento
                        // Schema di linee verticali interattive
                        GeometryReader { geometry in
                            let barCount = 20
                            let barWidth = geometry.size.width / CGFloat(barCount) * 0.8
                            let spacing = (geometry.size.width - (CGFloat(barCount) * barWidth)) / CGFloat(barCount - 1)
                            let selectedBar = Int(localIntensity * CGFloat(barCount - 1))
                            HStack(alignment: .bottom, spacing: spacing) {
                                ForEach(0..<barCount, id: \ .self) { i in
                                    Rectangle()
                                        .fill(i <= selectedBar ? Color.yellow : Color.white.opacity(0.2))
                                        .frame(width: barWidth, height: i <= selectedBar ? 40 : 24)
                                        .cornerRadius(2)
                                }
                            }
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        isDragging = true
                                        onDragChanged?(true)
                                        let x = min(max(0, value.location.x), geometry.size.width)
                                        let newIntensity = x / geometry.size.width
                                        localIntensity = newIntensity
                                        intensity = newIntensity
                                        onIntensityChanged(newIntensity)
                                    }
                                    .onEnded { _ in
                                        isDragging = false
                                        onDragChanged?(false)
                                    }
                            )
                        }
                        .frame(height: 50)
                        .padding(.top, 2)
                        
                        // Percentuale centrata sotto la barra
                        HStack {
                            Spacer()
                            Text("\(Int(localIntensity * 100))%")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.yellow)
                            Spacer()
                        }
                        .padding(.top, 2)
                        
                        // Etichette min/max
                        HStack {
                            Text("0%")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.7))
                            
                            Spacer()
                            
                            Text("100%")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.7))
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 4)
                    }
            .padding(.horizontal, 16)
            .frame(height: 120)
            .background(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
    }
}

#Preview {
    FilterIntensityBarView(
        intensity: .constant(0.75),
        filterName: "Kodak Portra 400",
        onIntensityChanged: { _ in },
        onBack: { },
        onDragChanged: { _ in }
    )
    .background(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
}
