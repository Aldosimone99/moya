import SwiftUI

/// Pannello "Strumenti": tutti gli strumenti in una fila scorrevole (T1). Grana e blur aprono
/// i loro pannelli; le altre regolazioni il pannello unico `PhotoEditAdjustmentPanelView`.
struct PhotoEditEffectsToolsBarView: View {
    enum Tool: Hashable, Identifiable {
        case grain
        case blur
        case adjustment(PhotoEditAdjustment)

        static let all: [Tool] = [.adjustment(.exposure), .adjustment(.brightness), .adjustment(.contrast),
                                  .adjustment(.highlights), .adjustment(.shadows), .adjustment(.saturation),
                                  .adjustment(.warmth), .adjustment(.fade), .adjustment(.vignette),
                                  .grain, .blur]

        var id: String {
            switch self {
            case .grain: return "grain"
            case .blur: return "blur"
            case .adjustment(let a): return a.rawValue
            }
        }

        var title: String {
            switch self {
            case .grain: return "Grana".loc
            case .blur: return "Blur".loc
            case .adjustment(let a): return a.title
            }
        }

        var icon: String {
            switch self {
            case .grain: return "sparkles"
            case .blur: return "camera.filters"
            case .adjustment(let a): return a.icon
            }
        }
    }

    /// Strumenti mostrati (l'editor video ne ha solo alcuni)
    var tools: [Tool] = Tool.all
    /// Strumenti con un valore diverso dal neutro (o col pannello aperto)
    let activeTools: Set<Tool>
    let onToolSelected: (Tool) -> Void
    let onClose: (() -> Void)?

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                if let _ = onClose {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: CloseButtonView.reservedHeight)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(tools) { tool in
                            toolButton(tool, isActive: activeTools.contains(tool))
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                }
                .background(panelBackground)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }

            if let onClose {
                CloseButtonView(action: onClose)
                    .frame(width: CloseButtonView.layoutSize, height: CloseButtonView.layoutSize)
                    .padding(.top, CloseButtonView.topInset)
                    .padding(.leading, CloseButtonView.leadingInset)
                    .zIndex(1000)
            }
        }
    }

    private func toolButton(_ tool: Tool, isActive: Bool) -> some View {
        Button {
            onToolSelected(tool)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: tool.icon)
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(
                        Circle().fill(isActive ? activeAccentColor.opacity(0.14) : PhotoEditControlPalette.cardFill)
                    )
                    .overlay(
                        Circle().stroke(isActive ? activeAccentColor.opacity(0.45) : PhotoEditControlPalette.cardStroke,
                                        lineWidth: 1)
                    )
                Text(tool.title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundColor(isActive ? activeAccentColor : Color.white.opacity(0.92))
            .frame(width: 66)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tool.title))
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    private var panelBackground: some View {
        RoundedRectangle(cornerRadius: 24)
            .fill(PhotoEditControlPalette.panelFill)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                ZStack {
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(PhotoEditControlPalette.panelStroke, lineWidth: 1.2)

                    RoundedRectangle(cornerRadius: 24)
                        .inset(by: 1)
                        .stroke(PhotoEditControlPalette.panelInnerStroke, lineWidth: 0.6)
                }
            )
            .shadow(color: Color.black.opacity(0.14), radius: 14, x: 0, y: 10)
    }

    private var activeAccentColor: Color {
        Color(red: 0.95, green: 0.82, blue: 0.59)
    }
}
