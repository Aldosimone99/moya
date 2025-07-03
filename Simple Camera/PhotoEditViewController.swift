import UIKit
import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import MobileCoreServices
import Foundation

class PhotoEditViewController: UIViewController {
    
    // MARK: - Properties
    
    private var originalImage: UIImage
    private var currentImage: UIImage
    private var imageView: UIImageView!
    private var applyButton: UIButton!
    private var cancelButton: UIButton!
    private var resetButton: UIButton!
    private var modeButtons: [UIButton] = []
    private var editModeSegmentedControl: UISegmentedControl!
    private var filtersBarHostingController: UIHostingController<AnyView>?
    private var toolsBarHostingController: UIHostingController<AnyView>?
    private var intensityViewHostingController: UIHostingController<AnyView>?
    
    // Stato dell'editing
    enum EditMode: Int {
        case filters = 0
        case tools = 1
    }
    
    private var currentEditMode: EditMode = .filters
    private let context = CIContext()
    private var selectedFilterIndex = 0
    private let filterManager = FilterManager.shared
    private var filters: [String] { filterManager.filters }
    
    // Callback per salvare l'immagine modificata
    var onImageEdited: ((UIImage) -> Void)?
    
    // Proprietà per l'identificatore univoco della foto
    private var photoIdentifier: String?
    
    // Proprietà per il pulsante di ripristino
    var showRestoreButton = false
    var onRestoreRequested: (() -> Void)?
    private var restoreButton: UIButton?
    
    // Timer di debouncing
    private var adjustmentTimer: Timer?
    
    // Immagine con filtro applicato
    private var filteredImage: UIImage?
    
    // Proprietà per lo zoom
    private var scrollView: UIScrollView!
    private var currentZoomScale: CGFloat = 1.0
    private var minimumZoomScale: CGFloat = 1.0
    private var maximumZoomScale: CGFloat = 5.0
    
    // Proprietà per gestire il caricamento
    private var isLoadingFilters = false
    private var filtersLoadingIndicator: UIView!
    
    // Proprietà per l'intensità del filtro
    private var filterIntensity: CGFloat = 1.0
    private var isShowingIntensityMode = false
    
    // Proprietà per gli strumenti di editing
    private var brightness: CGFloat = 0.0
    private var contrast: CGFloat = 1.0
    private var saturation: CGFloat = 1.0
    private var exposure: CGFloat = 0.0
    var highlights: CGFloat = 0.0
    var shadows: CGFloat = 0.0
    var temperature: CGFloat = 0.0
    var tint: CGFloat = 0.0
    var gamma: CGFloat = 1.0
    
    // Context condiviso per migliorare le performance
    private let ciContext = CIContext(options: [CIContextOption.useSoftwareRenderer: false])
    
    // Proprietà per il prerendering low-res
    private var lowResImage: UIImage?
    private var isDraggingAdjustmentSlider = false
    
    // Add property for tracking low-quality preview mode
    private var isLowQualityPreviewMode = false
    
    // Add property to cache the base image for faster adjustments
    private var baseImageForAdjustment: CIImage?
    
    // Add property to store original image orientation
    private var originalImageOrientation: UIImage.Orientation = .up
    
    // Add more properties for optimization
    private var processingQueue = DispatchQueue(label: "com.editPhoto.processingQueue", qos: .userInteractive)
    private var isCurrentlyProcessing = false
    
    // Constraint di bottom dell'imageView
    private var imageViewBottomConstraint: NSLayoutConstraint!

    // MARK: - Initialization

    init(image: UIImage) {
        self.originalImage = image
        self.currentImage = image
        self.showRestoreButton = false
        
        super.init(nibName: nil, bundle: nil)
        
        self.originalImageOrientation = image.imageOrientation
        
        if let cgImage = image.cgImage {
            self.baseImageForAdjustment = CIImage(cgImage: cgImage)
        }
        
        checkForSavedEdits()
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    convenience init(image: UIImage, identifier: String?) {
        self.init(image: image)
        if let id = identifier {
            self.photoIdentifier = id
            print("📷 PhotoEditViewController inizializzato con identificatore: \(id)")
        } else {
            self.photoIdentifier = UUID().uuidString
            print("📷 PhotoEditViewController inizializzato con nuovo identificatore: \(self.photoIdentifier!)")
        }
    }
    
    // MARK: - Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        debugEditedPhotos()
        
        if let identifier = self.photoIdentifier {
            loadSavedEdits(identifier: identifier)
        }
        setupUI()
        
        // Crea automaticamente la barra dei filtri all'avvio
        setupFiltersBarWithManager()
        updateUIForCurrentMode()
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        if scrollView != nil && scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
            scrollView.contentOffset = .zero
        }
        
        if let scrollView = scrollView {
            let imageViewSize = imageView.frame.size
            let scrollViewSize = scrollView.bounds.size
            
            let verticalPadding = imageViewSize.height < scrollViewSize.height ?
                (scrollViewSize.height - imageViewSize.height) / 2 : 0
            let horizontalPadding = imageViewSize.width < scrollViewSize.width ?
                (scrollViewSize.width - imageViewSize.width) / 2 : 0
            
            scrollView.contentInset = UIEdgeInsets(
                top: verticalPadding,
                left: horizontalPadding,
                bottom: verticalPadding,
                right: horizontalPadding
            )
        }
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        // Assicurati che la UI dei filtri sia sincronizzata
        if filtersBarHostingController != nil {
            updateUIForCurrentMode()
        }
        
