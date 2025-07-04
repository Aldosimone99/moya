import SwiftUI

struct FilterIntensityBarView: View {
    @Binding var intensity: CGFloat
    @Binding var grain: CGFloat
    @Binding var fade: CGFloat
    let filterName: String
    let onIntensityChanged: (CGFloat) -> Void
    let onGrainChanged: (CGFloat) -> Void
    let onFadeChanged: (CGFloat) -> Void
    let onBack: () -> Void
    let onDragChanged: ((Bool) -> Void)?
    
    @State private var selectedMode: ControlMode = .intensity
    
    enum ControlMode: String, CaseIterable {
        case intensity = "Intensità"
        case grain = "Grana"
        case fade = "Fade"
    }
    
    init(intensity: Binding<CGFloat>, grain: Binding<CGFloat>, fade: Binding<CGFloat>, filterName: String, onIntensityChanged: @escaping (CGFloat) -> Void, onGrainChanged: @escaping (CGFloat) -> Void, onFadeChanged: @escaping (CGFloat) -> Void, onBack: @escaping () -> Void, onDragChanged: ((Bool) -> Void)? = nil) {
        self._intensity = intensity
        self._grain = grain
        self._fade = fade
        self.filterName = filterName
        self.onIntensityChanged = onIntensityChanged
        self.onGrainChanged = onGrainChanged
        self.onFadeChanged = onFadeChanged
        self.onBack = onBack
        self.onDragChanged = onDragChanged
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Spacer per spingere tutto in basso
            Spacer()
            
            // Controllo attivo nella parte superiore
            VStack(spacing: 8) {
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
                    
                    Text(selectedMode.rawValue)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white)
                    
                    Spacer()
                    
                    Text(getCurrentPercentage())
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.yellow)
                }
                
                getCurrentSlider()
                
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
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 16)
            
            // Bottoni di selezione modalità in basso
            HStack(spacing: 0) {
                ForEach(ControlMode.allCases, id: \.self) { mode in
                    Button(action: {
                        selectedMode = mode
                    }) {
                        Text(mode.rawValue)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(selectedMode == mode ? .black : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 25)
                            .background(
                                Rectangle()
                                    .fill(selectedMode == mode ? Color.yellow : Color.black.opacity(0.3))
                            )
                    }
                    .overlay(
                        Rectangle()
                            .frame(height: 1)
                            .foregroundColor(Color.white.opacity(0.1)),
                        alignment: .top
                    )
                }
            }
        }
        .background(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
        .frame(height: 200) // Altezza ridotta per non coprire troppo la preview
    }
    
    // Funzione per ottenere la percentuale corrente
    private func getCurrentPercentage() -> String {
        switch selectedMode {
        case .intensity:
            return "\(Int(intensity * 100))%"
        case .grain:
            return "\(Int(grain * 100))%"
        case .fade:
            return "\(Int(fade * 100))%"
        }
    }
    
    // Funzione per ottenere lo slider corrente
    private func getCurrentSlider() -> some View {
        Group {
            switch selectedMode {
            case .intensity:
                Slider(value: $intensity, in: 0.0...1.0, step: 0.01, onEditingChanged: { editing in
                    onDragChanged?(editing)
                })
                .accentColor(.yellow)
                .onChange(of: intensity) { newValue in
                    onIntensityChanged(newValue)
                }
                
            case .grain:
                Slider(value: $grain, in: 0.0...1.0, step: 0.01, onEditingChanged: { editing in
                    onDragChanged?(editing)
                })
                .accentColor(.yellow)
                .onChange(of: grain) { newValue in
                    onGrainChanged(newValue)
                }
                
            case .fade:
                Slider(value: $fade, in: 0.0...1.0, step: 0.01, onEditingChanged: { editing in
                    onDragChanged?(editing)
                })
                .accentColor(.yellow)
                .onChange(of: fade) { newValue in
                    onFadeChanged(newValue)
                }
            }
        }
    }
}

#Preview {
    FilterIntensityBarView(
        intensity: .constant(0.75),
        grain: .constant(0.5),
        fade: .constant(0.3),
        filterName: "Kodak Portra 400",
        onIntensityChanged: { _ in },
        onGrainChanged: { _ in },
        onFadeChanged: { _ in },
        onBack: { },
        onDragChanged: { _ in }
    )
    .background(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
}
