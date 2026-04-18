import SwiftUI

struct PhotoEditControlPalette {
    static let accent = Color(red: 0.93, green: 0.80, blue: 0.60)
    static let accentSoft = Color(red: 0.93, green: 0.80, blue: 0.60).opacity(0.12)
    static let panelFill = Color(MOYAColors.uiElements.withAlphaComponent(0.08))
    static let panelStroke = Color(red: 0.94, green: 0.82, blue: 0.66).opacity(0.34)
    static let panelInnerStroke = Color.white.opacity(0.10)
    static let cardFill = Color.white.opacity(0.045)
    static let cardStroke = Color(red: 0.94, green: 0.82, blue: 0.66).opacity(0.18)
    static let buttonFill = Color(MOYAColors.texture.withAlphaComponent(0.95))
    static let buttonStroke = Color(red: 0.94, green: 0.82, blue: 0.66).opacity(0.28)
    static let title = Color.white.opacity(0.90)
    static let subtitle = Color.white.opacity(0.58)
    static let track = Color.white.opacity(0.10)
    static let trackFill = Color(red: 0.93, green: 0.80, blue: 0.60).opacity(0.55)
    static let thumb = Color.white.opacity(0.96)
}

struct PhotoEditControlPanel<Content: View>: View {
    let horizontalPadding: CGFloat
    let verticalPadding: CGFloat
    @ViewBuilder let content: Content

    init(
        horizontalPadding: CGFloat = 16,
        verticalPadding: CGFloat = 14,
        @ViewBuilder content: () -> Content
    ) {
        self.horizontalPadding = horizontalPadding
        self.verticalPadding = verticalPadding
        self.content = content()
    }

    var body: some View {
        content
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(PhotoEditControlPalette.panelFill)

                    RoundedRectangle(cornerRadius: 22)
                        .fill(.ultraThinMaterial)
                        .opacity(0.96)
                }
                .overlay(
                    ZStack {
                        RoundedRectangle(cornerRadius: 22)
                            .stroke(PhotoEditControlPalette.panelStroke, lineWidth: 1.15)

                        RoundedRectangle(cornerRadius: 22)
                            .inset(by: 1)
                            .stroke(PhotoEditControlPalette.panelInnerStroke, lineWidth: 0.6)
                    }
                )
                .shadow(color: Color.black.opacity(0.14), radius: 14, x: 0, y: 10)
            )
    }
}

struct PhotoEditControlHeader: View {
    let icon: String
    let title: String
    let value: String
    var accent: Color = PhotoEditControlPalette.accent

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(accent)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 18, height: 18)

            Text(title)
                .foregroundColor(PhotoEditControlPalette.title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .lineLimit(1)

            if !value.isEmpty {
                Spacer()

                Text(value)
                    .foregroundColor(accent)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
        }
    }
}

struct PhotoEditValueSlider: View {
    @Binding var value: CGFloat
    let range: ClosedRange<CGFloat>
    let step: CGFloat
    var accent: Color = PhotoEditControlPalette.accent
    var onEditingChanged: ((Bool) -> Void)? = nil
    var onValueChanged: ((CGFloat) -> Void)? = nil

    @State private var isDragging = false
    @State private var liveDragValue: CGFloat?

    var body: some View {
        GeometryReader { geometry in
            let thumbSize: CGFloat = 18
            let trackHeight: CGFloat = 6
            let availableWidth = max(geometry.size.width - thumbSize, 1)
            let progress = normalizedProgress(for: liveDragValue ?? value)
            let thumbOffset = progress * availableWidth

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(PhotoEditControlPalette.track)
                    .overlay(
                        Capsule()
                            .stroke(PhotoEditControlPalette.cardStroke.opacity(0.75), lineWidth: 0.8)
                    )
                    .frame(height: trackHeight)

                Capsule()
                    .fill(accent.opacity(0.55))
                    .frame(width: max(thumbSize * 0.5, thumbOffset + thumbSize * 0.5), height: trackHeight)

                Circle()
                    .fill(PhotoEditControlPalette.thumb)
                    .overlay(
                        Circle()
                            .stroke(accent.opacity(0.30), lineWidth: 1)
                    )
                    .frame(width: thumbSize, height: thumbSize)
                    .scaleEffect(isDragging ? 1.06 : 1.0)
                    .offset(x: thumbOffset)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        if !isDragging {
                            isDragging = true
                            onEditingChanged?(true)
                        }
                        updateValue(at: gesture.location.x, width: geometry.size.width, thumbSize: thumbSize)
                    }
                    .onEnded { _ in
                        isDragging = false
                        liveDragValue = nil
                        onEditingChanged?(false)
                    }
            )
        }
        .frame(height: 30)
        .animation(.easeOut(duration: 0.12), value: isDragging)
    }

    private func normalizedProgress(for sourceValue: CGFloat) -> CGFloat {
        let clamped = min(max(sourceValue, range.lowerBound), range.upperBound)
        let denominator = range.upperBound - range.lowerBound
        guard denominator > 0 else { return 0 }
        return (clamped - range.lowerBound) / denominator
    }

    private func updateValue(at locationX: CGFloat, width: CGFloat, thumbSize: CGFloat) {
        let clampedX = min(max(locationX - thumbSize / 2, 0), max(width - thumbSize, 1))
        let percentage = clampedX / max(width - thumbSize, 1)
        let rawValue = range.lowerBound + percentage * (range.upperBound - range.lowerBound)
        let steppedValue = round(rawValue / step) * step
        let clampedValue = min(max(steppedValue, range.lowerBound), range.upperBound)
        liveDragValue = clampedValue

        if abs(clampedValue - value) >= step / 2 {
            value = clampedValue
            onValueChanged?(clampedValue)
        }
    }
}