        if selectedFilterIndex > 0 {
            applyFilterOnStartup(selectedFilterIndex)
        } else {
            self.currentImage = self.originalImage
            self.imageView.image = self.originalImage
        }
        
        if brightness != 0.0 || contrast != 1.0 || saturation != 1.0 || exposure != 0.0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.applyAdjustments()
            }
        }
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        if scrollView != nil && scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
            scrollView.contentOffset = .zero
        }
    }
    
    // MARK: - Missing Methods
    
    private func checkForSavedEdits() {
        if let identifier = self.photoIdentifier {
            let (filterIndex, intensity, adjustments) = filterManager.loadFilterState(identifier: identifier)
            
            if filterIndex > 0 {
                self.selectedFilterIndex = filterIndex
                self.filterIntensity = intensity
                self.showRestoreButton = true
                
                if let adjustments = adjustments {
                    self.brightness = adjustments["brightness"] as? CGFloat ?? 0.0
                    self.contrast = adjustments["contrast"] as? CGFloat ?? 1.0
                    self.saturation = adjustments["saturation"] as? CGFloat ?? 1.0
                    self.exposure = adjustments["exposure"] as? CGFloat ?? 0.0
                }
            }
        }
    }
    
    private func loadOriginalImage(withIdentifier identifier: String) -> UIImage? {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let imageURL = documentsDirectory.appendingPathComponent("photo_\(identifier).jpg")
        
        if FileManager.default.fileExists(atPath: imageURL.path) {
            let loadedImage = UIImage(contentsOfFile: imageURL.path)
            print("✅ Immagine originale caricata dal disco: \(imageURL.path)")
            return loadedImage
        } else {
            print("⚠️ File immagine originale non trovato: \(imageURL.path)")
        }
        
        return nil
    }
    
    private func loadSavedEdits(identifier: String) {
        print("🔍 Cercando modifiche salvate per identificatore: \(identifier)")

        if let originalImageFromDisk = loadOriginalImage(withIdentifier: identifier) {
            print("✅ Immagine originale caricata dal disco per l'editing")
            self.originalImage = originalImageFromDisk
            self.currentImage = originalImageFromDisk

            if let imageView = self.imageView {
                imageView.image = originalImageFromDisk
            }
        } else {
            print("⚠️ Impossibile caricare l'immagine originale dal disco, uso quella in memoria")
        }

        let (filterIndex, intensity, adjustments) = filterManager.loadFilterState(identifier: identifier)
        
        if filterIndex > 0 {
            self.selectedFilterIndex = filterIndex
            self.filterIntensity = intensity
            self.showRestoreButton = true
            
            self.filteredImage = nil
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.updateFilterSelection(filterIndex)
                if let filterName = self.filterManager.filterName(at: filterIndex) {
                    print("🔄 UI filtri aggiornata per mostrare: \(filterName)")
                }
            }
        }
        
        if let adjustments = adjustments {
            print("🔧 Regolazioni trovate nei dati salvati")
            
            if let savedBrightness = adjustments["brightness"] as? CGFloat {
                self.brightness = savedBrightness
                print("☀️ Luminosità caricata: \(savedBrightness)")
            }
            
            if let savedContrast = adjustments["contrast"] as? CGFloat {
                self.contrast = savedContrast
                print("🔄 Contrasto caricato: \(savedContrast)")
            }
            
            if let savedSaturation = adjustments["saturation"] as? CGFloat {
                self.saturation = savedSaturation
                print("🎨 Saturazione caricata: \(savedSaturation)")
            }
            
            if let savedExposure = adjustments["exposure"] as? CGFloat {
                self.exposure = savedExposure
                print("📸 Esposizione caricata: \(savedExposure)")
            }
        }
    }
    
    private func applyFilterOnStartup(_ index: Int) {
        if self.imageView != nil && index > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.applyFilter(at: index)
            }
        }
    }
    
    private func debugEditedPhotos() {
        let defaults = UserDefaults.standard
        if let editedPhotos = defaults.dictionary(forKey: "EditedPhotos") {
            print("🗃️ Foto modificate in UserDefaults:")
            for (key, value) in editedPhotos {
                print("   \(key): \(value)")
            }
        } else {
            print("🗃️ Nessuna foto modificata trovata in UserDefaults")
        }
    }
    
    // MARK: - UI Setup
    
    private func setupUI() {
        view.backgroundColor = UIColor.black
        setupScrollViewForZoom()
        setupButtons()
        setupEditModeButtons()
    }
    
    private func setupScrollViewForZoom() {
        scrollView = UIScrollView(frame: view.bounds)
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scrollView.delegate = self
        scrollView.minimumZoomScale = minimumZoomScale
        scrollView.maximumZoomScale = maximumZoomScale
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.clipsToBounds = true
        scrollView.backgroundColor = UIColor.black
        scrollView.zoomScale = minimumZoomScale
        scrollView.bouncesZoom = false
        scrollView.alwaysBounceVertical = false
        scrollView.alwaysBounceHorizontal = false
        scrollView.bounces = false
        view.addSubview(scrollView)
        
        imageView = UIImageView(image: currentImage)
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.isUserInteractionEnabled = true
        imageView.layer.minificationFilter = .trilinear
        imageView.layer.magnificationFilter = .trilinear
        
        scrollView.addSubview(imageView)
        
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: -40),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -180)
        ])
        
        setupInitialImageFrame()
        
        let doubleTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTapGesture.numberOfTapsRequired = 2
        imageView.addGestureRecognizer(doubleTapGesture)
    }
    
    private func setupInitialImageFrame() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self = self, let currentImg = self.imageView.image else { return }

            let imageSize = currentImg.size
            let imageAspect = imageSize.width / imageSize.height

            let maxPreviewWidth = self.view.bounds.width * 0.98
            let maxPreviewHeight = self.view.bounds.height * 0.85

            var previewWidth: CGFloat
            var previewHeight: CGFloat
            if maxPreviewWidth / imageAspect <= maxPreviewHeight {
                previewWidth = maxPreviewWidth
                previewHeight = maxPreviewWidth / imageAspect
            } else {
                previewHeight = maxPreviewHeight
                previewWidth = maxPreviewHeight * imageAspect
            }

            let topGuide = self.view.safeAreaInsets.top - 25
            let bottomGuide = self.view.bounds.height - 150
            let availableHeight = bottomGuide - topGuide
            let verticalOffset: CGFloat = 0
            let previewY = topGuide + (availableHeight - previewHeight) / 2 + verticalOffset
            let previewX = (self.view.bounds.width - previewWidth) / 2

            let previewFrame = CGRect(
                x: previewX,
                y: previewY,
                width: previewWidth,
                height: previewHeight
            )

            self.imageView.frame = previewFrame
            self.scrollView.contentSize = previewFrame.size
            self.scrollView.contentInset = .zero
            self.scrollView.contentOffset = .zero

            print("🖼️ Nuovo frame preview: \(self.imageView.frame)")
        }
    }
    
    private func updateImageViewFrame() {
        print("ℹ️ updateImageViewFrame chiamato - mantengo dimensioni esistenti")
    }
    
    private func setupButtons() {
        cancelButton = UIButton(type: .system)
        cancelButton.setImage(UIImage(systemName: "chevron.left")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        cancelButton.tintColor = .white
        cancelButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        cancelButton.layer.cornerRadius = 25
        cancelButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        cancelButton.layer.borderWidth = 1
        cancelButton.layer.shadowColor = UIColor.black.cgColor
        cancelButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        cancelButton.layer.shadowRadius = 4
        cancelButton.layer.shadowOpacity = 0.25
        cancelButton.addTarget(self, action: #selector(cancelButtonTapped), for: .touchUpInside)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cancelButton)
        
        applyButton = UIButton(type: .system)
        
        if #available(iOS 14.0, *) {
            let saveAction = UIAction(title: "Salva", image: UIImage(systemName: "square.and.arrow.down")) { _ in
                self.saveInApp()
            }
            
            let shareAction = UIAction(title: "Condividi", image: UIImage(systemName: "square.and.arrow.up")) { _ in
                self.shareImage()
            }
            
            applyButton.menu = UIMenu(title: "", children: [saveAction, shareAction])
            applyButton.showsMenuAsPrimaryAction = true
        } else {
            applyButton.addTarget(self, action: #selector(showLegacyMenu), for: .touchUpInside)
        }
        
        applyButton.setImage(UIImage(systemName: "square.and.arrow.up")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        applyButton.tintColor = .white
        applyButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        applyButton.layer.cornerRadius = 25
        applyButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        applyButton.layer.borderWidth = 1
        applyButton.layer.shadowColor = UIColor.black.cgColor
        applyButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        applyButton.layer.shadowRadius = 4
        applyButton.layer.shadowOpacity = 0.25
        applyButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(applyButton)
        
        NSLayoutConstraint.activate([
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            cancelButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            cancelButton.widthAnchor.constraint(equalToConstant: 50),
            cancelButton.heightAnchor.constraint(equalToConstant: 50),
            
            applyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            applyButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            applyButton.widthAnchor.constraint(equalToConstant: 50),
            applyButton.heightAnchor.constraint(equalToConstant: 50)
        ])
    }
    
    private func setupEditModeButtons() {
        let filtersButton = createEditModeButton(title: "Filtri", image: "camera.filters", mode: .filters)
        let toolsButton = createEditModeButton(title: "Strumenti", image: "slider.horizontal.3", mode: .tools)
        
        modeButtons = [filtersButton, toolsButton]
        
        view.addSubview(filtersButton)
        view.addSubview(toolsButton)
        
        NSLayoutConstraint.activate([
            filtersButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            filtersButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            filtersButton.widthAnchor.constraint(equalToConstant: 130),
            filtersButton.heightAnchor.constraint(equalToConstant: 44),
            
            toolsButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            toolsButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            toolsButton.widthAnchor.constraint(equalToConstant: 130),
            toolsButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
    
    private func setupResetButton() {
        resetButton = UIButton(type: .system)
        resetButton.setImage(UIImage(systemName: "arrow.clockwise.circle"), for: .normal)
        resetButton.tintColor = .white
        resetButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        resetButton.layer.cornerRadius = 20
        resetButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        resetButton.layer.borderWidth = 1
        resetButton.layer.shadowColor = UIColor.black.cgColor
        resetButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        resetButton.layer.shadowRadius = 4
        resetButton.layer.shadowOpacity = 0.25
        resetButton.translatesAutoresizingMaskIntoConstraints = false
        resetButton.addTarget(self, action: #selector(restoreButtonTapped), for: .touchUpInside)
        view.addSubview(resetButton)
        
        NSLayoutConstraint.activate([
            resetButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            resetButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            resetButton.widthAnchor.constraint(equalToConstant: 40),
            resetButton.heightAnchor.constraint(equalToConstant: 40)
        ])
    }
    
    private func createEditModeButton(title: String, image: String, mode: EditMode) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        button.setTitleColor(.white, for: .normal)
        button.setImage(UIImage(systemName: image), for: .normal)
        button.tintColor = .white
        button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        button.layer.cornerRadius = 22
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        button.layer.borderWidth = 1
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOffset = CGSize(width: 0, height: 2)
        button.layer.shadowRadius = 4
        button.layer.shadowOpacity = 0.25
        button.titleEdgeInsets = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: -8)
        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: -8, bottom: 0, right: 8)
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        button.tag = mode.rawValue
        
        button.addTarget(self, action: #selector(editModeButtonTapped), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }
    
    // MARK: - Actions
    
    @objc private func cancelButtonTapped() {
        if scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
        }
        
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        UIView.animate(withDuration: 0.1, animations: {
            self.cancelButton.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                self.cancelButton.transform = .identity
            }
        }
        
        dismiss(animated: true)
    }
    
    private func saveInApp() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        saveCurrentEdits()
        
        if let identifier = photoIdentifier {
            saveOriginalImageToDisk(identifier: identifier)
        }
        
        onImageEdited?(currentImage)
        
        showToast(message: "Immagine salvata nell'app")
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.dismiss(animated: true)
        }
    }
    
    private func saveOriginalImageToDisk(identifier: String) {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let imageURL = documentsDirectory.appendingPathComponent("photo_\(identifier).jpg")
        
        guard let imageData = originalImage.jpegData(compressionQuality: 0.9) else {
            print("❌ Errore nella conversione dell'immagine originale in Data")
            return
        }
        
        do {
            try imageData.write(to: imageURL)
            print("✅ Immagine originale salvata su disco: \(imageURL.path)")
        } catch {
            print("❌ Errore nel salvataggio dell'immagine originale: \(error)")
        }
    }
    
    private func shareImage() {
        let imageToShare = currentImage
        
        let activityViewController = UIActivityViewController(activityItems: [imageToShare], applicationActivities: nil)
        
        if let popover = activityViewController.popoverPresentationController {
            popover.sourceView = applyButton
            popover.sourceRect = applyButton.bounds
            popover.permittedArrowDirections = [.up, .down]
        }
        
        activityViewController.completionWithItemsHandler = { [weak self] activityType, completed, items, error in
            if completed {
                let generator = UINotificationFeedbackGenerator()
                generator.notificationOccurred(.success)
                self?.showToast(message: "Immagine condivisa")
            }
        }
        
        present(activityViewController, animated: true)
    }
    
    @objc private func showLegacyMenu() {
        let alertController = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
        
        alertController.view.tintColor = .white
        alertController.overrideUserInterfaceStyle = .dark
        
        DispatchQueue.main.async {
            if let bgView = alertController.view.subviews.first?.subviews.first?.subviews.first {
                bgView.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.95)
                bgView.layer.cornerRadius = 16
                bgView.layer.borderColor = UIColor.white.withAlphaComponent(0.3).cgColor
                bgView.layer.borderWidth = 1
            }
        }
        
        let saveAction = UIAlertAction(title: "Salva", style: .default) { _ in
            self.saveInApp()
        }
        saveAction.setValue(UIImage(systemName: "square.and.arrow.down"), forKey: "image")
        
        let shareAction = UIAlertAction(title: "Condividi", style: .default) { _ in
            self.shareImage()
        }
        shareAction.setValue(UIImage(systemName: "square.and.arrow.up"), forKey: "image")
        
        let cancelAction = UIAlertAction(title: "Annulla", style: .cancel)
        
        alertController.addAction(saveAction)
        alertController.addAction(shareAction)
        alertController.addAction(cancelAction)
        
        if let popover = alertController.popoverPresentationController {
            popover.sourceView = applyButton
            popover.sourceRect = applyButton.bounds
            popover.permittedArrowDirections = [.up, .down]
            popover.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.95)
        }
        
        present(alertController, animated: true)
    }
    
    @objc private func restoreButtonTapped() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        UIView.animate(withDuration: 0.1, animations: {
            self.resetButton.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                self.resetButton.transform = .identity
            }
        }
        
        showRestoreAlert()
    }
    
    private func showRestoreAlert() {
        let alert = UIAlertController(
            title: "Ripristina modifiche", 
            message: "Tutte le modifiche salvate verranno rimosse e l'immagine tornerà all'originale.", 
            preferredStyle: .alert
        )
        
        alert.overrideUserInterfaceStyle = .dark
        
        let restoreAction = UIAlertAction(title: "Ripristina", style: .destructive) { _ in
            self.restoreToOriginal()
        }
        
        let cancelAction = UIAlertAction(title: "Annulla", style: .cancel)
        
        alert.addAction(restoreAction)
        alert.addAction(cancelAction)
        
        present(alert, animated: true)
    }
    
    private func restoreToOriginal() {
        guard let identifier = photoIdentifier else { return }
        
        filterManager.removeFilterState(identifier: identifier)
        
        selectedFilterIndex = 0
        filterIntensity = 1.0
        brightness = 0.0
        contrast = 1.0
        saturation = 1.0
        exposure = 0.0
        
        filteredImage = nil
        currentImage = originalImage
        imageView.image = originalImage
        
        if let filtersBar = filtersBarHostingController {
            filtersBar.view.removeFromSuperview()
            filtersBar.removeFromParent()
            filtersBarHostingController = nil
            
            if currentEditMode == .filters {
                setupFiltersBarWithManager()
                filtersBarHostingController?.view.isHidden = false
            }
        }
        
        if let toolsBar = toolsBarHostingController {
            toolsBar.view.removeFromSuperview()
            toolsBar.removeFromParent()
            toolsBarHostingController = nil
            
            if currentEditMode == .tools {
                setupToolsBar()
                toolsBarHostingController?.view.isHidden = false
            }
        }
        
        showRestoreButton = false
        resetButton?.removeFromSuperview()
        resetButton = nil
        
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        showToast(message: "Immagine ripristinata all'originale")
        
        print("✅ Foto ripristinata all'originale - tutte le modifiche e filtri rimossi")
    }
    
    @objc private func editModeButtonTapped(_ sender: UIButton) {
        guard let mode = EditMode(rawValue: sender.tag) else { return }
        currentEditMode = mode
        
        // Assicurati che la barra dei filtri sia sempre creata quando necessario
        if mode == .filters && filtersBarHostingController == nil {
            setupFiltersBarWithManager()
        }
        
        updateUIForCurrentMode()
        
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        UIView.animate(withDuration: 0.1, animations: {
            sender.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }) { _ in
            UIView.animate(withDuration: 0.1) {
                sender.transform = .identity
            }
        }
    }
    
    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: true)
        } else {
            let location = gesture.location(in: imageView)
            let zoomRect = calculateZoomRectForScale(scrollView.maximumZoomScale / 2, withCenter: location)
            scrollView.zoom(to: zoomRect, animated: true)
        }
    }
    
    // MARK: - Helper Methods
    
    private func calculateZoomRectForScale(_ scale: CGFloat, withCenter center: CGPoint) -> CGRect {
        var zoomRect = CGRect.zero
        zoomRect.size.width = scrollView.frame.size.width / scale
        zoomRect.size.height = scrollView.frame.size.height / scale
        zoomRect.origin.x = center.x - (zoomRect.size.width / 2)
        zoomRect.origin.y = center.y - (zoomRect.size.height / 2)
        return zoomRect
    }
    
    private func showToast(message: String) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        present(alert, animated: true)
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            alert.dismiss(animated: true)
        }
    }

    private func updateFilterSelection(_ index: Int) {
        selectedFilterIndex = index
        print("✅ Filtro selezionato aggiornato all'indice: \(index)")
    }

    private func hideFiltersLoadingIndicator() {
        filtersLoadingIndicator?.removeFromSuperview()
        filtersLoadingIndicator = nil
    }
    
    // MARK: - Edit Mode Management
    
    @objc private func editModeChanged(_ sender: UISegmentedControl) {
        guard let newMode = EditMode(rawValue: sender.selectedSegmentIndex) else { return }
        currentEditMode = newMode
        updateUIForCurrentMode()
    }
    
    private func updateUIForCurrentMode() {
        print("🔄 updateUIForCurrentMode chiamato - modalità: \(currentEditMode)")
        
        filtersBarHostingController?.view.isHidden = true
        toolsBarHostingController?.view.isHidden = true
        intensityViewHostingController?.view.isHidden = true
        hideFiltersLoadingIndicator()
        
        for (index, button) in modeButtons.enumerated() {
            if index == currentEditMode.rawValue {
                button.backgroundColor = .white
                button.setTitleColor(.black, for: .normal)
                button.tintColor = .black
                button.layer.borderColor = UIColor.white.cgColor
                button.layer.shadowOpacity = 0.4
            } else {
                button.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
                button.setTitleColor(.white, for: .normal)
                button.tintColor = .white
                button.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
                button.layer.shadowOpacity = 0.25
            }
        }
        
        switch currentEditMode {
        case .filters:
            if filtersBarHostingController == nil {
                print("🔧 Creando nuova PhotoEditFiltersBarView")
                setupFiltersBarWithManager()
            }
            filtersBarHostingController?.view.isHidden = false
            print("✅ Modalità filtri attiva - PhotoEditFiltersBarView visibile")
        case .tools:
            if toolsBarHostingController == nil {
                setupToolsBar()
            }
            toolsBarHostingController?.view.isHidden = false
            print("✅ Modalità strumenti attiva")
        }
    }
    
    private func setupFiltersBarWithManager() {
        // Debug: verifica se già esiste
        if filtersBarHostingController != nil {
            print("⚠️ PhotoEditFiltersBarView già esistente, rimuovo la precedente")
            filtersBarHostingController?.view.removeFromSuperview()
            filtersBarHostingController?.removeFromParent()
            filtersBarHostingController = nil
        }
        
        let filtersBar = createFiltersBarView()
        
        let hostingController = UIHostingController(rootView: AnyView(filtersBar))
        self.filtersBarHostingController = hostingController
        
        // Sfondo trasparente per il hosting controller
        hostingController.view.backgroundColor = UIColor.clear
        
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -65),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
        
        print("✅ PhotoEditFiltersBarView creata e configurata")
        print("📐 Frame atteso: bottom=-65, height=100")
        print("🎯 Filtro attualmente selezionato: \(selectedFilterIndex)")
    }

    private func setupToolsBar() {
        let toolsBar = PhotoEditToolsView(
            brightness: Binding(
                get: { self.brightness },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.brightness = value
                    self.applyAdjustments()
                }
            ),
            contrast: Binding(
                get: { self.contrast },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.contrast = value
                    self.applyAdjustments()
                }
            ),
            saturation: Binding(
                get: { self.saturation },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.saturation = value
                    self.applyAdjustments()
                }
            ),
            exposure: Binding(
                get: { self.exposure },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.exposure = value
                    self.applyAdjustments()
                }
            ),
            shadows: Binding(
                get: { self.shadows },
                set: { [weak self] value in
                    guard let self = self else { return }
                    self.shadows = value
                    self.applyAdjustments()
                }
            ),
            onBrightnessChanged: { [weak self] value in
                guard let self = self else { return }
                self.brightness = value
                self.applyAdjustments()
            },
            onContrastChanged: { [weak self] value in
                guard let self = self else { return }
                self.contrast = value
                self.applyAdjustments()
            },
            onSaturationChanged: { [weak self] value in
                guard let self = self else { return }
                self.saturation = value
                self.applyAdjustments()
            },
            onExposureChanged: { [weak self] value in
                guard let self = self else { return }
                self.exposure = value
                self.applyAdjustments()
            },
            onShadowsChanged: { [weak self] value in
                guard let self = self else { return }
                self.shadows = value
                self.applyAdjustments()
            },
            onAdjustmentDragChanged: { [weak self] isDragging in
                guard let self = self else { return }
                self.isDraggingAdjustmentSlider = isDragging
                if isDragging {
                    self.prepareLowResImageForAdjustment()
                }
            }
        )
        
        let hostingController = UIHostingController(rootView: AnyView(toolsBar))
        self.toolsBarHostingController = hostingController
        
        // Sfondo trasparente per il hosting controller
        hostingController.view.backgroundColor = UIColor.clear
        
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -65),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
    }
    
    private func prepareLowResImageForAdjustment() {
        let base = self.filteredImage ?? self.originalImage
        let targetSize = CGSize(width: 320, height: 320 * base.size.height / base.size.width)
        if let resized = base.resized(to: targetSize) {
            self.lowResImage = resized
        }
    }

    private func applyFilterWithIntensity() {
        adjustmentTimer?.invalidate()
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: false) { [weak self] _ in
            guard let self = self else { return }

            if self.selectedFilterIndex > 0, let filterName = self.filterManager.filterName(at: self.selectedFilterIndex) {
                if let blendedImage = self.filterManager.applyFilterWithIntensity(
                    named: filterName, 
                    to: self.originalImage, 
                    intensity: self.filterIntensity
                ) {
                    self.currentImage = blendedImage
                    self.imageView.image = blendedImage
                    print("🎚️ [SLIDER] Filtro \(filterName) applicato con intensità: \(self.filterIntensity)")
                } else {
                    print("❌ [SLIDER] Errore durante l'applicazione del filtro con intensità")
                }
            } else {
                self.currentImage = self.originalImage
                self.imageView.image = self.originalImage
                print("🎚️ [SLIDER] Normale - immagine originale mostrata")
            }
        }
    }

    private func applyFilter(at index: Int) {
        guard !isCurrentlyProcessing else {
            print("⚠️ Filter application already in progress, skipping")
            return
        }
        
        guard let _ = originalImage.cgImage else {
            print("❌ Immagine originale non valida, impossibile applicare filtro")
            return
        }
        
        if scrollView.zoomScale != minimumZoomScale {
            scrollView.setZoomScale(minimumZoomScale, animated: false)
            scrollView.contentOffset = .zero
            print("🔄 Zoom resetato prima dell'applicazione filtro")
        }
        
        isCurrentlyProcessing = true
        
        selectedFilterIndex = index
        
        let filters = self.filters
        
        guard index < filters.count else {
            print("❌ Indice filtro non valido: \(index)")
            isCurrentlyProcessing = false
            return
        }
        
        let filterName = filters[index]
        print("🔍 Applicazione filtro: \(filterName) (indice \(index)) con intensità: \(filterIntensity)")
        
        let currentFrame = imageView.frame
        print("📐 Frame salvato prima del filtro: \(currentFrame)")
        
        if filterName == "Normale" {
            print("🔄 Ripristino immagine originale senza filtri")
            
            self.filteredImage = nil
            self.currentImage = self.originalImage
            self.imageView.image = self.originalImage
            
            self.imageView.frame = currentFrame
            print("✅ Frame ripristinato dopo filtro normale: \(self.imageView.frame)")
            
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            isCurrentlyProcessing = false
            
            if brightness != 0.0 || contrast != 1.0 || saturation != 1.0 || exposure != 0.0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                    self.applyAdjustments()
                }
            }
        } else {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                guard let self = self else { return }
                
                let finalImage = self.filterManager.applyFilterWithIntensity(
                    named: filterName, 
                    to: self.originalImage, 
                    intensity: self.filterIntensity
                )
                
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    
                    autoreleasepool {
                        if let result = finalImage {
                            self.filteredImage = result
                            self.currentImage = result
                            self.imageView.image = result
                            
                            self.imageView.frame = currentFrame
                            if self.scrollView.zoomScale != self.minimumZoomScale {
                                self.scrollView.setZoomScale(self.minimumZoomScale, animated: false)
                                self.scrollView.contentOffset = .zero
                            }
                            print("✅ Filtro \(filterName) applicato con intensità \(self.filterIntensity) - frame ripristinato: \(self.imageView.frame)")
                            
                            if self.brightness != 0.0 || self.contrast != 1.0 || self.saturation != 1.0 || self.exposure != 0.0 {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                    self.applyAdjustments()
                                }
                            }
                        } else {
                            self.currentImage = self.originalImage
                            self.imageView.image = self.originalImage
                            self.filteredImage = nil
                            
                            self.imageView.frame = currentFrame
                            if self.scrollView.zoomScale != self.minimumZoomScale {
                                self.scrollView.setZoomScale(self.minimumZoomScale, animated: false)
                                self.scrollView.contentOffset = .zero
                            }
                            self.showToast(message: "Filtro \(filterName) non disponibile")
                            print("⚠️ Filtro fallito - frame ripristinato e zoom resetato: \(self.imageView.frame)")
                        }
                        
                        let generator = UIImpactFeedbackGenerator(style: .medium)
                        generator.impactOccurred()
                        self.isCurrentlyProcessing = false
                    }
                }
            }
        }
    }

    private func applyAdjustments() {
        adjustmentTimer?.invalidate()
        let debounce: TimeInterval = isDraggingAdjustmentSlider ? 0.01 : 0.02
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: debounce, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.performAdjustments()
        }
    }

    private func performAdjustments() {
        let baseImage: UIImage
        if isDraggingAdjustmentSlider, let lowRes = self.lowResImage {
            baseImage = lowRes
        } else {
            baseImage = self.filteredImage ?? self.originalImage
        }

        guard let ciImage = CIImage(image: baseImage) else {
            print("❌ Impossibile creare CIImage per le regolazioni")
            return
        }

        var adjustedImage = ciImage

        if brightness != 0.0 || contrast != 1.0 || saturation != 1.0 {
            let colorControlsFilter = CIFilter(name: "CIColorControls")
            colorControlsFilter?.setValue(adjustedImage, forKey: kCIInputImageKey)
            colorControlsFilter?.setValue(brightness, forKey: kCIInputBrightnessKey)
            colorControlsFilter?.setValue(contrast, forKey: kCIInputContrastKey)
            colorControlsFilter?.setValue(saturation, forKey: kCIInputSaturationKey)
            if let output = colorControlsFilter?.outputImage {
                adjustedImage = output
            }
        }
        
        if exposure != 0.0 {
            let exposureFilter = CIFilter(name: "CIExposureAdjust")
            exposureFilter?.setValue(adjustedImage, forKey: kCIInputImageKey)
            exposureFilter?.setValue(exposure, forKey: kCIInputEVKey)
            if let output = exposureFilter?.outputImage {
                adjustedImage = output
            }
        }
        
        if shadows != 0.0 || highlights != 0.0 {
            if let highlightShadowFilter = CIFilter(name: "CIHighlightShadowAdjust") {
                highlightShadowFilter.setValue(adjustedImage, forKey: kCIInputImageKey)
                highlightShadowFilter.setValue(shadows, forKey: "inputShadowAmount")
                highlightShadowFilter.setValue(highlights, forKey: "inputHighlightAmount")
                if let output = highlightShadowFilter.outputImage {
                    adjustedImage = output
                }
            }
        }

        DispatchQueue.global(qos: .userInteractive).async {
            if let cgImage = self.ciContext.createCGImage(adjustedImage, from: adjustedImage.extent) {
                let finalImage = UIImage(cgImage: cgImage, scale: baseImage.scale, orientation: baseImage.imageOrientation)
                
                DispatchQueue.main.async {
                    self.currentImage = finalImage
                    self.imageView.image = finalImage
                    
                    if let _ = self.photoIdentifier, !self.isDraggingAdjustmentSlider {
                        self.saveCurrentEdits()
                    }
                }
            }
        }
    }
    
    private func saveCurrentEdits() {
        guard let identifier = photoIdentifier else {
            print("⚠️ Nessun identificatore foto disponibile per salvare le modifiche")
            return
        }
        
        var adjustments: [String: Any] = [:]
        if brightness != 0.0 {
            adjustments["brightness"] = brightness
        }
        if contrast != 1.0 {
            adjustments["contrast"] = contrast
        }
        if saturation != 1.0 {
            adjustments["saturation"] = saturation
        }
        if exposure != 0.0 {
            adjustments["exposure"] = exposure
        }
        
        let filterName = selectedFilterIndex > 0 ? filterManager.filterName(at: selectedFilterIndex) : nil
        filterManager.saveFilterState(
            identifier: identifier,
            filterName: filterName,
            intensity: filterIntensity,
            adjustments: adjustments.isEmpty ? nil : adjustments
        )
    }
}

