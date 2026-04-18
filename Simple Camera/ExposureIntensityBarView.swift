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
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                if let _ = onBack {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: CloseButtonView.reservedHeight)
                }

                if isVisible {
                    exposureIntensityContent
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }

            if let onBack {
                CloseButtonView(action: onBack)
                    .frame(width: CloseButtonView.layoutSize, height: CloseButtonView.layoutSize)
                    .padding(.top, CloseButtonView.topInset)
                    .padding(.leading, CloseButtonView.leadingInset)
                    .zIndex(1000)
            }
        }
        .animation(.easeOut(duration: 0.2), value: isVisible)
    }

    private var exposureIntensityContent: some View {
        PhotoEditControlPanel(horizontalPadding: 18, verticalPadding: 14) {
            VStack(spacing: 12) {
                intensitySliderView
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 18)
    }

    private var intensitySliderView: some View {
        VStack(spacing: 12) {
            PhotoEditControlHeader(
                icon: "camera.aperture",
                title: "Esposizione".loc,
                value: formatValue(intensity)
            )

            PhotoEditValueSlider(
                value: liveIntensityBinding,
                range: -1.0...1.0,
                step: 0.01,
                onEditingChanged: { editing in
                    isDragging = editing
                    onEditingChanged?(editing)
                    if !editing {
                        triggerHapticFeedback(.light)
                    }
                }
            )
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
