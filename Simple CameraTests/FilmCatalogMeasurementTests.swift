import Testing
import UIKit
@testable import Simple_Camera

/// Misura il carattere di ogni filtro su una tavola colori di prova.
///
/// Serve a generare (e a tenere aggiornato) `FilmCatalog.entries`: se un filtro cambia,
/// `catalogMatchesMeasurements` fallisce e stampa le righe nuove da copiare.
struct FilmCatalogMeasurementTests {

    @Test func catalogMatchesMeasurements() throws {
        let chart = FilmCatalogChart.image()
        let manager = FilterManager.shared
        var lines: [String] = []
        var mismatches: [String] = []

        for (index, name) in manager.filters.enumerated() where index > 0 {
            let output = manager.applyFilter(named: name, to: chart) ?? chart
            let traits = try #require(FilmCatalogChart.measure(input: chart, output: output))
            lines.append(traits.swiftLiteral(index: index, name: name))
            if let entry = FilmCatalog.entries.first(where: { $0.index == index }) {
                if !entry.traits.isClose(to: traits) { mismatches.append(name) }
            } else {
                mismatches.append(name)
            }
        }
        if !mismatches.isEmpty {
            // Righe nuove per FilmCatalog.entries (nel simulatore il file finisce sul Mac)
            let text = lines.joined(separator: "\n")
            let url = URL(fileURLWithPath: ProcessInfo.processInfo.environment["FILM_CATALOG_OUTPUT"]
                          ?? NSTemporaryDirectory()).appendingPathComponent("FilmCatalog.generated.txt")
            try? text.write(to: url, atomically: true, encoding: .utf8)
            print("Catalogo misurato in \(url.path)")
        }
        #expect(mismatches.isEmpty, "Filtri da rimisurare: \(mismatches)")
    }
}
