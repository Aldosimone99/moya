import SwiftUI
import Foundation

#if canImport(UIKit)
import UIKit
#endif

struct ExposureIntensityBarView: View {
    @Binding var intensity: CGFloat
    @Binding var isVisible: Bool

    let onIntensityChanged: (CGFloat) -> Void
    let onEditingChanged: ((Bool) -> Void)?
    let onBack: (() -> Void)?

    @State private var isDragging = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                if let _ = onBack {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: 70)
                }

                if isVisible {
                    exposureIntensityContent
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }

            if let onBack {
                CloseButtonView(action: onBack)
                    .frame(width: 40, height: 40)
                    .padding(.top, 35)
                    .padding(.trailing, 20)
                    .zIndex(1000)
            }
        }
        .animation(.easeOut(duration: 0.2), value: isVisible)
    }

    private var exposureIntensityContent: some View {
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
                Image(systemName: "camera.aperture")
                    .foregroundColor(Color(MOYAColors.buttons))
                    .font(.system(size: 17, weight: .semibold))
                Text("Esposizione".loc)
                    .foregroundColor(Color(MOYAColors.titleText))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                Spacer()
                Text(formatValue(intensity))
                    .foregroundColor(Color(MOYAColors.buttons))
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }

            Slider(value: liveIntensityBinding, in: -1.0...1.0, step: 0.01) { editing in
                isDragging = editing
                onEditingChanged?(editing)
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

    private func formatValue(_ value: CGFloat) -> String {
        let number = String(format: "%.2f", value)
        return value > 0 ? "+\(number)" : number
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
