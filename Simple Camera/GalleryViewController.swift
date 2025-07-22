import UIKit
import Photos
import SwiftUI

class GalleryViewController: UIViewController, UICollectionViewDelegate, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private var customTabBarController: UIHostingController<TabBarView>?
    private var assets: [PHAsset] = []
    private var collectionView: UICollectionView!
    private var selectedAssets: Set<PHAsset> = []
    var onImagesImported: (([UIImage]) -> Void)?
    private var importButton: UIButton!
    
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = MOYAColors.background
        setupCollectionView()
        setupTitleLabelAndImportButton()
        requestPhotoLibraryAccess()
        setupTabBar()
    }

    private func setupTitleLabelAndImportButton() {
        let titleLabel = UILabel()
        titleLabel.text = "Galleria".loc
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 36) {
            titleLabel.font = playfairFont
        } else if let playfairFont = UIFont(name: "Playfair Display-Bold", size: 36) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont(descriptor: UIFontDescriptor.preferredFontDescriptor(withTextStyle: .largeTitle).withSymbolicTraits(.traitBold)!, size: 34)
        }
        titleLabel.textColor = MOYAColors.uiElements
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)

        importButton = UIButton(type: .system)
        // Rimuovo il testo e aggiungo l'icona +
        importButton.setTitle(nil, for: .normal)
        let plusConfig = UIImage.SymbolConfiguration(pointSize: 22, weight: .bold)
        let plusImage = UIImage(systemName: "plus", withConfiguration: plusConfig)
        importButton.setImage(plusImage, for: .normal)
        importButton.tintColor = MOYAColors.uiElements
        importButton.backgroundColor = MOYAColors.buttons
        importButton.layer.cornerRadius = 22
        importButton.clipsToBounds = true
        importButton.translatesAutoresizingMaskIntoConstraints = false
        importButton.addTarget(self, action: #selector(importSelectedImages), for: .touchUpInside)
        importButton.isHidden = true // Nascondi all'avvio
        view.addSubview(importButton)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            importButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
            importButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            importButton.heightAnchor.constraint(equalToConstant: 44),
            importButton.widthAnchor.constraint(equalTo: importButton.heightAnchor)
        ])
    }
    
    private func setupTabBar() {
        let tabBarView = TabBarView(selectedTab: .constant(2)) { [weak self] newTab in
            guard let self = self else { return }
            if newTab == 1 {
                self.dismiss(animated: true)
            }
        }
        let hostingController = UIHostingController(rootView: tabBarView)
        customTabBarController = hostingController
        hostingController.view.backgroundColor = .clear
        hostingController.view.isOpaque = false
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hostingController.view.widthAnchor.constraint(equalToConstant: 340), // larghezza aumentata
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            hostingController.view.heightAnchor.constraint(equalToConstant: 95)
        ])
    }
    
    private func requestPhotoLibraryAccess() {
        PHPhotoLibrary.requestAuthorization { [weak self] status in
            guard let self = self else { return }
            if status == .authorized || status == .limited {
                self.loadPhotoAssets()
            } else {
                DispatchQueue.main.async {
                    let alert = UIAlertController(title: "Permesso negato".loc, message: "Consenti l'accesso alle foto per importare immagini.".loc, preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK".loc, style: .default))
                    self.present(alert, animated: true)
                }
            }
        }
    }

    private func loadPhotoAssets() {
        let fetchOptions = PHFetchOptions()
        fetchOptions.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let fetchResult = PHAsset.fetchAssets(with: .image, options: fetchOptions)
        var assets: [PHAsset] = []
        fetchResult.enumerateObjects { asset, _, _ in
            assets.append(asset)
        }
        self.assets = assets
        DispatchQueue.main.async {
            self.collectionView.reloadData()
        }
    }
    
    private func setupCollectionView() {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumLineSpacing = 14
        layout.minimumInteritemSpacing = 10
        layout.sectionInset = UIEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.delegate = self
        collectionView.dataSource = self
        collectionView.backgroundColor = .clear
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.register(ImageCell.self, forCellWithReuseIdentifier: "ImageCell")
        collectionView.contentInsetAdjustmentBehavior = .always
        collectionView.showsVerticalScrollIndicator = true
        if #available(iOS 13.0, *) {
            collectionView.verticalScrollIndicatorInsets = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
            DispatchQueue.main.async {
                for subview in self.collectionView.subviews {
                    let className = String(describing: type(of: subview))
                    if className.contains("Indicator") || className.contains("ScrollIndicator") {
                        subview.backgroundColor = MOYAColors.buttons
                        subview.layer.cornerRadius = 0 // Non arrotondata
                        subview.layer.masksToBounds = true
                        var frame = subview.frame
                        frame.size.width = 24 // Molto più grande
                        subview.frame = frame
                    }
                }
            }
        }
        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -110)
        ])

        // Aggiungi gesture long press
        let longPressGesture = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        collectionView.addGestureRecognizer(longPressGesture)
    }
    
    // MARK: - UICollectionViewDataSource
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return assets.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "ImageCell", for: indexPath) as? ImageCell else {
            return UICollectionViewCell()
        }
        let asset = assets[indexPath.item]
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.isSynchronous = false
        options.deliveryMode = .highQualityFormat // Mostra solo immagini di alta qualità
        options.resizeMode = .exact // Evita variazioni visibili
        let cellSize = self.collectionView(collectionView, layout: collectionView.collectionViewLayout, sizeForItemAt: indexPath)
        manager.requestImage(for: asset, targetSize: CGSize(width: cellSize.width * UIScreen.main.scale, height: cellSize.height * UIScreen.main.scale), contentMode: .aspectFill, options: options) { image, _ in
            cell.configure(with: image)
        }
        cell.setSelected(selectedAssets.contains(asset))
        return cell
    }
    
    // MARK: - UICollectionViewDelegateFlowLayout
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let leftRightPadding: CGFloat = 20 + 20 // padding a sinistra e destra della collectionView
        let spacing: CGFloat = 10
        let itemsPerRow: CGFloat = 3 // 3 foto per riga
        let totalSpacing = spacing * (itemsPerRow - 1)
        let availableWidth = collectionView.bounds.width - leftRightPadding
        let itemWidth = (availableWidth - totalSpacing) / itemsPerRow
        return CGSize(width: itemWidth, height: itemWidth)
    }
    // MARK: - Preview Overlay
    private var previewOverlay: UIView?

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: collectionView)
        guard let indexPath = collectionView.indexPathForItem(at: point) else { return }
        let asset = assets[indexPath.item]
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = .highQualityFormat
        manager.requestImage(for: asset, targetSize: CGSize(width: 900, height: 900), contentMode: .aspectFit, options: options) { [weak self] image, _ in
            guard let self = self, let image = image else { return }
            if gesture.state == .began {
                self.showPreviewOverlay(with: image)
            } else if gesture.state == .ended || gesture.state == .cancelled {
                self.hidePreviewOverlay()
            }
        }
    }

    private func showPreviewOverlay(with image: UIImage) {
        let overlay = UIView(frame: view.bounds)
        overlay.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        overlay.isUserInteractionEnabled = true

        let imageView = UIImageView(image: image)
        imageView.contentMode = .scaleAspectFit
        imageView.layer.cornerRadius = 18
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        overlay.addSubview(imageView)

        view.addSubview(overlay)
        previewOverlay = overlay

        NSLayoutConstraint.activate([
            imageView.centerXAnchor.constraint(equalTo: overlay.centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: overlay.centerYAnchor),
            imageView.widthAnchor.constraint(lessThanOrEqualTo: overlay.widthAnchor, multiplier: 0.85),
            imageView.heightAnchor.constraint(lessThanOrEqualTo: overlay.heightAnchor, multiplier: 0.85)
        ])

        // Chiudi overlay con tap
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(hidePreviewOverlay))
        overlay.addGestureRecognizer(tapGesture)
    }

    @objc private func hidePreviewOverlay() {
        previewOverlay?.removeFromSuperview()
        previewOverlay = nil
    }

    // MARK: - UICollectionViewDelegate
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let asset = assets[indexPath.item]
        if selectedAssets.contains(asset) {
            selectedAssets.remove(asset)
        } else {
            selectedAssets.insert(asset)
        }
        collectionView.reloadItems(at: [indexPath])
        updateImportButtonVisibility()
    }

    @objc private func importSelectedImages() {
        guard !selectedAssets.isEmpty else { return }
        var imagesToImport: [UIImage] = []
        let manager = PHImageManager.default()
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.deliveryMode = .highQualityFormat
        for asset in selectedAssets {
            manager.requestImage(for: asset, targetSize: PHImageManagerMaximumSize, contentMode: .aspectFill, options: options) { image, _ in
                if let img = image {
                    imagesToImport.append(img)
                }
            }
        }
        onImagesImported?(imagesToImport)
        dismiss(animated: true)
        selectedAssets.removeAll()
        updateImportButtonVisibility()
    }

    private func updateImportButtonVisibility() {
        importButton.isHidden = selectedAssets.isEmpty
    }
}
