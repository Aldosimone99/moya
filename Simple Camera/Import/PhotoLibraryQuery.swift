import Photos

/// Cosa mostrare del rullino: album, ordine e tipo di file. Chi la usa rilegge `assets()` quando cambia.
struct PhotoLibraryQuery {
    enum Media: CaseIterable {
        case all, photos, videos

        var title: String {
            switch self {
            case .all: return "Tutti".loc
            case .photos: return "Foto".loc
            case .videos: return "Video".loc
            }
        }

        var iconName: String {
            switch self {
            case .all: return "rectangle.stack"
            case .photos: return "photo"
            case .videos: return "video"
            }
        }

        fileprivate var types: [Int] {
            switch self {
            case .all: return [PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue]
            case .photos: return [PHAssetMediaType.image.rawValue]
            case .videos: return [PHAssetMediaType.video.rawValue]
            }
        }

        fileprivate var predicate: NSPredicate { NSPredicate(format: "mediaType IN %@", types) }
    }

    enum Order: CaseIterable {
        case created, added

        var title: String {
            switch self {
            case .created: return "Per data di creazione".loc
            case .added: return "Per data di aggiunta".loc
            }
        }
    }

    var album: PHAssetCollection?
    var media = Media.all
    var order = Order.created

    /// Le foto e i video scelti, dal più recente.
    func assets() -> [PHAsset] {
        let options = PHFetchOptions()
        options.predicate = media.predicate
        if order == .created { options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)] }
        let result = album.map { PHAsset.fetchAssets(in: $0, options: options) } ?? PHAsset.fetchAssets(with: options)
        let assets = result.objects(at: IndexSet(integersIn: 0..<result.count))
        // Senza ordinamento Foto dà gli elementi nell'ordine in cui sono stati aggiunti, dal più vecchio
        return order == .created ? assets : assets.reversed()
    }

    /// Gli album con almeno una foto o un video. Lento con molti album: fuori dal main thread.
    static func albums() -> [PHAssetCollection] {
        let options = PHFetchOptions()
        options.predicate = Media.all.predicate
        options.fetchLimit = 1
        return [PHAssetCollectionType.album, .smartAlbum].flatMap { type -> [PHAssetCollection] in
            let result = PHAssetCollection.fetchAssetCollections(with: type, subtype: .any, options: nil)
            return result.objects(at: IndexSet(integersIn: 0..<result.count))
        }.filter { PHAsset.fetchAssets(in: $0, options: options).count > 0 }
    }
}
