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

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                toolButton(.grain, isActive: grainActive)
                toolButton(.blur, isActive: blurActive)
                toolButton(.exposure, isActive: exposureActive)
                toolButton(.highlights, isActive: highlightsActive)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(Color(MOYAColors.texture.withAlphaComponent(0.96)))
                .overlay(
                    RoundedRectangle(cornerRadius: 22)
                        .stroke(Color(MOYAColors.uiElements.withAlphaComponent(0.38)), lineWidth: 1.2)
                )
                .shadow(color: Color.black.opacity(0.24), radius: 10, x: 0, y: 4)
        )
        .padding(.horizontal, 16)
    }

    private func toolButton(_ tool: Tool, isActive: Bool) -> some View {
        Button {
            onToolSelected(tool)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: tool.icon)
                    .font(.system(size: 15, weight: .semibold))
                Text(tool.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
            }
            .foregroundColor(isActive ? Color.black : Color(MOYAColors.titleText))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(minWidth: 110)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .fill(isActive ? Color(MOYAColors.buttons) : Color.white.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color.white.opacity(isActive ? 0.0 : 0.12), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
