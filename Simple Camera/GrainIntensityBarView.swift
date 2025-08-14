import SwiftUI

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
                VStack(spacing: 12) {
                    // Label intensità – stile coerente con i bottoni (bianco)
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.footnote.weight(.semibold))
                            .foregroundColor(.white)
                        Text("Intensità")
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundColor(.white)
                            .shadow(color: Color.black.opacity(0.45), radius: 1, x: 0, y: 1)
                    }
                    .padding(.vertical, 2)
                    .accessibilityAddTraits(.isHeader)
                    
                    // Barra di intensità personalizzata stile MOYA
                    GeometryReader { geometry in
                        let trackH: CGFloat = 6
                        let thumb: CGFloat = 22
                        let width = geometry.size.width
                        let left = thumb / 2
                        let right = max(left, width - thumb / 2)
                        let range = max(1, right - left)
                        let centerX = left + range * intensity

                        ZStack(alignment: .leading) {
                            // Track scuro minimale
                            RoundedRectangle(cornerRadius: 3)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(0.16),
                                            Color.white.opacity(0.12)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3)
                                        .stroke(Color.white.opacity(0.28), lineWidth: 1)
                                )
                                .frame(height: trackH)

                            // Thumb (solo lui, niente progress-bar)
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: [
                                            MOYASwiftUIColors.background,
                                            Color.white.opacity(0.68)
                                        ],
                                        center: .center,
                                        startRadius: 0,
                                        endRadius: thumb
                                    )
                                )
                                .frame(width: thumb, height: thumb)
                                .overlay(
                                    Circle()
                                        .stroke(MOYASwiftUIColors.buttons, lineWidth: isDragging ? 2.5 : 2)
                                )
                                .overlay(
                                    Circle()
                                        .stroke(Color.white.opacity(0.35), lineWidth: 1)
                                        .blur(radius: 0.7)
                                        .offset(y: -0.5)
                                        .mask(Circle())
                                )
                                .compositingGroup()
                                .shadow(color: Color.black.opacity(0.22), radius: 6, x: 0, y: 3)
                                .offset(x: centerX - thumb/2)
                            if isDragging {
                                Text("\(Int(intensity * 100))%")
                                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(.ultraThinMaterial, in: Capsule())
                                    .overlay(
                                        Capsule().stroke(MOYASwiftUIColors.uiElements.opacity(0.6), lineWidth: 1)
                                    )
                                    .foregroundColor(MOYASwiftUIColors.mainText.opacity(0.9))
                                    .offset(x: centerX - 24, y: -28)
                                    .transition(.opacity.combined(with: .scale))
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    if !isDragging {
                                        isDragging = true
                                        let currentCenter = left + range * intensity
                                        draggingThumb = abs(value.startLocation.x - currentCenter) <= (thumb/2 + thumbHitSlop)
                                        dragGrabOffset = draggingThumb ? (value.startLocation.x - currentCenter) : 0
                                        #if canImport(UIKit)
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        #endif
                                    }
                                    let proposedCenter = draggingThumb ? (value.location.x - dragGrabOffset) : value.location.x
                                    let clampedCenter = min(max(proposedCenter, left), right)
                                    let new = (clampedCenter - left) / range
                                    intensity = new
                                    coalescedCallback(new)
                                }
                                .onEnded { _ in
                                    #if canImport(UIKit)
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    #endif
                                    isDragging = false
                                    draggingThumb = false
                                    onIntensityChanged(intensity)
                                }
                        )
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("Intensità grana"))
                        .accessibilityValue(Text("\(Int(intensity * 100)) percento"))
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
                    .frame(height: 28)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    MOYASwiftUIColors.uiElements.opacity(0.55),
                                    MOYASwiftUIColors.uiElements.opacity(0.40)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(MOYASwiftUIColors.buttons.opacity(0.60), lineWidth: 1)
                )
                .overlay(
                    // Subtle inner shadow for depth
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.black.opacity(0.10), lineWidth: 1)
                        .blur(radius: 1.2)
                        .mask(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .fill(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                        )
                )
                .shadow(color: Color.black.opacity(0.28), radius: 16, x: 0, y: 10)
                .padding(.horizontal, 20)
                .padding(.bottom, 10) // Padding inferiore per ancorarla in basso
            }
        }
        .background(
            LinearGradient(
                gradient: Gradient(colors: [
                    Color.clear,
                    Color(red: 0.08, green: 0.08, blue: 0.09)
                ]),
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .animation(.easeInOut(duration: 0.4), value: isVisible)
    }
    
    private func clamped(_ v: CGFloat) -> CGFloat { max(0, min(1, v)) }
    private func coalescedCallback(_ value: CGFloat) {
        if coalesceScheduled { return }
        coalesceScheduled = true
        DispatchQueue.main.async {
            coalesceScheduled = false
            onIntensityChanged(value)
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
