import SwiftUI
import Foundation

#if canImport(UIKit)
import UIKit
#endif

struct FilterAIIntensityBarView: View {
    @Binding var intensity: CGFloat
    @Binding var isVisible: Bool

    let onIntensityChanged: (CGFloat) -> Void

    @State private var isDragging = false

    var body: some View {
        VStack(spacing: 0) {
            if isVisible {
                filterAIContent
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeOut(duration: 0.2), value: isVisible)
    }

    private var filterAIContent: some View {
        VStack(spacing: 12) {
            intensitySliderView
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(MOYAColors.texture.withAlphaComponent(0.95)))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color(MOYAColors.uiElements.withAlphaComponent(0.4)), lineWidth: 1.5)
                )
                .shadow(color: Color(MOYAColors.uiElements.withAlphaComponent(0.3)), radius: 8, x: 0, y: 4)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 24)
    }

    private var intensitySliderView: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "wand.and.stars")
                    .foregroundColor(Color(MOYAColors.buttons))
                    .font(.system(size: 17, weight: .semibold))
                Text("FilterAI")
                    .foregroundColor(Color(MOYAColors.titleText))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                Spacer()
                Text("\(Int(intensity * 100))%")
                    .foregroundColor(Color(MOYAColors.buttons))
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }

            Slider(value: liveIntensityBinding, in: 0.0...1.0, step: 0.01) { editing in
                isDragging = editing
                if !editing {
                    triggerHapticFeedback(.light)
                }
            }
            .accentColor(Color(MOYAColors.buttons))
        }
    }

    private var liveIntensityBinding: Binding<CGFloat> {
        Binding(
            get: { intensity },
            set: { newValue in
                intensity = newValue
                onIntensityChanged(newValue)
            }
        )
    }

    private func triggerHapticFeedback(_ type: HapticType) {
        #if canImport(UIKit)
        DispatchQueue.main.async {
            switch type {
            case .light:
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
            case .selection:
                let generator = UISelectionFeedbackGenerator()
                generator.selectionChanged()
            case .success:
                let generator = UINotificationFeedbackGenerator()
                generator.notificationOccurred(.success)
            }
        }
        #endif
    }

    enum HapticType {
        case light, selection, success
    }
}

struct FilterAIIntensityBarView_Previews: PreviewProvider {
    @State static var intensity: CGFloat = 0.45
    @State static var isVisible: Bool = true

    static var previews: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack {
                Spacer()

                FilterAIIntensityBarView(
                    intensity: $intensity,
                    isVisible: $isVisible
                ) { newIntensity in
                    print("FilterAI intensity changed to: \(newIntensity)")
                }
                .padding(.bottom, 50)
            }
        }
        .preferredColorScheme(.dark)
    }
}
