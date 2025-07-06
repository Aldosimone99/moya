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
        VStack(spacing: 0) {
            // Spacer per spingere tutto in basso
            Spacer()
            
            // Controllo intensità - stesso layout della barra filtri
            VStack(spacing: 4) {
                ZStack {
                    // Scritta perfettamente centrata
                    HStack {
                        Spacer()
                        Text("Intensità")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                        Spacer()
                    }
                    
                    // Bottone back allineato a sinistra
                    HStack {
                        Button(action: onBack) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                                .padding(8)
                                .background(
                                    Circle()
                                        .fill(Color(MOYAColors.uiElements).opacity(0.25))
                                )
                        }
                        Spacer()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                
                // Slider senza applicazione filtro durante il movimento
                Slider(
                    value: $localIntensity,
                    in: 0.0...1.0,
                    step: 0.01,
                    onEditingChanged: { editing in
                        isDragging = editing
                        onDragChanged?(editing)
                        
                        if !editing {
                            // Solo quando finisce il drag - applica il filtro
                            intensity = localIntensity
                            onIntensityChanged(localIntensity)
                        }
                    }
                )
                .accentColor(.yellow)
                .onChange(of: localIntensity) { newValue in
                    // Aggiorna solo la percentuale visivamente, NO filtro
                    if !isDragging {
                        intensity = newValue
                    }
                }
                .onAppear {
                    localIntensity = intensity
                }
                .onChange(of: intensity) { newValue in
                    if !isDragging {
                        localIntensity = newValue
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                
                // Percentuale centrata sotto la barra
                HStack {
                    Spacer()
                    Text("\(Int(localIntensity * 100))%")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.yellow)
                    Spacer()
                }
                .padding(.top, 4)
                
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
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            }
        }
        .background(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
        .frame(height: 100) // Stessa altezza della barra filtri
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
