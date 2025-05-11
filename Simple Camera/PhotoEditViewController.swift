import UIKit
import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

class PhotoEditViewController: UIViewController {
    
    // MARK: - Properties
    
    private var originalImage: UIImage
    private var currentImage: UIImage
    private var imageView: UIImageView!
    private var filtersBarController: UIHostingController<FiltersBarView>?
    private var toolsBarController: UIHostingController<ToolsBarView>?
    private var cropOptionsBarController: UIHostingController<CropOptionsBarView>? // Nuovo controller per le opzioni di ritaglio
    private var applyButton: UIButton!
    private var cancelButton: UIButton!
    
    // Aggiungi il bottone ripristina
    private var resetButton: UIButton!
    
    // Aggiungi controller per la nuova barra inferiore
    private var editModesBarController: UIHostingController<EditModesBarView>?
    
    // Segmented control per la selezione della modalità di editing
    private var editModeSegmentedControl: UISegmentedControl!
    
    // Crop view controller per il ritaglio
    private var cropViewController: UIViewController?
    private var cropImageView: UIImageView?
    private var cropOverlayView: UIView?
    private var cropGridView: UIView?
    private var isCropping: Bool = false
    
    // Stato dell'editing
    enum EditMode: Int {
        case crop = 0
        case filters = 1
        case tools = 2
    }
    
    private var currentEditMode: EditMode = .filters
    
    // Context per l'elaborazione delle immagini
    private let context = CIContext()
    
    // Dizionario che mappa nomi completi dei filtri alle loro abbreviazioni per la UI
    private let filterAbbreviations: [String: String] = [
        "Nessun filtro": "Originale",
        "KodakPortra800": "KP800",
        "Kodak Ektar": "K.Ektar",
        "KodakGold200": "KG200",
        "KodakPortra400": "KP400",
        "Kodak Sunset": "K.Sunset",
        "CineStill400D": "CS400D",
        "CineStill800T": "CS800T",
        "CineStill800T2": "CS800T2",
        "Film Base Preset": "FilmBase",
        "Fuji Superia 400 Base": "FS400B",
        "Fuji Superia 400 Color": "FS400C",
        "Ilford HP5": "HP5",
        "Ilford OrthoPlus": "Ortho+",
        "Ilford SFX200": "SFX200",
        "LomoChrome 92": "LC92",
        "LomoChrome Metropolis": "LCMetro",
        "LomoChrome MetropolisCold": "LCMetroC"
    ]
    
    // Parametri di editing
    private var exposureValue: Float = 0.0
    private var contrastValue: Float = 0.0
    private var saturationValue: Float = 0.0
    private var sharpnessValue: Float = 0.0
    private var grainAmountValue: Float = 0.0
    
    // Filtri disponibili - usiamo la stessa logica di CameraViewController
    private let availableFilters: [String] = {
        // Lista non ordinata di tutti i filtri disponibili
        let allFilters = [
            "KodakPortra800",
            "Kodak Ektar",
            "KodakGold200",
            "KodakPortra400",
            "Kodak Sunset",
            "CineStill400D",
            "CineStill800T",
            "CineStill800T2",
            "Film Base Preset",
            "Fuji Superia 400 Base",
            "Fuji Superia 400 Color",
            "Ilford HP5",
            "Ilford OrthoPlus",
            "Ilford SFX200",
            "LomoChrome 92",
            "LomoChrome Metropolis",
            "LomoChrome MetropolisCold"
        ]
        
        // Ordina alfabeticamente tutti i filtri
        let sortedFilters = allFilters.sorted()
        
        // Aggiungi "Nessun filtro" come primo elemento
        var finalFilters = ["Nessun filtro"]
        finalFilters.append(contentsOf: sortedFilters)
        
        return finalFilters
    }()
    
    private var selectedFilterIndex = 0
    private var currentXMP: String = "Nessun filtro" // Default: nessun filtro
    
    // Callback per salvare l'immagine modificata
    var onImageEdited: ((UIImage) -> Void)?
    
    // Add property for tracking low-quality preview mode
    private var isLowQualityPreviewMode = false
    
    // Add property to cache the base image for faster adjustments
    private var baseImageForAdjustment: CIImage?
    
    // Add property to store original image orientation
    private var originalImageOrientation: UIImage.Orientation = .up
    
    // Add more properties for optimization
    private let thumbnailSize = CGSize(width: 800, height: 600) // Smaller size for processing
    private var processingQueue = DispatchQueue(label: "com.editPhoto.processingQueue", qos: .userInteractive)
    private var isCurrentlyProcessing = false
    
    // MARK: - Initialization
    
