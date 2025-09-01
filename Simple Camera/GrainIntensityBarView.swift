import SwiftUI
import Foundation

#if canImport(UIKit)
import UIKit
#endif

// Definizione colori MOYA per SwiftUI (evita conflitti con UIKit)
struct MOYASwiftUIColors {
    static let background = Color(red: 0.957, green: 0.886, blue: 0.812) // #F4E2CF
    static let uiElements = Color(red: 0.478, green: 0.361, blue: 0.314) // #7A5C50
    static let buttons = Color(red: 0.843, green: 0.655, blue: 0.627)    // #D7A7A0
    static let mainText = Color(red: 0.114, green: 0.114, blue: 0.114)   // #1D1D1D
    static let texture = Color(red: 0.937, green: 0.929, blue: 0.914)    // #EFEDE9
}

struct GrainIntensityBarView: View {
    @Binding var intensity: CGFloat
    @Binding var isVisible: Bool
    
    let onIntensityChanged: (CGFloat) -> Void
    
    @State private var isDragging = false
    @State private var dragStartIntensity: CGFloat = 0
    @State private var coalesceScheduled: Bool = false
    @State private var dragGrabOffset: CGFloat = 0
    @State private var draggingThumb: Bool = false
    @State private var thumbHitSlop: CGFloat = 10
    
    var body: some View {
        VStack(spacing: 0) {
            if isVisible {
                grainIntensityContent
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .background(backgroundGradient)
        .animation(.easeOut(duration: 0.2), value: isVisible)
    }
    
    private var grainIntensityContent: some View {
        VStack(spacing: 6) { // Ridotto da 8 a 6 per schermi 9:16
            intensityHeaderView
            intensitySliderView
        }
        .padding(.horizontal, 16) // Ridotto da 20 a 16 per iPhone 16
        .padding(.vertical, 16) // Standardizzato con blur: 16 invece di 10
        .background(containerBackground)
        .overlay(containerBorder)
        .shadow(color: Color.black.opacity(0.35), radius: 10, x: 0, y: 4) // Ombra più compatta
        .padding(.horizontal, 16) // Ridotto da 20 a 16
        .padding(.bottom, -24) // Posizione fissa come il blur
    }
    
    private var intensityHeaderView: some View {
        HStack(spacing: 4) { // Ridotto da 6 a 4 per iPhone 16
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .medium)) // Ridotto da 14 a 13
                .foregroundColor(.white.opacity(0.9))
            Text("Intensità")
                .font(.system(size: 14, weight: .semibold, design: .rounded)) // Ridotto da 15 a 14
                .foregroundColor(.white.opacity(0.95))
        }
        .padding(.vertical, 0) // Rimosso padding verticale per compattezza
        .accessibilityAddTraits(.isHeader)
    }
    
