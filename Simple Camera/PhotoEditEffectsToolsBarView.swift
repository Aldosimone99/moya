import SwiftUI

struct PhotoEditEffectsToolsBarView: View {
    enum Tool: String, CaseIterable {
        case grain
        case blur
        case exposure
        case highlights

        var title: String {
            switch self {
            case .grain:
                return "Grana".loc
            case .blur:
                return "Blur".loc
            case .exposure:
                return "Esposizione".loc
            case .highlights:
                return "Alte luci".loc
            }
        }

        var icon: String {
            switch self {
            case .grain:
                return "sparkles"
            case .blur:
                return "camera.filters"
            case .exposure:
                return "camera.aperture"
            case .highlights:
                return "sun.max.fill"
            }
        }
    }

    let grainActive: Bool
    let blurActive: Bool
    let exposureActive: Bool
    let highlightsActive: Bool
    let onToolSelected: (Tool) -> Void
    let onClose: (() -> Void)?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(spacing: 0) {
                if let _ = onClose {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: 70)
                }

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        toolButton(.grain, isActive: grainActive)
                        toolButton(.blur, isActive: blurActive)
                    }
                    HStack(spacing: 10) {
                        toolButton(.exposure, isActive: exposureActive)
                        toolButton(.highlights, isActive: highlightsActive)
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color(MOYAColors.texture.withAlphaComponent(0.96)))
                        .shadow(color: Color.black.opacity(0.24), radius: 10, x: 0, y: 4)
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }

            if let onClose {
                CloseButtonView(action: onClose)
                    .frame(width: 40, height: 40)
                    .padding(.top, 35)
                    .padding(.trailing, 20)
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
                    .font(.system(size: 14, weight: .semibold))
                Text(tool.title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Capsule()
                    .fill(isActive ? Color(MOYAColors.buttons) : Color.clear)
                    .frame(width: 28, height: 3)
            }
            .foregroundColor(isActive ? Color(MOYAColors.buttons) : Color(MOYAColors.titleText))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}
