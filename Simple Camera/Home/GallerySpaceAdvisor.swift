import UIKit

/// Tiene d'occhio lo spazio occupato dalla galleria: pulisce i file orfani e, se le foto pesano
/// molto, propone di liberare spazio.
final class GallerySpaceAdvisor {
    private let store: GalleryStore
    private let actions: GalleryActions
    /// La galleria è cambiata (voci tolte o foto ricompresse)
    var onChanged: (() -> Void)?

    private static let warningKey = "lastStorageWarning"
    private static let warningSize: Int64 = 1024 * 1024 * 1024

    init(store: GalleryStore, actions: GalleryActions) {
        self.store = store
        self.actions = actions
    }

    /// In background, ogni volta che la Home appare.
    func check(from host: UIViewController) {
        DispatchQueue.global(qos: .background).async { [store, weak host] in
            let cleanedMB = Double(store.removeOrphans()) / (1024 * 1024)
            let photosSize = store.photosSize()
            DispatchQueue.main.async {
                guard let host else { return }
                // Si dice solo se è significativo
                if cleanedMB > 10 {
                    host.view.showToast(message: String(format: "Liberati %.1f MB di spazio".loc, cleanedMB))
                }
                if photosSize > Self.warningSize { self.warn(from: host, photosSize: photosSize) }
            }
        }
    }

    private func warn(from host: UIViewController, photosSize: Int64) {
        // Al massimo una volta al giorno, e non sopra un'altra schermata
        let now = Date().timeIntervalSince1970
        guard host.presentedViewController == nil,
              now - UserDefaults.standard.double(forKey: Self.warningKey) > 86400 else { return }
        UserDefaults.standard.set(now, forKey: Self.warningKey)

        let size = String(format: "%.2f GB", Double(photosSize) / (1024 * 1024 * 1024))
        let alert = UIAlertController(
            title: "Spazio di archiviazione".loc,
            message: String(format: "La galleria di moya occupa %@. Puoi salvare le foto nel rullino e toglierle dall'app per liberare spazio.".loc, size),
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        alert.addAction(UIAlertAction(title: "Libera spazio".loc, style: .destructive) { [weak host] _ in
            host.map { self.showOptions(from: $0, size: size) }
        })
        host.present(alert, animated: true)
    }

    private func showOptions(from host: UIViewController, size: String) {
        let alert = UIAlertController(
            title: "Ottimizza spazio".loc,
            message: String(format: "Scegli come liberare spazio (%@ utilizzati):".loc, size),
            preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Salva tutto nel rullino e pulisci app".loc, style: .default) { _ in
            self.moveEverythingToPhotos()
        })
        alert.addAction(UIAlertAction(title: "Ricomprimi foto per risparmiare spazio".loc, style: .default) { _ in
            self.recompress()
        })
        alert.addAction(UIAlertAction(title: "Annulla".loc, style: .cancel))
        host.present(alert, animated: true)
    }

    private func moveEverythingToPhotos() {
        let items = store.items
        Task { @MainActor in
            // Si toglie dall'app solo ciò che è arrivato nel rullino
            let result = await GalleryExport.saveToPhotoLibrary(items)
            if result.isDenied { return actions.showPhotoLibraryDenied() }
            guard actions.saving({ try store.delete(ids: result.savedIDs) }) != nil else { return }
            onChanged?()
            actions.showToast(result.savedIDs.count == items.count
                ? "Foto e video salvati nel rullino e app pulita!".loc
                : "Alcuni elementi non sono stati salvati: restano nell'app.".loc)
        }
    }

    private func recompress() {
        DispatchQueue.global(qos: .background).async {
            let freedMB = Double(self.store.recompressPhotos()) / (1024 * 1024)
            DispatchQueue.main.async {
                self.actions.showToast(String(format: "Liberati %.1f MB ricomprimendo".loc, freedMB))
                // Le miniature vanno rilette dalle foto ricompresse
                GalleryThumbnailStore.shared.removeAllFromMemory()
                self.onChanged?()
            }
        }
    }
}
