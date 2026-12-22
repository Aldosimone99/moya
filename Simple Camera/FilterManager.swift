import Foundation
import UIKit

/// Elenco dei filtri e applicazione a una `UIImage`.
final class FilterManager {
    static let shared = FilterManager()

    private init() {}

    // MARK: - Filter Data

    /// "Normale" + gli id del catalogo. L'indice è usato solo dalle impostazioni salvate dei video.
    let filters: [String] = [FilterCatalog.noneID] + FilterCatalog.all.map(\.id)

    // MARK: - Filter Application

    /// Applica il filtro (ricetta `FilmLook`) a una `UIImage`. `nil` se il filtro non esiste.
    func applyFilter(named filterName: String, to image: UIImage) -> UIImage? {
        FramePipeline.shared.apply(named: filterName, to: image)
    }

    /// L'indice si salva ancora con i video (insieme al nome), per le versioni precedenti.
    func filterIndex(for filterName: String) -> Int? {
        let name = FilterCatalog.currentID(for: filterName)
        return filters.firstIndex(where: { $0 == name })
    }

    func filterName(at index: Int) -> String? {
        guard index >= 0 && index < filters.count else { return nil }
        return filters[index]
    }

    // MARK: - Filter State Management

    func removeFilterState(identifier: String) {
        let defaults = UserDefaults.standard
        var editedPhotos = defaults.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]] ?? [:]
        editedPhotos.removeValue(forKey: identifier)
        defaults.set(editedPhotos, forKey: "EditedPhotos")
    }
}
