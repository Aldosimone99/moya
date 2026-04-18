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
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                if let _ = onClose {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: CloseButtonView.reservedHeight)
                }

                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        toolButton(.grain, isActive: grainActive)
                        toolButton(.blur, isActive: blurActive)
                    }
                    HStack(spacing: 6) {
                        toolButton(.exposure, isActive: exposureActive)
                        toolButton(.highlights, isActive: highlightsActive)
                    }
                }
                .padding(8)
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
            HStack(spacing: 9) {
                Image(systemName: tool.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 20, height: 20)

                Text(tool.title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Spacer(minLength: 0)
            }
            .foregroundColor(isActive ? activeAccentColor : Color.white.opacity(0.92))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(isActive ? activeAccentColor.opacity(0.10) : PhotoEditControlPalette.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(isActive ? activeAccentColor.opacity(0.20) : PhotoEditControlPalette.cardStroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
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
