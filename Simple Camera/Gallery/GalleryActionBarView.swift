import SwiftUI
import UIKit

/// Barra delle azioni: nella selezione prende il posto della tab bar, a schermo intero sta sotto la foto.
struct GalleryActionBarView: View {
    @ObservedObject private var themeManager = ThemeManager.shared
    let selectedCount: Int
    var onEdit: () -> Void
    var onShare: () -> Void
    var onDelete: () -> Void
    var onSave: () -> Void
    /// `nil` a schermo intero, dove si esce con la chiusura: il pulsante non c'è.
    var onCancel: (() -> Void)?

    private struct ActionItemButton: View {
        let title: String
        let systemName: String
        let color: Color
        let iconSize: CGFloat
        let fontSize: CGFloat
        let isEnabled: Bool
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                VStack(spacing: 4) {
                    Image(systemName: systemName)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: iconSize, height: iconSize)
                    Text(title)
                        .font(.system(size: fontSize, weight: .medium))
                        .lineLimit(1)
                        .allowsTightening(true)
                }
                .frame(maxWidth: .infinity)
            }
            .foregroundColor(isEnabled ? color : color.opacity(0.3))
            .contentShape(Rectangle())
            .disabled(!isEnabled)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            // Scala tutto proporzionalmente rispetto a un width "di progetto" (430pt ~ Pro Max)
            let designWidth: CGFloat = 430
            let s = max(0.82, min(1.0, width / designWidth)) // clamp 0.82...1.0

            let deviceW = UIScreen.main.bounds.width
            let barHeight: CGFloat = deviceW >= 414 ? 82 : 72 // allinea esattamente alla Tab Bar su iPhone 16
            let iconSizeBase: CGFloat = round(25 * s)           // 20–25pt
            let baseFontSize: CGFloat = round(12 * s)           // 10–12pt
            let hSpacing: CGFloat = round(20 * s)               // 16–20pt
            let sidePadding: CGFloat = deviceW >= 414 ? 24 : max(18, round(width * 0.06))   // 24 sui device grandi
            let innerPadding: CGFloat = max(12, min(22, round(width * 0.045))) // 4.5% interno

            // Calcola una dimensione font uniforme che entri nello slot di ciascun bottone
            let titles = (onCancel == nil ? [] : ["Annulla".loc]) + ["Modifica".loc, "Condividi".loc, "Salva".loc, "Elimina".loc]
            let uiFont = UIFont.systemFont(ofSize: baseFontSize, weight: .medium)
            let maxTitleWidth = titles.map { (s) -> CGFloat in
                (s as NSString).size(withAttributes: [.font: uiFont]).width
            }.max() ?? 0

            let totalHorizontalPadding = sidePadding * 2 + innerPadding * 2
            let contentWidth = width - totalHorizontalPadding
            let totalSpacing = hSpacing * CGFloat(titles.count - 1)
            let slotWidth = max(1, (contentWidth - totalSpacing) / CGFloat(titles.count))

            let scale = min(1.0, slotWidth / maxTitleWidth)
            let uniformFontSize = max(9, baseFontSize * scale) // non scendere sotto 9pt

            let adjustedIconSize: CGFloat = (s < 0.92 && scale < 0.95) ? max(20, iconSizeBase - 2) : iconSizeBase

            ZStack {
                HStack(spacing: hSpacing) {
                    if let onCancel = onCancel {
                        ActionItemButton(
                            title: "Annulla".loc,
                            systemName: "xmark.circle",
                            color: Color(MOYAColors.uiElements),
                            iconSize: adjustedIconSize,
                            fontSize: uniformFontSize,
                            isEnabled: true,
                            action: onCancel
                        )
                    }
                    ActionItemButton(
                        title: "Modifica".loc, 
                        systemName: "pencil", 
                        color: Color(MOYAColors.uiElements), 
                        iconSize: adjustedIconSize, 
                        fontSize: uniformFontSize, 
                        isEnabled: selectedCount == 1, // Abilita solo per una singola immagine
                        action: onEdit
                    )
                    ActionItemButton(
                        title: "Condividi".loc, 
                        systemName: "square.and.arrow.up", 
                        color: Color(MOYAColors.uiElements), 
                        iconSize: adjustedIconSize, 
                        fontSize: uniformFontSize, 
                        isEnabled: selectedCount > 0,
                        action: onShare
                    )
                    ActionItemButton(
                        title: "Salva".loc, 
                        systemName: "tray.and.arrow.down", 
                        color: Color(MOYAColors.uiElements), 
                        iconSize: adjustedIconSize, 
                        fontSize: uniformFontSize, 
                        isEnabled: selectedCount > 0,
                        action: onSave
                    )
                    ActionItemButton(
                        title: "Elimina".loc, 
                        systemName: "trash", 
                        color: .red, 
                        iconSize: adjustedIconSize, 
                        fontSize: uniformFontSize, 
                        isEnabled: selectedCount > 0,
                        action: onDelete
                    )
                }
                .padding(.horizontal, innerPadding)
                .padding(.vertical, max(4, round(6 * s)))
            }
            .frame(height: barHeight)
            .background(Color(MOYAColors.buttons.withAlphaComponent(0.2)))
            .cornerRadius(barHeight / 2)
            .padding(.horizontal, sidePadding) // padding esterno
        }
    }
}
