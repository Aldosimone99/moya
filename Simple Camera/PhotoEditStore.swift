import Foundation

/// Salvataggio delle modifiche di una foto in `Documents/edit_<id>.json`, accanto all'immagine.
///
/// Prima stavano tutte nel dizionario `EditedPhotos` di `UserDefaults`, che cresceva senza
/// limiti (nessuno lo puliva quando si cancellava una foto). Le voci vecchie si leggono
/// ancora e vengono spostate nel JSON al primo salvataggio.
enum PhotoEditStore {

    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    }

    static func fileURL(for identifier: String, in directory: URL = documentsDirectory) -> URL {
        directory.appendingPathComponent("edit_\(identifier).json")
    }

    /// Stato salvato, o `nil` se la foto non ha modifiche salvate.
    static func load(
        identifier: String,
        directory: URL = documentsDirectory,
        filterIndexForName: (String) -> Int? = { FilterManager.shared.filterIndex(for: $0) },
        legacy: (String) -> (filterIndex: Int, adjustments: [String: Any]?)? = PhotoEditStore.legacyState
    ) -> PhotoEditState? {
        let url = fileURL(for: identifier, in: directory)
        if let data = try? Data(contentsOf: url),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let index = (json["filter"] as? String).flatMap(filterIndexForName) ?? 0
            return PhotoEditState(filterIndex: index, adjustments: json["adjustments"] as? [String: Any])
        }
        if let old = legacy(identifier) {
            return PhotoEditState(filterIndex: old.filterIndex, adjustments: old.adjustments)
        }
        return nil
    }

    /// Scrive lo stato (o cancella il file se non c'è nessuna modifica) e toglie la voce vecchia.
    static func save(
        _ state: PhotoEditState,
        includeVintageLook: Bool,
        filterName: String?,
        identifier: String,
        directory: URL = documentsDirectory,
        removeLegacy: (String) -> Void = { FilterManager.shared.removeFilterState(identifier: $0) }
    ) {
        let url = fileURL(for: identifier, in: directory)
        defer { removeLegacy(identifier) }

        var json: [String: Any] = ["version": 1, "lastEdited": Date().timeIntervalSince1970]
        if state.filterIndex > 0, let filterName { json["filter"] = filterName }
        if let adjustments = state.adjustmentsDictionary(includeVintageLook: includeVintageLook) {
            json["adjustments"] = adjustments
        }
        guard json["filter"] != nil || json["adjustments"] != nil else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        guard let data = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// Da chiamare quando la foto viene cancellata.
    static func delete(identifier: String, directory: URL = documentsDirectory) {
        try? FileManager.default.removeItem(at: fileURL(for: identifier, in: directory))
        FilterManager.shared.removeFilterState(identifier: identifier)
    }

    /// Voce nel vecchio dizionario `EditedPhotos` di `UserDefaults`, se esiste.
    static func legacyState(_ identifier: String) -> (filterIndex: Int, adjustments: [String: Any]?)? {
        guard let edited = UserDefaults.standard.dictionary(forKey: "EditedPhotos") as? [String: [String: Any]],
              edited[identifier] != nil else { return nil }
        let (index, _, adjustments) = FilterManager.shared.loadFilterState(identifier: identifier)
        return (index, adjustments)
    }
}
