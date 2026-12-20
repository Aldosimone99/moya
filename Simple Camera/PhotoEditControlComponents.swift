import SwiftUI
import UIKit

/// Colori dei pannelli in basso: gli stessi dei pulsanti in alto (`PhotoEditPalette`) e
/// della selezione dei filtri (oro).
struct PhotoEditControlPalette {
    /// Oro della selezione dei filtri e dello slider dell'intensità
    static let accent = Color(red: 0.95, green: 0.78, blue: 0.28)
    static let accentSoft = accent.opacity(0.14)
    static let panelFill = Color.clear
    static let panelStroke = Color.clear
    static let panelInnerStroke = Color.clear
    /// Cerchi degli strumenti e pulsanti: marrone dei pulsanti in alto
    static let cardFill = Color(PhotoEditPalette.button)
    static let cardStroke = Color.white.opacity(0.14)
    static let buttonFill = Color(PhotoEditPalette.button)
    static let buttonStroke = Color.white.opacity(0.18)
    static let title = Color.white
    static let subtitle = Color.white.opacity(0.6)
    static let track = Color.white.opacity(0.16)
    static let trackFill = accent
    static let thumb = Color.white
    /// Altezza della riga dei pannelli (come l'intensità dei filtri)
    static let rowHeight: CGFloat = 120
    /// Rientro di titolo e valore: allineati agli estremi della traccia dello slider
    static let sliderInset: CGFloat = 13
}

/// Contenuto di un pannello in basso. Niente più card grigia traslucida: i controlli stanno sul
/// fondo scuro dell'editor, come la barra dei filtri (critica di design del 20/12/2026).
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
    }
}

/// Riga di un pannello in basso: pulsante indietro a sinistra e controlli a destra, alta e
/// allineata come il pannello dell'intensità dei filtri.
struct PhotoEditPanelRow<Content: View>: View {
    let onBack: (() -> Void)?
    @ViewBuilder let content: Content

    init(onBack: (() -> Void)?, @ViewBuilder content: () -> Content) {
        self.onBack = onBack
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 16) {
            if let onBack {
                PhotoEditRoundButton(systemImage: "chevron.left", label: "Indietro".loc, action: onBack)
            }
            content
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 20)
        .frame(height: PhotoEditControlPalette.rowHeight)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Pulsante tondo marrone come quelli in alto (Indietro, Conferma)
struct PhotoEditRoundButton: View {
    let systemImage: String
    let label: String
    var size: CGFloat = 50
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: size, height: size)
                .background(Circle().fill(PhotoEditControlPalette.buttonFill))
                .overlay(Circle().stroke(PhotoEditControlPalette.buttonStroke, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

struct PhotoEditControlHeader: View {
    let icon: String
    let title: String
    let value: String
    var accent: Color = PhotoEditControlPalette.accent

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(PhotoEditControlPalette.subtitle)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 16, height: 16)

            Text(title)
                .foregroundColor(PhotoEditControlPalette.title)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)

            Spacer(minLength: 8)

            if !value.isEmpty {
                Text(value)
                    .foregroundColor(accent)
                    .font(.system(size: 14, weight: .semibold).monospacedDigit())
            }
        }
        .padding(.horizontal, PhotoEditControlPalette.sliderInset)
    }
}

/// Slider dei pannelli: traccia sottile, riempimento oro, pallino bianco grande (come lo slider
/// dell'intensità dei filtri). Se lo zero sta in mezzo (esposizione, contrasto…) il
/// riempimento parte dal centro e una tacca segna lo zero.
struct PhotoEditValueSlider: View {
    @Binding var value: CGFloat
    let range: ClosedRange<CGFloat>
    let step: CGFloat
    var accent: Color = PhotoEditControlPalette.accent
    /// Valore da cui parte il riempimento; `nil` = inizio dell'intervallo
    var origin: CGFloat? = nil
    var onEditingChanged: ((Bool) -> Void)? = nil
    var onValueChanged: ((CGFloat) -> Void)? = nil

    @State private var isDragging = false
    @State private var liveDragValue: CGFloat?

    private let thumbSize: CGFloat = 26
    private let trackHeight: CGFloat = 4

    var body: some View {
        GeometryReader { geometry in
            let usable = max(geometry.size.width - thumbSize, 1)
            let thumbX = normalized(liveDragValue ?? value) * usable
            let originX = normalized(origin ?? range.lowerBound) * usable
            let fillStart = min(thumbX, originX) + thumbSize / 2
            let fillWidth = abs(thumbX - originX)
            let hasCenter = origin.map { $0 > range.lowerBound && $0 < range.upperBound } ?? false

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(PhotoEditControlPalette.track)
                    .frame(height: trackHeight)
                    .padding(.horizontal, thumbSize / 2)

                if hasCenter {
                    Capsule()
                        .fill(Color.white.opacity(0.45))
                        .frame(width: 2, height: 10)
                        .offset(x: originX + thumbSize / 2 - 1)
                }

                Capsule()
                    .fill(accent)
                    .frame(width: fillWidth, height: trackHeight)
                    .offset(x: fillStart)

                Circle()
                    .fill(PhotoEditControlPalette.thumb)
                    .shadow(color: .black.opacity(0.28), radius: 4, x: 0, y: 2)
                    .frame(width: thumbSize, height: thumbSize)
                    .scaleEffect(isDragging ? 1.08 : 1.0)
                    .offset(x: thumbX)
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
                        updateValue(at: gesture.location.x, width: geometry.size.width)
                    }
                    .onEnded { _ in
                        isDragging = false
                        liveDragValue = nil
                        onEditingChanged?(false)
                    }
            )
        }
        .frame(height: 34)
        .animation(.easeOut(duration: 0.12), value: isDragging)
    }

    private func normalized(_ sourceValue: CGFloat) -> CGFloat {
        let clamped = min(max(sourceValue, range.lowerBound), range.upperBound)
        let denominator = range.upperBound - range.lowerBound
        guard denominator > 0 else { return 0 }
        return (clamped - range.lowerBound) / denominator
    }

    private func updateValue(at locationX: CGFloat, width: CGFloat) {
        let usable = max(width - thumbSize, 1)
        let clampedX = min(max(locationX - thumbSize / 2, 0), usable)
        let rawValue = range.lowerBound + clampedX / usable * (range.upperBound - range.lowerBound)
        let steppedValue = round(rawValue / step) * step
        let clampedValue = min(max(steppedValue, range.lowerBound), range.upperBound)
        liveDragValue = clampedValue

        if abs(clampedValue - value) >= step / 2 {
            value = clampedValue
            onValueChanged?(clampedValue)
        }
    }
}
