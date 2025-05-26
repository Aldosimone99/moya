import SwiftUI
import UIKit

// MARK: - FiltersBarView Unificata
struct FiltersBarView: View {
    let filters: [String]
    let abbreviations: [String: String]
    let filterThumbnailNames: [String: String]
    @Binding var selectedIndex: Int
    let onFilterSelected: (Int) -> Void
    
    // Stato interno per forzare aggiornamenti UI
    @State private var localSelectedIndex: Int
    
    // Inizializzatore aggiornato
    init(filters: [String], abbreviations: [String: String], filterThumbnailNames: [String: String], 
         selectedIndex: Binding<Int>, onFilterSelected: @escaping (Int) -> Void) {
        self.filters = filters
        self.abbreviations = abbreviations
        self.filterThumbnailNames = filterThumbnailNames
        self._selectedIndex = selectedIndex
        self.onFilterSelected = onFilterSelected
        self._localSelectedIndex = State(initialValue: selectedIndex.wrappedValue)
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 20) {
                ForEach(0..<filters.count, id: \.self) { index in
                    FilterItemView(
                        name: abbreviations[filters[index]] ?? filters[index],
                        imageName: filterThumbnailNames[filters[index]] ?? "placeholder",
                        isSelected: localSelectedIndex == index
                    )
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            localSelectedIndex = index
                            selectedIndex = index
                        }
                        onFilterSelected(index)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .frame(height: 100)
        .background(Color(MOYAColors.texture.withAlphaComponent(0.85)))
        .cornerRadius(15)
        .onChange(of: selectedIndex) { newValue in
            localSelectedIndex = newValue
        }
    }
}

// MARK: - FilterItemView Unificata
struct FilterItemView: View {
    let name: String
    let imageName: String
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 4) {
            let image = UIImage(named: imageName) ?? UIImage(named: "placeholder") ?? UIImage()
            
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? Color(MOYAColors.uiElements) : Color.clear, lineWidth: 3)
                )

            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isSelected ? Color(MOYAColors.uiElements) : Color(MOYAColors.mainText))
                .fixedSize(horizontal: true, vertical: false)

            Circle()
                .fill(Color(MOYAColors.uiElements))
                .frame(width: 6, height: 6)
                .opacity(isSelected ? 1 : 0)
        }
    }
}

// MARK: - FiltersBarManager per gestire la logica comune
class FiltersBarManager {
    static let shared = FiltersBarManager()
    
    // Filtri CUBE supportati
    let cubeFilters = [
        "Normale",
        "Kodak Ektar",
        "KodakGold200",
        "KodakPortra400",
        "KodakPortra800",
        "CineStill800T",
        "Ilford HP5",
        "LomoChrome 92",
        "Fuji Velvia"
    ]
    
    // Mappa filtro → nome immagine in Assets.xcassets
    let filterThumbnailNames: [String: String] = [
        "Normale": "normal",
        "Kodak Ektar": "KodakEktar",
        "KodakGold200": "KodakGold200",
        "KodakPortra400": "KodakPortra400",
        "KodakPortra800": "KodakPortra800",
        "CineStill800T": "CineStill800T",
        "Ilford HP5": "IlfordHP5",
        "LomoChrome 92": "LomoChrome92",
        "Fuji Velvia": "FujiVelvia100"
    ]
    
    private init() {}
    
    // Metodo per creare la barra dei filtri
    func createFiltersBarView(
        selectedIndex: Binding<Int>,
        onFilterSelected: @escaping (Int) -> Void
    ) -> FiltersBarView {
        return FiltersBarView(
            filters: cubeFilters,
            abbreviations: FiltersManager.shared.filterAbbreviations,
            filterThumbnailNames: filterThumbnailNames,
            selectedIndex: selectedIndex,
            onFilterSelected: onFilterSelected
        )
    }
    
    // Metodo per configurare l'hosting controller
    func setupFiltersBarHostingController<T: UIViewController>(
        in viewController: T,
        selectedIndex: Binding<Int>,
        onFilterSelected: @escaping (Int) -> Void
    ) -> UIHostingController<AnyView> {
        let filtersBarView = createFiltersBarView(
            selectedIndex: selectedIndex,
            onFilterSelected: onFilterSelected
        )
        
        let hostingController = UIHostingController(rootView: AnyView(filtersBarView))
        hostingController.view.backgroundColor = .clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true
        
        viewController.addChild(hostingController)
        viewController.view.addSubview(hostingController.view)
        hostingController.view.layer.zPosition = 1000
        hostingController.didMove(toParent: viewController)
        
        return hostingController
    }
    
    // Metodo per applicare i constraints
    func addConstraints(
        to hostingController: UIHostingController<AnyView>,
        in viewController: UIViewController
    ) {
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: viewController.view.leadingAnchor, constant: 5),
            hostingController.view.trailingAnchor.constraint(equalTo: viewController.view.trailingAnchor, constant: -5),
            hostingController.view.bottomAnchor.constraint(equalTo: viewController.view.safeAreaLayoutGuide.bottomAnchor, constant: -128),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
    }
}