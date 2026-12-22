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
        HStack(spacing: 0) {
            if let onClose {
                PhotoEditRoundButton(systemImage: "chevron.left", label: "Indietro".loc, action: onClose)
                    .padding(.leading, 20)
                    .padding(.trailing, 4)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(tools) { tool in
                        toolButton(tool, isActive: activeTools.contains(tool))
                    }
                }
                .padding(.leading, 10)
                .padding(.trailing, 44)
            }
            // La fila sfuma ai bordi: si capisce che continua
            .mask(
                LinearGradient(stops: [.init(color: .clear, location: 0),
                                       .init(color: .black, location: 0.04),
                                       .init(color: .black, location: 0.88),
                                       .init(color: .clear, location: 1)],
                               startPoint: .leading, endPoint: .trailing)
            )
        }
        .frame(height: PhotoEditControlPalette.rowHeight)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func toolButton(_ tool: Tool, isActive: Bool) -> some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            onToolSelected(tool)
        } label: {
            VStack(spacing: 7) {
                Image(systemName: tool.icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(isActive ? PhotoEditControlPalette.accent : .white)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(PhotoEditControlPalette.buttonFill))
                    .overlay(
                        Circle().stroke(isActive ? PhotoEditControlPalette.accent : PhotoEditControlPalette.buttonStroke,
                                        lineWidth: isActive ? 1.5 : 1)
                    )
                Text(tool.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(isActive ? PhotoEditControlPalette.accent : Color.white.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: 68)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tool.title))
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }
}
