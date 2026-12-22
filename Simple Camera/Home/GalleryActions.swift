import UIKit
import AVFoundation

/// Le azioni sulle voci della galleria: modifica, condivisione, salvataggio nel rullino, eliminazione.
/// Le usano la selezione della Home e la vista a schermo intero.
final class GalleryActions {
    private let store: GalleryStore
    /// Una voce è cambiata: la griglia va aggiornata
    var onChanged: (() -> Void)?
    /// Le voci sono state eliminate
    var onDeleted: (() -> Void)?
    /// Video in esportazione
    var isProcessing: ((String) -> Bool)?
    /// La schermata che ospita le altre
    weak var host: UIViewController?

    init(store: GalleryStore) {
        self.store = store
    }

    /// La schermata davanti a tutte: può esserci sopra la vista a schermo intero, la camera o l'editor.
    private var front: UIViewController? {
        var front = host
        while let next = front?.presentedViewController, !next.isBeingDismissed { front = next }
        return front
    }

    func showToast(_ message: String) {
        front?.view.showToast(message: message)
    }

    func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
        front?.present(alert, animated: true)
    }

    /// Esegue una modifica della galleria; se il salvataggio fallisce lo dice e restituisce `nil`.
    @discardableResult
    func saving<Result>(_ change: () throws -> Result) -> Result? {
        do {
            return try change()
        } catch {
            camLog("❌ Errore nel salvare la galleria: \(error)")
            showAlert(title: "Errore di salvataggio".loc,
                      message: "Non è stato possibile salvare le modifiche.".loc + "\n" + error.localizedDescription)
            return nil
        }
    }

    // MARK: - Modifica

    func edit(_ item: GalleryItem) {
        if item.isVideo { editVideo(item) } else { editPhoto(item) }
    }

    private func editVideo(_ item: GalleryItem) {
        let id = item.stableID
        // Due esportazioni dello stesso video: resterebbe quella che finisce per ultima, non la più recente
        guard isProcessing?(id) != true else { return showToast("Esportazione in corso".loc) }
        guard let videoURL = item.videoURL() else { return showToast("Video non trovato".loc) }
        let editor = VideoEditViewController(videoAsset: AVAsset(url: videoURL), identifier: id)
        editor.modalPresentationStyle = .fullScreen
        // L'esportazione continua dopo la chiusura dell'editor: lo store cerca la voce solo alla fine
        editor.onVideoEdited = { [weak self] editedURL, thumbnail in
            guard let self else { return false }
            let index = self.saving { try self.store.replaceVideo(id: id, with: editedURL, thumbnail: thumbnail) } ?? nil
            self.onChanged?()
            return index != nil
        }
        front?.present(editor, animated: true)
    }

    private func editPhoto(_ item: GalleryItem) {
        guard let image = item.loadImage() else { return showToast("Foto non trovata".loc) }
        let id = item.stableID
        let editor = PhotoEditViewController(image: image, identifier: item.photoEditIdentifier, imageFileURL: item.imageURL())
        editor.modalPresentationStyle = .fullScreen
        // Il JPEG arriva già codificato dall'editor (P3, con i metadati): si scrive così com'è
        editor.onImageEdited = { [weak self] editedImage, jpegData in
            guard let self else { return false }
            let isSaved = self.saving { try self.store.replacePhoto(id: id, with: editedImage, jpegData: jpegData) } != nil
            DispatchQueue.main.async { self.onChanged?() }
            return isSaved
        }
        front?.present(editor, animated: true)
    }

    // MARK: - Condivisione e rullino

    func share(_ items: [GalleryItem]) {
        let presenter = front
        // Togliere la posizione da molte foto richiede un attimo: fuori dal main thread
        DispatchQueue.global(qos: .userInitiated).async {
            let urls = items.compactMap { GalleryExport.shareableURL(for: $0) }
            DispatchQueue.main.async {
                guard let presenter, !urls.isEmpty, presenter.presentedViewController == nil,
                      presenter.viewIfLoaded?.window != nil else { return }
                presenter.present(UIActivityViewController(activityItems: urls, applicationActivities: nil), animated: true)
            }
        }
    }

    func saveToPhotos(_ items: [GalleryItem]) {
        guard !items.isEmpty else { return }
        Task { @MainActor in
            let result = await GalleryExport.saveToPhotoLibrary(items)
            if result.isDenied {
                showPhotoLibraryDenied()
            } else if result.savedIDs.count == items.count {
                front?.view.showSuccessPopup()
            } else {
                showToast(String(format: "Salvati nel rullino: %d di %d".loc, result.savedIDs.count, items.count))
            }
        }
    }

    func showPhotoLibraryDenied() {
        showAlert(title: "Permesso negato".loc,
                  message: "Per salvare nel rullino consenti a moya di aggiungere foto, nelle Impostazioni di iPhone.".loc)
    }

    // MARK: - Eliminazione

    /// `items` è la scelta al momento della richiesta: il popup resta aperto mentre la galleria può cambiare.
    func confirmDelete(_ items: [GalleryItem]) {
        guard !items.isEmpty, let view = front?.view else { return }
        let ids = Set(items.map(\.stableID))
        let text = Self.deletionText(photos: items.filter { !$0.isVideo }.count, videos: items.filter(\.isVideo).count)
        DeleteConfirmationView.show(in: view, title: text.title, message: text.message) { [weak self] in
            guard let self, self.saving({ try self.store.delete(ids: ids) }) != nil else { return }
            self.onDeleted?()
        }
    }

    static func deletionText(photos: Int, videos: Int) -> (title: String, message: String) {
        switch (photos, videos) {
        case (0, 1):
            return ("Elimina video".loc,
                    "Questa azione non può essere annullata.\nIl video verrà eliminato da moya. Se non è nel rullino, andrà perso.".loc)
        case (1, 0):
            return ("Elimina immagine".loc,
                    "Questa azione non può essere annullata.\nL'immagine verrà eliminata da moya. Se non è nel rullino, andrà persa.".loc)
        case (0, _):
            return ("Elimina video".loc, String(
                format: "Questa azione non può essere annullata.\nI %d video verranno eliminati da moya. Quelli che non sono nel rullino andranno persi.".loc, videos))
        case (_, 0):
            return ("Elimina immagini".loc, String(
                format: "Questa azione non può essere annullata.\nLe %d immagini verranno eliminate da moya. Quelle che non sono nel rullino andranno perse.".loc, photos))
        default:
            return ("Elimina file".loc,
                    "Questa azione non può essere annullata.\nI file selezionati verranno eliminati da moya. Quelli che non sono nel rullino andranno persi.".loc)
        }
    }
}
