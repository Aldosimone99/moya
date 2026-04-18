import SwiftUI
import Foundation

#if canImport(UIKit)
import UIKit
#endif

struct BlurIntensityBarView: View {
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
                    blurIntensityContent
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
    
    private var blurIntensityContent: some View {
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
                icon: "camera.filters",
                title: "Blur".loc,
                value: "\(Int(intensity * 100))%"
            )

            PhotoEditValueSlider(
                value: liveIntensityBinding,
                range: 0.0...1.0,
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

// MARK: - Preview
struct BlurIntensityBarView_Previews: PreviewProvider {
    @State static var intensity: CGFloat = 0.5
    @State static var isVisible: Bool = true
    
    static var previews: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            
            VStack {
                Spacer()
                
                BlurIntensityBarView(
                    intensity: $intensity,
                    isVisible: $isVisible
                ) { newIntensity in
                    print("Blur intensity changed to: \(newIntensity)")
                } onEditingChanged: { _ in } onBack: {}
                .padding(.bottom, 50)
            }
        }
        .preferredColorScheme(.dark)
    }
}
