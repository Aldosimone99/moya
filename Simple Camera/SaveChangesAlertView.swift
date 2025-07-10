import SwiftUI

struct SaveChangesAlertView: View {
    let onSave: () -> Void
    let onDiscard: () -> Void
    let onCancel: () -> Void
    
    @State private var scale: CGFloat = 0.8
    @State private var opacity: Double = 0.0
    @State private var backgroundOpacity: Double = 0.0
    
    var body: some View {
        ZStack {
            // Overlay scuro di sfondo
            Color.black
                .opacity(backgroundOpacity * 0.6)
                .ignoresSafeArea()
                .onTapGesture {
                    dismissWithAnimation {
                        onCancel()
                    }
                }
            
            // Alert principale
            VStack(spacing: 24) {
                // Icona e titolo
                VStack(spacing: 16) {
                    // Icona di avviso in stile Moya
                    ZStack {
                        Circle()
                            .fill(Color.yellow.opacity(0.2))
                            .frame(width: 60, height: 60)
                        
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 24, weight: .medium))
                            .foregroundColor(.yellow)
                    }
                    
                    VStack(spacing: 8) {
                        Text("Salvare le modifiche?")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                        
                        Text("Hai apportato delle modifiche alla foto.\nVuoi salvarle prima di uscire?")
                            .font(.system(size: 14, weight: .regular))
                            .foregroundColor(.white.opacity(0.8))
                            .multilineTextAlignment(.center)
                            .lineLimit(nil)
                    }
                }
                
                // Bottoni
                VStack(spacing: 12) {
                    // Bottone Salva (principale)
                    Button(action: {
                        let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                        impactFeedback.impactOccurred()
                        dismissWithAnimation {
                            onSave()
                        }
                    }) {
                        HStack {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 16, weight: .medium))
                            Text("Salva modifiche")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color.yellow)
                        )
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    HStack(spacing: 12) {
                        // Bottone Scarta
                        Button(action: {
                            let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                            impactFeedback.impactOccurred()
                            dismissWithAnimation {
                                onDiscard()
                            }
                        }) {
                            HStack {
                                Image(systemName: "trash")
                                    .font(.system(size: 16, weight: .medium))
                                Text("Scarta")
                                    .font(.system(size: 16, weight: .medium))
                            }
                            .foregroundColor(.red)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color.red.opacity(0.15))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color.red.opacity(0.3), lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        // Bottone Annulla
                        Button(action: {
                            let impactFeedback = UIImpactFeedbackGenerator(style: .light)
                            impactFeedback.impactOccurred()
                            dismissWithAnimation {
                                onCancel()
                            }
                        }) {
                            Text("Annulla")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(Color(MOYAColors.uiElements).opacity(0.25))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                                        )
                                )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
                    .shadow(color: Color.black.opacity(0.3), radius: 20, x: 0, y: 10)
            )
            .frame(maxWidth: 320)
            .scaleEffect(scale)
            .opacity(opacity)
            .onAppear {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    scale = 1.0
                    opacity = 1.0
                    backgroundOpacity = 1.0
                }
            }
        }
    }
    
    private func dismissWithAnimation(completion: @escaping () -> Void) {
        withAnimation(.easeInOut(duration: 0.25)) {
            scale = 0.8
            opacity = 0.0
            backgroundOpacity = 0.0
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            completion()
        }
    }
}

#Preview {
    SaveChangesAlertView(
        onSave: { print("Save tapped") },
        onDiscard: { print("Discard tapped") },
        onCancel: { print("Cancel tapped") }
    )
    .background(Color.black.opacity(0.5))
}
