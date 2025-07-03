import SwiftUI

struct FilterIntensityBarView: View {
    @Binding var intensity: CGFloat
    let filterName: String
    let onIntensityChanged: (CGFloat) -> Void
    let onBack: () -> Void
    
    var body: some View {
        VStack(spacing: 16) {
            // Header con pulsante indietro e titolo
            HStack {
                Button(action: onBack) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .medium))
                        Text("Indietro")
                            .font(.system(size: 14, weight: .medium))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color.white.opacity(0.15))
                    )
                }
                
                Spacer()
                
                Text("Intensità \(filterName)")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white)
                
                Spacer()
                
                // Valore percentuale
                Text("\(Int(intensity * 100))%")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.yellow)
                    .frame(width: 50)
            }
            .padding(.horizontal, 20)
            
            // Slider dell'intensità
            VStack(spacing: 8) {
                Slider(value: $intensity, in: 0.0...1.0, step: 0.01)
                    .accentColor(.yellow)
                    .onChange(of: intensity) { newValue in
                        onIntensityChanged(newValue)
                    }
                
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
        }
        .background(Color.black)
        .frame(height: 100)
    }
}

#Preview {
    FilterIntensityBarView(
        intensity: .constant(0.75),
        filterName: "Kodak Portra 400",
        onIntensityChanged: { _ in },
        onBack: { }
    )
    .background(Color.black)
}
