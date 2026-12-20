import Foundation

/// Famiglia di filtri: le pellicole base stanno nella prima pagina della barra, le altre
/// in una cartella ("PACK").
enum FilterCategory: String, CaseIterable, Identifiable {
    case base
    case sicilianMood
    case film
    case cinematic
    case expired

    var id: String { rawValue }

    /// Titolo della cartella (VoiceOver)
    var title: String {
        switch self {
        case .base: return "Base"
        case .sicilianMood: return "Sicilian Mood"
        case .film: return "Film"
        case .cinematic: return "Cinematic"
        case .expired: return "Expired"
        }
    }

    /// Immagine della cartella in `Assets.xcassets`
    var folderThumbnail: String {
        switch self {
        case .base: return "normale"
        case .sicilianMood: return "sicilianmood"
        case .film: return "film"
        case .cinematic: return "cinematic"
        case .expired: return "expired"
        }
    }

    /// Le cartelle, nell'ordine della barra
    static let folders: [FilterCategory] = [.sicilianMood, .film, .cinematic, .expired]
}

/// Un filtro del catalogo.
struct FilterInfo: Identifiable, Hashable {
    /// Id stabile: è il nome salvato nelle modifiche delle foto (`edit_<id>.json`) e nelle
    /// impostazioni dei video, e la chiave della ricetta `FilmLook`. Non va mai cambiato.
    let id: String
    /// Nome mostrato all'utente (senza i nomi delle aziende, FC6)
    let displayName: String
    let category: FilterCategory
    /// Miniatura statica in `Assets.xcassets` (usata finché non c'è quella generata dalla foto)
    var thumbnailAsset: String { id.replacingOccurrences(of: " ", with: "").lowercased() }

    var look: FilmLook? { FilmLook.named(id) }
}

/// Elenco tipizzato di tutti i filtri (F3/F4): un'unica fonte per la barra dell'editor foto e
/// video, `FilterManager` (fotocamera) e il Rullino automatico. L'ordine è quello della barra.
enum FilterCatalog {

    /// Id del "nessun filtro" (primo elemento di `FilterManager.filters`)
    static let noneID = "Normale"

    static let all: [FilterInfo] = {
        var list: [FilterInfo] = [
            FilterInfo(id: "Kodak Ektar", displayName: "Ektar", category: .base),
            FilterInfo(id: "KodakGold200", displayName: "Gold 200", category: .base),
            FilterInfo(id: "KodakPortra400", displayName: "Portra 400", category: .base),
            FilterInfo(id: "KodakPortra800", displayName: "Portra 800", category: .base),
            FilterInfo(id: "CineStill800T", displayName: "Cine 800T", category: .base),
            FilterInfo(id: "Ilford HP5", displayName: "Mono HP5", category: .base),
            FilterInfo(id: "Fuji Velvia", displayName: "Velvia 100", category: .base),
        ]
        list += (1...10).map { FilterInfo(id: "Sicilian Mood \($0)", displayName: "Sicilian Mood \($0)", category: .sicilianMood) }
        list += (1...10).map { FilterInfo(id: "Film \($0)", displayName: "Film \($0)", category: .film) }
        // Il nome mostrato è numerato di seguito (senza il buco lasciato da Expired 7); l'id resta quello salvato
        list += (1...17).filter { $0 != 7 }.enumerated().map { FilterInfo(id: "Expired \($0.element)", displayName: "Expired \($0.offset + 1)", category: .expired) }
        list.append(FilterInfo(id: "Expired BW", displayName: "Expired B&W", category: .expired))
        list.append(FilterInfo(id: "Expired Sepia", displayName: "Expired Sepia", category: .expired))
        list += (1...17).map { FilterInfo(id: "Cinematic \($0)", displayName: "Cinematic \($0)", category: .cinematic) }
        return list
    }()

    private static let byID: [String: FilterInfo] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// Filtri tolti → filtro che li sostituisce, perché foto e video già salvati con il vecchio
    /// id continuino ad aprirsi con lo stesso look. Expired 7 aveva la stessa LUT di Expired 1.
    static let removedIDs: [String: String] = ["Expired 7": "Expired 1"]

    /// L'id attuale per un id salvato (sostituisce quelli tolti, gli altri restano invariati)
    static func currentID(for id: String) -> String {
        removedIDs[id] ?? id
    }

    /// Il filtro con questo id (anche un id tolto, risolto col sostituto);
    /// `nil` per "Normale", `nil` o id sconosciuti.
    static func info(for id: String?) -> FilterInfo? {
        guard let id else { return nil }
        return byID[currentID(for: id)]
    }

    static func filters(in category: FilterCategory) -> [FilterInfo] {
        all.filter { $0.category == category }
    }

    /// Nome da mostrare per un id (anche "Normale" e id sconosciuti, invariati)
    static func displayName(for id: String) -> String {
        byID[currentID(for: id)]?.displayName ?? id
    }
}