// MARK: - UIScrollViewDelegate

extension PhotoEditViewController: UIScrollViewDelegate {
    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        return imageView
    }
    
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let imageViewSize = imageView.frame.size
        let scrollViewSize = scrollView.bounds.size
        
        guard imageViewSize.width > 0 && imageViewSize.height > 0 &&
              scrollViewSize.width > 0 && scrollViewSize.height > 0 else {
            print("⚠️ Dimensioni non valide durante lo zoom")
            return
        }
        
        let verticalPadding = imageViewSize.height < scrollViewSize.height ?
            (scrollViewSize.height - imageViewSize.height) / 2 : 0
        let horizontalPadding = imageViewSize.width < scrollViewSize.width ?
            (scrollViewSize.width - imageViewSize.width) / 2 : 0
        
        scrollView.contentInset = UIEdgeInsets(
            top: verticalPadding,
            left: horizontalPadding,
            bottom: verticalPadding,
            right: horizontalPadding
        )
        
        let maxOffsetX = max(0, imageViewSize.width - scrollViewSize.width)
        let maxOffsetY = max(0, imageViewSize.height - scrollViewSize.height)
        
        let currentOffset = scrollView.contentOffset
        let limitedOffsetX = max(0, min(currentOffset.x, maxOffsetX))
        let limitedOffsetY = max(0, min(currentOffset.y, maxOffsetY))
        
        if currentOffset.x != limitedOffsetX || currentOffset.y != limitedOffsetY {
            scrollView.contentOffset = CGPoint(x: limitedOffsetX, y: limitedOffsetY)
        }
        
        print("🔍 Zoom: \(scrollView.zoomScale), ImageView size: \(imageViewSize), ScrollView size: \(scrollViewSize)")
        print("🔍 ContentOffset limitato: \(scrollView.contentOffset), Max offset: (\(maxOffsetX), \(maxOffsetY))")
    }
    
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        let imageViewSize = imageView.frame.size
        let scrollViewSize = scrollView.bounds.size
        
        guard imageViewSize.width > 0 && imageViewSize.height > 0 else { return }
        
        let maxOffsetX = max(0, imageViewSize.width - scrollViewSize.width)
        let maxOffsetY = max(0, imageViewSize.height - scrollViewSize.height)
        
        let currentOffset = scrollView.contentOffset
        let limitedOffsetX = max(0, min(currentOffset.x, maxOffsetX))
        let limitedOffsetY = max(0, min(currentOffset.y, maxOffsetY))
        
        if abs(currentOffset.x - limitedOffsetX) > 1 || abs(currentOffset.y - limitedOffsetY) > 1 {
            scrollView.contentOffset = CGPoint(x: limitedOffsetX, y: limitedOffsetY)
        }
    }
}

