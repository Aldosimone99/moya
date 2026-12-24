import SwiftUI
import UIKit

// Aggiornato per includere solo Home, Camera e Gallery
public enum TabbedItems: Int, CaseIterable {
    case camera = 0
    case home = 1   // Home è ora il tab centrale
    case gallery = 2
    
    var title: String {
        switch self {
        case .camera:
            return "Fotocamera".loc
        case .home:
            return "Home".loc
        case .gallery:
            return "Galleria".loc
        }
    }
    
    var iconName: String {
        switch self {
        case .camera:
            return "camera.fill"
        case .home:
            return "house.fill"
        case .gallery:
            return "photo.stack"
        }
    }
    
    // Aggiungiamo una proprietà per determinare se l'elemento è il pulsante home centrale
    var isHomeButton: Bool {
        return self == .home
    }
}

public struct TabBarView: View {
    @Binding var selectedTab: Int
    /// Larghezza dello schermo, non della pillola
    let screenWidth: CGFloat
    @Environment(\.colorScheme) var colorScheme
    @ObservedObject private var themeManager = ThemeManager.shared

    var onTabChanged: ((Int) -> Void)?

    private var backgroundColor: Color {
        Color(MOYAColors.buttons.withAlphaComponent(0.2))
    }

    private var activeColor: Color {
        Color(MOYAColors.uiElements)
    }

    private var inactiveColor: Color {
        Color(MOYAColors.uiElements.withAlphaComponent(0.6))
    }

    public var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            // Scala in base a 430pt (Pro Max)
            let designWidth: CGFloat = 430
            let s = max(0.82, min(1.0, width / designWidth))

            // Altezza della pillola: su device grandi allineata alla Tab Bar (~82pt)
            let barHeight: CGFloat = screenWidth >= 414 ? 82 : max(72, round(80 * s))
            let sidePadding: CGFloat = 24 // torna alla larghezza visiva precedente
            let hSpacing: CGFloat = round(18 * s)
            // Scala le icone rispetto alla larghezza del dispositivo (non quella della pillola)
            let sIcons = min(1.0, screenWidth / designWidth)
            let iconSize: CGFloat = max(23, round(26 * sIcons))           // laterali
            let activeDiameter: CGFloat = max(52, round(60 * sIcons))     // cerchi laterali
            let homeActiveDiameter: CGFloat = max(60, round(64 * sIcons)) // cerchio centrale leggermente più piccolo
            let homeIconSize: CGFloat = max(24, round(26 * sIcons))       // icona home

            ZStack {
                HStack(spacing: hSpacing) {
                    ForEach(TabbedItems.allCases, id: \.self) { item in
                        Button {
                            selectedTab = item.rawValue
                            onTabChanged?(item.rawValue)
                        } label: {
                            if item.isHomeButton {
                                homeButton(isActive: selectedTab == item.rawValue,
                                           iconSize: homeIconSize,
                                           activeDiameter: homeActiveDiameter)
                            } else {
                                customTabItem(
                                    systemName: item.iconName,
                                    title: item.title,
                                    isActive: (selectedTab == item.rawValue),
                                    iconSize: iconSize,
                                    activeDiameter: activeDiameter
                                )
                            }
                        }
                        .accessibilityLabel(item.title)
                        .accessibilityAddTraits(selectedTab == item.rawValue ? .isSelected : [])
                    }
                }
                .padding(.all, max(4, round(6 * s)))
            }
            .frame(height: barHeight)
            .background(backgroundColor)
            .cornerRadius(barHeight / 2)
            .padding(.horizontal, sidePadding)
        }
    }

    private func homeButton(isActive: Bool, iconSize: CGFloat, activeDiameter: CGFloat) -> some View {
        VStack(spacing: 4) {
            if isActive {
                ZStack {
                    Circle()
                        .foregroundColor(activeColor)
                        .frame(width: activeDiameter, height: activeDiameter)
                    Image(systemName: "house.fill")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .foregroundColor(Color.white)
                        .frame(width: iconSize, height: iconSize)
                }
            } else {
                Image(systemName: "house.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(inactiveColor)
                    .frame(width: iconSize, height: iconSize)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func customTabItem(systemName: String, title: String, isActive: Bool, iconSize: CGFloat, activeDiameter: CGFloat) -> some View {
        ZStack {
            if isActive {
                Circle()
                    .fill(activeColor)
                    .frame(width: activeDiameter, height: activeDiameter)
            }
            Image(systemName: systemName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundColor(isActive ? Color.white : inactiveColor)
                .frame(width: iconSize, height: iconSize)
        }
        .frame(width: activeDiameter, height: activeDiameter)
    }
}

extension TabBarView {
    static let height: CGFloat = 100

    /// Larghezza della barra su uno schermo largo `screenWidth`
    static func width(in screenWidth: CGFloat) -> CGFloat {
        if screenWidth >= 430 { return (screenWidth * 0.84).rounded() } // Pro Max
        if screenWidth >= 414 { return 340 }                           // Plus
        return (screenWidth * 0.78).rounded()
    }
}

extension UIViewController {
    /// Mette la tab bar in basso al centro (Home e import).
    func embedTabBar(selected: TabbedItems, onSelect: @escaping (TabbedItems) -> Void) -> UIHostingController<TabBarView> {
        let controller = UIHostingController(rootView: TabBarView(selectedTab: .constant(selected.rawValue),
                                                                    screenWidth: view.bounds.width) { tab in
            TabbedItems(rawValue: tab).map(onSelect)
        })
        controller.view.backgroundColor = .clear
        controller.view.isOpaque = false
        addChild(controller)
        view.addSubview(controller.view)
        controller.didMove(toParent: self)
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            controller.view.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            controller.view.widthAnchor.constraint(equalToConstant: TabBarView.width(in: view.bounds.width)),
            controller.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            controller.view.heightAnchor.constraint(equalToConstant: TabBarView.height)
        ])
        return controller
    }
}
