import Foundation

/// Gestisce il precaricamento di tutti i filtri disponibili nell'app.
class FiltersPreloader {
    static let shared = FiltersPreloader()
    private init() {}

    /// Precarica tutti i filtri LUT disponibili. Chiama il completion handler quando ha finito.
    func preloadAllFilters(completion: (() -> Void)? = nil) {
        DispatchQueue.global(qos: .utility).async {
            let startTime = CFAbsoluteTimeGetCurrent()
            var preloadedCount = 0
            let filterList: [(String, () -> Bool)] = [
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
            for (name, isAvailable) in filterList {
                if isAvailable() {
                    preloadedCount += 1
                    print("✅ Filtro \(name) precaricato")
                }
            }
            let endTime = CFAbsoluteTimeGetCurrent()
            let timeElapsed = endTime - startTime
            print("🎯 Precaricamento completato: \(preloadedCount)/\(filterList.count) filtri in \(String(format: "%.2f", timeElapsed))s")
            completion?()
        }
    }
}