// MARK: - UIImage Extension

extension UIImage {
    func resized(to size: CGSize) -> UIImage? {
        UIGraphicsBeginImageContextWithOptions(size, false, self.scale)
        defer { UIGraphicsEndImageContext() }
        
        draw(in: CGRect(origin: .zero, size: size))
        return UIGraphicsGetImageFromCurrentImageContext()
    }
}

extension CGRect {
    func scaled(to size: CGSize) -> CGRect {
        let aspectRatio = min(size.width / width, size.height / height)
        let scaledSize = CGSize(width: width * aspectRatio, height: height * aspectRatio)
        return CGRect(origin: .zero, size: scaledSize)
    }
}

// MARK: - Intensity Screen Management
    
extension PhotoEditViewController {
    private func showIntensityScreen() {
        guard selectedFilterIndex > 0 else { return }
        
        let filterName = filterManager.filterName(at: selectedFilterIndex) ?? "Filtro"
        isShowingIntensityMode = true
        
        // Nasconde la barra dei filtri
        filtersBarHostingController?.view.isHidden = true
        
        let intensityBarView = FilterIntensityBarView(
            intensity: Binding(
                get: { self.filterIntensity },
                set: { [weak self] newIntensity in
                    guard let self = self else { return }
                    self.filterIntensity = newIntensity
                    self.applyFilterWithIntensity()
                }
            ),
            filterName: filterName,
            onIntensityChanged: { [weak self] intensity in
                guard let self = self else { return }
                self.filterIntensity = intensity
                self.applyFilterWithIntensity()
            },
            onBack: { [weak self] in
                self?.hideIntensityScreen()
            }
        )
        
        let hostingController = UIHostingController(rootView: AnyView(intensityBarView))
        self.intensityViewHostingController = hostingController
        
        hostingController.view.backgroundColor = UIColor.clear
        
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -65),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
        
