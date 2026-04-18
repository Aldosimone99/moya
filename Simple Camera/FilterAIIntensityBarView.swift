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
                icon: "wand.and.stars",
                title: "FilterAI".loc,
                value: "\(Int(intensity * 100))%"
            )

            PhotoEditValueSlider(
                value: liveIntensityBinding,
                range: 0.0...1.0,
                step: 0.01,
                onEditingChanged: { editing in
                    isDragging = editing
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
