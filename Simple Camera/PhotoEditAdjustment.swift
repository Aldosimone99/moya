import SwiftUI

/// Le regolazioni a un solo slider dell'editor (T1). Ognuna sa dove sta in `PhotoEditState`,
/// il suo intervallo, il valore neutro e come mostrare il numero: un solo pannello
/// (`PhotoEditAdjustmentPanelView`) le serve tutte, al posto di un pannello per strumento.
enum PhotoEditAdjustment: String, CaseIterable, Identifiable {
    case exposure
    case brightness
    case contrast
    case saturation
    case highlights
    case shadows
    case warmth
    case fade
    case vignette

    var id: String { rawValue }

    var title: String {
        switch self {
        case .exposure: return "Esposizione".loc
        case .brightness: return "Luminosità".loc
        case .contrast: return "Contrasto".loc
        case .saturation: return "Saturazione".loc
        case .highlights: return "Alte luci".loc
        case .shadows: return "Ombre".loc
        case .warmth: return "Calore".loc
        case .fade: return "Sbiadito".loc
        case .vignette: return "Vignetta".loc
        }
    }

    var icon: String {
        switch self {
        case .exposure: return "plusminus.circle"
        case .brightness: return "sun.min"
        case .contrast: return "circle.lefthalf.filled"
        case .saturation: return "drop"
        case .highlights: return "sun.max.fill"
        case .shadows: return "moon"
        case .warmth: return "thermometer.medium"
        case .fade: return "cloud.fog"
        case .vignette: return "circle.dashed"
        }
    }

    var keyPath: WritableKeyPath<PhotoEditState, CGFloat> {
        switch self {
        case .exposure: return \.exposure
        case .brightness: return \.brightness
        case .contrast: return \.contrast
        case .saturation: return \.saturation
        case .highlights: return \.highlights
        case .shadows: return \.shadows
        case .warmth: return \.warmth
        case .fade: return \.filterFade
        case .vignette: return \.vignette
        }
    }

    var range: ClosedRange<CGFloat> {
        switch self {
        case .exposure, .warmth: return -1...1
        case .brightness: return -0.3...0.3
        case .contrast: return 0.7...1.3
        case .saturation: return 0...2
        case .highlights, .shadows, .fade, .vignette: return 0...1
        }
    }

    /// Valore neutro (anche quello del doppio tocco)
    var neutral: CGFloat {
        switch self {
        case .contrast, .saturation: return 1
        default: return 0
        }
    }

    func value(in state: PhotoEditState) -> CGFloat { state[keyPath: keyPath] }

    func isActive(in state: PhotoEditState) -> Bool { abs(value(in: state) - neutral) > 0.0001 }

    /// Numero mostrato: EV per l'esposizione, altrimenti −100…+100 (o 0…100) attorno al neutro
    func display(_ value: CGFloat) -> String {
        if self == .exposure {
            let ev = String(format: "%.2f", value)
            return value > 0.004 ? "+\(ev)" : ev
        }
        let span = range.upperBound - neutral
        let percent = Int(((value - neutral) / span * 100).rounded())
        return range.lowerBound < neutral && percent > 0 ? "+\(percent)" : "\(percent)"
    }

    /// Passo per VoiceOver (un decimo dell'intervallo)
    var accessibilityStep: CGFloat { (range.upperBound - range.lowerBound) / 20 }
}

/// Regolazione mostrata dal pannello e il suo valore, osservabili.
final class PhotoEditAdjustmentModel: ObservableObject {
    @Published var adjustment: PhotoEditAdjustment = .exposure
    @Published var value: CGFloat = 0
}

/// Pannello con lo slider della regolazione corrente. Doppio tocco sul titolo (o "Reimposta")
/// riporta al valore neutro (T3).
struct PhotoEditAdjustmentPanelView: View {
    @ObservedObject var model: PhotoEditAdjustmentModel
    /// Nuovo valore; `true` quando il dito si stacca (o dopo un reset)
    let onChange: (CGFloat, Bool) -> Void
    let onEditingChanged: (Bool) -> Void
    let onBack: () -> Void

    private var adjustment: PhotoEditAdjustment { model.adjustment }

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Color.clear)
                    .frame(height: CloseButtonView.reservedHeight)

                PhotoEditControlPanel(horizontalPadding: 18, verticalPadding: 14) {
                    VStack(spacing: 12) {
                        HStack(spacing: 8) {
                            PhotoEditControlHeader(icon: adjustment.icon, title: adjustment.title,
                                                   value: adjustment.display(model.value))
                            if adjustment.isActive(in: stateProxy) {
                                Button(action: reset) {
                                    Image(systemName: "arrow.counterclockwise")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundColor(PhotoEditControlPalette.subtitle)
                                        .frame(width: 28, height: 28)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text("Reimposta".loc))
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2, perform: reset)

                        PhotoEditValueSlider(
                            value: Binding(
                                get: { model.value },
                                set: { newValue in
                                    model.value = newValue
                                    onChange(newValue, false)
                                }
                            ),
                            range: adjustment.range,
                            step: 0.01,
                            onEditingChanged: { editing in
                                onEditingChanged(editing)
                                if !editing { onChange(model.value, true) }
                            }
                        )
                        .frame(height: 28)
                        .accessibilityElement()
                        .accessibilityLabel(Text(adjustment.title))
                        .accessibilityValue(Text(adjustment.display(model.value)))
                        .accessibilityAdjustableAction { direction in
                            let step = adjustment.accessibilityStep
                            let next = direction == .increment ? model.value + step : model.value - step
                            model.value = min(max(next, adjustment.range.lowerBound), adjustment.range.upperBound)
                            onChange(model.value, true)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 18)
            }

            CloseButtonView(action: onBack)
                .frame(width: CloseButtonView.layoutSize, height: CloseButtonView.layoutSize)
                .padding(.top, CloseButtonView.topInset)
                .padding(.leading, CloseButtonView.leadingInset)
                .zIndex(1000)
        }
    }

    /// Stato minimo per sapere se la regolazione è fuori dal neutro
    private var stateProxy: PhotoEditState {
        var s = PhotoEditState()
        s[keyPath: adjustment.keyPath] = model.value
        return s
    }

    private func reset() {
        guard adjustment.isActive(in: stateProxy) else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        model.value = adjustment.neutral
        onChange(adjustment.neutral, true)
    }
}
