import SwiftUI

struct FilterIntensityView: View {
    @Binding var intensity: CGFloat
    let filterName: String
    let onIntensityChanged: (CGFloat) -> Void
    let onClose: () -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            // Sfondo scuro che copre tutta la schermata
            Color.black.opacity(0.8)
                .ignoresSafeArea()
                .onTapGesture {
                    onClose()
                }
            
            // Area del controllo intensità
            VStack(spacing: 20) {
                // Titolo
                Text("Intensità \(filterName)")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.white)
                
                // Valore corrente
                Text("\(Int(intensity * 100))%")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.yellow)
                
                // Slider
                VStack(spacing: 12) {
                    Slider(value: $intensity, in: 0.0...1.0, step: 0.01)
                        .accentColor(.yellow)
                        .onChange(of: intensity) { newValue in
                            onIntensityChanged(newValue)
                        }
                    
                    // Etichette min/max
                    HStack {
                        Text("0%")
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.7))
                        
                        Spacer()
                        
                        Text("100%")
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.7))
                    }
                }
                
                // Pulsante Chiudi
                Button(action: onClose) {
                    Text("Chiudi")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.white)
                        )
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 30)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color.black.opacity(0.95))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20)
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
            )
            .padding(.horizontal, 40)
            .padding(.bottom, 100)
        }
    }
}

#Preview {
    FilterIntensityView(
        intensity: .constant(0.75),
        filterName: "Kodak Portra 400",
        onIntensityChanged: { _ in },
        onClose: { }
    )
}
