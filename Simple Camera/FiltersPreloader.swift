import Foundation

/// Gestisce il precaricamento di tutti i filtri disponibili nell'app.
class FiltersPreloader {
    static let shared = FiltersPreloader()
    private init() {
        // Precarica tutti i filtri LUT all'avvio per massima reattività
        preloadAllFiltersConcurrent {
            print("✅ Precaricamento filtri LUT completato all'avvio")
        }
    }

    // Cache thread-safe semplice per i file CUBE/DAT
    private var cubeCache: [String: Data] = [:]
    private let cacheQueue = DispatchQueue(label: "com.simplecamera.cubecache", attributes: .concurrent)

    // Filtri "hot" da precaricare subito (puoi personalizzare la lista)
    private let hotFilters: [String] = [
        "Normale", "Kodak Ektar", "KodakGold200", "KodakPortra400", "KodakPortra800", "CineStill800T", "Ilford HP5"
    ]

    // Lista completa dei filtri (come prima)
    private var filterList: [(String, () -> Bool)] {
        return [
            ("Normale", { true }),
            ("Kodak Ektar", { KodakEktarFilter.shared.isCUBEFileAvailable }),
            ("KodakGold200", { KodakGoldFilter.shared.isCUBEFileAvailable }),
            ("KodakPortra400", { KodakPortra400Filter.shared.isCUBEFileAvailable }),
            ("KodakPortra800", { KodakPortra800Filter.shared.isCUBEFileAvailable }),
            ("CineStill800T", { CineStill800TFilter.shared.isCUBEFileAvailable }),
            ("Ilford HP5", { IlfordHP5Filter.shared.isCUBEFileAvailable }),
            ("Fuji Velvia", { FujiVelviaFilter.shared.isCUBEFileAvailable }),
            ("Warm Breeze", { WarmBreezeFilter.shared.isCUBEFileAvailable }),
            ("Cinetal", { CinetalFilter.shared.isCUBEFileAvailable }),
            ("Analog Blue", { AnalogBlueFilter.shared.isCUBEFileAvailable }),
            ("Golden Drift", { GoldenDriftFilter.shared.isCUBEFileAvailable }),
            ("Cali Haze", { CaliHazeFilter.shared.isCUBEFileAvailable }),
            ("Neon Palm", { NeonPalmFilter.shared.isCUBEFileAvailable }),
            ("Muted Teal", { MutedTealFilter.shared.isCUBEFileAvailable }),
            ("Sicilian Mood 1", { SicilianMood1Filter.shared.isCUBEFileAvailable }),
            ("Sicilian Mood 2", { SicilianMood2Filter.shared.isCUBEFileAvailable }),
            ("Sicilian Mood 3", { SicilianMood3Filter.shared.isCUBEFileAvailable }),
            ("Sicilian Mood 4", { SicilianMood4Filter.shared.isCUBEFileAvailable }),
            ("Sicilian Mood 5", { SicilianMood5Filter.shared.isCUBEFileAvailable }),
            ("Sicilian Mood 6", { SicilianMood6Filter.shared.isCUBEFileAvailable }),
            ("Sicilian Mood 7", { SicilianMood7Filter.shared.isCUBEFileAvailable }),
            ("Sicilian Mood 8", { SicilianMood8Filter.shared.isCUBEFileAvailable }),
            ("Sicilian Mood 9", { SicilianMood9Filter.shared.isCUBEFileAvailable }),
            ("Sicilian Mood 10", { SicilianMood10Filter.shared.isCUBEFileAvailable }),
            ("Expired 1", { Expired1Filter.shared.isCUBEFileAvailable }),
            ("Expired 2", { Expired2Filter.shared.isCUBEFileAvailable }),
            ("Expired 3", { Expired3Filter.shared.isCUBEFileAvailable }),
            ("Expired 4", { Expired4Filter.shared.isCUBEFileAvailable }),
            ("Expired 5", { Expired5Filter.shared.isCUBEFileAvailable }),
            ("Expired 6", { Expired6Filter.shared.isCUBEFileAvailable }),
            ("Expired 7", { Expired7Filter.shared.isCUBEFileAvailable }),
            ("Expired 8", { Expired8Filter.shared.isCUBEFileAvailable }),
            ("Expired 9", { Expired9Filter.shared.isCUBEFileAvailable }),
            ("Expired 10", { Expired10Filter.shared.isCUBEFileAvailable }),
            ("Expired 11", { Expired11Filter.shared.isCUBEFileAvailable }),
            ("Expired 12", { Expired12Filter.shared.isCUBEFileAvailable }),
            ("Expired 13", { Expired13Filter.shared.isCUBEFileAvailable }),
            ("Expired 14", { Expired14Filter.shared.isCUBEFileAvailable }),
            ("Expired 15", { Expired15Filter.shared.isCUBEFileAvailable }),
            ("Expired 16", { Expired16Filter.shared.isCUBEFileAvailable }),
            ("Expired 17", { Expired17Filter.shared.isCUBEFileAvailable }),
            ("Expired BW", { ExpiredBWFilter.shared.isCUBEFileAvailable }),
            ("Expired Sepia", { ExpiredSepiaFilter.shared.isCUBEFileAvailable }),
            ("Cinematic 1", { Cinematic1Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 2", { Cinematic2Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 3", { Cinematic3Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 4", { Cinematic4Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 5", { Cinematic5Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 6", { Cinematic6Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 7", { Cinematic7Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 8", { Cinematic8Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 9", { Cinematic9Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 10", { Cinematic10Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 11", { Cinematic11Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 12", { Cinematic12Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 13", { Cinematic13Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 14", { Cinematic14Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 15", { Cinematic15Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 16", { Cinematic16Filter.shared.isCUBEFileAvailable }),
            ("Cinematic 17", { Cinematic17Filter.shared.isCUBEFileAvailable })
            // Se aggiungi nuovi filtri, inseriscili qui
        ]
    }

    /// Precarica solo i filtri "hot" in parallelo
    func preloadHotFilters(completion: (() -> Void)? = nil) {
        let group = DispatchGroup()
        let startTime = CFAbsoluteTimeGetCurrent()
        var preloadedCount = 0
        for (name, isAvailable) in filterList {
            if self.hotFilters.contains(name) {
                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    if isAvailable() {
                        preloadedCount += 1
                        print("✅ Filtro \(name) precaricato (hot)")
                    }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) {
            let endTime = CFAbsoluteTimeGetCurrent()
            let timeElapsed = endTime - startTime
            print("🎯 Precaricamento HOT completato: \(preloadedCount)/\(self.hotFilters.count) filtri in \(String(format: "%.2f", timeElapsed))s")
            completion?()
        }
    }

    /// Carica un filtro su richiesta (lazy), con caching reale del file .dat/.cube
    func loadFilterIfNeeded(name: String, completion: @escaping (Bool) -> Void) {
        guard let filterTuple = filterList.first(where: { $0.0 == name }) else {
            completion(false)
            return
        }
        // Controlla se già in cache
        cacheQueue.sync {
            if self.cubeCache[name] != nil {
                DispatchQueue.main.async {
                    completion(true)
                }
                return
            }
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let isAvailable = filterTuple.1()
            var loaded = false
            if isAvailable {
                if let url = self.urlForFilterData(name: name),
                   let cubeData = try? Data(contentsOf: url) {
                    self.cacheQueue.async(flags: .barrier) {
                        self.cubeCache[name] = cubeData
                    }
                    print("🔄 Filtro lazy \(name) caricato e cachato (", cubeData.count, " bytes)")
                    loaded = true
                }
            }
            DispatchQueue.main.async {
                completion(isAvailable && loaded)
            }
        }
    }


    /// Restituisce l'URL del file .dat o .cube associato al filtro (se esiste)
    private func urlForFilterData(name: String) -> URL? {
        // Cerca prima .dat, poi .cube
        let possibleExtensions = ["dat", "cube"]
        let bundle = Bundle.main
        for ext in possibleExtensions {
            if let url = bundle.url(forResource: name, withExtension: ext) {
                return url
            }
        }
        // Prova anche con nomi senza spazi
        let nameNoSpace = name.replacingOccurrences(of: " ", with: "")
        for ext in possibleExtensions {
            if let url = bundle.url(forResource: nameNoSpace, withExtension: ext) {
                return url
            }
        }
        return nil
    }

    /// Precarica tutti i filtri LUT disponibili in parallelo (come prima, senza LRU e senza log dettagliato errori)
    func preloadAllFiltersConcurrent(completion: (() -> Void)? = nil) {
        let group = DispatchGroup()
        let startTime = CFAbsoluteTimeGetCurrent()
        var preloadedCount = 0
        for (name, isAvailable) in filterList {
            group.enter()
            DispatchQueue.global(qos: .utility).async {
                if isAvailable(), let url = self.urlForFilterData(name: name), let cubeData = try? Data(contentsOf: url) {
                    self.cacheQueue.async(flags: .barrier) {
                        self.cubeCache[name] = cubeData
                    }
                    preloadedCount += 1
                    print("✅ Filtro \(name) precaricato (all, \(cubeData.count) bytes)")
                }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            let endTime = CFAbsoluteTimeGetCurrent()
            let timeElapsed = endTime - startTime
            print("🎯 Precaricamento TUTTI completato: \(preloadedCount)/\(self.filterList.count) filtri in \(String(format: "%.2f", timeElapsed))s")
            completion?()
        }
    }
    // ...existing code...
}
