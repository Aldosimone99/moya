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
        // Usa topAnchor senza safeArea e aumenta la costante per visibilità
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.topAnchor, constant: 36),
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
            collectionView.topAnchor.constraint(equalTo: view.topAnchor, constant: 80),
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
        // Tap per visualizzare l'immagine a schermo intero
        cell.tapAction = { [weak self] in
            self?.showFullScreenImage(url: url, index: indexPath.item)
        }
        return cell
    }

    // Rimuovi i bottoni di share/delete dalla cella, ora sono solo nel full screen

    func deleteImage(at index: Int) {
        let url = images[index]
        try? FileManager.default.removeItem(at: url)
        images.remove(at: index)
        collectionView.reloadData()
    }

    func shareImage(at index: Int) {
        let url = images[index]
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        present(activity, animated: true)
    }

    func showFullScreenImage(url: URL, index: Int) {
        let vc = UIViewController()
        vc.view.backgroundColor = .black
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        if let data = try? Data(contentsOf: url) {
            imageView.image = UIImage(data: data)
        }
        vc.view.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: vc.view.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: vc.view.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor)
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
        delete.addTarget(nil, action: #selector(deleteCurrentImage(_:)), for: .touchUpInside)
        vc.view.addSubview(delete)
        delete.tag = index
        NSLayoutConstraint.activate([
            delete.bottomAnchor.constraint(equalTo: vc.view.safeAreaLayoutGuide.bottomAnchor, constant: -30),
            delete.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor, constant: 40),
            delete.widthAnchor.constraint(equalToConstant: 44),
            delete.heightAnchor.constraint(equalToConstant: 44)
        ])

        // Bottone condividi
        let share = UIButton(type: .system)
        share.setImage(UIImage(systemName: "square.and.arrow.up"), for: .normal)
        share.tintColor = .white
        share.translatesAutoresizingMaskIntoConstraints = false
        share.addTarget(nil, action: #selector(shareCurrentImage(_:)), for: .touchUpInside)
        vc.view.addSubview(share)
        share.tag = index
        NSLayoutConstraint.activate([
            share.bottomAnchor.constraint(equalTo: vc.view.safeAreaLayoutGuide.bottomAnchor, constant: -30),
            share.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor, constant: -40),
            share.widthAnchor.constraint(equalToConstant: 44),
            share.heightAnchor.constraint(equalToConstant: 44)
        ])

        // Passa self come target per delete/share
        delete.addTarget(self, action: #selector(deleteCurrentImage(_:)), for: .touchUpInside)
        share.addTarget(self, action: #selector(shareCurrentImage(_:)), for: .touchUpInside)

        // Salva il controller presentato per poterlo chiudere dopo delete
        objc_setAssociatedObject(delete, &AssociatedKeys.presentedVC, vc, .OBJC_ASSOCIATION_ASSIGN)
        objc_setAssociatedObject(share, &AssociatedKeys.presentedVC, vc, .OBJC_ASSOCIATION_ASSIGN)

        vc.modalPresentationStyle = .fullScreen
        present(vc, animated: true)
    }

    @objc func deleteCurrentImage(_ sender: UIButton) {
        let index = sender.tag
        // Chiudi il full screen
        if let presentedVC = objc_getAssociatedObject(sender, &AssociatedKeys.presentedVC) as? UIViewController {
            presentedVC.dismiss(animated: true) { [weak self] in
                self?.deleteImage(at: index)
            }
        } else {
            deleteImage(at: index)
        }
    }

    @objc func shareCurrentImage(_ sender: UIButton) {
        let index = sender.tag
        if let presentedVC = objc_getAssociatedObject(sender, &AssociatedKeys.presentedVC) as? UIViewController {
            presentedVC.dismiss(animated: false) { [weak self] in
                self?.shareImage(at: index)
            }
        } else {
            shareImage(at: index)
        }
    }
}

private struct AssociatedKeys {
    static var presentedVC = "presentedVC"
}

private extension UIViewController {
    @objc func dismissFullScreen() {
        dismiss(animated: true, completion: nil)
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
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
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
