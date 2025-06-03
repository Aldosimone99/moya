import SwiftUI
import UIKit

// MARK: - FiltersBarManager per gestire la logica comune
class FiltersBarManager {
    static let shared = FiltersBarManager()
    private init() {}
    
    // NUOVO: Filtri specifici per CUBE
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
    
    // NUOVO: Abbreviazioni specifiche
    let cubeFilterAbbreviations: [String: String] = [
        "Normale": "Normale",
        "Kodak Ektar": "Ektar",
        "KodakGold200": "Gold 200",
        "KodakPortra400": "Portra 400",
        "KodakPortra800": "Portra 800",
        "CineStill800T": "CineStill",
        "Ilford HP5": "HP5",
        "LomoChrome 92": "Lomo 92",
        "Fuji Velvia": "Velvia"
    ]
    
    // NUOVO: Thumbnails specifici
    let cubeFilterThumbnailNames: [String: String] = [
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
    
    // Metodo per creare la barra dei filtri
    func createFiltersBarView(
        selectedIndex: Binding<Int>,
        onFilterSelected: @escaping (Int) -> Void
    ) -> FiltersBarView {
        return FiltersBarView(
            filters: cubeFilters,
            abbreviations: cubeFilterAbbreviations,
            filterThumbnailNames: cubeFilterThumbnailNames,
            selectedIndex: selectedIndex,
            onFilterSelected: onFilterSelected,
            useDarkBackground: false,
            useWhiteText: true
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
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        
        viewController.addChild(hostingController)
        viewController.view.addSubview(hostingController.view)
        hostingController.didMove(toParent: viewController)
        
        return hostingController
    }
}