    private var intensitySliderView: some View {
        GeometryReader { geometry in
            let trackH: CGFloat = 5 // Ridotto da 6 a 5 per compattezza
            let thumb: CGFloat = 20 // Ridotto da 22 a 20 per iPhone 16
            let width = max(20, geometry.size.width) // Protezione contro larghezza troppo piccola
            let left = thumb / 2
            let right = max(left, width - thumb / 2)
            let range = max(1, right - left)
            // Protezione contro valori non validi che potrebbero causare problemi di animazione
            let safeIntensity = clamped(intensity)
            let centerX = left + range * safeIntensity

            ZStack(alignment: .leading) {
                sliderTrack(height: trackH)
                sliderThumb(size: thumb, centerX: centerX)
                if isDragging {
                    intensityLabel(centerX: centerX)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(sliderGesture(left: left, right: right, range: range, thumb: thumb))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Intensità grana"))
            .accessibilityValue(Text("\(Int(safeIntensity * 100)) percento"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    intensity = min(intensity + 0.05, 1)
                    onIntensityChanged(intensity)
                case .decrement:
                    intensity = max(intensity - 0.05, 0)
                    onIntensityChanged(intensity)
                default:
                    break
                }
            }
            .onTapGesture(count: 2) {
                intensity = 0.5
                onIntensityChanged(intensity)
            }
        }
        .frame(height: 32) // Standardizzato con blur: 32 invece di 24
    }
    
    private func sliderTrack(height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: height/2)
            .fill(Color.white.opacity(0.2)) // Più semplice e pulito
            .frame(height: height)
    }
    
    private func sliderThumb(size: CGFloat, centerX: CGFloat) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [
                        Color.white,
                        Color.white.opacity(0.95)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: size/2
                )
            )
            .frame(width: size, height: size)
            .overlay(
                Circle()
                    .stroke(Color.black.opacity(0.2), lineWidth: isDragging ? 2 : 1.5) // Bordo più sottile
            )
            .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2) // Ombra più sottile
            .scaleEffect(isDragging ? 1.1 : 1.0) // Effetto scala durante il drag
            .offset(x: centerX - size/2)
            // Rimossa animazione per evitare conflitti durante il drag veloce
    }
    
    private func intensityLabel(centerX: CGFloat) -> some View {
        Text("\(Int(intensity * 100))%")
            .font(.system(size: 11, weight: .semibold, design: .rounded)) // Ridotto da 12 a 11
            .monospacedDigit()
            .padding(.horizontal, 5) // Ridotto da 6 a 5
            .padding(.vertical, 2) // Ridotto da 3 a 2
            .background(
                Capsule()
                    .fill(Color.black.opacity(0.8))
                    .overlay(
                        Capsule().stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
            )
            .foregroundColor(.white)
            .offset(x: centerX - 16, y: -22) // Posizione più compatta per iPhone 16
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }
    
    private func sliderGesture(left: CGFloat, right: CGFloat, range: CGFloat, thumb: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !isDragging {
                    isDragging = true
                    let currentCenter = left + range * intensity
                    draggingThumb = abs(value.startLocation.x - currentCenter) <= (thumb/2 + thumbHitSlop)
                    dragGrabOffset = draggingThumb ? (value.startLocation.x - currentCenter) : 0
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    // Notifica l'inizio del trascinamento della grana
                    NotificationCenter.default.post(
                        name: Notification.Name("MoyaGrainDragChanged"),
                        object: nil,
                        userInfo: ["isDragging": true]
                    )
                    #endif
                }
                let proposedCenter = draggingThumb ? (value.location.x - dragGrabOffset) : value.location.x
                let clampedCenter = min(max(proposedCenter, left), right)
                let new = max(0, min(1, (clampedCenter - left) / range)) // Assicura valori validi
                
                // Evita aggiornamenti troppo frequenti con differenze minime
                if abs(new - intensity) > 0.001 {
                    intensity = new
                    coalescedCallback(new)
                }
            }
            .onEnded { _ in
                #if canImport(UIKit)
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                // Notifica la fine del trascinamento della grana
                NotificationCenter.default.post(
                    name: Notification.Name("MoyaGrainDragChanged"),
                    object: nil,
                    userInfo: ["isDragging": false]
                )
                #endif
                isDragging = false
                draggingThumb = false
                onIntensityChanged(intensity)
            }
    }
    
    private var containerBackground: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous) // Ridotto da 16 a 14 per compattezza
            .fill(
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.75), // Più scuro e minimalista
                        Color.black.opacity(0.65)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
    }
    
    private var containerBorder: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous) // Ridotto da 16 a 14 per compattezza
            .stroke(Color.white.opacity(0.15), lineWidth: 1) // Bordo più sottile e elegante
    }
    
    private var backgroundGradient: some View {
        LinearGradient(
            gradient: Gradient(colors: [
                Color.clear,
                Color(red: 0.08, green: 0.08, blue: 0.09)
            ]),
            startPoint: .top,
            endPoint: .bottom
        )
    }
    
    private func clamped(_ v: CGFloat) -> CGFloat { 
        let value = max(0, min(1, v))
        // Protezione contro NaN e infiniti
        return value.isFinite ? value : 0.0
    }
    
    private func coalescedCallback(_ value: CGFloat) {
        if coalesceScheduled { return }
        
        // Verifica che il valore sia valido prima di procedere
        guard value.isFinite && value >= 0 && value <= 1 else {
            print("⚠️ GrainIntensityBarView: Valore non valido ignorato: \(value)")
            return
        }
        
        coalesceScheduled = true
        DispatchQueue.main.async {
            self.coalesceScheduled = false
            self.onIntensityChanged(value)
        }
    }
    
    private func intensity(fromX x: CGFloat, width: CGFloat, thumb: CGFloat) -> CGFloat {
        let left = thumb / 2
        let right = width - thumb / 2
        let clampedX = min(max(x, left), right)
        return (clampedX - left) / max(1, right - left)
    }
}

// Preference key per la larghezza
private struct WidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - Preview
struct GrainIntensityBarView_Previews: PreviewProvider {
    @State static var intensity: CGFloat = 0.5
    @State static var isVisible: Bool = true
    
    static var previews: some View {
        ZStack {
            // Sfondo scuro simile all'app per vedere meglio il design MOYA
            Color(red: 0.08, green: 0.08, blue: 0.09).ignoresSafeArea()
            
            VStack {
                Spacer()
                
                GrainIntensityBarView(
                    intensity: $intensity,
                    isVisible: $isVisible
                ) { newIntensity in
                    print("Intensity changed to: \(newIntensity)")
                }
                .padding(.bottom, 50)
            }
        }
        .preferredColorScheme(.dark)
    }
}
