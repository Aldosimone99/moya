import UIKit

class AppGalleryViewController: UIViewController, UICollectionViewDelegate, UICollectionViewDataSource {

    var images: [URL] = []
    var collectionView: UICollectionView!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        setupStatusBar()
        loadImages()
        setupCollectionView()
    }

    func setupStatusBar() {
        let bar = UIView()
        bar.backgroundColor = .black
        bar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        let label = UILabel()
        label.text = "Galleria"
        label.textColor = .white
        label.font = UIFont.boldSystemFont(ofSize: 20)
        label.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(label)
        let close = UIButton(type: .system)
        close.setTitle("Chiudi", for: .normal)
        close.setTitleColor(.systemBlue, for: .normal)
        close.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        close.translatesAutoresizingMaskIntoConstraints = false
        close.addTarget(self, action: #selector(closeGallery), for: .touchUpInside)
        bar.addSubview(close)
        // Porta la statusbar più in basso (es. 70pt)
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.topAnchor, constant: 70),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 44),
            label.centerXAnchor.constraint(equalTo: bar.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            close.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -16),
            close.centerYAnchor.constraint(equalTo: bar.centerYAnchor)
        ])
    }

    func setupCollectionView() {
        let layout = UICollectionViewFlowLayout()
        let spacing: CGFloat = 4
        layout.minimumLineSpacing = spacing
        layout.minimumInteritemSpacing = spacing
        let side = (view.bounds.width - spacing * 3) / 4
        layout.itemSize = CGSize(width: side, height: side)
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .black
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.delegate = self
        collectionView.dataSource = self
        collectionView.register(GalleryCell.self, forCellWithReuseIdentifier: "cell")
        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor, constant: 120), // Più in basso per la nuova statusbar
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: 0)
        ])
    }

    func loadImages() {
        let fm = FileManager.default
        let dir = fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("AppGallery", isDirectory: true)
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [])) ?? []
        images = files.filter { $0.pathExtension.lowercased() == "jpg" || $0.pathExtension.lowercased() == "jpeg" }
        images.sort { $0.lastPathComponent > $1.lastPathComponent }
    }

    @objc func closeGallery() {
        dismiss(animated: true, completion: nil)
    }

    // MARK: - UICollectionView

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        images.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "cell", for: indexPath) as! GalleryCell
        let url = images[indexPath.item]
        cell.setImage(url: url)
        cell.tapAction = { [weak self] in
            self?.showFullScreenImage(url: url, index: indexPath.item)
        }
        return cell
    }

    func deleteImage(at index: Int) {
        let url = images[index]
        try? FileManager.default.removeItem(at: url)
        images.remove(at: index)
        collectionView.reloadData()
    }

    func shareImage(at index: Int, from vc: UIViewController) {
        let url = images[index]
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        activity.popoverPresentationController?.sourceView = vc.view
        vc.present(activity, animated: true)
    }

    @objc func applyFilterToCurrentImage(_ sender: UIButton) {
        let index = sender.tag
        guard let presentedVC = objc_getAssociatedObject(sender, &AssociatedKeys.presentedVC) as? UIViewController else { return }

        // Show a menu to select the filter
        let alert = UIAlertController(title: "Seleziona filtro", message: nil, preferredStyle: .actionSheet)
        let lutOptions = ["Portra800", "TestRedBoost"] // Aggiunto "TestRedBoost"
        for lutName in lutOptions {
            alert.addAction(UIAlertAction(title: lutName, style: .default, handler: { [weak self] _ in
                self?.modifyImage(at: index, withFilter: lutName) {
                    // Reload the image in the full-screen view after applying the filter
                    if let imageView = presentedVC.view.subviews.compactMap({ $0 as? UIImageView }).first,
                       let updatedData = try? Data(contentsOf: self?.images[index] ?? URL(fileURLWithPath: "")) {
                        imageView.image = UIImage(data: updatedData)
                    }
                }
            }))
        }
        alert.addAction(UIAlertAction(title: "Annulla", style: .cancel, handler: nil))
        presentedVC.present(alert, animated: true, completion: nil)
    }

    func modifyImage(at index: Int, withFilter filterName: String, completion: (() -> Void)? = nil) {
        let url = images[index]
        guard let data = try? Data(contentsOf: url),
              let ciImage = CIImage(data: data) else {
            print("Errore: impossibile caricare l'immagine.")
            return
        }

        // Load the LUT filter
        guard let lutFilter = ViewController().lutFilterFromCubeFile(named: filterName) else {
            print("Errore: impossibile caricare il filtro \(filterName).")
            return
        }

        // Apply the LUT filter
        lutFilter.setValue(ciImage, forKey: kCIInputImageKey)
        if let outputImage = lutFilter.outputImage,
           let cgImage = CIContext().createCGImage(outputImage, from: outputImage.extent) {
            print("Filtro \(filterName) applicato correttamente.")
            let modifiedImage = UIImage(cgImage: cgImage)
            let modifiedData = modifiedImage.jpegData(compressionQuality: 1.0)

            // Save the modified image
            do {
                try modifiedData?.write(to: url)
                print("Immagine modificata salvata con successo.")
            } catch {
                print("Errore durante il salvataggio dell'immagine modificata: \(error)")
            }

            // Reload the gallery and update the UI
            loadImages()
            DispatchQueue.main.async {
                self.collectionView.reloadData()
                completion?()
            }
        } else {
            print("Errore: impossibile applicare il filtro \(filterName).")
        }
    }

    func showFullScreenImage(url: URL, index: Int) {
        let vc = UIViewController()
        vc.view.backgroundColor = .black

        // UIScrollView per zoom
        let scrollView = UIScrollView()
        scrollView.minimumZoomScale = 1.0
        scrollView.maximumZoomScale = 6.0
        scrollView.delegate = vc as? UIScrollViewDelegate // impostato sotto con extension
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        vc.view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: vc.view.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: vc.view.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor)
        ])

        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        if let data = try? Data(contentsOf: url) {
            imageView.image = UIImage(data: data)
        }
        scrollView.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: scrollView.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            imageView.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor)
        ])

        // Bottone chiudi
        let close = UIButton(type: .system)
        close.setTitle("Chiudi", for: .normal)
        close.setTitleColor(.white, for: .normal)
        close.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .bold)
        close.translatesAutoresizingMaskIntoConstraints = false
        close.addTarget(vc, action: #selector(UIViewController.dismissFullScreen), for: .touchUpInside)
        vc.view.addSubview(close)
        NSLayoutConstraint.activate([
            close.topAnchor.constraint(equalTo: vc.view.safeAreaLayoutGuide.topAnchor, constant: 16),
            close.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor, constant: -20)
        ])

        // Bottone elimina
        let delete = UIButton(type: .system)
        delete.setImage(UIImage(systemName: "trash"), for: .normal)
        delete.tintColor = .white
        delete.translatesAutoresizingMaskIntoConstraints = false
        delete.tag = index
        vc.view.addSubview(delete)
        NSLayoutConstraint.activate([
            delete.bottomAnchor.constraint(equalTo: vc.view.safeAreaLayoutGuide.bottomAnchor, constant: -30),
            delete.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor, constant: 40),
            delete.widthAnchor.constraint(equalToConstant: 44),
            delete.heightAnchor.constraint(equalToConstant: 44)
        ])
        delete.addTarget(self, action: #selector(confirmDeleteCurrentImage(_:)), for: .touchUpInside)

        // Bottone condividi
        let share = UIButton(type: .system)
        share.setImage(UIImage(systemName: "square.and.arrow.up"), for: .normal)
        share.tintColor = .white
        share.translatesAutoresizingMaskIntoConstraints = false
        share.tag = index
        vc.view.addSubview(share)
        NSLayoutConstraint.activate([
            share.bottomAnchor.constraint(equalTo: vc.view.safeAreaLayoutGuide.bottomAnchor, constant: -30),
            share.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor, constant: -40),
            share.widthAnchor.constraint(equalToConstant: 44),
            share.heightAnchor.constraint(equalToConstant: 44)
        ])
        share.addTarget(self, action: #selector(shareCurrentImageInFullScreen(_:)), for: .touchUpInside)
        objc_setAssociatedObject(share, &AssociatedKeys.presentedVC, vc, .OBJC_ASSOCIATION_ASSIGN)
        objc_setAssociatedObject(delete, &AssociatedKeys.presentedVC, vc, .OBJC_ASSOCIATION_ASSIGN)

        // Bottone modifica
        let modify = UIButton(type: .system)
        modify.setTitle("Modifica", for: .normal)
        modify.setTitleColor(.white, for: .normal)
        modify.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .bold)
        modify.translatesAutoresizingMaskIntoConstraints = false
        modify.tag = index
        vc.view.addSubview(modify)
        NSLayoutConstraint.activate([
            modify.bottomAnchor.constraint(equalTo: vc.view.safeAreaLayoutGuide.bottomAnchor, constant: -30),
            modify.centerXAnchor.constraint(equalTo: vc.view.centerXAnchor)
        ])
        modify.addTarget(self, action: #selector(applyFilterToCurrentImage(_:)), for: .touchUpInside)
        objc_setAssociatedObject(modify, &AssociatedKeys.presentedVC, vc, .OBJC_ASSOCIATION_ASSIGN)

        // Imposta il delegate per lo zoom
        (vc as? ZoomableImageViewController)?.imageView = imageView
        let zoomDelegate = ZoomableImageViewController()
        zoomDelegate.imageView = imageView
        scrollView.delegate = zoomDelegate
        objc_setAssociatedObject(vc, &AssociatedKeys.zoomDelegate, zoomDelegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)

        vc.modalPresentationStyle = .fullScreen
        present(vc, animated: true)
    }

    @objc func confirmDeleteCurrentImage(_ sender: UIButton) {
        let index = sender.tag
        guard let presentedVC = objc_getAssociatedObject(sender, &AssociatedKeys.presentedVC) as? UIViewController else { return }
        let alert = UIAlertController(title: "Elimina foto?", message: "Questa azione non può essere annullata.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Annulla", style: .cancel, handler: nil))
        alert.addAction(UIAlertAction(title: "Elimina", style: .destructive, handler: { [weak self] _ in
            presentedVC.dismiss(animated: true) {
                self?.deleteImage(at: index)
            }
        }))
        presentedVC.present(alert, animated: true)
    }

    @objc func shareCurrentImageInFullScreen(_ sender: UIButton) {
        let index = sender.tag
        if let presentedVC = objc_getAssociatedObject(sender, &AssociatedKeys.presentedVC) as? UIViewController {
            shareImage(at: index, from: presentedVC)
        }
    }
}

private struct AssociatedKeys {
    static var presentedVC = "presentedVC"
    static var zoomDelegate = "zoomDelegate"
}

private extension UIViewController {
    @objc func dismissFullScreen() {
        dismiss(animated: true, completion: nil)
    }
}

// UIScrollViewDelegate per zoom
private class ZoomableImageViewController: NSObject, UIScrollViewDelegate {
    weak var imageView: UIImageView?
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return imageView
    }
}

class GalleryCell: UICollectionViewCell {
    let imageView = UIImageView()
    var tapAction: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(imageView)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor) // fix: use trailingAnchor, not trailingEdge
        ])

        // Tap per visualizzare l'immagine
        let tap = UITapGestureRecognizer(target: self, action: #selector(imageTapped))
        imageView.isUserInteractionEnabled = true
        imageView.addGestureRecognizer(tap)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setImage(url: URL) {
        if let data = try? Data(contentsOf: url) {
            imageView.image = UIImage(data: data)
        }
    }

    @objc func imageTapped() {
        tapAction?()
    }
}
