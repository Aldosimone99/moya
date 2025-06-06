

import SwiftUI

struct FiltersPagingBarView: UIViewRepresentable {
    let filters: [String]
    let filterThumbnailNames: [String]
    @Binding var selectedIndex: Int
    var onFilterSelected: ((Int) -> Void)?
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    func makeUIView(context: Context) -> UICollectionView {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 100, height: 100)
        layout.minimumLineSpacing = 12
        layout.sectionInset = UIEdgeInsets(
            top: 0,
            left: (UIScreen.main.bounds.width / 2) - 50,
            bottom: 0,
            right: (UIScreen.main.bounds.width / 2) - 50
        )
        
        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.register(FilterCell.self, forCellWithReuseIdentifier: "FilterCell")
        collectionView.backgroundColor = .clear
        collectionView.decelerationRate = .fast
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.delegate = context.coordinator
        collectionView.dataSource = context.coordinator
        collectionView.layer.masksToBounds = false
        
        return collectionView
    }
    
    func updateUIView(_ uiView: UICollectionView, context: Context) {
        uiView.reloadData()
        
        let indexPath = IndexPath(item: selectedIndex, section: 0)
        uiView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: true)
    }
    
    class Coordinator: NSObject, UICollectionViewDelegate, UICollectionViewDataSource, UIScrollViewDelegate {
        var parent: FiltersPagingBarView
        
        init(_ parent: FiltersPagingBarView) {
            self.parent = parent
        }
        
        func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
            parent.filters.count
        }
        
        func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
            guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "FilterCell", for: indexPath) as? FilterCell else {
                return UICollectionViewCell()
            }
            let imageName = parent.filterThumbnailNames[indexPath.item]
            cell.imageView.image = UIImage(named: imageName)
            return cell
        }
        
        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            centerCurrentItem(scrollView)
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if !decelerate {
                centerCurrentItem(scrollView)
            }
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            updateVisibleCellsAppearance(scrollView)
        }

        private func updateVisibleCellsAppearance(_ scrollView: UIScrollView) {
            guard let collectionView = scrollView as? UICollectionView else { return }
            let centerX = scrollView.bounds.size.width / 2 + scrollView.contentOffset.x

            for cell in collectionView.visibleCells {
                guard let indexPath = collectionView.indexPath(for: cell) else { continue }
                let attributes = collectionView.layoutAttributesForItem(at: indexPath)
                let cellCenterX = attributes?.center.x ?? 0

                let distance = abs(centerX - cellCenterX)
                let maxDistance: CGFloat = 150
                let t = min(distance / maxDistance, 1.0)
                let easedT = pow(1.0 - t, 2.5)  // easing curve
                let scale = 0.85 + easedT * (1.2 - 0.85)
                let glowOpacity = easedT * 0.6

                if let filterCell = cell as? FilterCell {
                    filterCell.transform = CGAffineTransform(scaleX: scale, y: scale)
                    filterCell.layer.shadowColor = UIColor.yellow.cgColor
                    filterCell.layer.shadowOpacity = Float(glowOpacity)
                    filterCell.layer.shadowRadius = 10
                    filterCell.layer.shadowOffset = .zero
                }
            }
        }

        // Optionally, a single-cell update method (not used by scrollViewDidScroll, but as requested)
        func updateAppearance(for cell: UICollectionViewCell, in collectionView: UICollectionView) {
            guard let indexPath = collectionView.indexPath(for: cell) else { return }
            let centerX = collectionView.bounds.size.width / 2 + collectionView.contentOffset.x
            let attributes = collectionView.layoutAttributesForItem(at: indexPath)
            let cellCenterX = attributes?.center.x ?? 0
            let distance = abs(centerX - cellCenterX)
            let maxDistance: CGFloat = 150
            let t = min(distance / maxDistance, 1.0)
            let easedT = pow(1.0 - t, 2.5)
            let scale = 0.85 + easedT * (1.2 - 0.85)
            let glowOpacity = easedT * 0.6
            if let filterCell = cell as? FilterCell {
                filterCell.transform = CGAffineTransform(scaleX: scale, y: scale)
                filterCell.layer.shadowColor = UIColor.yellow.cgColor
                filterCell.layer.shadowOpacity = Float(glowOpacity)
                filterCell.layer.shadowRadius = 10
                filterCell.layer.shadowOffset = .zero
            }
        }

        // Center the current item after scroll ends, update selected index, haptics, and snap to center.
        private func centerCurrentItem(_ scrollView: UIScrollView) {
            let center = scrollView.bounds.size.width / 2 + scrollView.contentOffset.x
            if let collectionView = scrollView as? UICollectionView,
               let indexPath = collectionView.indexPathForItem(at: CGPoint(x: center, y: scrollView.bounds.midY)) {
                if parent.selectedIndex != indexPath.item {
                    parent.selectedIndex = indexPath.item
                    parent.onFilterSelected?(indexPath.item)

                    // Haptic feedback
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                }

                // Snap to center with spring animation
                UIView.animate(withDuration: 0.4,
                               delay: 0,
                               usingSpringWithDamping: 0.75,
                               initialSpringVelocity: 0.8,
                               options: [.curveEaseOut],
                               animations: {
                    collectionView.scrollToItem(at: indexPath, at: .centeredHorizontally, animated: false)
                }, completion: nil)
            }
        }
    }
}

class FilterCell: UICollectionViewCell {
    let imageView = UIImageView()
    
    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        contentView.addSubview(imageView)
        imageView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            imageView.widthAnchor.constraint(equalToConstant: 80),
            imageView.heightAnchor.constraint(equalToConstant: 80),
            imageView.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
