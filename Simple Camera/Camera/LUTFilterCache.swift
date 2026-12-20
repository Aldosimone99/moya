import Foundation
import UIKit

/// Cache thread-safe delle LUT `.dat` decodificate (vedi `LUTLoader`).
///
/// Ogni LUT viene letta e decodificata una sola volta; i dati restano in memoria finché
/// il sistema non segnala memoria scarsa. Il `CIColorCube` si crea al volo a ogni uso:
/// costa poco, mentre la decodifica del file no.
final class LUTFilterCache {

    static let shared = LUTFilterCache()

    struct Cube {
        let dimension: Int
        let data: Data
    }

    private var cubes: [String: Cube] = [:]
    private let lock = NSLock()
    private var memoryWarningObserver: NSObjectProtocol?

    init(observeMemoryWarnings: Bool = true) {
        guard observeMemoryWarnings else { return }
        memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.removeAll()
        }
    }

    deinit {
        if let observer = memoryWarningObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// Restituisce la LUT con questo nome file (senza estensione), caricandola se serve.
    func cube(named name: String) -> Cube? {
        lock.lock()
        if let cached = cubes[name] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        // Decodifica fuori dal lock: può richiedere qualche millisecondo
        guard let decoded = LUTLoader.loadDAT(named: [name]) else { return nil }
        let cube = Cube(dimension: decoded.dimension, data: decoded.data)

        lock.lock()
        cubes[name] = cube
        lock.unlock()
        return cube
    }

    /// Carica in background la LUT di un filtro (per non decodificarla sul primo frame video).
    /// `completion` arriva sul main thread; `true` se il filtro esiste.
    func preload(filterNamed name: String, completion: ((Bool) -> Void)? = nil) {
        guard let look = FilmLook.named(name) else {
            DispatchQueue.main.async { completion?(false) }
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            if let file = look.lutFile { _ = self.cube(named: file) }
            DispatchQueue.main.async { completion?(true) }
        }
    }

    func removeAll() {
        lock.lock()
        cubes.removeAll()
        lock.unlock()
    }
}
