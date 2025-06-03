import SwiftUI
import UIKit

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
        "Fuji Velvia",
        "MonoChrome"
    ]
    
    // Mappa filtro → nome immagine in Assets.xcassets
    let filterThumbnailNames: [String: String] = [
        "Normale": "normal",
        "Kodak Ektar": "KodakEktar",
        "KodakGold200": "KodakGold200", 
        "KodakPortra400": "KodakPortra400",
        "KodakPortra800": "KodakPortra800",
        "CineStill800T": "CineStill800T",
        "Ilford HP5": "IlFordHP5", // iOS sceglierà automaticamente tra 1x, 2x, 3x
        "LomoChrome 92": "LomoChrome92",
        "Fuji Velvia": "FujiVelvia100",
        "MonoChrome": "MonoChrome"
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
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true
        
        viewController.addChild(hostingController)
        viewController.view.addSubview(hostingController.view)
        hostingController.view.layer.zPosition = 1000
        hostingController.didMove(toParent: viewController)
        
        print("✅ FiltersBarHostingController configurato per \(String(describing: type(of: viewController)))")
        
        return hostingController
    }
    
    // Metodo per applicare i constraints - VERSIONE MIGLIORATA
    func addConstraints(
        to hostingController: UIHostingController<AnyView>,
        in viewController: UIViewController
    ) {
        // Applica constraints diversi in base al tipo di view controller
        if viewController is CameraViewController {
            // Constraints per CameraViewController
            NSLayoutConstraint.activate([
                hostingController.view.leadingAnchor.constraint(equalTo: viewController.view.leadingAnchor, constant: 5),
                hostingController.view.trailingAnchor.constraint(equalTo: viewController.view.trailingAnchor, constant: -5),
                hostingController.view.bottomAnchor.constraint(equalTo: viewController.view.safeAreaLayoutGuide.bottomAnchor, constant: -128),
                hostingController.view.heightAnchor.constraint(equalToConstant: 100)
            ])
        } else {
            // Constraints di default per altri view controller (come HomeViewController)
            NSLayoutConstraint.activate([
                hostingController.view.leadingAnchor.constraint(equalTo: viewController.view.leadingAnchor, constant: 5),
                hostingController.view.trailingAnchor.constraint(equalTo: viewController.view.trailingAnchor, constant: -5),
                hostingController.view.bottomAnchor.constraint(equalTo: viewController.view.safeAreaLayoutGuide.bottomAnchor, constant: -128),
                hostingController.view.heightAnchor.constraint(equalToConstant: 100)
            ])
        }
        
        print("✅ Constraints applicati per \(String(describing: type(of: viewController)))")
    }
    
    // RIPRISTINATO: Metodo debug semplice come prima
    func debugFilterMappings() {
        print("🔍 DEBUG: Mappings filtri disponibili:")
        for filter in cubeFilters {
            let asset = filterThumbnailNames[filter] ?? "placeholder"
            let abbreviation = FiltersManager.shared.filterAbbreviations[filter] ?? filter
            
            if let image = UIImage(named: asset) {
                print("  ✅ '\(filter)' → '\(asset)' → abbreviazione: '\(abbreviation)' (dimensioni: \(image.size))")
            } else {
                print("  ❌ '\(filter)' → '\(asset)' → abbreviazione: '\(abbreviation)' (IMMAGINE NON TROVATA)")
            }
        }
    }
    
    // MARK: - Metodi per applicazione filtri
    
    /// Applica un filtro CUBE basato sull'indice selezionato
    /// - Parameters:
    ///   - index: Indice del filtro nella lista cubeFilters
    ///   - image: Immagine da processare
    /// - Returns: Immagine filtrata o immagine originale se il filtro non è disponibile
    func applyCubeFilter(at index: Int, to image: UIImage) -> UIImage {
        guard index >= 0 && index < cubeFilters.count else {
            print("❌ Indice filtro non valido: \(index)")
            return image
        }
        
        let filterName = cubeFilters[index]
        print("🔍 Tentativo di applicare filtro: \(filterName) (indice \(index))")
        
        // Se è "Normale", restituisci l'immagine originale
        if filterName == "Normale" {
            print("✅ Applicato filtro Normale (nessuna modifica)")
            return image
        }
        
        // Verifica disponibilità del filtro
        guard MonoChromeFilter.isCubeFilterAvailable(filterName: filterName) else {
            print("❌ Filtro \(filterName) non disponibile")
            return image
        }
        
        // Applica il filtro
        if let filteredImage = MonoChromeFilter.applyCubeFilter(filterName: filterName, to: image) {
            print("✅ Filtro \(filterName) applicato con successo")
            return filteredImage
        } else {
            print("❌ Errore nell'applicazione del filtro \(filterName)")
            return image
        }
    }
    
    /// Ottiene il nome del filtro dall'indice
    /// - Parameter index: Indice del filtro
    /// - Returns: Nome del filtro o "Sconosciuto" se l'indice non è valido
    func getFilterName(at index: Int) -> String {
        guard index >= 0 && index < cubeFilters.count else {
            return "Sconosciuto"
        }
        return cubeFilters[index]
    }
}