        print("✅ Barra intensità mostrata per: \(filterName)")
    }
    
    private func hideIntensityScreen() {
        isShowingIntensityMode = false
        
        // Rimuove la barra dell'intensità
        intensityViewHostingController?.view.removeFromSuperview()
        intensityViewHostingController?.removeFromParent()
        intensityViewHostingController = nil
        
        // Mostra di nuovo la barra dei filtri se siamo in modalità filtri
        if currentEditMode == .filters {
            filtersBarHostingController?.view.isHidden = false
        }
        
        print("✅ Barra intensità nascosta - tornato ai filtri")
    }
    
    private func createFiltersBarView() -> PhotoEditFiltersBarView {
        return PhotoEditFiltersBarView(
            selectedIndex: Binding(
                get: { 
                    return self.selectedFilterIndex 
                },
                set: { [weak self] newIndex in
                    guard let self = self else { return }
                    self.selectedFilterIndex = newIndex
                    self.applyFilter(at: newIndex)
                    
                    // Aggiungi feedback visivo
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    
                    // Mostra il pulsante di reset se necessario
                    if newIndex > 0 && !self.showRestoreButton {
                        self.showRestoreButton = true
                        self.setupResetButton()
                    }
                }
            ),
            filterIntensity: Binding(
                get: { 
                    return self.filterIntensity 
                },
                set: { [weak self] newIntensity in
                    guard let self = self else { return }
                    self.filterIntensity = newIntensity
                    self.applyFilterWithIntensity()
                }
            ),
            onFilterSelected: { [weak self] index in
                guard let self = self else { return }
                print("🎯 PhotoEditFiltersBarView - onFilterSelected: \(index)")
                
                // Forza l'aggiornamento dell'UI prima di applicare il filtro
                DispatchQueue.main.async {
                    self.selectedFilterIndex = index
                    
                    // Forza il refresh della barra dei filtri per triggare l'animazione
                    if let hostingController = self.filtersBarHostingController {
                        hostingController.rootView = AnyView(self.createFiltersBarView())
                    }
                    
                    self.applyFilter(at: index)
                    
                    // Aggiungi feedback visivo
                    let generator = UIImpactFeedbackGenerator(style: .light)
                    generator.impactOccurred()
                    
                    // Mostra il pulsante di reset se necessario
                    if index > 0 && !self.showRestoreButton {
                        self.showRestoreButton = true
                        self.setupResetButton()
                    }
                }
            },
            onIntensityChanged: { [weak self] intensity in
                guard let self = self else { return }
                self.filterIntensity = intensity
                self.applyFilterWithIntensity()
            },
            onDoubleTap: { [weak self] in
                guard let self = self else { return }
                self.showIntensityScreen()
            }
        )
    }
}
