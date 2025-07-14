//
//  ShareViewController.swift
//  Shareconfiguration
//
//  Created by Aldosimone on 14/07/25.
//

import UIKit
import Social
import MobileCoreServices

class ShareViewController: SLComposeServiceViewController {


    override func isContentValid() -> Bool {
        return true
    }


    override func didSelectPost() {
        // Recupera l'immagine condivisa
        guard let item = extensionContext?.inputItems.first as? NSExtensionItem,
              let attachments = item.attachments else {
            self.extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
            return
        }
        for provider in attachments {
            if provider.hasItemConformingToTypeIdentifier(kUTTypeImage as String) {
                provider.loadItem(forTypeIdentifier: kUTTypeImage as String, options: nil) { [weak self] (data, error) in
                    guard let self = self else { return }
                    var image: UIImage? = nil
                    if let url = data as? URL {
                        image = UIImage(contentsOfFile: url.path)
                    } else if let img = data as? UIImage {
                        image = img
                    }
                    if let image = image {
                        self.saveImageToAppGroup(image)
                    } else {
                        self.extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
                    }
                }
                return // Solo la prima immagine
            }
        }
        // Se nessuna immagine trovata
        self.extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
    }

    private func saveImageToAppGroup(_ image: UIImage) {
        let appGroupID = "com.aldosimone.moya" 
        if let data = image.jpegData(compressionQuality: 0.9),
           let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            let fileURL = containerURL.appendingPathComponent("shared.jpg")
            do {
                try data.write(to: fileURL)
            } catch {
                print("Errore nel salvataggio dell'immagine: \(error)")
            }
        }
        // Chiudi l'estensione
        self.extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
    }

    override func configurationItems() -> [Any]! {
        return []
    }

}
