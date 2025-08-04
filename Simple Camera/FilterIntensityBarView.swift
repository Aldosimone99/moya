import SwiftUI
import UIKit
import Foundation

struct FilterIntensityBarView: View {
    @Binding var intensity: CGFloat
    let filterName: String
    let onIntensityChanged: (CGFloat) -> Void
    let onBack: () -> Void
    let onDragChanged: ((Bool) -> Void)?
    
    @State private var localIntensity: CGFloat = 0.0
    @State private var isDragging: Bool = false
    @State private var lastHapticLineIndex: Int = -1
    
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
                        .padding(.top, 18)
                        .padding(.bottom, 15)
                        
                        // Slider con linea gialla mobile
                        // Schema di linee verticali con indicatore mobile
                        GeometryReader { geometry in
                            let lineCount = 20
                            let lineWidth: CGFloat = 2
                            let lineHeight: CGFloat = 30
                            let totalLinesWidth = CGFloat(lineCount) * lineWidth
                            let spacing = (geometry.size.width - totalLinesWidth) / CGFloat(lineCount - 1)
                            
                            ZStack {
                                // Linee di sfondo fisse
                                HStack(alignment: .center, spacing: spacing) {
                                    ForEach(0..<lineCount, id: \.self) { i in
                                        RoundedRectangle(cornerRadius: lineWidth / 2)
                                            .fill(Color.white.opacity(0.2))
                                            .frame(width: lineWidth, height: lineHeight)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                
                                // Linea gialla mobile
                                HStack {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(Color.yellow)
                                        .frame(width: 4, height: lineHeight + 8)
                                        .shadow(color: Color.yellow.opacity(0.5), radius: 4, x: 0, y: 0)
                                        .offset(x: localIntensity * (geometry.size.width - 4))
                                        .animation(.easeOut(duration: 0.1), value: localIntensity)
                                    
                                    Spacer()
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
                                        
                                        // Calcola quale linea verticale è più vicina alla barra gialla
                                        let lineCount = 20
                                        let currentLineIndex = Int(round(newIntensity * CGFloat(lineCount - 1)))
                                        
                                        // Genera feedback aptico se tocchiamo una nuova linea
                                        if currentLineIndex != lastHapticLineIndex && isDragging {
                                            let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                                            impactFeedback.impactOccurred()
                                            lastHapticLineIndex = currentLineIndex
                                        }
                                        
                                        localIntensity = newIntensity
                                        intensity = newIntensity
                                        onIntensityChanged(newIntensity)
                                    }
                                    .onEnded { _ in
                                        isDragging = false
                                        onDragChanged?(false)
                                        lastHapticLineIndex = -1 // Reset quando finisce il drag
                                    }
                            )
                        }
                        .frame(height: 40)
                        
                        // Percentuale centrata sotto la barra
                        HStack {
                            Spacer()
                            Text("\(Int(localIntensity * 100))%")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.yellow)
                            Spacer()
                        }
                        .padding(.top, 15)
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
