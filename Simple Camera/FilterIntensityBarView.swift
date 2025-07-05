import SwiftUI

struct FilterIntensityBarView: View {
    @Binding var intensity: CGFloat
    let filterName: String
    let onIntensityChanged: (CGFloat) -> Void
    let onBack: () -> Void
    let onDragChanged: ((Bool) -> Void)?
    
    init(intensity: Binding<CGFloat>, filterName: String, onIntensityChanged: @escaping (CGFloat) -> Void, onBack: @escaping () -> Void, onDragChanged: ((Bool) -> Void)? = nil) {
        self._intensity = intensity
        self.filterName = filterName
        self.onIntensityChanged = onIntensityChanged
        self.onBack = onBack
        self.onDragChanged = onDragChanged
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Spacer per spingere tutto in basso
            Spacer()
            
            // Controllo intensità - stesso layout della barra filtri
            VStack(spacing: 4) {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                            .padding(8)
                            .background(
                                Circle()
                                    .fill(Color.white.opacity(0.15))
                            )
                    }
                    
                    Spacer()
                    
                    Text("Intensità")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                    
                    Spacer()
                    
                    Text("\(Int(intensity * 100))%")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.yellow)
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                
                // Slider
                Slider(value: $intensity, in: 0.0...1.0, step: 0.01, onEditingChanged: { editing in
                    onDragChanged?(editing)
                })
                .accentColor(.yellow)
                .onChange(of: intensity) { newValue in
                    onIntensityChanged(newValue)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                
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
