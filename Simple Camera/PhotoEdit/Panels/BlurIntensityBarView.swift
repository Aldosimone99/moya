import SwiftUI

/// Pannello del blur (editor foto e video)
struct BlurIntensityBarView: View {
    @State var intensity: CGFloat
    let onIntensityChanged: (CGFloat) -> Void
    var onEditingChanged: (Bool) -> Void = { _ in }
    let onBack: () -> Void

    var body: some View {
        PhotoEditPanelRow(onBack: onBack) {
            VStack(spacing: 6) {
                PhotoEditControlHeader(icon: "camera.filters", title: "Blur".loc, value: "\(Int(intensity * 100))%")
                PhotoEditValueSlider(
                    value: $intensity,
                    range: 0...1,
                    step: 0.01,
                    onEditingChanged: { editing in
                        onEditingChanged(editing)
                        if !editing { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                    },
                    onValueChanged: onIntensityChanged
                )
            }
        }
    }
}
