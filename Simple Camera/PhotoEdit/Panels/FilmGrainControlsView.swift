import SwiftUI

/// Pannello della grana, con intensità e dimensione (editor foto, editor video e fotocamera)
struct FilmGrainControlsView: View {
    @State var intensity: CGFloat
    /// Parametro di `FilmGrain`: più è piccolo, più la grana è grossa
    @State var size: CGFloat
    let onIntensityChanged: (CGFloat) -> Void
    let onSizeChanged: (CGFloat) -> Void
    var onEditingChanged: (Bool) -> Void = { _ in }
    let onBack: () -> Void

    private enum Control: CaseIterable {
        case intensity, size
        var title: String { self == .intensity ? "Intensità".loc : "Dimensione".loc }
    }
    @State private var control = Control.intensity

    private static let sizeRange = PhotoEditState.grainSizeRange

    /// Da fine (0) a grossa (1), come si legge lo slider
    private var coarseness: Binding<CGFloat> {
        let range = Self.sizeRange
        return Binding(get: { (range.upperBound - size) / (range.upperBound - range.lowerBound) },
                       set: { size = Self.size(forCoarseness: $0) })
    }

    private static func size(forCoarseness value: CGFloat) -> CGFloat {
        sizeRange.upperBound - value * (sizeRange.upperBound - sizeRange.lowerBound)
    }

    var body: some View {
        PhotoEditPanelRow(onBack: onBack) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    controlPicker
                    Spacer(minLength: 4)
                    Text("\(Int(((control == .intensity ? intensity : coarseness.wrappedValue) * 100).rounded()))%")
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                        .foregroundColor(PhotoEditControlPalette.accent)
                        .padding(.trailing, PhotoEditControlPalette.sliderInset)
                }
                switch control {
                case .intensity: slider($intensity, onChange: onIntensityChanged)
                case .size: slider(coarseness) { onSizeChanged(Self.size(forCoarseness: $0)) }
                }
            }
        }
    }

    private func slider(_ value: Binding<CGFloat>, onChange: @escaping (CGFloat) -> Void) -> some View {
        PhotoEditValueSlider(
            value: value,
            range: 0...1,
            step: 0.01,
            onEditingChanged: { editing in
                onEditingChanged(editing)
                if !editing { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            },
            onValueChanged: onChange
        )
        .transition(.opacity)
    }

    private var controlPicker: some View {
        HStack(spacing: 2) {
            ForEach(Control.allCases, id: \.self) { item in
                let isSelected = control == item
                Button {
                    guard !isSelected else { return }
                    withAnimation(.easeInOut(duration: 0.2)) { control = item }
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(isSelected ? PhotoEditControlPalette.accent : .white.opacity(0.75))
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().fill(isSelected ? Color(PhotoEditPalette.activeSegment) : .clear))
                        .overlay(Capsule().stroke(isSelected ? PhotoEditControlPalette.accent.opacity(0.6) : .clear, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(PhotoEditControlPalette.buttonFill))
    }
}
