import Foundation

/// Famiglia di filtri: le pellicole base stanno nella prima pagina della barra, le altre
/// in una cartella ("PACK").
enum FilterCategory: String, CaseIterable, Identifiable {
    case base
    case sicilianMood
    case film
    case cinematic
    case expired
    case retro

    var id: String { rawValue }

    /// Titolo della cartella (VoiceOver)
    var title: String {
        switch self {
        case .base: return "Base"
        case .sicilianMood: return "Sicilian Mood"
        case .film: return "Film"
        case .cinematic: return "Cinematic"
        case .expired: return "Expired"
        case .retro: return "Retro"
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
        case .retro: return "retro"
        }
    }

    /// Le cartelle, nell'ordine della barra
    static let folders: [FilterCategory] = [.sicilianMood, .film, .cinematic, .expired, .retro]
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
        // Il nome mostrato è numerato di seguito (senza i buchi dei filtri tolti); l'id resta quello salvato
        func family(_ prefix: String, _ numbers: [Int], _ category: FilterCategory) -> [FilterInfo] {
            numbers.enumerated().map { index, number in
                let id = "\(prefix) \(number)"
                return FilterInfo(id: id, displayName: blackAndWhiteNames[id] ?? "\(prefix) \(index + 1)", category: category)
            }
        }
        list += family("Sicilian Mood", sicilianMoodNumbers, .sicilianMood)
        list += family("Film", filmNumbers, .film)
        list += family("Expired", expiredNumbers, .expired)
        list.append(FilterInfo(id: "Expired BW", displayName: "Expired B&W", category: .expired))
        list.append(FilterInfo(id: "Expired Sepia", displayName: "Expired Sepia", category: .expired))
        list += family("Cinematic", cinematicNumbers, .cinematic)
        // In coda: l'editor video salva anche l'indice del filtro
        list += retroNames.map { FilterInfo(id: "Retro \($0)", displayName: "Retro \($0)", category: .retro) }
        return list
    }()

    /// I bianco e nero delle cartelle numerate si riconoscono dal nome. Sono gli ultimi della loro
    /// famiglia: così la numerazione degli altri resta senza buchi.
    private static let blackAndWhiteNames = [
        "Film 9": "Film B&W", "Cinematic 15": "Cinematic B&W 1", "Cinematic 16": "Cinematic B&W 2",
    ]

    /// Numeri (negli id) dei filtri LUT rimasti dopo la pulizia del 20/12/2026 (task-filtri.md §2)
    static let sicilianMoodNumbers = [1, 2, 4, 6, 7]
    static let filmNumbers = [1, 2, 3, 6, 9]
    static let expiredNumbers = [1, 3, 4, 5, 6, 8, 9, 10, 16, 17]
    static let cinematicNumbers = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 14, 15, 16]

    /// Cartella Retro (24/12/2026, task-filtri.md §2.1), dai look più naturali ai più forti.
    /// L'id è "Retro <nome>", il file `RETRO <NOME>.dat`.
    static let retroNames = ["Airy", "Pastel", "Honey", "Blush", "Lagoon", "Sunset",
                             "Miami", "Flash", "Cobalt", "Shadow", "Booth", "Neon"]

    private static let byID: [String: FilterInfo] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// Filtri tolti → filtro che li sostituisce, perché foto e video già salvati con il vecchio
    /// id continuino ad aprirsi con il look più vicino. Expired 7 aveva la stessa LUT di Expired 1;
    /// gli altri sono stati tolti il 20/12/2026 perché quasi uguali al sostituto (distanza media
    /// tra le LUT < ~10/255, misurata con `Scripts/lut_similarity.py`; task-filtri.md §2).
    static let removedIDs: [String: String] = [
        "Expired 7": "Expired 1",
        "Sicilian Mood 3": "Sicilian Mood 1", "Sicilian Mood 5": "Sicilian Mood 1",
        "Sicilian Mood 9": "Sicilian Mood 1", "Sicilian Mood 10": "Sicilian Mood 1",
        "Sicilian Mood 8": "Sicilian Mood 6",
        "Film 4": "Film 1", "Film 5": "Film 1", "Film 7": "Film 3", "Film 8": "Film 2", "Film 10": "Film 2",
        "Expired 2": "Expired 1", "Expired 13": "Expired 3", "Expired 14": "Expired 9",
        "Expired 15": "Expired 9", "Expired 11": "Expired 8", "Expired 12": "Expired 8",
        "Cinematic 11": "Cinematic 7", "Cinematic 12": "Cinematic 1", "Cinematic 13": "Cinematic 1",
        "Cinematic 17": "Cinematic 15",
    ]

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