    init(image: UIImage) {
        // Normalize the image orientation at the very beginning
        if image.imageOrientation != .up {
            // Create a normalized version of the image with .up orientation
            UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
            image.draw(in: CGRect(origin: .zero, size: image.size))
            if let normalizedImage = UIGraphicsGetImageFromCurrentImageContext() {
                self.originalImage = normalizedImage
                self.currentImage = normalizedImage
            } else {
                self.originalImage = image
                self.currentImage = image
            }
            UIGraphicsEndImageContext()
        } else {
            self.originalImage = image
            self.currentImage = image
        }
        
        // Store the original orientation for reference
        self.originalImageOrientation = image.imageOrientation
        
        // Pre-cache a CIImage version for faster processing
        if let cgImage = self.originalImage.cgImage {
            self.baseImageForAdjustment = CIImage(cgImage: cgImage)
        }
        
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    // MARK: - Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }
    
    // MARK: - UI Setup
    
    private func setupUI() {
        // Configura lo sfondo
        view.backgroundColor = MOYAColors.background
        
        // Configura l'ImageView
        setupImageView()
        
        // Configura i pulsanti principali
        setupButtons()
        
        // Aggiungi il bottone per ripristinare
        setupResetButton()
        
        // Configura la nuova barra modalità in basso
        setupEditModesBar()
        
        // Configura la barra dei filtri (nascosta inizialmente se non è la modalità selezionata)
        setupFiltersBar()
        
        // Configura la barra degli strumenti (nascosta inizialmente se non è la modalità selezionata)
        setupToolsBar()
        
        // Mostra l'UI appropriata per la modalità corrente
        updateUIForCurrentMode()
    }
    
    private func setupImageView() {
        // Crea il contenitore per l'immagine
        imageView = UIImageView(image: currentImage)
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(imageView)
        
        // Posiziona l'imageView
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 60), // Spazio per il segmented control
            imageView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            imageView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            // Lascia spazio in basso per i controlli
            imageView.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -150)
        ])
        
        // Aggiungi tap gesture recognizer per interagire con l'immagine durante il ritaglio
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleImageTap(_:)))
        imageView.isUserInteractionEnabled = true
        imageView.addGestureRecognizer(tapGesture)
    }
    
    private func setupSegmentedControl() {
        // Crea il segmented control
        editModeSegmentedControl = UISegmentedControl(items: ["Ritaglia", "Filtri", "Strumenti"])
        editModeSegmentedControl.selectedSegmentIndex = currentEditMode.rawValue
        editModeSegmentedControl.backgroundColor = MOYAColors.texture
        editModeSegmentedControl.selectedSegmentTintColor = MOYAColors.uiElements
        editModeSegmentedControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        editModeSegmentedControl.setTitleTextAttributes([.foregroundColor: MOYAColors.uiElements], for: .normal)
        editModeSegmentedControl.addTarget(self, action: #selector(editModeChanged(_:)), for: .valueChanged)
        editModeSegmentedControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(editModeSegmentedControl)
        
        // Posiziona il segmented control
        NSLayoutConstraint.activate([
            editModeSegmentedControl.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10),
            editModeSegmentedControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            editModeSegmentedControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40),
            editModeSegmentedControl.heightAnchor.constraint(equalToConstant: 40)
        ])
    }
    
    private func setupButtons() {
        // Configura il pulsante Annulla
        cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla", for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        cancelButton.setTitleColor(MOYAColors.uiElements, for: .normal)
        cancelButton.backgroundColor = MOYAColors.texture
        cancelButton.layer.cornerRadius = 10
        cancelButton.addTarget(self, action: #selector(cancelButtonTapped), for: .touchUpInside)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cancelButton)
        
        // Configura il pulsante Applica
        applyButton = UIButton(type: .system)
        applyButton.setTitle("Applica", for: .normal)
        applyButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        applyButton.setTitleColor(.white, for: .normal)
        applyButton.backgroundColor = MOYAColors.uiElements
        applyButton.layer.cornerRadius = 10
        applyButton.addTarget(self, action: #selector(applyButtonTapped), for: .touchUpInside)
        applyButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(applyButton)
        
        // Posiziona i pulsanti
        NSLayoutConstraint.activate([
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            cancelButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            cancelButton.widthAnchor.constraint(equalToConstant: 100),
            cancelButton.heightAnchor.constraint(equalToConstant: 44),
            
            applyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            applyButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            applyButton.widthAnchor.constraint(equalToConstant: 100),
            applyButton.heightAnchor.constraint(equalToConstant: 44)
        ])
    }
    
    // Nuovo metodo per configurare il pulsante di ripristino
    private func setupResetButton() {
        resetButton = UIButton(type: .system)
        resetButton.setImage(UIImage(systemName: "arrow.counterclockwise"), for: .normal)
        resetButton.tintColor = MOYAColors.uiElements
        resetButton.backgroundColor = MOYAColors.texture
        resetButton.layer.cornerRadius = 20
        resetButton.translatesAutoresizingMaskIntoConstraints = false
        resetButton.addTarget(self, action: #selector(resetButtonTapped), for: .touchUpInside)
        view.addSubview(resetButton)
        
        NSLayoutConstraint.activate([
            resetButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 15),
            resetButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            resetButton.widthAnchor.constraint(equalToConstant: 40),
            resetButton.heightAnchor.constraint(equalToConstant: 40)
        ])
    }
    
    // Nuovo metodo per configurare la barra inferiore delle modalità di editing
    private func setupEditModesBar() {
        let editModesView = EditModesBarView(
            selectedMode: Binding<EditMode>(
                get: { self.currentEditMode },
                set: { self.currentEditMode = $0; self.updateUIForCurrentMode() }
            )
        )
        
        let hostingController = UIHostingController(rootView: editModesView)
        editModesBarController = hostingController
        
        hostingController.view.backgroundColor = .clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: cancelButton.topAnchor, constant: -20),
            hostingController.view.heightAnchor.constraint(equalToConstant: 60)
        ])
    }
    
    // MARK: - Edit Mode Management
    
    @objc private func editModeChanged(_ sender: UISegmentedControl) {
        guard let newMode = EditMode(rawValue: sender.selectedSegmentIndex) else { return }
        currentEditMode = newMode
        updateUIForCurrentMode()
    }
    
    private func updateUIForCurrentMode() {
        // Nascondi tutti i controlli specifici
        filtersBarController?.view.isHidden = true
        toolsBarController?.view.isHidden = true
        hideCropControls()
        
        // Aggiorna l'aspetto della barra inferiore per evidenziare la modalità corrente
        // (implementato tramite binding nella UI SwiftUI)
        
        // Mostra i controlli appropriati per la modalità corrente
        switch currentEditMode {
        case .crop:
            showCropControls()
        case .filters:
            filtersBarController?.view.isHidden = false
        case .tools:
            toolsBarController?.view.isHidden = false
        }
    }
    
    // MARK: - Crop Mode
    
    // Aggiungiamo la struttura AspectRatio per gestire i rapporti di aspetto del ritaglio
    enum AspectRatio: String, CaseIterable, Identifiable {
        case free = "Libero"
        case square = "1:1"
        case portrait = "4:5"
        case landscape = "5:4"
        case standard = "4:3"
        case widescreen = "16:9"
        
        var id: String { self.rawValue }
        
        // Icona per ciascun rapporto di aspetto
        var iconName: String {
            switch self {
            case .free: return "crop"
            case .square: return "square"
            case .portrait: return "rectangle.portrait"
            case .landscape: return "rectangle"
            case .standard: return "rectangle.compress.vertical"
            case .widescreen: return "rectangle.arrowtriangle.2.outward"
            }
        }
        
        // Restituisce il valore numerico del rapporto di aspetto
        var ratio: CGFloat? {
            switch self {
            case .free: return nil
            case .square: return 1.0
            case .portrait: return 4.0/5.0
            case .landscape: return 5.0/4.0
            case .standard: return 4.0/3.0
            case .widescreen: return 16.0/9.0
            }
        }
    }
    
    // Aggiungiamo le proprietà per il ritaglio
    private var currentAspectRatio: AspectRatio = .free
    private var cropAngle: CGFloat = 0.0
    
    // Proprietà aggiuntive per il ritaglio
    private var cropStartPoint: CGPoint?
    private var initialCropFrame: CGRect?
    private var cropEdgeInsets = UIEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
    private var isResizingCrop = false
    private var resizeDirection: ResizeDirection = .none

    // Enum per la direzione di ridimensionamento
    enum ResizeDirection {
        case none, topLeft, topRight, bottomLeft, bottomRight, top, left, bottom, right
    }

    private func setupCropControls() {
        // Crea un overlay per il ritaglio
        cropOverlayView = UIView(frame: imageView.bounds)
        cropOverlayView?.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        cropOverlayView?.isUserInteractionEnabled = true
        cropOverlayView?.isHidden = true
        
        // Aggiungi la vista di ritaglio sopra l'immagine
        if let cropOverlay = cropOverlayView {
            imageView.addSubview(cropOverlay)
        }
        
        // Vista per la griglia di ritaglio
        let initialCropSize = CGSize(width: imageView.bounds.width * 0.8, height: imageView.bounds.height * 0.8)
        let initialCropOrigin = CGPoint(
            x: (imageView.bounds.width - initialCropSize.width) / 2,
            y: (imageView.bounds.height - initialCropSize.height) / 2
        )
        cropGridView = UIView(frame: CGRect(origin: initialCropOrigin, size: initialCropSize))
        cropGridView?.layer.borderColor = UIColor.white.cgColor
        cropGridView?.layer.borderWidth = 1.0
        cropGridView?.backgroundColor = .clear
        cropGridView?.isHidden = true
        
        // Aggiungi la griglia all'overlay
        if let gridView = cropGridView, let overlayView = cropOverlayView {
            overlayView.addSubview(gridView)
            
            // Aggiungi una maschera per l'overlay che mostri l'area di ritaglio
            setupCropOverlayMask()
        }
        
        // Aggiungi le linee della griglia 3x3 (regola dei terzi)
        setupCropGridLines()
        
        // Aggiungi i controlli di ridimensionamento agli angoli
        setupCropResizeControls()
        
        // Aggiungi i gesti per il ritaglio
        setupCropGestures()
        
        // Imposta la barra delle opzioni di ritaglio
        setupCropOptionsBar()
    }

    private func setupCropOverlayMask() {
        guard let cropOverlayView = cropOverlayView, let cropGridView = cropGridView else { return }
        
        // Crea una funzione per aggiornare la maschera
        updateCropOverlayMask()
    }

    private func updateCropOverlayMask() {
        guard let cropOverlayView = cropOverlayView, let cropGridView = cropGridView else { return }
        
        let path = UIBezierPath(rect: cropOverlayView.bounds)
        let cropRect = cropGridView.frame
        let transparentPath = UIBezierPath(rect: cropRect)
        path.append(transparentPath)
        path.usesEvenOddFillRule = true
        
        let maskLayer = CAShapeLayer()
        maskLayer.path = path.cgPath
        maskLayer.fillRule = .evenOdd
        maskLayer.fillColor = UIColor.black.withAlphaComponent(0.5).cgColor
        
        // Rimuovi tutti i layer precedenti
        cropOverlayView.layer.sublayers?.removeAll(where: { $0 is CAShapeLayer })
        cropOverlayView.layer.addSublayer(maskLayer)
    }

    // Aggiungi controlli di ridimensionamento agli angoli
    private func setupCropResizeControls() {
        guard let cropGridView = cropGridView else { return }
        
        // Rimuovi eventuali controlli esistenti
        for view in cropGridView.subviews where view.tag >= 100 && view.tag <= 108 {
            view.removeFromSuperview()
        }
        
        // Dimensione del controllo di ridimensionamento
        let controlSize: CGFloat = 20
        
        // Posizioni dei controlli (TL, TR, BL, BR, T, L, B, R)
        let positions = [
            CGPoint(x: 0, y: 0), // Top-Left
            CGPoint(x: cropGridView.bounds.width, y: 0), // Top-Right
            CGPoint(x: 0, y: cropGridView.bounds.height), // Bottom-Left
            CGPoint(x: cropGridView.bounds.width, y: cropGridView.bounds.height), // Bottom-Right
            CGPoint(x: cropGridView.bounds.width/2, y: 0), // Top
            CGPoint(x: 0, y: cropGridView.bounds.height/2), // Left
            CGPoint(x: cropGridView.bounds.width/2, y: cropGridView.bounds.height), // Bottom
            CGPoint(x: cropGridView.bounds.width, y: cropGridView.bounds.height/2) // Right
        ]
        
        // Crea controlli di ridimensionamento agli angoli e bordi
        for (index, position) in positions.enumerated() {
            let resizeControl = UIView(frame: CGRect(
                x: position.x - controlSize/2,
                y: position.y - controlSize/2,
                width: controlSize,
                height: controlSize
            ))
            resizeControl.backgroundColor = .clear
            resizeControl.tag = 100 + index // Tag per identificare ogni controllo
            
            // Aggiungi un indicatore visivo
            let indicator = UIView(frame: CGRect(x: 4, y: 4, width: 12, height: 12))
            indicator.backgroundColor = .white
            indicator.layer.cornerRadius = 6
            indicator.layer.masksToBounds = true
            resizeControl.addSubview(indicator)
            
            cropGridView.addSubview(resizeControl)
        }
    }

    private func setupCropGestures() {
        guard let cropGridView = cropGridView else { return }
        
        // Rimuovi i gesture recognizer esistenti
        cropGridView.gestureRecognizers?.forEach { cropGridView.removeGestureRecognizer($0) }
        
        // Gesture per spostare il riquadro di ritaglio
        let panGesture = UIPanGestureRecognizer(target: self, action: #selector(handleCropPan(_:)))
        cropGridView.addGestureRecognizer(panGesture)
        
        // Gesture per ridimensionare dagli angoli
        for i in 0..<8 {
            if let resizeControl = cropGridView.viewWithTag(100 + i) {
                let resizePan = UIPanGestureRecognizer(target: self, action: #selector(handleResizePan(_:)))
                resizeControl.addGestureRecognizer(resizePan)
                resizeControl.isUserInteractionEnabled = true
            }
        }
    }

    @objc private func handleCropPan(_ gesture: UIPanGestureRecognizer) {
        guard let gridView = cropGridView, let overlayView = cropOverlayView else { return }
        
        switch gesture.state {
        case .began:
            cropStartPoint = gridView.center
        
        case .changed:
            guard let startPoint = cropStartPoint else { return }
            
            let translation = gesture.translation(in: overlayView)
            
            // Calcola la nuova posizione
            var newCenter = CGPoint(
                x: startPoint.x + translation.x,
                y: startPoint.y + translation.y
            )
            
            // Limita il ritaglio all'interno dell'immagine
            let halfWidth = gridView.bounds.width / 2
            let halfHeight = gridView.bounds.height / 2
            
            newCenter.x = max(halfWidth, min(newCenter.x, overlayView.bounds.width - halfWidth))
            newCenter.y = max(halfHeight, min(newCenter.y, overlayView.bounds.height - halfHeight))
            
            gridView.center = newCenter
            
            // Aggiorna la maschera dell'overlay
            updateCropOverlayMask()
            
        case .ended, .cancelled:
            cropStartPoint = nil
            
            // Fornisci feedback aptico
            let feedbackGenerator = UIImpactFeedbackGenerator(style: .light)
            feedbackGenerator.impactOccurred()
            
        default:
            break
        }
    }

    @objc private func handleResizePan(_ gesture: UIPanGestureRecognizer) {
        guard let resizeControl = gesture.view,
              let gridView = resizeControl.superview,
              let overlayView = gridView.superview else { return }
        
        let resizeControlTag = resizeControl.tag - 100
        
        switch gesture.state {
        case .began:
            initialCropFrame = gridView.frame
            
            // Determina la direzione di ridimensionamento in base al tag
            switch resizeControlTag {
            case 0: resizeDirection = .topLeft
            case 1: resizeDirection = .topRight
            case 2: resizeDirection = .bottomLeft
            case 3: resizeDirection = .bottomRight
            case 4: resizeDirection = .top
            case 5: resizeDirection = .left
            case 6: resizeDirection = .bottom
            case 7: resizeDirection = .right
            default: resizeDirection = .none
            }
            
            isResizingCrop = true
            
        case .changed:
            guard let initialFrame = initialCropFrame, isResizingCrop else { return }
            
            let translation = gesture.translation(in: overlayView)
            
            var newFrame = initialFrame
            
            // Applica il ridimensionamento in base alla direzione
            switch resizeDirection {
            case .topLeft:
                newFrame.origin.x += translation.x
                newFrame.origin.y += translation.y
                newFrame.size.width -= translation.x
                newFrame.size.height -= translation.y
                
            case .topRight:
                newFrame.origin.y += translation.y
                newFrame.size.width += translation.x
                newFrame.size.height -= translation.y
                
            case .bottomLeft:
                newFrame.origin.x += translation.x
                newFrame.size.width -= translation.x
                newFrame.size.height += translation.y
                
            case .bottomRight:
                newFrame.size.width += translation.x
                newFrame.size.height += translation.y
                
            case .top:
                newFrame.origin.y += translation.y
                newFrame.size.height -= translation.y
                
            case .left:
                newFrame.origin.x += translation.x
                newFrame.size.width -= translation.x
                
            case .bottom:
                newFrame.size.height += translation.y
                
            case .right:
                newFrame.size.width += translation.x
                
            case .none:
                break
            }
            
            // Assicurati che il frame rispetti le dimensioni minime
            let minSize: CGFloat = 60
            if newFrame.size.width >= minSize && newFrame.size.height >= minSize {
                // Assicurati che il ritaglio rimanga all'interno dell'immagine
                let imageFrame = overlayView.bounds
                
                if newFrame.minX < 0 {
                    newFrame.origin.x = 0
                    newFrame.size.width = initialFrame.maxX
                }
                if newFrame.minY < 0 {
                    newFrame.origin.y = 0
                    newFrame.size.height = initialFrame.maxY
                }
                if newFrame.maxX > imageFrame.width {
                    newFrame.size.width = imageFrame.width - newFrame.minX
                }
                if newFrame.maxY > imageFrame.height {
                    newFrame.size.height = imageFrame.height - newFrame.minY
                }
                
                // Se è stato impostato un rapporto di aspetto specifico, mantienilo
                if currentAspectRatio != .free, let ratio = currentAspectRatio.ratio {
                    // Calcola le nuove dimensioni rispettando il rapporto
                    let newWidth: CGFloat
                    let newHeight: CGFloat
                    
                    switch resizeDirection {
                    case .topLeft, .bottomLeft, .left:
                        // Se stiamo trascinando da sinistra, calcola l'altezza basata sulla larghezza
                        newWidth = newFrame.width
                        newHeight = newWidth / ratio
                        
                        // Aggiorna il frame
                        if resizeDirection == .topLeft {
                            newFrame.origin.y = initialFrame.maxY - newHeight
                        } else if resizeDirection == .left {
                            let centerY = initialFrame.midY
                            newFrame.origin.y = centerY - newHeight / 2
                        }
                        newFrame.size.height = newHeight
                        
                    case .topRight, .bottomRight, .right:
                        // Se stiamo trascinando da destra, calcola l'altezza basata sulla larghezza
                        newWidth = newFrame.width
                        newHeight = newWidth / ratio
                        
                        // Aggiorna il frame
                        if resizeDirection == .topRight {
                            newFrame.origin.y = initialFrame.maxY - newHeight
                        } else if resizeDirection == .right {
                            let centerY = initialFrame.midY
                            newFrame.origin.y = centerY - newHeight / 2
                        }
                        newFrame.size.height = newHeight
                        
                    case .top, .bottom:
                        // Se stiamo trascinando dall'alto o dal basso, calcola la larghezza basata sull'altezza
                        newHeight = newFrame.height
                        newWidth = newHeight * ratio
                        
                        // Centra orizzontalmente
                        let centerX = initialFrame.midX
                        newFrame.origin.x = centerX - newWidth / 2
                        newFrame.size.width = newWidth
                        
                    default:
                        break
                    }
                }
                
                gridView.frame = newFrame
                
                // Aggiorna la posizione dei controlli di ridimensionamento
                updateResizeControlsPosition()
                
                // Aggiorna la maschera dell'overlay
                updateCropOverlayMask()
                
                // Aggiorna le linee della griglia
                setupCropGridLines()
            }
            
        case .ended, .cancelled:
            isResizingCrop = false
            initialCropFrame = nil
            resizeDirection = .none
            
            // Fornisci feedback aptico
            let feedbackGenerator = UIImpactFeedbackGenerator(style: .light)
            feedbackGenerator.impactOccurred()
            
        default:
            break
        }
    }

    private func updateResizeControlsPosition() {
        guard let cropGridView = cropGridView else { return }
        
        let controlSize: CGFloat = 20
        
        // Posizioni dei controlli (TL, TR, BL, BR, T, L, B, R)
        let positions = [
            CGPoint(x: 0, y: 0), // Top-Left
            CGPoint(x: cropGridView.bounds.width, y: 0), // Top-Right
            CGPoint(x: 0, y: cropGridView.bounds.height), // Bottom-Left
            CGPoint(x: cropGridView.bounds.width, y: cropGridView.bounds.height), // Bottom-Right
            CGPoint(x: cropGridView.bounds.width/2, y: 0), // Top
            CGPoint(x: 0, y: cropGridView.bounds.height/2), // Left
            CGPoint(x: cropGridView.bounds.width/2, y: cropGridView.bounds.height), // Bottom
            CGPoint(x: cropGridView.bounds.width, y: cropGridView.bounds.height/2) // Right
        ]
        
        // Aggiorna la posizione di ogni controllo
        for (index, position) in positions.enumerated() {
            if let control = cropGridView.viewWithTag(100 + index) {
                control.center = position
            }
        }
    }

    private func showCropControls() {
        if cropOverlayView == nil {
            setupCropControls()
        }
        
        cropOverlayView?.isHidden = false
        cropGridView?.isHidden = false
        cropOptionsBarController?.view.isHidden = false
        isCropping = true
        
        // Aggiorna le dimensioni della griglia in base al rapporto di aspetto selezionato
        updateCropGridForAspectRatio()
    }
    
    private func hideCropControls() {
        cropOverlayView?.isHidden = true
        cropGridView?.isHidden = true
        cropOptionsBarController?.view.isHidden = true
        isCropping = false
    }
    
    // Imposta il rapporto di aspetto e aggiorna la griglia
    private func setAspectRatio(_ ratio: AspectRatio) {
        currentAspectRatio = ratio
        updateCropGridForAspectRatio()
    }
    
    // Aggiorna la griglia di ritaglio in base al rapporto di aspetto selezionato
    private func updateCropGridForAspectRatio() {
        guard let gridView = cropGridView, let overlayView = cropOverlayView else { return }
        
        // Ottieni le dimensioni dell'immagine visualizzata
        let imageFrame = imageView.bounds
        let imageSize = imageFrame.size
        
        // Calcola le dimensioni della griglia in base al rapporto di aspetto
        var gridSize = CGSize(width: imageSize.width * 0.8, height: imageSize.height * 0.8)
        
        if let ratio = currentAspectRatio.ratio {
            // Se è specificato un rapporto, adatta la larghezza o altezza
            if ratio > 1.0 { // Più largo che alto
                gridSize.height = gridSize.width / ratio
            } else { // Più alto che largo o quadrato
                gridSize.width = gridSize.height * ratio
            }
        }
        
        // Assicurati che la griglia resti all'interno dell'immagine
        gridSize.width = min(gridSize.width, imageSize.width * 0.95)
        gridSize.height = min(gridSize.height, imageSize.height * 0.95)
        
        // Centra la griglia sull'immagine
        let gridOrigin = CGPoint(
            x: (imageSize.width - gridSize.width) / 2,
            y: (imageSize.height - gridSize.height) / 2
        )
        
        // Aggiorna il frame della griglia
        gridView.frame = CGRect(origin: gridOrigin, size: gridSize)
        
        // Aggiorna le linee della griglia
        setupCropGridLines()
    }
    
    // Ruota l'immagine di 90 gradi in senso orario
    private func rotateCropImage() {
        // Creiamo un'animazione quando ruotiamo
        UIView.animate(withDuration: 0.3, animations: {
            self.cropAngle += .pi/2
            self.imageView.transform = self.imageView.transform.rotated(by: .pi/2)
        }, completion: { _ in
            // Aggiorna l'immagine attuale con quella ruotata
            let rotatedImage = self.rotateImage(self.currentImage, byDegrees: 90)
            self.currentImage = rotatedImage
            self.imageView.transform = .identity
            self.imageView.image = rotatedImage
            
            // Riapplica tutti i filtri e le modifiche sull'immagine ruotata
            self.applyAllAdjustments()
        })
    }
    
    // Capovolge l'immagine orizzontalmente
    private func flipImageHorizontally() {
        UIView.animate(withDuration: 0.3, animations: {
            self.imageView.transform = self.imageView.transform.scaledBy(x: -1, y: 1)
        }, completion: { _ in
            // Aggiorna l'immagine attuale con quella capovolta
            let flippedImage = self.flipImage(self.currentImage, horizontal: true)
            self.currentImage = flippedImage
            self.imageView.transform = .identity
            self.imageView.image = flippedImage
            
            // Riapplica tutti i filtri e le modifiche sull'immagine capovolta
            self.applyAllAdjustments()
        })
    }
    
    // Capovolge l'immagine verticalmente
    private func flipImageVertically() {
        UIView.animate(withDuration: 0.3, animations: {
            self.imageView.transform = self.imageView.transform.scaledBy(x: 1, y: -1)
        }, completion: { _ in
            // Aggiorna l'immagine attuale con quella capovolta
            let flippedImage = self.flipImage(self.currentImage, horizontal: false)
            self.currentImage = flippedImage
            self.imageView.transform = .identity
            self.imageView.image = flippedImage
            
            // Riapplica tutti i filtri e le modifiche sull'immagine capovolta
            self.applyAllAdjustments()
        })
    }
    
    // Helper: Ruota un'immagine di un certo angolo in gradi
    private func rotateImage(_ image: UIImage, byDegrees degrees: CGFloat) -> UIImage {
        let radians = degrees * .pi / 180.0
        let rotationTransform = CGAffineTransform(rotationAngle: radians)
        
        let rotatedSize = CGRect(origin: .zero, size: image.size)
            .applying(rotationTransform)
            .integral.size
        
        UIGraphicsBeginImageContextWithOptions(rotatedSize, false, image.scale)
        if let context = UIGraphicsGetCurrentContext() {
            context.translateBy(x: rotatedSize.width / 2, y: rotatedSize.height / 2)
            context.rotate(by: radians)
            context.scaleBy(x: 1.0, y: -1.0)
            
            let origin = CGPoint(x: -image.size.width / 2, y: -image.size.height / 2)
            let rect = CGRect(origin: origin, size: image.size)
            
            if let cgImage = image.cgImage {
                context.draw(cgImage, in: rect)
            }
        }
        
        let rotatedImage = UIGraphicsGetImageFromCurrentImageContext() ?? image
        UIGraphicsEndImageContext()
        
        return rotatedImage
    }
    
    // Helper: Capovolge un'immagine orizzontalmente o verticalmente
    private func flipImage(_ image: UIImage, horizontal: Bool) -> UIImage {
        UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
        
        let context = UIGraphicsGetCurrentContext()!
        context.translateBy(x: horizontal ? image.size.width : 0, y: horizontal ? 0 : image.size.height)
        context.scaleBy(x: horizontal ? -1 : 1, y: horizontal ? 1 : -1)
        
        if let cgImage = image.cgImage {
            context.draw(cgImage, in: CGRect(origin: .zero, size: image.size))
        }
        
        let flippedImage = UIGraphicsGetImageFromCurrentImageContext() ?? image
        UIGraphicsEndImageContext()
        
        return flippedImage
    }
    
    @objc private func applyCrop() {
        guard let gridView = cropGridView, isCropping else { return }
        
        // Feedback aptico
        let feedbackGenerator = UIImpactFeedbackGenerator(style: .medium)
        feedbackGenerator.impactOccurred()
        
        // Converti le coordinate della griglia nel sistema di coordinate dell'immagine
        let imageViewRect = imageView.bounds
        let gridRect = gridView.frame
        
        // Calcola il rapporto tra la dimensione dell'immagine visualizzata e quella reale
        let scaleX = currentImage.size.width / imageViewRect.width
        let scaleY = currentImage.size.height / imageViewRect.height
        
        // Calcola il rettangolo di ritaglio nelle coordinate dell'immagine reale
        let cropX = gridRect.origin.x * scaleX
        let cropY = gridRect.origin.y * scaleY
        let cropWidth = gridRect.size.width * scaleX
        let cropHeight = gridRect.size.height * scaleY
        
        let cropRect = CGRect(x: cropX, y: cropY, width: cropWidth, height: cropHeight)
        
        // Esegui il ritaglio dell'immagine
        if let cgImage = currentImage.cgImage,
           let croppedCGImage = cgImage.cropping(to: cropRect) {
            
            // Crea una nuova immagine ritagliata
            let croppedImage = UIImage(cgImage: croppedCGImage, scale: currentImage.scale, orientation: .up)
            
            // Aggiorna l'immagine corrente
            currentImage = croppedImage
            imageView.image = croppedImage
            
            // Pre-cache l'immagine ritagliata per le modifiche future
            if let cgImage = croppedImage.cgImage {
                baseImageForAdjustment = CIImage(cgImage: cgImage)
            }
            
            // Nascondi i controlli di ritaglio
            hideCropControls()
            
            // Mostra il dialogo di decisione post-modifica
            showPostEditOptions()
            
            // Mostra un toast di successo
            showToast(message: "Ritaglio applicato")
        }
    }

    private func showToast(message: String) {
        let toastLabel = UILabel()
        toastLabel.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        toastLabel.textColor = UIColor.white
        toastLabel.textAlignment = .center
        toastLabel.font = UIFont.systemFont(ofSize: 16)
        toastLabel.text = message
        toastLabel.alpha = 0.0
        toastLabel.layer.cornerRadius = 10
        toastLabel.clipsToBounds = true
        
        let toastWidth: CGFloat = 200
        let toastHeight: CGFloat = 40
        let toastX = (view.frame.size.width - toastWidth) / 2
        let toastY = view.frame.size.height - 150
        
        toastLabel.frame = CGRect(x: toastX, y: toastY, width: toastWidth, height: toastHeight)
        view.addSubview(toastLabel)
        
        UIView.animate(withDuration: 0.5, delay: 0.0, options: .curveEaseOut, animations: {
            toastLabel.alpha = 1.0
        }, completion: { _ in
            UIView.animate(withDuration: 0.5, delay: 1.0, options: .curveEaseIn, animations: {
                toastLabel.alpha = 0.0
            }, completion: { _ in
                toastLabel.removeFromSuperview()
            })
        })
    }

    // Aggiunge le linee della griglia per la regola dei terzi
    private func setupCropGridLines() {
        guard let gridView = cropGridView else { return }
        
        // Rimuovi eventuali linee esistenti
        gridView.subviews.forEach { 
            if $0.tag >= 200 && $0.tag <= 205 {
                $0.removeFromSuperview()
            }
        }
        
        // Crea linee orizzontali (regola dei terzi)
        for i in 1...2 {
            let lineView = UIView()
            lineView.backgroundColor = UIColor.white.withAlphaComponent(0.7)
            lineView.tag = 200 + i
            lineView.translatesAutoresizingMaskIntoConstraints = false
            gridView.addSubview(lineView)
            
            let yPosition = gridView.bounds.height / 3.0 * CGFloat(i)
            
            NSLayoutConstraint.activate([
                lineView.leadingAnchor.constraint(equalTo: gridView.leadingAnchor),
                lineView.trailingAnchor.constraint(equalTo: gridView.trailingAnchor),
                lineView.centerYAnchor.constraint(equalTo: gridView.topAnchor, constant: yPosition),
                lineView.heightAnchor.constraint(equalToConstant: 0.5)
            ])
        }
        
        // Crea linee verticali (regola dei terzi)
        for i in 1...2 {
            let lineView = UIView()
            lineView.backgroundColor = UIColor.white.withAlphaComponent(0.7)
            lineView.tag = 203 + i
            lineView.translatesAutoresizingMaskIntoConstraints = false
            gridView.addSubview(lineView)
            
            let xPosition = gridView.bounds.width / 3.0 * CGFloat(i)
            
            NSLayoutConstraint.activate([
                lineView.topAnchor.constraint(equalTo: gridView.topAnchor),
                lineView.bottomAnchor.constraint(equalTo: gridView.bottomAnchor),
                lineView.centerXAnchor.constraint(equalTo: gridView.leadingAnchor, constant: xPosition),
                lineView.widthAnchor.constraint(equalToConstant: 0.5)
            ])
        }
    }

    // Configura la barra delle opzioni di ritaglio
    private func setupCropOptionsBar() {
        // Crea la vista SwiftUI per le opzioni di ritaglio
        let cropOptionsView = CropOptionsBarView(
            selectedRatio: Binding<AspectRatio>(
                get: { self.currentAspectRatio },
                set: { self.setAspectRatio($0) }
            ),
            onRotate: { self.rotateCropImage() },
            onFlipHorizontal: { self.flipImageHorizontally() },
            onFlipVertical: { self.flipImageVertically() },
            onApplyCrop: { self.applyCrop() }
        )
        
        // Crea l'hosting controller
        let hostingController = UIHostingController(rootView: cropOptionsView)
        cropOptionsBarController = hostingController
        
        // Configura l'hosting controller
        hostingController.view.backgroundColor = .clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true // Nascosto inizialmente
        
        // Aggiungi alla gerarchia delle view
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Posiziona la barra delle opzioni
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: cancelButton.topAnchor, constant: -20),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
    }

    // MARK: - Filters Mode
    
    private func setupFiltersBar() {
        // Genera le anteprime dei filtri
        let filterPreviews = generateFilterPreviews()
        
        // Crea la vista SwiftUI per la barra dei filtri
        let filtersBarView = FiltersBarView(
            filters: availableFilters,
            abbreviations: filterAbbreviations,
            filterPreviews: filterPreviews,
            selectedIndex: Binding<Int>(
                get: { self.selectedFilterIndex },
                set: { self.selectedFilterIndex = $0 }
            ),
            onFilterSelected: { [weak self] index in
                self?.applyFilter(at: index)
            }
        )
        
        // Crea l'hosting controller per la vista SwiftUI
        let hostingController = UIHostingController(rootView: filtersBarView)
        filtersBarController = hostingController
        
        // Configura l'hosting controller
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true // Assicurati che sia nascosto inizialmente
        
        // Aggiungi alla gerarchia delle view
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Posiziona la barra dei filtri
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: cancelButton.topAnchor, constant: -20),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
    }
    
    // MARK: - Tools Mode
    
    private func setupToolsBar() {
        // Crea la vista SwiftUI per la barra degli strumenti
        let toolsBarView = ToolsBarView(
            exposureValue: Binding<Float>(
                get: { self.exposureValue },
                set: { self.applyExposureAdjustment($0) }
            ),
            contrastValue: Binding<Float>(
                get: { self.contrastValue },
                set: { self.applyContrastAdjustment($0) }
            ),
            saturationValue: Binding<Float>(
                get: { self.saturationValue },
                set: { self.applySaturationAdjustment($0) }
            ),
            sharpnessValue: Binding<Float>(
                get: { self.sharpnessValue },
                set: { self.applySharpnessAdjustment($0) }
            ),
            grainValue: Binding<Float>(
                get: { self.grainAmountValue },
                set: { self.applyGrainAdjustment($0) }
            ),
            // Passaggio aggiuntivo per fine-drag, quando l'utente rilascia lo slider
            onExposureChanged: { [weak self] value in
                self?.applyAllAdjustments()
            },
            onContrastChanged: { [weak self] value in
                self?.applyAllAdjustments()
            },
            onSaturationChanged: { [weak self] value in
                self?.applyAllAdjustments()
            },
            onSharpnessChanged: { [weak self] value in
                self?.applyAllAdjustments()
            },
            onGrainChanged: { [weak self] value in
                self?.applyAllAdjustments()
            }
        )
        
        // Crea l'hosting controller per la vista SwiftUI
        let hostingController = UIHostingController(rootView: toolsBarView)
        toolsBarController = hostingController
        
        // Configura l'hosting controller
        hostingController.view.backgroundColor = .clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true // Nascosto inizialmente
        
        // Aggiungi alla gerarchia delle view
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Posiziona la barra degli strumenti - altezza ridotta da 180 a 100
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: cancelButton.topAnchor, constant: -20),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100) // Modificato a 100 come la barra dei filtri
        ])
    }
    
    // Aggiorna questi metodi per applicare le modifiche in tempo reale sull'immagine
    // Aggiunto debouncing per evitare che l'immagine "impazzisca"
    private func applyExposureAdjustment(_ value: Float) {
        // Solo se il valore è diverso, per evitare operazioni inutili
        if exposureValue != value {
            exposureValue = value
            debouncedApplyAdjustments()
        }
    }
    
    private func applyContrastAdjustment(_ value: Float) {
        if contrastValue != value {
            contrastValue = value
            debouncedApplyAdjustments()
        }
    }
    
    private func applySaturationAdjustment(_ value: Float) {
        if saturationValue != value {
            saturationValue = value
            debouncedApplyAdjustments()
        }
    }
    
    private func applySharpnessAdjustment(_ value: Float) {
        if sharpnessValue != value {
            sharpnessValue = value
            debouncedApplyAdjustments()
        }
    }
    
    private func applyGrainAdjustment(_ value: Float) {
        if grainAmountValue != value {
            grainAmountValue = value
            debouncedApplyAdjustments()
        }
    }
    
    // Timer per implementare il debouncing delle modifiche
    private var adjustmentTimer: Timer?
    
    // Metodo per applicare le modifiche con debounce
    private func debouncedApplyAdjustments() {
        // Mostra una versione a bassa qualità immediatamente per feedback
        showLowQualityPreview()
        
        // Annulla il timer precedente se esiste
        adjustmentTimer?.invalidate()
        
        // Crea un nuovo timer che applicherà le modifiche dopo un breve ritardo
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in
            self?.applyAllAdjustments()
        }
    }
    
    // Mostra una versione a bassa qualità dell'immagine durante l'editing
    private func showLowQualityPreview() {
        // Skip if we're already processing to avoid overloading
        if isCurrentlyProcessing {
            return
        }
        
        isCurrentlyProcessing = true
        isLowQualityPreviewMode = true
        
        // Process in background with low quality for immediate feedback
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let self = self else { return }
            
            // Use the pre-cached base image
            let inputImage = self.baseImageForAdjustment ?? CIImage(image: self.originalImage)
            
            if let inputImage = inputImage {
                // Apply quick adjustments
                var processedImage = inputImage
                
                // Apply basic adjustments only (minimized for speed)
                if self.exposureValue != 0 {
                    let filter = CIFilter(name: "CIExposureAdjust")
                    filter?.setValue(processedImage, forKey: kCIInputImageKey)
                    filter?.setValue(self.exposureValue, forKey: kCIInputEVKey)
                    if let output = filter?.outputImage {
                        processedImage = output
                    }
                }
                
                if self.contrastValue != 0 || self.saturationValue != 0 {
                    let filter = CIFilter(name: "CIColorControls")
                    filter?.setValue(processedImage, forKey: kCIInputImageKey)
                    if self.contrastValue != 0 {
                        filter?.setValue(1.0 + self.contrastValue, forKey: kCIInputContrastKey)
                    }
                    if self.saturationValue != 0 {
                        filter?.setValue(1.0 + self.saturationValue, forKey: kCIInputSaturationKey)
                    }
                    if let output = filter?.outputImage {
                        processedImage = output
                    }
                }
                
                // Convert to UIImage with consistent orientation
                let tempContext = CIContext(options: [.priorityRequestLow: true])
                if let cgImage = tempContext.createCGImage(processedImage, from: processedImage.extent) {
                    let previewImage = UIImage(cgImage: cgImage, scale: self.originalImage.scale, orientation: .up)
                    
                    // Update UI on main thread
                    DispatchQueue.main.async {
                        self.imageView.image = previewImage
                        self.isCurrentlyProcessing = false
                    }
                } else {
                    self.isCurrentlyProcessing = false
                }
            } else {
                self.isCurrentlyProcessing = false
            }
        }
    }
    
    // Add the missing applyAllAdjustments method with improved stability
    private func applyAllAdjustments() {
        // Flag that we want high quality now
        isLowQualityPreviewMode = false
        
        // Cancel any in-progress fast adjustments
        isCurrentlyProcessing = true
        
        // Process high-quality adjustment in background
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            // Start with the original image - always using the same base
            let baseImage = self.originalImage
            
            // Debug output
            self.checkImageOrientation(baseImage, message: "Original image before adjustments")
            
            // Apply adjustments with original orientation preserved
            if let adjustedImage = self.applyManualAdjustments(to: baseImage) {
                // Debug output
                self.checkImageOrientation(adjustedImage, message: "After applying adjustments")
                
                // Update UI on main thread
                DispatchQueue.main.async {
                    self.currentImage = adjustedImage
                    
                    // Use a transition to smooth the update
                    UIView.transition(with: self.imageView,
                                     duration: 0.2,
                                     options: .transitionCrossDissolve,
                                     animations: { self.imageView.image = adjustedImage },
                                     completion: nil)
                    
                    self.isCurrentlyProcessing = false
                    
                    // Debug output
                    self.checkImageOrientation(self.imageView.image!, message: "Image in UIImageView")
                }
            } else {
                self.isCurrentlyProcessing = false
            }
        }
    }
    
    // New faster adjustment method for slider movement
    private func applyFastAdjustment() {
        // Skip if we're already processing to avoid overloading
        if isCurrentlyProcessing {
            return
        }
        
        isCurrentlyProcessing = true
        
        // Process adjustments in background with maximum priority
        processingQueue.async { [weak self] in
            guard let self = self else {
                self?.isCurrentlyProcessing = false
                return
            }
            
            // Use extremely downsized image for slider movement
            let thumbnail = self.createThumbnail(from: self.originalImage, size: self.thumbnailSize)
            
            // Apply adjustments to thumbnail
            if let adjustedImage = self.applyFastManualAdjustments(to: thumbnail, skipExpensiveEffects: true) {
                // Update UI immediately
                DispatchQueue.main.async {
                    self.imageView.image = adjustedImage
                    self.isCurrentlyProcessing = false
                }
            } else {
                self.isCurrentlyProcessing = false
            }
        }
    }
    
    // Helper method to create a properly oriented thumbnail
    private func createThumbnail(from image: UIImage, size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            // Draw the image respecting its orientation
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
    
    // Fast manual adjustments with options to skip expensive operations
    private func applyFastManualAdjustments(to image: UIImage, skipExpensiveEffects: Bool) -> UIImage? {
        // Create a new CIImage ensuring we handle orientation correctly
        var ciImage: CIImage?
        if let cgImage = image.cgImage {
            ciImage = CIImage(cgImage: cgImage)
            
            // Explicitly set the image extent to match the original image dimensions
            // This prevents aspect ratio distortion
            if let currentCIImage = ciImage {
                let originalSize = image.size
                let newExtent = CGRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height)
                ciImage = currentCIImage.cropped(to: newExtent)
            }
        } else {
            // Fallback - try creating directly, but be aware it might not handle orientation
            ciImage = CIImage(image: image)
        }
        
        guard let outputImage = ciImage else { return nil }
        
        var processedImage = outputImage
        
        // Simplified adjustments for speed
        let contextOptions: [CIContextOption: Any] = [.priorityRequestLow: true]
        let tempContext = CIContext(options: contextOptions)
        
        // Apply basic adjustments
        if exposureValue != 0 {
            let filter = CIFilter(name: "CIExposureAdjust")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            filter?.setValue(exposureValue, forKey: kCIInputEVKey)
            if let output = filter?.outputImage {
                processedImage = output
            }
        }
        
        if contrastValue != 0 || saturationValue != 0 {
            let filter = CIFilter(name: "CIColorControls")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            if contrastValue != 0 {
                filter?.setValue(1.0 + contrastValue, forKey: kCIInputContrastKey)
            }
            if saturationValue != 0 {
                filter?.setValue(1.0 + saturationValue, forKey: kCIInputSaturationKey)
            }
            if let output = filter?.outputImage {
                processedImage = output
            }
        }
        
        // Skip expensive effects during fast preview
        if !skipExpensiveEffects {
            if sharpnessValue > 0 {
                let filter = CIFilter(name: "CISharpenLuminance")
                filter?.setValue(processedImage, forKey: kCIInputImageKey)
                filter?.setValue(sharpnessValue * 0.5, forKey: kCIInputSharpnessKey)
                if let output = filter?.outputImage {
                    processedImage = output
                }
            }
            
            if grainAmountValue > 0 {
                processedImage = applyGrain(to: processedImage, amount: Double(grainAmountValue * 10), size: 40, frequency: 50)
            }
        }
        
        // Create the final image with proper size and orientation
        if let cgImage = tempContext.createCGImage(processedImage, from: processedImage.extent) {
            // Use the original image's size and scale when creating the new UIImage
            // This ensures the aspect ratio is preserved
            let finalImage = UIImage(cgImage: cgImage, scale: image.scale, orientation: .up)
            return finalImage
        }
        
        return nil
    }
    
    // Optimize manual adjustments for better performance
    private func applyManualAdjustments(to image: UIImage) -> UIImage? {
        // Usa sempre la stessa immagine base pre-elaborata se disponibile
        var processedImage: CIImage
        if let baseImage = baseImageForAdjustment {
            processedImage = baseImage
        } else {
            // Create a new CIImage ensuring we handle orientation correctly
            guard let cgImage = image.cgImage else { return nil }
            let ciImage = CIImage(cgImage: cgImage)
            
            // Explicitly set the image extent to match the original image dimensions
            let originalSize = image.size
            let newExtent = CGRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height)
            processedImage = ciImage.cropped(to: newExtent)
        }
        
        // Apply all adjustments
        // Exposure
        if exposureValue != 0 {
            let filter = CIFilter(name: "CIExposureAdjust")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            filter?.setValue(exposureValue, forKey: kCIInputEVKey)
            if let output = filter?.outputImage {
                processedImage = output
            }
        }
        
        // Color controls
        if contrastValue != 0 || saturationValue != 0 {
            let filter = CIFilter(name: "CIColorControls")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            if contrastValue != 0 {
                filter?.setValue(1.0 + contrastValue, forKey: kCIInputContrastKey)
            }
            if saturationValue != 0 {
                filter?.setValue(1.0 + saturationValue, forKey: kCIInputSaturationKey)
            }
            if let output = filter?.outputImage {
                processedImage = output
            }
        }
        
        // Sharpness
        if sharpnessValue > 0 {
            let filter = CIFilter(name: "CISharpenLuminance")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            filter?.setValue(sharpnessValue * 0.5, forKey: kCIInputSharpnessKey)
            if let output = filter?.outputImage {
                processedImage = output
            }
        }
        
        // Grain
        if grainAmountValue > 0 {
            processedImage = applyGrain(to: processedImage, amount: Double(grainAmountValue * 10), size: 40, frequency: 50)
        }
        
        // Create the final image with normalized orientation and preserving aspect ratio
        if let cgImage = context.createCGImage(processedImage, from: processedImage.extent) {
            // Use the original image size and scale to preserve aspect ratio
            let originalSize = image.size
            let finalImage = UIImage(cgImage: cgImage, scale: image.scale, orientation: .up)
            
            // Check if the aspect ratio has been accidentally changed
            let finalAspectRatio = finalImage.size.width / finalImage.size.height
            let originalAspectRatio = originalSize.width / originalSize.height
            
            // If aspect ratio is significantly different, fix it using UIGraphics
            if abs(finalAspectRatio - originalAspectRatio) > 0.01 {
                UIGraphicsBeginImageContextWithOptions(originalSize, false, image.scale)
                finalImage.draw(in: CGRect(origin: .zero, size: originalSize))
                let correctedImage = UIGraphicsGetImageFromCurrentImageContext()
                UIGraphicsEndImageContext()
                return correctedImage
            }
            
            return finalImage
        }
        
        return nil
    }
    
    // MARK: - Filter Generation and Application
    
    // Genera le miniature per i filtri
    private func generateFilterPreviews() -> [UIImage] {
        var previews: [UIImage] = []
        
        // Crea una miniatura più piccola dell'immagine originale
        let thumbSize = CGSize(width: 60, height: 60)
        
        // Calcola le dimensioni mantenendo l'aspect ratio
        let imageAspect = originalImage.size.width / originalImage.size.height
        var drawSize: CGSize
        var drawPoint: CGPoint
        
        if imageAspect > 1 { // Immagine più larga che alta
            drawSize = CGSize(width: thumbSize.width, height: thumbSize.width / imageAspect)
            drawPoint = CGPoint(x: 0, y: (thumbSize.height - drawSize.height) / 2)
        } else { // Immagine più alta che larga o quadrata
            drawSize = CGSize(width: thumbSize.height * imageAspect, height: thumbSize.height)
            drawPoint = CGPoint(x: (thumbSize.width - drawSize.width) / 2, y: 0)
        }
        
        // Crea una miniatura originale
        let originalThumbnail = createThumbnailPreserving(from: originalImage, fitSize: thumbSize, drawSize: drawSize, drawPoint: drawPoint)
        previews.append(originalThumbnail)
        
        // Genera un'anteprima per ogni filtro (evita il primo che è "Nessun filtro")
        for (index, filterName) in availableFilters.enumerated() {
            if index == 0 { continue } // Saltiamo "Nessun filtro" perché abbiamo già aggiunto originalThumbnail
            
            if let xmpURL = Bundle.main.url(forResource: filterName, withExtension: "xmp"),
               let edits = parseXMP(from: xmpURL),
               let filteredImage = applyXMPEdits(edits, to: originalImage) {
                
                // Crea una miniatura dal filtro
                let filteredThumbnail = createThumbnailPreserving(from: filteredImage, fitSize: thumbSize, drawSize: drawSize, drawPoint: drawPoint)
                previews.append(filteredThumbnail)
            } else {
                // Se il filtro fallisce, usa la miniatura originale
                previews.append(originalThumbnail)
            }
        }
        
        return previews
    }
    
    // Nuovo metodo per creare miniature che mantengono l'aspect ratio
    private func createThumbnailPreserving(from image: UIImage, fitSize: CGSize, drawSize: CGSize, drawPoint: CGPoint) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: fitSize)
        return renderer.image { ctx in
            // Riempimento sfondo con colore di sfondo
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: fitSize))
            
            // Disegna l'immagine mantenendo l'aspect ratio
            image.draw(in: CGRect(origin: drawPoint, size: drawSize))
        }
    }
    
    // Add these new model structures to match CameraViewController
    struct BlackAndWhiteMix {
        var red: Double?
        var orange: Double?
        var yellow: Double?
        var green: Double?
        var aqua: Double?
        var blue: Double?
        var purple: Double?
        var magenta: Double?
    }

    struct LightroomEdit {
        var exposure: Double?
        var contrast: Double?
        var saturation: Double?
        var temperature: Double?
        var tint: Double?
        var vibrance: Double?
        var grainAmount: Double?
        var grainSize: Double?
        var grainFrequency: Double?
        var highlights: Double?
        var shadows: Double?
        var whites: Double?
        var blacks: Double?
        var texture: Double?
        var clarity: Double?
        var dehaze: Double?
        var vignette: Double?
        var parametricShadows: Double?
        var parametricDarks: Double?
        var parametricLights: Double?
        var parametricHighlights: Double?
        var parametricShadowSplit: Double?
        var parametricMidtoneSplit: Double?
        var parametricHighlightSplit: Double?
        var sharpness: Double?
        var sharpenRadius: Double?
        var sharpenDetail: Double?
        var sharpenEdgeMasking: Double?
        var luminanceSmoothing: Double?
        var colorNoiseReduction: Double?
        var colorNoiseReductionDetail: Double?
        var colorNoiseReductionSmoothness: Double?
        var splitToningShadowHue: Double?
        var splitToningShadowSaturation: Double?
        var splitToningHighlightHue: Double?
        var splitToningHighlightSaturation: Double?
        var splitToningBalance: Double?
        var colorGradeMidtoneHue: Double?
        var colorGradeMidtoneSat: Double?
        var colorGradeShadowLum: Double?
        var colorGradeMidtoneLum: Double?
        var colorGradeHighlightLum: Double?
        var colorGradeBlending: Double?
        var colorGradeGlobalHue: Double?
        var colorGradeGlobalSat: Double?
        var colorGradeGlobalLum: Double?
        var shadowTint: Double?
        var redHue: Double?
        var redSaturation: Double?
        var greenHue: Double?
        var greenSaturation: Double?
        var blueHue: Double?
        var blueSaturation: Double?
        var bwMix: BlackAndWhiteMix?
    }

    private func applyFilter(at index: Int) {
        selectedFilterIndex = index
        currentXMP = availableFilters[index]
        
        // Add haptic feedback
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // Show loading indicator
        let activityIndicator = UIActivityIndicatorView(style: .medium)
        activityIndicator.color = MOYAColors.uiElements
        activityIndicator.center = imageView.center
        activityIndicator.startAnimating()
        imageView.addSubview(activityIndicator)
        
        // Background processing
        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let self = self else { return }
            
            // Start with original image
            var newImage: UIImage = self.originalImage
            
            if self.currentXMP == "Nessun filtro" {
                // Use original image if no filter is selected
                newImage = self.originalImage
                
                // Reset processing flag for "No filter"
                self.isLowQualityPreviewMode = false
                self.baseImageForAdjustment = nil
            } else {
                // Try to find and apply XMP filter
                if let xmpURL = Bundle.main.url(forResource: self.currentXMP, withExtension: "xmp") {
                    print("✅ Found XMP file: \(self.currentXMP).xmp")
                    
                    if let edits = self.parseXMP(from: xmpURL) {
                        if let filteredImage = self.applyXMPEdits(edits, to: self.originalImage) {
                            newImage = filteredImage
                            print("✅ Successfully applied filter: \(self.currentXMP)")
                        } else {
                            print("❌ Failed to apply filter: \(self.currentXMP)")
                        }
                    } else {
                        print("❌ Failed to parse XMP file: \(self.currentXMP).xmp")
                    }
                } else {
                    print("❌ XMP file not found: \(self.currentXMP).xmp")
                }
            }
            
            // Apply any manual adjustments
            if let adjustedImage = self.applyManualAdjustments(to: newImage) {
                DispatchQueue.main.async {
                    self.currentImage = adjustedImage
                    self.imageView.image = adjustedImage
                    activityIndicator.stopAnimating()
                    activityIndicator.removeFromSuperview()
                }
            } else {
                DispatchQueue.main.async {
                    self.currentImage = newImage
                    self.imageView.image = newImage
                    activityIndicator.stopAnimating()
                    activityIndicator.removeFromSuperview()
                }
            }
        }
    }

    // Replace the existing parseXMP method with this updated version that matches CameraViewController
    func parseXMP(from url: URL) -> LightroomEdit? {
        do {
            let data = try Data(contentsOf: url)
            guard let xmpString = String(data: data, encoding: .utf8) else {
                print("❌ Impossibile leggere il contenuto del file XMP.")
                return nil
            }

            // Debug log to check XMP content
            print("🔍 Parsing XMP file: \(url.lastPathComponent)")
            
            // Extract values from the XMP string
            let exposure = extractValue(from: xmpString, key: "Exposure2012")
            let contrast = extractValue(from: xmpString, key: "Contrast2012")
            let saturation = extractValue(from: xmpString, key: "Saturation")
            let temperature = extractValue(from: xmpString, key: "Temperature")
            let tint = extractValue(from: xmpString, key: "Tint")
            let vibrance = extractValue(from: xmpString, key: "Vibrance")
            let grainAmount = extractValue(from: xmpString, key: "GrainAmount")
            let grainSize = extractValue(from: xmpString, key: "GrainSize")
            let grainFrequency = extractValue(from: xmpString, key: "GrainFrequency")
            let highlights = extractValue(from: xmpString, key: "Highlights2012")
            let shadows = extractValue(from: xmpString, key: "Shadows2012")
            let whites = extractValue(from: xmpString, key: "Whites2012")
            let blacks = extractValue(from: xmpString, key: "Blacks2012")
            let texture = extractValue(from: xmpString, key: "Texture")
            let clarity = extractValue(from: xmpString, key: "Clarity2012")
            let dehaze = extractValue(from: xmpString, key: "Dehaze")
            let vignette = extractValue(from: xmpString, key: "PostCropVignetteAmount")
            
            // Black-and-white mix details
            let bwRed = extractValue(from: xmpString, key: "GrayMixerRed")
            let bwOrange = extractValue(from: xmpString, key: "GrayMixerOrange")
            let bwYellow = extractValue(from: xmpString, key: "GrayMixerYellow")
            let bwGreen = extractValue(from: xmpString, key: "GrayMixerGreen")
            let bwAqua = extractValue(from: xmpString, key: "GrayMixerAqua")
            let bwBlue = extractValue(from: xmpString, key: "GrayMixerBlue")
            let bwPurple = extractValue(from: xmpString, key: "GrayMixerPurple")
            let bwMagenta = extractValue(from: xmpString, key: "GrayMixerMagenta")

            print("✅ Parsed XMP values - Exposure: \(exposure ?? 0), Contrast: \(contrast ?? 0), GrainAmount: \(grainAmount ?? 0)")

            return LightroomEdit(
                exposure: exposure,
                contrast: contrast,
                saturation: saturation,
                temperature: temperature,
                tint: tint,
                vibrance: vibrance,
                grainAmount: grainAmount,
                grainSize: grainSize,
                grainFrequency: grainFrequency,
                highlights: highlights,
                shadows: shadows,
                whites: whites,
                blacks: blacks,
                texture: texture,
                clarity: clarity,
                dehaze: dehaze,
                vignette: vignette,
                bwMix: BlackAndWhiteMix(
                    red: bwRed,
                    orange: bwOrange,
                    yellow: bwYellow,
                    green: bwGreen,
                    aqua: bwAqua,
                    blue: bwBlue,
                    purple: bwPurple,
                    magenta: bwMagenta
                )
            )
        } catch {
            print("❌ Errore leggendo il file XMP: \(error)")
            return nil
        }
    }

    // Replace the existing applyXMPEdits with this updated version
    func applyXMPEdits(_ edits: LightroomEdit, to image: UIImage) -> UIImage? {
        // Create a new CIImage ensuring we handle orientation correctly
        var ciImage: CIImage?
        if let cgImage = image.cgImage {
            ciImage = CIImage(cgImage: cgImage)
            
            // Explicitly set the image extent to match the original dimensions
            if let currentCIImage = ciImage {
                let originalSize = image.size
                let newExtent = CGRect(x: 0, y: 0, width: originalSize.width, height: originalSize.height)
                ciImage = currentCIImage.cropped(to: newExtent)
            }
        } else {
            ciImage = CIImage(image: image)
        }
        
        guard let outputImage = ciImage else {
            print("❌ Failed to create CIImage from UIImage")
            return nil
        }
        
        var processedImage = outputImage
        
        // Apply exposure
        if let exposure = edits.exposure {
            let filter = CIFilter(name: "CIExposureAdjust")
            filter?.setValue(processedImage, forKey: kCIInputImageKey)
            filter?.setValue(Float(exposure), forKey: kCIInputEVKey)
            if let output = filter?.outputImage {
                processedImage = output
            } else {
                print("⚠️ Failed to apply exposure adjustment")
            }
        }
        
        // Apply contrast and saturation together if needed
        if let contrast = edits.contrast, let saturation = edits.saturation {
            let colorControls = CIFilter(name: "CIColorControls")
            colorControls?.setValue(processedImage, forKey: kCIInputImageKey)
            colorControls?.setValue(Float(contrast / 25 + 1), forKey: kCIInputContrastKey)
            colorControls?.setValue(Float(saturation / 50 + 1), forKey: kCIInputSaturationKey)
            if let output = colorControls?.outputImage {
                processedImage = output
            }
        } else {
            // Apply just contrast if available
            if let contrast = edits.contrast {
                let contrastFilter = CIFilter(name: "CIColorControls")
                contrastFilter?.setValue(processedImage, forKey: kCIInputImageKey)
                contrastFilter?.setValue(Float(contrast / 25 + 1), forKey: kCIInputContrastKey)
                if let output = contrastFilter?.outputImage {
                    processedImage = output
                }
            }
            
            // Apply just saturation if available
            if let saturation = edits.saturation {
                let saturationFilter = CIFilter(name: "CIColorControls")
                saturationFilter?.setValue(processedImage, forKey: kCIInputImageKey)
                saturationFilter?.setValue(Float(saturation / 50 + 1), forKey: kCIInputSaturationKey)
                if let output = saturationFilter?.outputImage {
                    processedImage = output
                }
            }
        }
        
        // Special handling for black and white filters
        if ["Ilford HP5", "Ilford OrthoPlus", "Ilford SFX200"].contains(currentXMP) {
            print("🖤 Applying black and white filter: \(currentXMP)")
            // Force desaturation for black and white effect
            let bwFilter = CIFilter(name: "CIColorControls")
            bwFilter?.setValue(processedImage, forKey: kCIInputImageKey)
            bwFilter?.setValue(0.0, forKey: kCIInputSaturationKey)  // Fully desaturate
            
            if let output = bwFilter?.outputImage {
                processedImage = output
                
                // Apply BW mixer if available and not for special filters
                if currentXMP != "Ilford OrthoPlus" && currentXMP != "Ilford SFX200", 
                   let bwMix = edits.bwMix {
                    
                    let hasMixer = [bwMix.red, bwMix.green, bwMix.blue].contains { ($0 ?? 0) != 0 }
                    if hasMixer {
                        // Use safe values for the B&W mixer
                        func safeBW(_ v: Double?) -> CGFloat {
                            if let v = v, v != 0 { return CGFloat(v) }
                            return 1.0
                        }
                        
                        let r = safeBW(bwMix.red)
                        let g = safeBW(bwMix.green)
                        let b = safeBW(bwMix.blue)
                        
                        let grayMixerFilter = CIFilter(name: "CIColorMatrix")
                        grayMixerFilter?.setValue(outputImage, forKey: kCIInputImageKey)
                        grayMixerFilter?.setValue(CIVector(x: r, y: 0, z: 0, w: 0), forKey: "inputRVector")
                        grayMixerFilter?.setValue(CIVector(x: 0, y: g, z: 0, w: 0), forKey: "inputGVector")
                        grayMixerFilter?.setValue(CIVector(x: 0, y: 0, z: b, w: 0), forKey: "inputBVector")
                        grayMixerFilter?.setValue(CIVector(x: 0, y: 0, z: 0, w: 1), forKey: "inputAVector")
                        
                        if let output = grayMixerFilter?.outputImage {
                            processedImage = output
                        }
                    }
                }
            }
        }
        
        // Apply grain if specified
        if let grainAmount = edits.grainAmount, grainAmount > 0 {
            print("🌟 Applying grain effect: \(grainAmount)")
            let grainSize = edits.grainSize ?? 40
            let grainFrequency = edits.grainFrequency ?? 50
            processedImage = applyGrain(to: processedImage, amount: grainAmount, size: grainSize, frequency: grainFrequency)
        }
        
        // Apply clarity (approximated with UnsharpMask)
        if let clarity = edits.clarity, clarity != 0 {
            let clarityFilter = CIFilter(name: "CIUnsharpMask")
            clarityFilter?.setValue(processedImage, forKey: kCIInputImageKey)
            clarityFilter?.setValue(abs(clarity) / 60.0, forKey: kCIInputIntensityKey)
            clarityFilter?.setValue(2.5, forKey: kCIInputRadiusKey)
            if let output = clarityFilter?.outputImage {
                processedImage = output
            }
        }
        
        // Create the final image preserving original orientation
        if let cgImage = context.createCGImage(processedImage, from: processedImage.extent) {
            // Always use .up orientation since we normalized at the beginning
            let finalImage = UIImage(cgImage: cgImage, scale: image.scale, orientation: .up)
            
            // Check if the aspect ratio is preserved
            let finalAspectRatio = finalImage.size.width / finalImage.size.height
            let originalAspectRatio = image.size.width / image.size.height
            
            // Correct aspect ratio if needed
            if abs(finalAspectRatio - originalAspectRatio) > 0.01 {
                UIGraphicsBeginImageContextWithOptions(image.size, false, image.scale)
                finalImage.draw(in: CGRect(origin: .zero, size: image.size))
                let correctedImage = UIGraphicsGetImageFromCurrentImageContext()
                UIGraphicsEndImageContext()
                return correctedImage
            }
            
            return finalImage
        } else {
            print("❌ Failed to create CGImage from CIImage")
            return nil
        }
    }
    
    // MARK: - Actions
    
    @objc private func cancelButtonTapped() {
        // Chiedi conferma se sono state apportate modifiche all'immagine
        if currentImage != originalImage && (currentXMP != "Nessun filtro" || exposureValue != 0 || contrastValue != 0 || saturationValue != 0 || sharpnessValue != 0 || grainAmountValue != 0) {
            let alert = UIAlertController(
                title: "Annullare le modifiche?",
                message: "Le modifiche apportate all'immagine andranno perse.",
                preferredStyle: .alert
            )
            
            alert.addAction(UIAlertAction(title: "Continua a modificare", style: .cancel))
            alert.addAction(UIAlertAction(title: "Annulla modifiche", style: .destructive) { [weak self] _ in
                self?.dismiss(animated: true)
            })
            
            present(alert, animated: true)
        } else {
            dismiss(animated: true)
        }
    }
    
    @objc private func applyButtonTapped() {
        // Mostra indicatore di caricamento
        let loadingIndicator = showLoadingIndicator()
        
        // Crea una copia dell'immagine per evitare problemi di riferimento
        // L'immagine verrà salvata anche se il controller verrà chiuso
        let finalImage = self.currentImage.copy() as! UIImage
        
        // Esegui il salvataggio in background per evitare blocchi UI
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else {
                DispatchQueue.main.async {
                    loadingIndicator.removeFromSuperview()
                }
                return
            }
            
            // Assicurati che l'immagine sia pronta per il salvataggio
            DispatchQueue.main.async {
                // Rimuovi l'indicatore di caricamento
                loadingIndicator.removeFromSuperview()
                
                // Verifica che il callback esista e chiama esplicitamente il callback di salvataggio
                if let saveCallback = self.onImageEdited {
                    // IMPORTANTE: Qui avviene effettivamente il salvataggio tramite il callback
                    saveCallback(finalImage)
                    
                    // Mostra feedback di successo
                    self.showSaveSuccessToast {
                        // Chiudi la vista solo dopo che il toast è scomparso
                        self.dismiss(animated: true)
                    }
                } else {
                    // Se il callback non esiste, mostra un messaggio di errore
                    self.showErrorAlert(message: "Impossibile salvare le modifiche: callback non impostato.")
                }
            }
        }
    }
    
    // MARK: - UI Feedback Helpers
    
    private func showLoadingIndicator() -> UIView {
        // Crea uno sfondo semitrasparente
        let containerView = UIView(frame: self.view.bounds)
        containerView.backgroundColor = UIColor.black.withAlphaComponent(0.3)
        
        // Crea e configura l'indicatore di caricamento
        let activityIndicator = UIActivityIndicatorView(style: .large)
        activityIndicator.color = .white
        activityIndicator.center = containerView.center
        activityIndicator.startAnimating()
        
        // Aggiungi una label sotto l'indicatore
        let loadingLabel = UILabel()
        loadingLabel.text = "Applicazione filtro..."
        loadingLabel.textColor = .white
        loadingLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        loadingLabel.textAlignment = .center
        loadingLabel.translatesAutoresizingMaskIntoConstraints = false
        
        // Aggiungi gli elementi alla vista container
        containerView.addSubview(activityIndicator)
        containerView.addSubview(loadingLabel)
        
        // Configura i vincoli per la label
        loadingLabel.centerXAnchor.constraint(equalTo: containerView.centerXAnchor).isActive = true
        loadingLabel.topAnchor.constraint(equalTo: activityIndicator.bottomAnchor, constant: 12).isActive = true
        
        // Aggiungi il container alla view principale
        self.view.addSubview(containerView)
        return containerView
    }
    
    private func showSaveSuccessToast(completion: @escaping () -> Void) {
        // Crea il toast container
        let toastContainer = UIView()
        toastContainer.backgroundColor = MOYAColors.uiElements
        toastContainer.alpha = 0
        toastContainer.layer.cornerRadius = 20
        toastContainer.clipsToBounds = true
        toastContainer.translatesAutoresizingMaskIntoConstraints = false
        
        // Aggiungi icona di spunta
        let checkmarkImage = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
        checkmarkImage.tintColor = .white
        checkmarkImage.contentMode = .scaleAspectFit
        checkmarkImage.translatesAutoresizingMaskIntoConstraints = false
        
        // Correzione del messaggio per maggiore chiarezza
        let messageLabel = UILabel()
        messageLabel.text = "Modifiche salvate" // Messagggio più chiaro
        messageLabel.textColor = .white
        messageLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        
        // Aggiungi gli elementi al container
        toastContainer.addSubview(checkmarkImage)
        toastContainer.addSubview(messageLabel)
        
        // Aggiungi il container alla view
        view.addSubview(toastContainer)
        
        // Configura i vincoli
        NSLayoutConstraint.activate([
            toastContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toastContainer.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            toastContainer.widthAnchor.constraint(greaterThanOrEqualToConstant: 220),
            toastContainer.heightAnchor.constraint(equalToConstant: 56),
            
            checkmarkImage.leadingAnchor.constraint(equalTo: toastContainer.leadingAnchor, constant: 16),
            checkmarkImage.centerYAnchor.constraint(equalTo: toastContainer.centerYAnchor),
            checkmarkImage.widthAnchor.constraint(equalToConstant: 24),
            checkmarkImage.heightAnchor.constraint(equalToConstant: 24),
            
            messageLabel.leadingAnchor.constraint(equalTo: checkmarkImage.trailingAnchor, constant: 12),
            messageLabel.trailingAnchor.constraint(equalTo: toastContainer.trailingAnchor, constant: -16),
            messageLabel.centerYAnchor.constraint(equalTo: toastContainer.centerYAnchor)
        ])
        
        // Mostra il toast con animazione
        UIView.animate(withDuration: 0.3, animations: {
            toastContainer.alpha = 1
        }, completion: { _ in
            // Mantieni visibile per un breve momento
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                // Nascondi con animazione e poi rimuovi
                UIView.animate(withDuration: 0.3, animations: {
                    toastContainer.alpha = 0
                }, completion: { _ in
                    toastContainer.removeFromSuperview()
                    completion()
                })
            }
        })
    }
    
    // Aggiungi questa nuova funzione per mostrare errori
    private func showErrorAlert(message: String) {
        let alert = UIAlertController(
            title: "Errore",
            message: message,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    // Funzione per aggiungere grana a un'immagine
    func applyGrain(to image: CIImage, amount: Double, size: Double, frequency: Double) -> CIImage {
        // Crea rumore casuale
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage else { return image }
        
        // Scala la grana in base a size/frequency
        let scale = CGFloat(1.0 + (100.0 - size) / 50.0)
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        let scaledNoise = noise.transformed(by: transform)
        
        // Riduci la saturazione per un effetto grana più naturale
        let monochrome = CIFilter(name: "CIColorControls")!
        monochrome.setValue(scaledNoise, forKey: kCIInputImageKey)
        monochrome.setValue(0.0, forKey: kCIInputSaturationKey)
        monochrome.setValue(1.5, forKey: kCIInputContrastKey)
        guard let monoNoise = monochrome.outputImage else { return image }
        
        // Modula l'intensità della grana
        let grainAlpha = CGFloat(amount / 300.0) // Riduce per un effetto più naturale
        
        let grainImage = CIFilter(name: "CIColorMatrix")!
        grainImage.setValue(monoNoise, forKey: kCIInputImageKey)
        grainImage.setValue(CIVector(x: 0, y: 0, z: 0, w: grainAlpha), forKey: "inputAVector")
        
        guard let alphaAdjustedNoise = grainImage.outputImage else { return image }
        
        // Ritaglia alla dimensione dell'immagine originale
        let croppedNoise = alphaAdjustedNoise.cropped(to: image.extent)
        
        // Blend la grana sopra l'immagine originale
        let blend = CIFilter(name: "CISoftLightBlendMode")!
        blend.setValue(croppedNoise, forKey: kCIInputImageKey)
        blend.setValue(image, forKey: kCIInputBackgroundImageKey)
        
        return blend.outputImage ?? image
    }

    // Extract a value from an XMP string using a key
    func extractValue(from xmpString: String, key: String) -> Double? {
        let pattern = "\(key)=\"([^\"]+)\""
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(xmpString.startIndex..<xmpString.endIndex, in: xmpString)
        if let match = regex.firstMatch(in: xmpString, options: [], range: range),
           let valueRange = Range(match.range(at: 1), in: xmpString) {
            return Double(xmpString[valueRange])
        }
        return nil
    }
    
    // Helper function to debug orientation issues
    private func checkImageOrientation(_ image: UIImage, message: String) {
        print("📷 \(message) - Orientation: \(image.imageOrientation.rawValue), Size: \(image.size)")
    }
    
    // MARK: - Image Interaction
    
    // Handler per il tap sull'immagine
    @objc private func handleImageTap(_ gesture: UITapGestureRecognizer) {
        // Gestiamo il tocco sull'immagine durante il ritaglio
        if currentEditMode == .crop && isCropping {
            let location = gesture.location(in: imageView)
            
            // Verifica se il tocco è all'interno del riquadro di ritaglio
            if let cropGridView = cropGridView, cropGridView.frame.contains(location) {
                // Il tocco è all'interno, mostra un'indicazione visiva
                flashCropGrid()
            } else {
                // Il tocco è all'esterno, centriamo il grid lì
                adjustCropGridToLocation(location)
            }
        }
    }
    
    // Effetto visivo per il riquadro di ritaglio
    private func flashCropGrid() {
        guard let gridView = cropGridView else { return }
        
        // Salva il colore originale del bordo
        let originalColor = gridView.layer.borderColor
        
        // Cambia il colore per un flash
        gridView.layer.borderColor = UIColor.white.cgColor
        
        // Ripristina dopo un breve periodo
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            UIView.animate(withDuration: 0.2) {
                self.cropGridView?.layer.borderColor = originalColor
            }
        }
        
        // Fornisci feedback aptico
        let feedback = UIImpactFeedbackGenerator(style: .light)
        feedback.impactOccurred()
    }
    
    // Sposta il grid di ritaglio nella posizione toccata
    private func adjustCropGridToLocation(_ location: CGPoint) {
        guard let gridView = cropGridView, let overlayView = cropOverlayView else { return }
        
        // Calcola la nuova posizione mantenendo il grid all'interno dei limiti
        let halfWidth = gridView.bounds.width / 2
        let halfHeight = gridView.bounds.height / 2
        
        // Nuova posizione centrata sul tocco
        let newCenterX = max(halfWidth, min(location.x, overlayView.bounds.width - halfWidth))
        let newCenterY = max(halfHeight, min(location.y, overlayView.bounds.height - halfHeight))
        
        // Anima lo spostamento
        UIView.animate(withDuration: 0.3, animations: {
            gridView.center = CGPoint(x: newCenterX, y: newCenterY)
        }) { _ in
            // Aggiorna la maschera dell'overlay
            self.updateCropOverlayMask()
        }
        
        // Feedback aptico
        let feedback = UIImpactFeedbackGenerator(style: .medium)
        feedback.impactOccurred()
    }
    
    // MARK: - Reset Button
    
    @objc private func resetButtonTapped() {
        // Chiedi conferma prima di ripristinare
        let alert = UIAlertController(
            title: "Ripristina immagine",
            message: "Vuoi ripristinare l'immagine allo stato originale? Tutte le modifiche saranno perse.",
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Annulla", style: .cancel))
        alert.addAction(UIAlertAction(title: "Ripristina", style: .destructive) { [weak self] _ in
            guard let self = self else { return }
            
            // Ripristina l'immagine originale
            self.currentImage = self.originalImage
            self.imageView.image = self.originalImage
            
            // Ricrea il base image per gli aggiustamenti futuri
            if let cgImage = self.originalImage.cgImage {
                self.baseImageForAdjustment = CIImage(cgImage: cgImage)
            }
            
            // Resetta tutti i valori
            self.exposureValue = 0.0
            self.contrastValue = 0.0
            self.saturationValue = 0.0
            self.sharpnessValue = 0.0
            self.grainAmountValue = 0.0
            
            // Resetta il filtro
            self.currentXMP = "Nessun filtro"
            self.selectedFilterIndex = 0
            
            // Fornisci feedback aptico
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
            
            // Mostra toast di conferma
            self.showToast(message: "Immagine ripristinata")
        })
        
        present(alert, animated: true)
    }
    
    // MARK: - Post Edit Options
    
    // Nuovo metodo per mostrare le opzioni dopo la modifica
    private func showPostEditOptions() {
        // Crea un UIAlertController con le opzioni
        let actionSheet = UIAlertController(
            title: "Modifica completata",
            message: "Cosa vuoi fare con questa immagine?",
            preferredStyle: .actionSheet
        )
        
        // Opzioni disponibili
        actionSheet.addAction(UIAlertAction(title: "Continua a modificare", style: .default) { [weak self] _ in
            // Passa alla modalità filtri
            self?.currentEditMode = .filters
            self?.updateUIForCurrentMode()
        })
        
        actionSheet.addAction(UIAlertAction(title: "Salva modifiche", style: .default) { [weak self] _ in
            self?.applyButtonTapped()
        })
        
        actionSheet.addAction(UIAlertAction(title: "Annulla", style: .cancel))
        
        // Mostra l'action sheet
        present(actionSheet, animated: true)
    }
}

// MARK: - FiltersBarView

struct FiltersBarView: View {
    let filters: [String]
    let abbreviations: [String: String]
    let filterPreviews: [UIImage]
    @Binding var selectedIndex: Int
    let onFilterSelected: (Int) -> Void
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 15) {
                ForEach(0..<filters.count, id: \.self) { index in
                    FilterItemView(
                        name: abbreviations[filters[index]] ?? filters[index],
                        preview: index < filterPreviews.count ? filterPreviews[index] : filterPreviews.first!,
                        isSelected: selectedIndex == index
                    )
                    .onTapGesture {
                        selectedIndex = index
                        onFilterSelected(index)
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .frame(height: 100)
        .background(Color(MOYAColors.texture.withAlphaComponent(0.85)))
        .cornerRadius(15)
    }
}

struct FilterItemView: View {
    let name: String
    let preview: UIImage
    let isSelected: Bool
    
    var body: some View {
        VStack {
            // Miniatura del filtro con la preview effettiva
            Image(uiImage: preview)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSelected ? Color(MOYAColors.uiElements) : Color.clear, lineWidth: 3)
                )
            
            // Nome del filtro
            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(isSelected ? Color(MOYAColors.uiElements) : Color.gray)
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}

// MARK: - ToolsBarView

struct ToolsBarView: View {
    // Enum per gestire i diversi strumenti disponibili
    enum Tool: String, CaseIterable, Identifiable {
        case exposure = "Esposizione"
        case contrast = "Contrasto"
        case saturation = "Saturazione"
        case sharpness = "Nitidezza"
        case grain = "Grana"
        
        var id: String { self.rawValue }
        
        var iconName: String {
            switch self {
            case .exposure: return "sun.max.fill"
            case .contrast: return "circle.lefthalf.filled"
            case .saturation: return "drop.fill"
            case .sharpness: return "triangle.fill"
            case .grain: return "aqi.medium"
            }
        }
        
        var range: ClosedRange<Float> {
            switch self {
            case .exposure: return -2.0...2.0
            case .contrast: return -1.0...1.0
            case .saturation: return -1.0...1.0
            case .sharpness: return 0.0...1.0
            case .grain: return 0.0...1.0
            }
        }
    }
    
    // Stato interno per il tool attualmente selezionato
    @State private var selectedTool: Tool?
    
    // Add a tracking state to differentiate between dragging and finished adjustment
    @State private var isDraggingSlider = false
    
    // Add debouncing to make slider more responsive
    @State private var lastUpdateTime = Date()
    private let updateThreshold: TimeInterval = 0.05 // 50ms threshold for updates
    
    // Valori di input
    @Binding var exposureValue: Float
    @Binding var contrastValue: Float
    @Binding var saturationValue: Float
    @Binding var sharpnessValue: Float
    @Binding var grainValue: Float
    
    // Callback per le modifiche
    let onExposureChanged: (Float) -> Void
    let onContrastChanged: (Float) -> Void
    let onSaturationChanged: (Float) -> Void
    let onSharpnessChanged: (Float) -> Void
    let onGrainChanged: (Float) -> Void
    
    var body: some View {
        ZStack {
            if let tool = selectedTool {
                // Mostra solo lo slider quando è selezionato uno strumento
                sliderView(for: tool)
                    .transition(.opacity)
            } else {
                // Mostra griglia di strumenti quando nessuno strumento è selezionato
                toolsGridView
                    .transition(.opacity)
            }
        }
        .frame(height: 100) // Modificato a 100 come la barra dei filtri
        .background(Color(MOYAColors.buttons.withAlphaComponent(0.2)))
        .animation(.none, value: selectedTool != nil) // Rimuovi animazione per rendere la transizione istantanea
    }
    
    // Vista della griglia degli strumenti
    private var toolsGridView: some View {
        HStack(spacing: 20) {
            ForEach(Tool.allCases) { tool in
                toolButton(for: tool)
            }
        }
        .padding(.horizontal, 20)
    }
    
    // Visualizzazione dello slider per lo strumento selezionato
    @ViewBuilder
    private func sliderView(for tool: Tool) -> some View {
        VStack(spacing: 10) {
            // Header con il nome dello strumento e pulsante per chiudere
            HStack {
                Text(tool.rawValue)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(Color(MOYAColors.uiElements))
                
                Spacer()
                
                Button(action: {
                    selectedTool = nil
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(Color(MOYAColors.uiElements))
                }
            }
            .padding(.horizontal, 20)
            
            // Slider corrispondente allo strumento
            customSlider(for: tool)
                .padding(.horizontal, 20)
        }
        .padding(.vertical, 10)
    }
    
    // Crea un bottone per uno strumento specifico
    private func toolButton(for tool: Tool) -> some View {
        Button(action: {
            selectedTool = tool
            // Fornisci feedback tattile
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
        }) {
            VStack(spacing: 5) {
                Image(systemName: tool.iconName)
                    .font(.system(size: 24))
                    .foregroundColor(Color(MOYAColors.uiElements))
                
                Text(tool.rawValue)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Color(MOYAColors.mainText))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
    }
    
    // Restituisce lo slider appropriato per lo strumento selezionato
    @ViewBuilder
    private func customSlider(for tool: Tool) -> some View {
        VStack(spacing: 6) {
            // Valori minimo, corrente e massimo
            HStack {
                Text(formattedValue(tool.range.lowerBound))
                    .font(.system(size: 12))
                    .foregroundColor(Color(MOYAColors.mainText))
                
                Spacer()
                
                Text(formattedValue(currentValue(for: tool)))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(MOYAColors.uiElements))
                    .frame(width: 40)
                
                Spacer()
                
                Text(formattedValue(tool.range.upperBound))
                    .font(.system(size: 12))
                    .foregroundColor(Color(MOYAColors.mainText))
            }
            
            // Optimize slider for even faster performance
            Slider(
                value: binding(for: tool),
                in: tool.range,
                step: 0.05, // Larger step for better performance
                onEditingChanged: { editing in
                    isDraggingSlider = editing
                    if !editing {
                        // Apply final high-quality adjustment when slider is released
                        applyFinalAdjustment(for: tool)
                    }
                }
            )
            .accentColor(Color(MOYAColors.uiElements))
        }
    }
    
    // Apply final high-quality adjustment when slider is released
    private func applyFinalAdjustment(for tool: Tool) {
        switch tool {
        case .exposure:
            onExposureChanged(exposureValue)
        case .contrast:
            onContrastChanged(contrastValue)
        case .saturation:
            onSaturationChanged(saturationValue)
        case .sharpness:
            onSharpnessChanged(sharpnessValue)
        case .grain:
            onGrainChanged(grainValue)
        }
    }
    
    // Return the appropriate binding based on selected tool with optimized behavior
    private func binding(for tool: Tool) -> Binding<Float> {
        switch tool {
        case .exposure:
            return Binding(
                get: { self.exposureValue },
                set: { 
                    self.exposureValue = $0
                    // Only send updates if enough time has passed since last update
                    let now = Date()
                    if now.timeIntervalSince(self.lastUpdateTime) > self.updateThreshold {
                        self.lastUpdateTime = now
                        self.onExposureChanged($0)
                    }
                }
            )
        // Similar optimizations for other tools
        case .contrast:
            return Binding(
                get: { self.contrastValue },
                set: { 
                    self.contrastValue = $0
                    let now = Date()
                    if now.timeIntervalSince(self.lastUpdateTime) > self.updateThreshold {
                        self.lastUpdateTime = now
                        self.onContrastChanged($0)
                    }
                }
            )
        case .saturation:
            return Binding(
                get: { self.saturationValue },
                set: { 
                    self.saturationValue = $0
                    let now = Date()
                    if now.timeIntervalSince(self.lastUpdateTime) > self.updateThreshold {
                        self.lastUpdateTime = now
                        self.onSaturationChanged($0)
                    }
                }
            )
        case .sharpness:
            return Binding(
                get: { self.sharpnessValue },
                set: { 
                    self.sharpnessValue = $0
                    let now = Date()
                    if now.timeIntervalSince(self.lastUpdateTime) > self.updateThreshold {
                        self.lastUpdateTime = now
                        self.onSharpnessChanged($0)
                    }
                }
            )
        case .grain:
            return Binding(
                get: { self.grainValue },
                set: { 
                    self.grainValue = $0
                    let now = Date()
                    if now.timeIntervalSince(self.lastUpdateTime) > self.updateThreshold {
                        self.lastUpdateTime = now
                        self.onGrainChanged($0)
                    }
                }
            )
        }
    }
    
    // Ottiene il valore corrente per lo strumento
    private func currentValue(for tool: Tool) -> Float {
        switch tool {
        case .exposure: return exposureValue
        case .contrast: return contrastValue
        case .saturation: return saturationValue
        case .sharpness: return sharpnessValue
        case .grain: return grainValue
        }
    }
    
    // Formatta i valori per la visualizzazione
    private func formattedValue(_ value: Float) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "0"
    }
}

// MARK: - CropOptionsBarView
struct CropOptionsBarView: View {
    @Binding var selectedRatio: PhotoEditViewController.AspectRatio
    let onRotate: () -> Void
    let onFlipHorizontal: () -> Void
    let onFlipVertical: () -> Void
    let onApplyCrop: () -> Void // Aggiungi il callback per applicare il ritaglio
    
    var body: some View {
        ZStack {
            VStack(spacing: 8) {
                // Riga superiore: pulsanti azione e applica
                HStack(spacing: 25) {
                    // Pulsante rotazione
                    Button(action: onRotate) {
                        VStack(spacing: 4) {
                            Image(systemName: "rotate.right")
                                .font(.system(size: 22))
                            Text("Ruota")
                                .font(.system(size: 12))
                        }
                    }
                    .foregroundColor(Color(MOYAColors.uiElements))
                    
                    // Pulsante capovolgi orizzontalmente
                    Button(action: onFlipHorizontal) {
                        VStack(spacing: 4) {
                            Image(systemName: "arrow.left.and.right.square")
                                .font(.system(size: 22))
                            Text("Orizzontale")
                                .font(.system(size: 12))
                        }
                    }
                    .foregroundColor(Color(MOYAColors.uiElements))
                    
                    // Pulsante capovolgi verticalmente
                    Button(action: onFlipVertical) {
                        VStack(spacing: 4) {
                            Image(systemName: "arrow.up.and.down.square")
                                .font(.system(size: 22))
                            Text("Verticale")
                                .font(.system(size: 12))
                        }
                    }
                    .foregroundColor(Color(MOYAColors.uiElements))
                    
                    Spacer()
                    
                    // Pulsante applica ritaglio
                    Button(action: onApplyCrop) {
                        Text("Applica Ritaglio")
                            .font(.system(size: 16, weight: .medium))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color(MOYAColors.uiElements))
                            .foregroundColor(.white)
                            .cornerRadius(8)
                    }
                }
                .padding(.horizontal, 20)
                
                // Riga inferiore: opzioni proporzioni
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 20) {
                        ForEach(PhotoEditViewController.AspectRatio.allCases) { ratio in
                            Button(action: {
                                selectedRatio = ratio
                            }) {
                                VStack(spacing: 4) {
                                    Image(systemName: ratio.iconName)
                                        .font(.system(size: 20))
                                        .foregroundColor(selectedRatio == ratio ? 
                                                        Color(MOYAColors.uiElements) : 
                                                        Color(UIColor.lightGray))
                                    
                                    Text(ratio.rawValue)
                                        .font(.system(size: 12))
                                        .foregroundColor(selectedRatio == ratio ? 
                                                        Color(MOYAColors.uiElements) : 
                                                        Color(UIColor.lightGray))
                                }
                                .padding(.vertical, 4)
                                .padding(.horizontal, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(selectedRatio == ratio ? 
                                             Color(MOYAColors.uiElements).opacity(0.1) : Color(UIColor.clear))
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
            .padding(.vertical, 8)
        }
        .frame(height: 100)
        .background(Color(MOYAColors.buttons.withAlphaComponent(0.2)))
        .cornerRadius(15)
    }
}

// MARK: - Struttura per la barra inferiore delle modalità di editing
struct EditModesBarView: View {
    @Binding var selectedMode: PhotoEditViewController.EditMode
    
    var body: some View {
        HStack(spacing: 30) {
            Spacer()
            
            // Pulsante "Ritaglia"
            Button(action: {
                selectedMode = .crop
            }) {
                VStack(spacing: 5) {
                    Image(systemName: "crop")
                        .font(.system(size: 24))
                    Text("Ritaglia")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(selectedMode == .crop ? 
                                Color(MOYAColors.uiElements) : 
                                Color(MOYAColors.uiElements.withAlphaComponent(0.6)))
            }
            
            Spacer()
            
            // Pulsante "Filtri"
            Button(action: {
                selectedMode = .filters
            }) {
                VStack(spacing: 5) {
                    Image(systemName: "camera.filters")
                        .font(.system(size: 24))
                    Text("Filtri")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(selectedMode == .filters ? 
                                Color(MOYAColors.uiElements) : 
                                Color(MOYAColors.uiElements.withAlphaComponent(0.6)))
            }
            
            Spacer()
            
            // Pulsante "Strumenti"
            Button(action: {
                selectedMode = .tools
            }) {
                VStack(spacing: 5) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 24))
                    Text("Strumenti")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(selectedMode == .tools ? 
                                Color(MOYAColors.uiElements) : 
                                Color(MOYAColors.uiElements.withAlphaComponent(0.6)))
            }
            
            Spacer()
        }
        .padding(.vertical, 10)
        .background(Color(MOYAColors.texture.withAlphaComponent(0.9)))
        .cornerRadius(15)
    }
}
