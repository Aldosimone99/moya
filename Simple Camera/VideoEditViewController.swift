import UIKit
import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins
import AVFoundation
import AVKit
import MetalKit
import VideoToolbox
import Photos

class VideoEditViewController: UIViewController {
    
    // MARK: - Properties
    
    private var originalVideoAsset: AVAsset
    private var currentVideoAsset: AVAsset
    private var videoPreviewView: UIView!
    private var playerLayer: AVPlayerLayer!
    private var player: AVPlayer!
    private var playerItem: AVPlayerItem!
    private var progressAlert: UIAlertController?
    
    // Video controls
    // Removed time indicator - using tap for play/pause and long press for before/after preview
    
    // UI Elements (simplified from PhotoEditViewController)
    private var cancelButton: UIButton!
    private var saveButton: UIButton!
    private var filtersBarHostingController: UIHostingController<AnyView>?
    private let context = CIContext()
    private var selectedFilterIndex = 0
    private let filterManager = FilterManager.shared
    private var filters: [String] { filterManager.filters }
    
    // Prevenzione loop infinito
    private var isApplyingFilter: Bool = false
    
    // Video-specific properties
    private var videoComposition: AVMutableVideoComposition?
    private var ciContext: CIContext!
    private var isExporting = false
    private var exportProgress: Float = 0.0
    
    // Performance optimization properties
    private var filterApplicationQueue = DispatchQueue(label: "com.simplecamera.filterApplication", qos: .userInteractive)
    private var debounceTimer: Timer?
    private var pendingFilterIndex: Int?
    private var lastAppliedFilterIndex: Int = -1
    private var isTransitioningFilter = false
    
    // Callback for video editing completion
    var onVideoEdited: ((URL, UIImage) -> Void)?
    
    // Video identifier
    private var videoIdentifier: String?
    
    // Premium properties (mirrored from PhotoEditViewController)
    private var isCurrentVideoUnlocked: Bool = false
    
    // Video settings key for persistence
    private var videoSettingsKey: String? {
        guard let identifier = videoIdentifier else { return nil }
        return "video_settings_\(identifier)"
    }
    
    // Structure for saving video settings
    private struct VideoSettings: Codable {
        let filterIndex: Int
        let brightness: CGFloat
        let contrast: CGFloat
        let saturation: CGFloat
        let exposure: CGFloat
        let highlights: CGFloat
        let shadows: CGFloat
        let temperature: CGFloat
        let tint: CGFloat
        let blurIntensity: CGFloat?
        let gamma: CGFloat
        let filterFade: CGFloat
        let grainType: String
        let grainIntensity: CGFloat
        let filmGrainIntensity: CGFloat
        let filmGrainSize: CGFloat
    }
    
    // Processing queues
    private let videoProcessingQueue = DispatchQueue(label: "com.simplecamera.videoProcessing", qos: .userInteractive)
    private let filterProcessingQueue = DispatchQueue(label: "com.simplecamera.videoFilterProcessing", qos: .userInteractive)
    
    // Filter and adjustment properties (same as photo)
    private var brightness: CGFloat = 0.0
    private var contrast: CGFloat = 1.0
    private var saturation: CGFloat = 1.0
    private var blurIntensity: CGFloat = 0.0
    private var exposure: CGFloat = 0.0
    var highlights: CGFloat = 0.0
    var shadows: CGFloat = 0.0
    var temperature: CGFloat = 0.0
    var tint: CGFloat = 0.0
    var gamma: CGFloat = 1.0

    var filterFade: CGFloat = 0.0
    
    // Old grain system properties completely removed - use CleanGrainProcessor for video grain effects
    
    // MARK: - New Film Grain System (VSCO-style) for Video
    
    /// Nuove proprietà per il sistema Film Grain VSCO con controlli Intensità e Dimensione
    private var filmGrainIntensity: CGFloat = 0.0
    private var filmGrainSize: CGFloat = 1.0
    private var isFilmGrainControlsVisible = false
    private var filmGrainControlsHostingController: UIHostingController<FilmGrainControlsViewWrapper>?
    private var blurIntensityBarHostingController: UIHostingController<BlurIntensityBarView>?
    private var isBlurIntensityBarVisible = false
    private var exposureIntensityBarHostingController: UIHostingController<ExposureIntensityBarView>?
    private var isExposureIntensityBarVisible = false
    private var highlightsIntensityBarHostingController: UIHostingController<HighlightsIntensityBarView>?
    private var isHighlightsIntensityBarVisible = false
    private var effectsToolsBarHostingController: UIHostingController<AnyView>?
    private var isEffectsToolsBarVisible = false
    
    // Proprietà per gli indicatori di grana video

    
    // Barra di intensità della grana per video - RIMOSSA
    
    // Bottone strumenti per video
    private var effectsToolsButton: UIButton!
    
    // Pillola per grana (come in PhotoEdit)
    private var effectsPillContainer: UIView!
    private let floatingSelectionBarBottomInset: CGFloat = -2
    private let floatingSelectionBarHeight: CGFloat = 168
    private let floatingAdjustmentPanelBottomInset: CGFloat = -6
    private let floatingAdjustmentPanelHeight: CGFloat = 168
    
    // Advanced systems (mirrored from photo)
    private let smartCache = SmartCacheManager.shared
    private let backgroundProcessor = BackgroundProcessor.shared
    private var metalGPU: MetalGPUManager? = MetalGPUManager.shared
    private let memoryManager = AdvancedMemoryManager.shared
    private var performanceMetrics: [String: Double] = [:]
    
    // Video playback state
    private var isPlaying = false
    private var timeObserver: Any?
    
    // Pre-processed video composition for instant save (Tezza-style optimization)
    private var preProcessedComposition: AVVideoComposition?
    private var isCompositionReady = false
    
    // Cancellation and operations
    private var currentFilterOperation: DispatchWorkItem?
    private var currentAdjustmentOperation: DispatchWorkItem?
    private var adjustmentTimer: Timer?
    
    // Loading indicators
    private var isLoadingFilters = false
    private var filtersLoadingIndicator: UIView!
    
    // Alert controller reference for dismissal
    private var currentAlertController: UIViewController?
    
    // MARK: - Initialization
    
    init(videoAsset: AVAsset) {
        print("🎬 DEBUG VideoEditViewController.init:")
        print("   📹 Video asset: \(videoAsset)")
        
        self.originalVideoAsset = videoAsset
        self.currentVideoAsset = videoAsset
        
        super.init(nibName: nil, bundle: nil)
        
        // Initialize Core Image context for video processing
        self.ciContext = CIContext(options: [
            CIContextOption.useSoftwareRenderer: false,
            CIContextOption.priorityRequestLow: false,
            CIContextOption.cacheIntermediates: true,
            CIContextOption.allowLowPower: false
        ])
        
        print("✅ VideoEditViewController inizializzato")
    }
    
    convenience init(videoAsset: AVAsset, identifier: String?) {
        // 🔧 FIX: Carica sempre il video originale se esiste per permettere la retroattività
        var videoAssetToUse = videoAsset
        if let id = identifier, let originalVideoURL = VideoEditViewController.loadOriginalVideoURL(withIdentifier: id) {
            print("🎬 RETROATTIVO: Trovato video originale per \(id)")
            print("   📂 URL originale: \(originalVideoURL)")
            videoAssetToUse = AVAsset(url: originalVideoURL)
        } else {
            print("🎬 NUOVO: Usando video asset fornito (no video originale trovato)")
        }
        
        self.init(videoAsset: videoAssetToUse)
        self.videoIdentifier = identifier
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        // Cancel all operations
        cancelAllOperations()
        
        // Old grain system cleanup removed
        
        // Cleanup film grain controls
        filmGrainControlsHostingController?.removeFromParent()
        filmGrainControlsHostingController = nil
        
        // Remove KVO observers
        playerItem?.removeObserver(self, forKeyPath: "status")
        
        // Remove notification observers
        NotificationCenter.default.removeObserver(self)
        
        // Clean up player
        player?.pause()
        playerLayer?.removeFromSuperlayer()
        
        print("🗑️ VideoEditViewController deallocated")
    }
    
    // MARK: - Lifecycle
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        // Initialize premium state using global system
        GlobalPremiumUnlockManager.cleanupExpiredUnlocks()
        self.isCurrentVideoUnlocked = GlobalPremiumUnlockManager.isPremiumUnlockedGlobally()
        
        setupUI()
        initializeAdvancedSystems()
        
        // 🔥 CHECK if filters are already cached, if not pre-compile them
        if VideoFilterCache.shared.getCachedFilterNames().isEmpty {
            print("⚠️ VideoEdit: No cached filters found, starting pre-compilation...")
            showFilterLoadingAndPreCompile()
        } else {
            print("✅ VideoEdit: Filters already cached (\(VideoFilterCache.shared.getCachedFilterNames().count) filters), ready to use!")
            isLoadingFilters = false
            // Filters ready - interface will be shown after video player setup
        }
        
        print("🎬 VideoEditViewController loaded")
    }
    
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        // Setup video player after view is fully loaded
        setupVideoPlayer()
        
        // Add video loading observer
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(playerItemDidBecomeReady),
            name: .AVPlayerItemDidPlayToEndTime,
            object: nil
        )
        
        // Add grain notification observers
        // OLD GRAIN SYSTEM OBSERVERS REMOVED
        /*
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(grainIntensityChanged),
            name: Notification.Name("MoyaGrainIntensityChanged"),
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(grainTypeChanged),
            name: Notification.Name("MoyaGrainTypeChanged"),
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(grainEditingChanged),
            name: Notification.Name("MoyaGrainEditingChanged"),
            object: nil
        )
        */
        
        // All old grain system observers removed
        /*
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onGrainDragChanged),
            name: Notification.Name("MoyaGrainDragChanged"),
            object: nil
        )
        */
        
        print("🎯 Video edit interface ready")
    }
    
    private var isInterfaceFinalized = false
    
    private func finalizeInterfaceSetup() {
        // Avoid duplicate calls
        guard !isInterfaceFinalized else { return }
        isInterfaceFinalized = true
        
        // Load saved settings if editing an existing video
        loadVideoSettings()
        
        // Setup filters bar AFTER loading settings so it shows the correct selection
        setupFiltersBarWithManager()
        
        // Apply loaded settings to the video
        if selectedFilterIndex > 0 {
            applyVideoFilter(at: selectedFilterIndex)
        }
        
        // Old grain system check removed - grain now handled by CleanGrainProcessor
        updateVideoCompositionWithGrain()
        
        // Start video playbook immediately (UI will update automatically through binding)
        player?.play()
        isPlaying = true
        
        // Show interface immediately - no delay
        showInterfaceWhenReady()
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        // Pause video
        player?.pause()
        isPlaying = false
        
        // Hide film grain controls if visible
        if isFilmGrainControlsVisible {
            hideFilmGrainControlsForVideo(showFiltersBar: false)
        }
        
        // Cancel all operations
        cancelAllOperations()
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        
        // Update player layer frame when view changes - especially important for 4K videos
        if let playerLayer = playerLayer {
            let newFrame = videoPreviewView.bounds
            if newFrame.width > 0 && newFrame.height > 0 {
                playerLayer.frame = newFrame
                // Force display update for high-resolution content
                playerLayer.setNeedsDisplay()
                print("🎬 Player layer frame updated to: \(newFrame)")
            }
        }
    }
    
    private func showFilterLoadingAndPreCompile() {
        print("🔥 VideoEdit: Starting filter loading with UI feedback...")
        
        // Show loading indicator
        showFilterLoadingIndicator()
        
        // Pre-compile all filters with completion callback
        let startTime = CFAbsoluteTimeGetCurrent()
        
        VideoFilterCache.shared.preCompileAllAvailableFilters { [weak self] compiledFilters in
            DispatchQueue.main.async {
                let totalTime = CFAbsoluteTimeGetCurrent() - startTime
                print("🎉 VideoEdit: SMART filter pre-compilation completed!")
                print("   ✅ Compiled: \(compiledFilters.count) filters automatically discovered")
                print("   ⏱️ Time: \(String(format: "%.2f", totalTime))s")
                print("   📝 Available filters: \(compiledFilters.sorted())")
                
                // Log specifically for "Expired 1" to verify it's working
                if compiledFilters.contains("Expired 1") {
                    print("🎯 VideoEdit: 'Expired 1' successfully pre-compiled and cached!")
                } else {
                    print("⚠️ VideoEdit: 'Expired 1' not found in compiled filters")
                    print("🔍 VideoEdit: All discovered filters: \(compiledFilters)")
                }
                
                // Hide loading indicator
                self?.hideFilterLoadingIndicator()
                
                // Enable filter usage
                self?.isLoadingFilters = false
                
                // If video player is already setup, finalize interface
                if self?.player != nil {
                    self?.finalizeInterfaceSetup()
                }
                
                print("✅ VideoEdit: Filters ready for immediate use!")
            }
        }
    }
    
    private func showFilterLoadingIndicator() {
        print("📱 VideoEdit: Showing filter loading indicator...")
        isLoadingFilters = true
        
        // Create loading overlay
        filtersLoadingIndicator = UIView()
        filtersLoadingIndicator.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        filtersLoadingIndicator.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(filtersLoadingIndicator)
        
        // Loading label
        let loadingLabel = UILabel()
        loadingLabel.text = "🎬 Pre-caricamento filtri..."
        loadingLabel.textColor = .white
        loadingLabel.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        loadingLabel.textAlignment = .center
        loadingLabel.translatesAutoresizingMaskIntoConstraints = false
        filtersLoadingIndicator.addSubview(loadingLabel)
        
        // Activity indicator
        let activityIndicator = UIActivityIndicatorView(style: .large)
        activityIndicator.color = .white
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        activityIndicator.startAnimating()
        filtersLoadingIndicator.addSubview(activityIndicator)
        
        // Constraints
        NSLayoutConstraint.activate([
            filtersLoadingIndicator.topAnchor.constraint(equalTo: view.topAnchor),
            filtersLoadingIndicator.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            filtersLoadingIndicator.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            filtersLoadingIndicator.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            
            loadingLabel.centerXAnchor.constraint(equalTo: filtersLoadingIndicator.centerXAnchor),
            loadingLabel.centerYAnchor.constraint(equalTo: filtersLoadingIndicator.centerYAnchor),
            
            activityIndicator.centerXAnchor.constraint(equalTo: filtersLoadingIndicator.centerXAnchor),
            activityIndicator.topAnchor.constraint(equalTo: loadingLabel.bottomAnchor, constant: 20)
        ])
    }
    
    private func hideFilterLoadingIndicator() {
        print("📱 VideoEdit: Hiding filter loading indicator...")
        
        UIView.animate(withDuration: 0.3, animations: {
            self.filtersLoadingIndicator?.alpha = 0
        }) { _ in
            self.filtersLoadingIndicator?.removeFromSuperview()
            self.filtersLoadingIndicator = nil
        }
        
        isLoadingFilters = false
    }
    
    private func preCompileAllFiltersImmediately() {
        print("🔥 VideoEdit: Starting SMART IMMEDIATE filter discovery and pre-compilation...")
        
        // Use the smart discovery system to automatically find and compile ALL filters
        let startTime = CFAbsoluteTimeGetCurrent()
        
        VideoFilterCache.shared.preCompileAllAvailableFilters { compiledFilters in
            let totalTime = CFAbsoluteTimeGetCurrent() - startTime
            print("🎉 VideoEdit: SMART IMMEDIATE pre-compilation completed!")
            print("   ✅ Compiled: \(compiledFilters.count) filters automatically discovered")
            print("   ⏱️ Time: \(String(format: "%.2f", totalTime))s")
            print("   📝 Available filters: \(compiledFilters.sorted())")
            
            // Log specifically for "Expired 1" to verify it's working
            if compiledFilters.contains("Expired 1") {
                print("🎯 VideoEdit: 'Expired 1' successfully pre-compiled and cached!")
            } else {
                print("⚠️ VideoEdit: 'Expired 1' not found in compiled filters")
            }
        }
    }

    // MARK: - Interface Loading
    private func showInterfaceWhenReady() {
        // Show main view first
        view.alpha = 1.0
        
        // Show all elements simultaneously without animation delays
        cancelButton?.isHidden = false
        saveButton?.isHidden = false
        videoPreviewView?.isHidden = false
        effectsPillContainer?.isHidden = false
        filtersBarHostingController?.view.isHidden = false
        
        print("🎯 Video edit interface loaded and visible")
    }

    // MARK: - Core Setup Methods
    private func setupUI() {
        view.backgroundColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0) // #141416 - same as PhotoEditViewController
        view.alpha = 0.0  // Hide entire view initially
        
        // Video preview view
        setupVideoPreviewView()
        
        // UI Controls
        setupBasicControls()
        setupVideoControls()
        
        print("🎨 UI setup completed")
    }
    
    private func setupVideoPreviewView() {
        videoPreviewView = UIView()
        videoPreviewView.backgroundColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0) // #141416 - same as PhotoEditViewController
        videoPreviewView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(videoPreviewView)
        videoPreviewView.isHidden = true  // Hidden after adding to view
        
        NSLayoutConstraint.activate([
            videoPreviewView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 80),
            videoPreviewView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            videoPreviewView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            videoPreviewView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -180)
        ])
    }
    
    private func setupBasicControls() {
        // Cancel button (styled with original MOYA colors)
        cancelButton = UIButton(type: .system)
        cancelButton.setImage(UIImage(systemName: "xmark")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .bold)), for: .normal)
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
        cancelButton.isHidden = true  // Hidden after adding to view
        
        // Save button (styled with original MOYA colors)
        saveButton = UIButton(type: .system)
        saveButton.setImage(UIImage(systemName: "checkmark")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 16, weight: .bold)), for: .normal)
        saveButton.tintColor = .white
        saveButton.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        saveButton.layer.cornerRadius = 25
        saveButton.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        saveButton.layer.borderWidth = 1
        saveButton.layer.shadowColor = UIColor.black.cgColor
        saveButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        saveButton.layer.shadowRadius = 4
        saveButton.layer.shadowOpacity = 0.25
        saveButton.addTarget(self, action: #selector(saveVideoButtonTapped), for: .touchUpInside)
        saveButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(saveButton)
        saveButton.isHidden = true  // Hidden after adding to view
        
        // Button constraints - allineati allo stesso livello
        NSLayoutConstraint.activate([
            cancelButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            cancelButton.widthAnchor.constraint(equalToConstant: 50),
            cancelButton.heightAnchor.constraint(equalToConstant: 50),
            
            saveButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            saveButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            saveButton.widthAnchor.constraint(equalToConstant: 50),
            saveButton.heightAnchor.constraint(equalToConstant: 50)
        ])
        
        // Setup effects pill for grain
        setupEffectsPillForVideo()
    }
    
    private func setupVideoPlayer() {
        print("🎬 Setting up video player...")
        
        // Validate video asset first
        if !validateVideoAsset(currentVideoAsset) {
            print("❌ [VALIDATION] Video asset validation failed - continuing anyway to avoid popup")
            // Continue with setup instead of showing error popup
        }
        
        // Get video track info for proper sizing
        guard let videoTrack = currentVideoAsset.tracks(withMediaType: .video).first else {
            print("❌ No video track found - attempting to continue")
            // Try to continue instead of showing error popup
            return
        }
        
        let videoSize = videoTrack.naturalSize
        let transform = videoTrack.preferredTransform
        print("🎬 Video natural size: \(videoSize)")
        print("🎬 Video transform: \(transform)")
        
        // Set proper background for video preview
        videoPreviewView.backgroundColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0) // #141416 - same as PhotoEditViewController
        
        // Add tap gesture to video preview for play/pause
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(videoPreviewTapped))
        videoPreviewView.addGestureRecognizer(tapGesture)
        
        // Add long press gesture for before/after preview when filter is applied
        let longPressGesture = UILongPressGestureRecognizer(target: self, action: #selector(videoPreviewLongPressed))
        longPressGesture.minimumPressDuration = 0.1  // Ridotto per maggiore reattività (iOS gallery style)
        videoPreviewView.addGestureRecognizer(longPressGesture)
        
        // Create player item from asset
        playerItem = AVPlayerItem(asset: currentVideoAsset)
        player = AVPlayer(playerItem: playerItem)
        
        // Add error monitoring
        setupPlayerErrorMonitoring()
        
        // Create player layer with proper configuration for high-res videos
        playerLayer = AVPlayerLayer(player: player)
        playerLayer.videoGravity = .resizeAspect  // Maintain aspect ratio
        playerLayer.backgroundColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1.0).cgColor // #141416 - same as PhotoEditViewController
        
        // Important: Set proper scale and rendering for 4K videos
        playerLayer.contentsScale = UIScreen.main.scale
        playerLayer.needsDisplayOnBoundsChange = true
        
        // Force layout update to ensure proper view dimensions
        view.layoutIfNeeded()
        videoPreviewView.layoutIfNeeded()
        
        // Configure frame with proper size handling for 4K videos
        setupPlayerLayerFrame()
        
        // ADD THE LAYER
        videoPreviewView.layer.addSublayer(playerLayer)
        
        // Add time observer
        setupTimeObserver()
        
        // Setup player notifications
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(playerDidFinishPlaying),
            name: .AVPlayerItemDidPlayToEndTime,
            object: playerItem
        )
        
        // Additional observer to ensure video always loops
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(playerDidFinishPlaying),
            name: .AVPlayerItemDidPlayToEndTime,
            object: nil  // Listen to all player items
        )
        
        print("✅ Video player setup completed")
        
        // Finalize interface setup after everything is ready
        finalizeInterfaceSetup()
    }
    
    private func forcePlayerLayerUpdate() {
        guard let playerLayer = playerLayer else { return }
        
        print("🔧 [4K FIX] Forcing player layer update after composition change")
        
        // Store current frame
        let currentFrame = playerLayer.frame
        
        // Force layout update
        videoPreviewView.layoutIfNeeded()
        
        // Reset player layer properties for 4K videos
        playerLayer.frame = videoPreviewView.bounds
        playerLayer.videoGravity = .resizeAspect
        playerLayer.needsDisplayOnBoundsChange = true
        playerLayer.contentsScale = UIScreen.main.scale
        
        // Force display update
        playerLayer.setNeedsDisplay()
        playerLayer.displayIfNeeded()
        
        print("🔧 [4K FIX] Player layer updated - frame: \(playerLayer.frame)")
    }
    
    private func setupPlayerLayerFrame() {
        guard let playerLayer = playerLayer else { return }
        
        // Get the actual container bounds
        let containerBounds = videoPreviewView.bounds
        print("🎬 Container bounds: \(containerBounds)")
        
        // Ensure we have valid container dimensions
        guard containerBounds.width > 0 && containerBounds.height > 0 else {
            print("⚠️ Container bounds not ready, scheduling retry...")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self.setupPlayerLayerFrame()
            }
            return
        }
        
        // Set player layer frame to fill the entire container
        playerLayer.frame = containerBounds
        print("🎬 Player layer frame set to: \(playerLayer.frame)")
        
        // Force display update for high-resolution videos
        playerLayer.setNeedsDisplay()
    }
    
    private func validateVideoAsset(_ asset: AVAsset) -> Bool {
        print("🔍 [VALIDATION] Checking video asset...")
        
        // Check if asset is playable
        guard asset.isPlayable else {
            print("❌ [VALIDATION] Asset is not playable")
            return false
        }
        
        // Check duration
        let duration = asset.duration
        guard duration.isValid && duration.seconds > 0 else {
            print("❌ [VALIDATION] Invalid duration: \(duration)")
            return false
        }
        
        // Check for video tracks
        let videoTracks = asset.tracks(withMediaType: .video)
        guard !videoTracks.isEmpty else {
            print("❌ [VALIDATION] No video tracks found")
            return false
        }
        
        // Log validation success
        print("✅ [VALIDATION] Video asset is valid")
        print("   📹 Duration: \(duration.seconds)s")
        print("   📹 Video tracks: \(videoTracks.count)")
        for (index, track) in videoTracks.enumerated() {
            print("   📹 Track \(index): \(track.naturalSize)")
        }
        
        return true
    }
    
    private func setupPlayerErrorMonitoring() {
        // Monitor player item status
        playerItem?.addObserver(self, forKeyPath: "status", options: [.new], context: nil)
        
        // Monitor for errors
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(playerItemFailedToPlayToEndTime(_:)),
            name: .AVPlayerItemFailedToPlayToEndTime,
            object: playerItem
        )
    }
    
    @objc private func playerItemFailedToPlayToEndTime(_ notification: Notification) {
        print("❌ [ERROR] Player item failed to play to end time")
        if let error = notification.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error {
            print("❌ [ERROR] Details: \(error.localizedDescription)")
            
            // Always ignore errors during filter transitions to avoid annoying popups
            print("⚠️ [FILTER] Ignoring playback error to prevent popup during filter changes")
            return
        }
        // Don't show any error alerts for playback issues during filter changes
        print("⚠️ [FILTER] Skipping error alert to prevent interruptions during editing")
    }
    
    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey : Any]?, context: UnsafeMutableRawPointer?) {
        if keyPath == "status" {
            if let playerItem = object as? AVPlayerItem {
                switch playerItem.status {
                case .readyToPlay:
                    print("✅ [STATUS] Player item ready to play")
                case .failed:
                    print("❌ [STATUS] Player item failed")
                    if let error = playerItem.error {
                        print("❌ [ERROR] Player item error: \(error.localizedDescription)")
                        
                        // Always ignore failed status during video editing to prevent popups
                        print("⚠️ [FILTER] Ignoring player failure to prevent popup during filter changes")
                        
                        // Try to recover by removing and reapplying the composition
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                            if self.lastAppliedFilterIndex > 0 {
                                print("🔄 [RECOVERY] Reapplying filter after error...")
                                self.createVideoCompositionWithFilterOptimized(at: self.lastAppliedFilterIndex)
                            }
                        }
                        return // Never show error alert during video editing
                    }
                    // Don't show error alerts for player failures during editing
                    print("⚠️ [FILTER] Skipping error alert for player failure")
                case .unknown:
                    print("⏳ [STATUS] Player item status unknown")
                @unknown default:
                    print("⚠️ [STATUS] Unknown player item status")
                }
            }
        }
    }
    
    private func showVideoErrorAndReturn() {
        DispatchQueue.main.async {
            let alert = UIAlertController(
                title: "Errore Video",
                message: "Il file video selezionato non è valido o è corrotto.",
                preferredStyle: .alert
            )
            
            alert.addAction(UIAlertAction(title: "Usa Video Test", style: .default) { _ in
                self.useTestVideo()
            })
            
            alert.addAction(UIAlertAction(title: "Scegli Altro", style: .default) { _ in
                self.navigationController?.popViewController(animated: true)
            })
            
            self.present(alert, animated: true)
        }
    }
    
    private func useTestVideo() {
        print("❌ [ERRORE] Video non valido - ritornando alla galleria")
        DispatchQueue.main.async { [weak self] in
            self?.showVideoErrorAndReturn()
        }
    }
    
    private func createTestVideoAsset(completion: @escaping (AVAsset?) -> Void) {
        // For now, just return nil - we'll implement this if needed
        // The main goal is to show proper error handling
        completion(nil)
    }
    
    private func showVideoErrorAlert() {
        DispatchQueue.main.async {
            let alert = UIAlertController(
                title: "Problemi di Riproduzione",
                message: "Si è verificato un errore durante la riproduzione del video. Il file potrebbe essere corrotto.",
                preferredStyle: .alert
            )
            
            alert.addAction(UIAlertAction(title: "Riprova", style: .default) { _ in
                self.setupVideoPlayer()
            })
            
            alert.addAction(UIAlertAction(title: "Indietro", style: .cancel) { _ in
                self.navigationController?.popViewController(animated: true)
            })
            
            self.present(alert, animated: true)
        }
    }
    
    private func setupTimeObserver() {
        guard let player = player else { return }
        
        let timeScale = CMTimeScale(NSEC_PER_SEC)
        let time = CMTime(seconds: 0.5, preferredTimescale: timeScale)
        
        timeObserver = player.addPeriodicTimeObserver(forInterval: time, queue: .main) { [weak self] time in
            // No UI updates needed - using gesture-based controls only
        }
    }
    
    private func setupVideoControls() {
        // No controls needed - using gestures on video preview
        // Tap for play/pause, long press for before/after when filter is applied
        print("🎬 Video controls setup: gesture-based only")
    }
    
    private func setupEditModeButtons() {
        // Rimuoviamo questa funzione dato che non abbiamo più le modalità di editing
        // Nel nuovo layout abbiamo solo la barra dei filtri sempre visibile
    }
    
    private func createEditModeButton(title: String, image: String, mode: Int) -> UIButton {
        // Rimuoviamo questa funzione dato che non usiamo più i bottoni delle modalità
        return UIButton()
    }
    

    
    // MARK: - Video Control Actions
    
    @objc private func videoPreviewTapped() {
        // Simple haptic feedback
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        if isPlaying {
            player?.pause()
            isPlaying = false
        } else {
            // 🔧 FIX: Check if we're at the end and restart if needed
            if let player = player, let duration = player.currentItem?.duration {
                let currentTime = player.currentTime()
                let timeRemaining = CMTimeSubtract(duration, currentTime)
                
                // If less than 0.1 seconds remaining, restart from beginning
                if timeRemaining.seconds < 0.1 {
                    print("🔄 Video near end - restarting from beginning")
                    player.seek(to: .zero) { [weak self] _ in
                        self?.player?.play()
                        self?.isPlaying = true
                    }
                } else {
                    player.play()
                    isPlaying = true
                }
            } else {
                player?.play()
                isPlaying = true
            }
        }
        print("🎬 Video \(isPlaying ? "playing" : "paused")")
    }
    
    @objc private func videoPreviewLongPressed(_ gesture: UILongPressGestureRecognizer) {
        // Only show before/after if a filter is applied
        guard selectedFilterIndex > 0 else { return }
        
        switch gesture.state {
        case .began:
            // Show original (remove filter temporarily)
            let generator = UIImpactFeedbackGenerator(style: .medium)
            generator.impactOccurred()
            
            print("🎬 Long press began - showing original video")
            showOriginalVideo()
            
        case .ended, .cancelled:
            // Restore filtered version
            print("🎬 Long press ended - restoring filtered video")
            restoreFilteredVideo()
            
        default:
            break
        }
    }
    
    private func showOriginalVideo() {
        // Temporarily remove video composition to show original
        playerItem.videoComposition = nil
        print("🎬 Temporarily removed video composition - showing original")
    }
    
    private func restoreFilteredVideo() {
        // Restore the current filter
        if selectedFilterIndex > 0 {
            createVideoCompositionWithFilterOptimized(at: selectedFilterIndex)
            print("🎬 Restored filter at index \(selectedFilterIndex)")
        }
    }
    
    @objc private func playPauseButtonTapped() {
        // Keep this method for compatibility but redirect to tap handler
        videoPreviewTapped()
    }
    
    @objc private func playerDidFinishPlaying() {
        // Loop the video - always restart from beginning
        print("🔄 Video finished playing - restarting from beginning")
        player?.seek(to: .zero) { [weak self] finished in
            if finished {
                self?.player?.play()
                self?.isPlaying = true
                print("✅ Video restarted successfully")
            }
        }
    }
    
    @objc private func playerItemDidBecomeReady() {
        print("🎬 Player item became ready!")
        // No UI updates needed - using gesture-based controls only
    }
    
    private func formatTime(_ seconds: Double) -> String {
        // Keep this method for potential future use
        guard seconds.isFinite && seconds >= 0 else {
            return "0:00"
        }
        
        let minutes = Int(seconds) / 60
        let remainingSeconds = Int(seconds) % 60
        return String(format: "%d:%02d", minutes, remainingSeconds)
    }
    
    // MARK: - Advanced Systems and Initialization
    
    private func initializeAdvancedSystems() {
        print("🚀 ADVANCED SYSTEMS: Inizializzazione per video...")
        
        // Register memory usage for video
        let estimatedMemory = 100 * 1024 * 1024 // Rough estimate
        memoryManager.registerCacheUsage(estimatedMemory, identifier: "video_asset") { [weak self] in
            self?.player?.pause()
        }
        
        // Start Metal GPU if available
        if metalGPU != nil {
            print("🔥 METAL: GPU disponibile per video processing")
        }
        
        // Start performance monitoring
        startPerformanceMonitoring()
        
        print("✅ ADVANCED SYSTEMS: Inizializzazione video completata")
    }
    
    private func startPerformanceMonitoring() {
        performanceMetrics["session_start"] = CFAbsoluteTimeGetCurrent()
        
        // Monitor every 10 seconds
        Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            self?.logPerformanceMetrics()
        }
    }
    
    private func logPerformanceMetrics() {
        let memoryInfo = memoryManager.getMemoryInfo()
        
        print("📊 VIDEO PERFORMANCE METRICS:")
        print("   💾 Memory: \(memoryInfo.used/1024/1024)MB (\(memoryInfo.caches) caches)")
        print("   ⏱️ Session: \(Int(CFAbsoluteTimeGetCurrent() - (performanceMetrics["session_start"] ?? 0)))s")
        print("   🎬 Playing: \(isPlaying)")
    }
    
    // MARK: - Video Grain Methods (Metal/CI)
    
    // setupMetalPreviewIfNeeded method removed - old grain system deprecated

    private func previewScaleForCurrentImage() -> CGFloat {
        let maxDimension = max(videoPreviewView.bounds.width, videoPreviewView.bounds.height)
        return min(1.0, max(0.3, maxDimension / 1200))
    }

    // Prepara la sessione live della grana (full o preview in base alla scala)
    // prepareGrainSession and display link methods removed - old grain system deprecated

    // onDisplayLinkTick method removed - old grain system deprecated

    // renderGrainPreview method removed - old grain system deprecated

    // renderGrainPreviewNow method removed - old grain system deprecated

    // API da collegare alla UI (slider/segment)
    // Old grain system method removed - use CleanGrainProcessor for video grain effects
    func setGrainType_deprecated() {
        print("⚠️ setGrainType is deprecated - old grain system removed")
    }

    // updateGrainIntensity method removed - old grain system deprecated
    func updateGrainIntensity_deprecated(_ value: CGFloat) {
        print("⚠️ updateGrainIntensity is deprecated - old grain system removed")
    }

    // Old grain system notification methods removed

    @objc private func onGrainDragChanged(_ note: Notification) {
        // OLD GRAIN SYSTEM - DEPRECATED
        let dragging = (note.userInfo?["isDragging"] as? Bool) ?? false
        // isDraggingGrain = dragging
        print("🎞️ onGrainDragChanged video: isDragging=\(dragging) - DEPRECATED")
        
        // Quando finiamo di trascinare, aggiorna la composizione video per qualità finale
        if !dragging {
            print("🎞️ Fine trascinamento video: aggiorno composizione finale")
            DispatchQueue.main.async { [weak self] in
                self?.updateVideoCompositionWithGrain()
            }
        }
    }
    
    // Helper per ottenere il frame corrente del video come CIImage
    private func getCurrentVideoFrame() -> CIImage? {
        guard let playerItem = playerItem else { return nil }
        
        // Per ora creiamo un'immagine di test. In una implementazione completa,
        // dovremmo estrarre un frame dal video asset
        let size = CGSize(width: 1920, height: 1080)
        let ciImage = CIImage(color: CIColor.black).cropped(to: CGRect(origin: .zero, size: size))
        return ciImage
    }
    
    // Aggiorna la composizione video per includere la grana
    private func updateVideoCompositionWithGrain() {
        print("🎞️ updateVideoCompositionWithGrain: using new film grain system")
        
        // 🔧 FIX: Prevent multiple simultaneous composition updates to avoid flickering
        guard !isApplyingFilter else {
            print("🎞️ 🚀 PERFORMANCE: Skipping composition update - filter application in progress")
            return
        }
        
        isApplyingFilter = true
        print("🎞️ 🚀 PERFORMANCE: Starting composition update with grain optimization")
        
        // Se abbiamo già un filtro applicato, riapplicalo con il nuovo sistema di grana
        if selectedFilterIndex > 0 {
            createVideoCompositionWithFilterOptimized(at: selectedFilterIndex)
        } else if filmGrainIntensity > 0.0 {
            // Applica solo la grana con il nuovo sistema VSCO
            createVideoCompositionWithNewGrainOnly()
        } else {
            // Rimuovi tutto
            removeVideoCompositionOptimized()
        }
        
        // 🚀 PERFORMANCE: Reset flag faster to allow quicker subsequent updates
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            self?.isApplyingFilter = false
            print("🎞️ 🚀 PERFORMANCE: Composition update completed, ready for next update")
        }
    }
    
    // Crea una composizione video con solo il nuovo sistema di grana VSCO
    private func createVideoCompositionWithNewGrainOnly() {
        guard filmGrainIntensity > 0.0 else {
            removeVideoCompositionOptimized()
            return
        }
        
        print("🎞️ [VideoEdit] Creating video composition with new VSCO grain: intensity=\(filmGrainIntensity), size=\(filmGrainSize)")
        
        let videoComposition = AVMutableVideoComposition()
        
        // Set up basic composition properties
        if let track = originalVideoAsset.tracks(withMediaType: .video).first {
            let naturalSize = track.naturalSize
            let transform = track.preferredTransform
            
            // 🔧 FIX 4K: Calcolo corretto delle dimensioni per video 4K e tutti i formati
            var renderSize: CGSize
            
            // Analizza il transform per determinare l'orientamento
            let isPortrait = transform.b != 0 || transform.c != 0
            
            if isPortrait {
                // Video portrait: scambia width e height
                renderSize = CGSize(width: naturalSize.height, height: naturalSize.width)
            } else {
                // Video landscape: usa dimensioni naturali
                renderSize = naturalSize
            }
            
            // Assicurati che le dimensioni siano positive e multiple di 2 (requisito video)
            renderSize.width = max(2, ceil(abs(renderSize.width) / 2) * 2)
            renderSize.height = max(2, ceil(abs(renderSize.height) / 2) * 2)
            
            print("🎞️ [VideoEdit] 🎨 Video composition grain-only:")
            print("🎞️ [VideoEdit]    📹 Natural size: \(naturalSize)")
            print("🎞️ [VideoEdit]    📹 Transform: \(transform)")
            print("🎞️ [VideoEdit]    📹 Is portrait: \(isPortrait)")
            print("🎞️ [VideoEdit]    📹 Final render size: \(renderSize)")
            
            // Use final render size to maintain video quality and proper 4K display
            videoComposition.renderSize = renderSize
            
            // 🎯 MANTIENI IL FRAME RATE ORIGINALE: Usa nominalFrameRate ma con timescale corretto
            // Per evitare arrotondamenti, usa un timescale alto (600 o 1000)
            let originalFrameRate = track.nominalFrameRate
            let fps = originalFrameRate > 0 ? originalFrameRate : 30.0
            
            // Usa timescale alto per preservare frame rate frazionari (es. 29.97, 23.976)
            // 600 è lo standard usato da iOS per video NTSC
            let timescale: CMTimeScale = 600
            let frameDurationValue = Int64(Double(timescale) / Double(fps))
            videoComposition.frameDuration = CMTime(value: frameDurationValue, timescale: timescale)
            
            print("🎞️ [VideoEdit] Original FPS: \(fps), Frame duration: \(frameDurationValue)/\(timescale)")
            print("🎞️ [VideoEdit] Calculated FPS: \(Double(timescale) / Double(frameDurationValue))")
            
            // Create custom video composition instruction with only grain parameters
            let grainInstruction = VideoFilterInstruction(
                timeRange: CMTimeRange(start: .zero, duration: originalVideoAsset.duration),
                sourceTrackID: track.trackID,
                videoTransform: transform,
                filterName: nil, // No filter, only grain
                filterIndex: 0,
                brightness: brightness,
                contrast: contrast,
                saturation: saturation,
                blurIntensity: blurIntensity,
                exposure: exposure,
                shadows: shadows,
                highlights: highlights,
                temperature: temperature,
                tint: tint,
                filmGrainIntensity: filmGrainIntensity,
                filmGrainSize: filmGrainSize
                // grainType: selectedGrainType, // OLD GRAIN SYSTEM REMOVED
                // grainIntensity: grainIntensity // OLD GRAIN SYSTEM REMOVED
            )
            
            videoComposition.instructions = [grainInstruction]
            
            // Custom compositor for Core Image processing
            videoComposition.customVideoCompositorClass = VideoFilterCompositor.self
            
            // Apply the composition to the player
            print("🎞️ [VideoEdit] ✅ Applying grain-only video composition to player item")
            
            // 🔧 FIX: Apply new composition directly without clearing first to avoid flash/flicker
            playerItem.videoComposition = videoComposition
            
            // ⚡ INSTANT SAVE: Cache grain-only composition too
            preProcessedComposition = videoComposition
            isCompositionReady = true
            print("⚡ Grain-only composition cached for instant save")
            
            // 🔧 FIX 4K: Force player layer update after composition change
            DispatchQueue.main.async { [weak self] in
                self?.forcePlayerLayerUpdate()
            }
            
            // NEVER seek during playback to prevent errors - only when paused
            if !isPlaying {
                if let currentTime = player?.currentTime() {
                    player?.seek(to: currentTime, toleranceBefore: CMTime(seconds: 0.1, preferredTimescale: 600), toleranceAfter: CMTime(seconds: 0.1, preferredTimescale: 600))
                }
            } else {
                print("🎞️ [VideoEdit] ⚡ Applying grain during playback - no seek needed for seamless transition")
            }
        } else {
            print("❌ [VideoEdit] No video track found for grain composition")
        }
    }
    
    // RIMOSSO: Metodo per i controlli grana
    /*
    // Ricreare la barra dell'intensità per aggiornare il binding
    private func recreateGrainIntensityBar() {
        // Rimuovi la barra esistente
        grainIntensityBarHostingController?.view.removeFromSuperview()
        grainIntensityBarHostingController = nil
        
        // Crea una nuova barra con il binding corretto per permettere al cursore di funzionare
        let grainIntensityBarView = GrainIntensityBarView(
            intensity: Binding(
                get: { [weak self] in 
                    let value = self?.grainIntensity ?? 0.5
                    print("🎞️ [Recreate] Grain intensity getter: \(value)")
                    return value
                },
                set: { [weak self] newValue in 
                    print("🎞️ [Recreate] Grain intensity setter: \(newValue)")
                    self?.grainIntensity = newValue
                    self?.updateGrainIntensity(newValue)
                }
            ),
            isVisible: Binding(
                get: { [weak self] in self?.isGrainIntensityBarVisible ?? false },
                set: { [weak self] _ in }
            )
        ) { [weak self] newIntensity in
            print("🎞️ [Recreate] Grain intensity callback: \(newIntensity)")
            self?.updateGrainIntensity(newIntensity)
        }
        
        let hostingController = UIHostingController(rootView: grainIntensityBarView)
        hostingController.view.backgroundColor = UIColor.clear
        grainIntensityBarHostingController = hostingController
        
        // NON aggiungere la vista qui - sarà aggiunta in showGrainIntensityBarForVideo()
    }
    */

    // MARK: - Video Settings Persistence
    
    private func loadVideoSettings() {
        guard let settingsKey = videoSettingsKey,
              let data = UserDefaults.standard.data(forKey: settingsKey) else {
            print("🎬 No saved settings found for video: \(videoIdentifier ?? "unknown")")
            print("🎬 Settings key: \(videoSettingsKey ?? "nil")")
            return
        }
        
        do {
            let settings = try JSONDecoder().decode(VideoSettings.self, from: data)
            
            print("🎬 ✅ Loading saved video settings:")
            print("   🎨 Filter index: \(settings.filterIndex)")
            print("   🌾 Grain type: \(settings.grainType), intensity: \(settings.grainIntensity)")
            print("   📱 Before loading - current selectedFilterIndex: \(selectedFilterIndex)")
            
            // Apply loaded settings
            selectedFilterIndex = settings.filterIndex
            brightness = settings.brightness
            contrast = settings.contrast
            saturation = settings.saturation
            blurIntensity = settings.blurIntensity ?? 0.0
            exposure = settings.exposure
            highlights = settings.highlights
            shadows = settings.shadows
            temperature = settings.temperature
            tint = settings.tint
            gamma = settings.gamma
            filterFade = settings.filterFade
            
            // Load grain settings - OLD SYSTEM REMOVED
            /*
            if let grainType = String(rawValue: settings.grainType) {
                selectedGrainType = grainType
                grainIntensity = settings.grainIntensity
            }
            */
            
            // Load film grain settings
            filmGrainIntensity = settings.filmGrainIntensity
            filmGrainSize = settings.filmGrainSize
            
            print("   📱 After loading - new selectedFilterIndex: \(selectedFilterIndex)")
            print("   🎞️ Film grain: intensity=\(filmGrainIntensity), size=\(filmGrainSize)")
            print("✅ Video settings loaded successfully")
        } catch {
            print("❌ Failed to load video settings: \(error)")
        }
    }
    
    private func saveVideoSettings() {
        guard let settingsKey = videoSettingsKey else {
            print("⚠️ No video identifier - cannot save settings")
            return
        }
        
        let settings = VideoSettings(
            filterIndex: selectedFilterIndex,
            brightness: brightness,
            contrast: contrast,
            saturation: saturation,
            exposure: exposure,
            highlights: highlights,
            shadows: shadows,
            temperature: temperature,
            tint: tint,
            blurIntensity: blurIntensity,
            gamma: gamma,
            filterFade: filterFade,
            grainType: "none", // OLD GRAIN SYSTEM - DEFAULT VALUE
            grainIntensity: 0.0, // OLD GRAIN SYSTEM - DEFAULT VALUE
            filmGrainIntensity: filmGrainIntensity,
            filmGrainSize: filmGrainSize
        )
        
        do {
            let data = try JSONEncoder().encode(settings)
            UserDefaults.standard.set(data, forKey: settingsKey)
            print("✅ Video settings saved for: \(videoIdentifier ?? "unknown")")
            print("   🎨 Saved filter index: \(selectedFilterIndex)")
            // print("   🌾 Saved grain: \(selectedGrainType.rawValue) intensity: \(grainIntensity)") // OLD GRAIN SYSTEM
            print("   🎞️ Saved strumenti: grana=\(filmGrainIntensity), blur=\(blurIntensity), esposizione=\(exposure), alteLuci=\(highlights)")
        } catch {
            print("❌ Failed to save video settings: \(error)")
        }
    }
    
    // MARK: - Helper Methods
    
    /// Salva il video originale per permettere la retroattività futura
    private func saveOriginalVideoForRetroactivity(sourceURL: URL) {
        guard let identifier = videoIdentifier else {
            print("⚠️ Nessun identifier video - impossibile salvare per retroattività")
            return
        }
        
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let originalVideoURL = documentsDirectory.appendingPathComponent("original_video_\(identifier).mp4")
        
        // Se il video originale esiste già, non sovrascriverlo
        if FileManager.default.fileExists(atPath: originalVideoURL.path) {
            print("✅ Video originale già salvato per la retroattività: \(originalVideoURL)")
            return
        }
        
        print("💾 Salvando video originale per retroattività...")
        print("   📂 Source: \(sourceURL)")
        print("   📂 Destination: \(originalVideoURL)")
        
        do {
            try FileManager.default.copyItem(at: sourceURL, to: originalVideoURL)
            print("✅ Video originale salvato per retroattività: \(originalVideoURL)")
        } catch {
            print("❌ Errore nel salvare video originale: \(error)")
        }
    }
    
    /// Carica l'URL del video originale dal disco (se esiste)
    private func loadOriginalVideoURL(withIdentifier identifier: String) -> URL? {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let originalVideoURL = documentsDirectory.appendingPathComponent("original_video_\(identifier).mp4")
        
        print("🔍 DEBUG loadOriginalVideoURL:")
        print("   🆔 Identifier: \(identifier)")
        print("   📂 Cercando: \(originalVideoURL.path)")
        
        if FileManager.default.fileExists(atPath: originalVideoURL.path) {
            print("✅ Video originale trovato: \(originalVideoURL)")
            return originalVideoURL
        } else {
            print("❌ Video originale non trovato")
            return nil
        }
    }
    
    /// Versione statica del metodo per uso esterno
    private static func loadOriginalVideoURL(withIdentifier identifier: String) -> URL? {
        let documentsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let originalVideoURL = documentsDirectory.appendingPathComponent("original_video_\(identifier).mp4")
        
        print("🔍 DEBUG loadOriginalVideoURL (static):")
        print("   🆔 Identifier: \(identifier)")
        print("   📂 Cercando: \(originalVideoURL.path)")
        
        if FileManager.default.fileExists(atPath: originalVideoURL.path) {
            print("✅ Video originale trovato: \(originalVideoURL)")
            return originalVideoURL
        } else {
            print("❌ Video originale non trovato")
            return nil
        }
    }
    
    private func cancelAllOperations() {
        currentFilterOperation?.cancel()
        currentAdjustmentOperation?.cancel()
        adjustmentTimer?.invalidate()
        debounceTimer?.invalidate()
        
        // Cancel any pending filter applications
        pendingFilterIndex = nil
        isApplyingFilter = false
        isTransitioningFilter = false
    }
    
    private func performFinalCleanup() {
        // Memory cleanup
        let estimatedMemory = 100 * 1024 * 1024 // Rough estimate for video
        memoryManager.unregisterCacheUsage(estimatedMemory, identifier: "video_asset")
    }
    
    private func updateFiltersBarIfNeeded() {
        // Use the same approach as PhotoEditViewController: update only rootView, don't recreate controller
        guard let hostingController = filtersBarHostingController else {
            print("🔄 [VideoEdit] ⚠️ No filters bar controller found, setting up new one")
            setupFiltersBarWithManager()
            return
        }
        
        print("🔄 [VideoEdit] 🎨 Updating filters bar rootView with selectedIndex: \(selectedFilterIndex)")
        
        // Update only the rootView like PhotoEditViewController does - this preserves scroll position
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let newFiltersBarView = self.createVideoFiltersBarView()
            hostingController.rootView = AnyView(newFiltersBarView)
            print("🔄 [VideoEdit] ✅ Filters bar rootView updated without recreating container")
        }
    }
    
    private func refreshVideoFiltersBarUI() {
        guard let filtersBarHostingController = filtersBarHostingController else { return }
        
        print("🔄 refreshVideoFiltersBarUI con selectedFilterIndex: \(selectedFilterIndex)")
        
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            // Ricrea solo la vista con il nuovo index, come in PhotoEditViewController
            let newView = self.createVideoFiltersBarView()
            filtersBarHostingController.rootView = AnyView(newView)
        }
    }
}

// MARK: - Button Actions
extension VideoEditViewController {
    
    @objc private func cancelButtonTapped() {
        dismiss(animated: true)
    }
    
    @objc private func saveVideoButtonTapped() {
        print("🎬 SAVE BUTTON TAPPED - Starting instant save process...")
        print("🎬 Current video asset: \(currentVideoAsset)")
        print("🎬 Player item: \(String(describing: playerItem))")
        print("🎬 Video composition ready: \(isCompositionReady)")
        
        // Provide immediate haptic feedback
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        
        // ⚡ INSTANT SAVE: No loading indicator - immediate action like Tezza
        saveVideoInstantly()
    }
    
    private func showProgressIndicator() {
        // Create and show a simple alert with loading message
        progressAlert = UIAlertController(title: "Salvando video", message: "Applicando filtri e salvando...\n\n", preferredStyle: .alert)
        
        // Add activity indicator programmatically to the message area
        let loadingIndicator = UIActivityIndicatorView(style: .medium)
        loadingIndicator.hidesWhenStopped = true
        loadingIndicator.startAnimating()
        loadingIndicator.translatesAutoresizingMaskIntoConstraints = false
        
        progressAlert?.view.addSubview(loadingIndicator)
        NSLayoutConstraint.activate([
            loadingIndicator.centerXAnchor.constraint(equalTo: progressAlert!.view.centerXAnchor),
            loadingIndicator.bottomAnchor.constraint(equalTo: progressAlert!.view.bottomAnchor, constant: -50)
        ])
        
        present(progressAlert!, animated: true)
    }
    
    private func hideProgressIndicator() {
        progressAlert?.dismiss(animated: true) {
            self.progressAlert = nil
        }
    }
    

    
    // MARK: - Direct Video Save (Immediate)
    
    private func saveVideoDirectly() {
        print("🎬 INSTANT SAVE: Starting immediate video save (Tezza-style)...")
        
        // Instant save strategy: Use the current playerItem's composition
        // which is already being applied in real-time
        saveVideoInstantly()
    }
    
    private func saveVideoInstantly() {
        print("⚡ INSTANT SAVE: Implementing elegant video save...")
        
        // ✨ ELEGANT STRATEGY: Always show immediate success and return home
        // Let the HomeViewController handle the processing indicator
        
        if selectedFilterIndex == 0 && !hasAnyVideoAdjustments() {
            // No filters applied - save original
            startBackgroundSaveForOriginalVideo()
        } else {
            // Filters applied - save with processing
            startBackgroundSaveForFilteredVideo()
        }
        
        // Always return to home immediately with elegant feedback
        showElegantSuccessAndDismiss()
    }
    
    private func showElegantSuccessAndDismiss() {
        print("✨ ELEGANT: Showing success and returning home...")
        
        // Immediate haptic feedback
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        // Show elegant popup like PhotoEditViewController
        let popupSize: CGFloat = 110
        let popupView = UIView(frame: CGRect(x: 0, y: 0, width: popupSize, height: popupSize))
        popupView.backgroundColor = MOYAColors.buttons.withAlphaComponent(0.92)
        popupView.layer.cornerRadius = popupSize / 2
        popupView.layer.shadowColor = MOYAColors.uiElements.cgColor
        popupView.layer.shadowOffset = CGSize(width: 0, height: 4)
        popupView.layer.shadowRadius = 12
        popupView.layer.shadowOpacity = 0.18
        popupView.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        popupView.alpha = 0.0
        popupView.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)

        // Checkmark
        let checkmark = UIImageView(image: UIImage(systemName: "checkmark")?.withConfiguration(UIImage.SymbolConfiguration(pointSize: 38, weight: .bold)))
        checkmark.tintColor = MOYAColors.uiElements
        checkmark.contentMode = .scaleAspectFit
        checkmark.translatesAutoresizingMaskIntoConstraints = false
        popupView.addSubview(checkmark)

        NSLayoutConstraint.activate([
            checkmark.centerXAnchor.constraint(equalTo: popupView.centerXAnchor),
            checkmark.centerYAnchor.constraint(equalTo: popupView.centerYAnchor),
            checkmark.widthAnchor.constraint(equalToConstant: 44),
            checkmark.heightAnchor.constraint(equalToConstant: 44)
        ])

        view.addSubview(popupView)
        popupView.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)

        UIView.animate(withDuration: 0.32, delay: 0, usingSpringWithDamping: 0.78, initialSpringVelocity: 0.45, options: [.curveEaseOut], animations: {
            popupView.alpha = 1.0
            popupView.transform = .identity
        }, completion: { _ in
            UIView.animate(withDuration: 0.22, delay: 0.7, options: [], animations: {
                popupView.alpha = 0.0
            }, completion: { _ in
                popupView.removeFromSuperview()
            })
        })
        
        // Return to home after animation completes
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            self?.dismiss(animated: true)
        }
    }
    
    private func startBackgroundSaveForOriginalVideo() {
        print("📁 ELEGANT: Starting background save for original video...")
        
        guard let urlAsset = currentVideoAsset as? AVURLAsset else {
            startBackgroundSaveForFilteredVideo()
            return
        }
        
        let originalURL = urlAsset.url
        
        // 🔧 RETROATTIVITÀ: Salva il video originale per permettere la retroattività futura
        saveOriginalVideoForRetroactivity(sourceURL: originalURL)
        
        // Post notification to HomeViewController to show processing indicator
        NotificationCenter.default.post(name: NSNotification.Name("VideoSaveStarted"), object: nil, userInfo: [
            "isOriginal": true,
            "estimatedDuration": 2.0, // Quick copy
            "videoURL": originalURL
        ])
        
        DispatchQueue.global(qos: .userInitiated).async {
            let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            let destinationURL = documentsPath.appendingPathComponent("elegant_original_\(Date().timeIntervalSince1970).mov")
            
            do {
                if FileManager.default.fileExists(atPath: destinationURL.path) {
                    try FileManager.default.removeItem(at: destinationURL)
                }
                
                try FileManager.default.copyItem(at: originalURL, to: destinationURL)
                print("✅ Original video copied successfully")
                
                DispatchQueue.main.async {
                    // Generate thumbnail for the video
                    let asset = AVAsset(url: destinationURL)
                    let imageGenerator = AVAssetImageGenerator(asset: asset)
                    imageGenerator.appliesPreferredTrackTransform = true
                    let time = CMTime(seconds: 1.0, preferredTimescale: 600)
                    
                    if let cgImage = try? imageGenerator.copyCGImage(at: time, actualTime: nil) {
                        let thumbnail = UIImage(cgImage: cgImage)
                        
                        // Use callback to show in gallery instead of saving to photo library
                        self.onVideoEdited?(destinationURL, thumbnail)
                    }
                    
                    // Notify completion
                    NotificationCenter.default.post(name: NSNotification.Name("VideoSaveCompleted"), object: nil, userInfo: [
                        "success": true
                    ])
                }
                
            } catch {
                print("❌ Copy failed: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: NSNotification.Name("VideoSaveCompleted"), object: nil, userInfo: [
                        "success": false
                    ])
                }
            }
        }
    }
    
    private func startBackgroundSaveForFilteredVideo() {
        print("🎨 ELEGANT: Starting background save for filtered video...")
        
        // 🔧 RETROATTIVITÀ: Salva il video originale per permettere la retroattività futura
        if let urlAsset = currentVideoAsset as? AVURLAsset {
            saveOriginalVideoForRetroactivity(sourceURL: urlAsset.url)
        }
        
        // Post notification to HomeViewController to show processing indicator
        var notificationUserInfo: [String: Any] = [
            "isOriginal": false,
            "estimatedDuration": 30.0 // Longer for filtering
        ]
        
        // Includi l'URL del video per identificarlo correttamente
        if let urlAsset = currentVideoAsset as? AVURLAsset {
            notificationUserInfo["videoURL"] = urlAsset.url
        }
        
        NotificationCenter.default.post(name: NSNotification.Name("VideoSaveStarted"), object: nil, userInfo: notificationUserInfo)
        
        let videoAssetToSave = currentVideoAsset
        let compositionToSave = isCompositionReady ? preProcessedComposition : playerItem?.videoComposition
        
        DispatchQueue.global(qos: .background).async {
            // 🚀 MEMORY FIX: Use autoreleasepool for export to prevent memory buildup
            autoreleasepool {
                // 🚀 HIGH QUALITY: Always use highest quality for better user experience
                let presetName = AVAssetExportPresetHighestQuality
                
                guard let exportSession = AVAssetExportSession(
                    asset: videoAssetToSave,
                    presetName: presetName
                ) else {
                    print("❌ Export session creation failed")
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: NSNotification.Name("VideoSaveCompleted"), object: nil, userInfo: [
                            "success": false
                        ])
                    }
                    return
                }
                
                // Configure export for MAXIMUM QUALITY
                exportSession.outputFileType = .mp4
                exportSession.shouldOptimizeForNetworkUse = false  // Don't compress for streaming
                exportSession.canPerformMultiplePassesOverSourceMediaData = true  // Better quality encoding
                
                let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                let outputURL = documentsPath.appendingPathComponent("elegant_filtered_\(Date().timeIntervalSince1970).mp4")
                exportSession.outputURL = outputURL
                
                if let composition = compositionToSave {
                    exportSession.videoComposition = composition
                }
            
            // Start export
            let semaphore = DispatchSemaphore(value: 0)
            exportSession.exportAsynchronously {
                semaphore.signal()
            }
                semaphore.wait()
                
                if exportSession.status == .completed,
                   let outputURL = exportSession.outputURL {
                    print("✅ Filtered video exported successfully")
                    
                    DispatchQueue.main.async {
                        // Generate thumbnail for the video
                        let asset = AVAsset(url: outputURL)
                        let imageGenerator = AVAssetImageGenerator(asset: asset)
                        imageGenerator.appliesPreferredTrackTransform = true
                        let time = CMTime(seconds: 1.0, preferredTimescale: 600)
                        
                        if let cgImage = try? imageGenerator.copyCGImage(at: time, actualTime: nil) {
                            let thumbnail = UIImage(cgImage: cgImage)
                            
                            // Use callback to show in gallery instead of saving to photo library
                            self.onVideoEdited?(outputURL, thumbnail)
                        }
                        
                        // Notify completion
                        NotificationCenter.default.post(name: NSNotification.Name("VideoSaveCompleted"), object: nil, userInfo: [
                            "success": true
                        ])
                    }
                } else {
                    print("❌ Export failed: \(exportSession.error?.localizedDescription ?? "Unknown")")
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: NSNotification.Name("VideoSaveCompleted"), object: nil, userInfo: [
                            "success": false
                        ])
                    }
                }
            } // End autoreleasepool
        }
    }
    
    private func saveOriginalVideoInstantly() {
        print("🚀 INSTANT SAVE: Saving original video (no processing needed)...")
        
        // Get the original video URL directly
        guard let urlAsset = currentVideoAsset as? AVURLAsset else {
            print("❌ Cannot get original URL - falling back to export")
            saveFilteredVideoWithPreviewQuality()
            return
        }
        
        let originalURL = urlAsset.url
        print("🚀 Original video URL: \(originalURL)")
        
        // Copy original file to Documents for Photos Library save
        startBackgroundSaveForOriginalVideo()
    }
    
    private func saveFilteredVideoWithPreviewQuality() {
        print("🚀 INSTANT SAVE: Using PREVIEW QUALITY for speed...")
        
        // 🎯 TEZZA STRATEGY: Show success immediately and process in background
        showSuccessAndDismissImmediately()
        
        // Continue processing in background for the actual save
        processVideoInBackground()
    }
    
    private func showSuccessAndDismissImmediately() {
        print("⚡ INSTANT UX: Showing immediate success like Tezza...")
        
        // Immediate haptic feedback
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        // Show brief success indicator
        let successView = UIView()
        successView.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.9)
        successView.layer.cornerRadius = 8
        successView.translatesAutoresizingMaskIntoConstraints = false
        
        let label = UILabel()
        label.text = "Video Salvato ✓"
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.translatesAutoresizingMaskIntoConstraints = false
        
        successView.addSubview(label)
        view.addSubview(successView)
        
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: successView.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: successView.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: successView.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: successView.trailingAnchor, constant: -16),
            
            successView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            successView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -100),
            successView.heightAnchor.constraint(equalToConstant: 44)
        ])
        
        // Fade in quickly
        successView.alpha = 0
        UIView.animate(withDuration: 0.2) {
            successView.alpha = 1
        }
        
        // Dismiss after 1 second
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            UIView.animate(withDuration: 0.3, animations: {
                successView.alpha = 0
            }) { _ in
                successView.removeFromSuperview()
                // Return to HomeViewController immediately
                self?.dismiss(animated: true)
            }
        }
    }
    
    private func processVideoInBackground() {
        // This method is no longer needed - replaced with elegant notifications
        print("🔄 DEPRECATED: This method has been replaced with elegant background saving")
    }
    
    private func saveToPhotoLibraryInBackground(url: URL) {
        PHPhotoLibrary.requestAuthorization { status in
            guard status == .authorized else {
                print("❌ Photo library authorization denied in background")
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: NSNotification.Name("VideoSaveCompleted"), object: nil, userInfo: [
                        "success": false
                    ])
                }
                return
            }
            
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { success, error in
                if success {
                    print("✅ Video saved to photo library in background")
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: NSNotification.Name("VideoSaveCompleted"), object: nil, userInfo: [
                            "success": true
                        ])
                    }
                } else {
                    print("❌ Background photo library save failed: \(error?.localizedDescription ?? "Unknown")")
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(name: NSNotification.Name("VideoSaveCompleted"), object: nil, userInfo: [
                            "success": false
                        ])
                    }
                }
                
                // Clean up temporary file
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
    
    // MARK: - Deprecated Methods (Cleaned Up)
    
    private func setupInstantExportSession(_ exportSession: AVAssetExportSession, composition: AVVideoComposition?) {
        print("⚡ SETUP EXPORT SESSION: Starting configuration...")
        
        // ⚡ AGGRESSIVE OPTIMIZATION for Tezza-style instant save
        exportSession.outputFileType = .mp4
        
        // Create output URL in optimized location
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let outputURL = documentsPath.appendingPathComponent("instant_video_\(Date().timeIntervalSince1970).mp4")
        exportSession.outputURL = outputURL
        
        print("⚡ OUTPUT URL SET: \(outputURL)")
        
        // Apply the pre-cached composition (this is the secret to speed!)
        if let composition = composition {
            exportSession.videoComposition = composition
            print("⚡ INSTANT SAVE: Using optimized composition (already processed)")
        } else {
            print("⚡ INSTANT SAVE: No composition - exporting original video")
        }
        
        // MAXIMUM SPEED SETTINGS - Tezza-style optimizations
        exportSession.shouldOptimizeForNetworkUse = false  // Skip web optimization for speed
        exportSession.canPerformMultiplePassesOverSourceMediaData = false  // Single pass only
        
        // Additional speed optimizations
        if #available(iOS 15.0, *) {
            exportSession.canPerformMultiplePassesOverSourceMediaData = false
        }
        
        print("⚡ INSTANT export session configured with MAXIMUM SPEED settings")
        print("⚡ Ready to start export to: \(outputURL)")
    }
    
    private func handleInstantExportCompletion(_ exportSession: AVAssetExportSession) {
        switch exportSession.status {
        case .completed:
            if let outputURL = exportSession.outputURL {
                print("⚡ INSTANT SAVE COMPLETED - Video saved instantly!")
                // Save to photo library without any UI feedback - just like Tezza
                saveVideoToPhotoLibraryInstantly(url: outputURL)
            } else {
                print("❌ Export completed but no output URL")
                showSaveErrorAlert(message: "Errore durante il salvataggio del video")
            }
        case .failed:
            print("❌ Export failed: \(exportSession.error?.localizedDescription ?? "Unknown error")")
            showSaveErrorAlert(message: "Errore durante il salvataggio del video")
        case .cancelled:
            print("⚠️ Export cancelled")
        default:
            print("⚠️ Export status: \(exportSession.status)")
        }
    }
    
    private func saveVideoToPhotoLibraryInstantly(url: URL) {
        print("📸 SAVE TO PHOTO LIBRARY: Starting authorization check...")
        
        PHPhotoLibrary.requestAuthorization { [weak self] status in
            print("📸 AUTHORIZATION STATUS: \(status.rawValue)")
            
            guard status == .authorized else {
                print("❌ AUTHORIZATION DENIED: Status = \(status)")
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: NSNotification.Name("VideoSaveCompleted"), object: nil, userInfo: [
                        "success": false
                    ])
                }
                return
            }
            
            print("✅ AUTHORIZATION GRANTED: Starting photo library save...")
            
            PHPhotoLibrary.shared().performChanges({
                print("📸 CREATING ASSET REQUEST: \(url)")
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { [weak self] success, error in
                print("📸 PHOTO LIBRARY SAVE RESULT: Success = \(success)")
                if let error = error {
                    print("❌ PHOTO LIBRARY ERROR: \(error.localizedDescription)")
                }
                
                DispatchQueue.main.async {
                    if success {
                        print("⚡ Video saved to photo library instantly!")
                        // Show final success notification
                        NotificationCenter.default.post(name: NSNotification.Name("VideoSaveCompleted"), object: nil, userInfo: [
                            "success": true
                        ])
                    } else {
                        print("❌ Failed to save to photo library: \(error?.localizedDescription ?? "Unknown error")")
                        NotificationCenter.default.post(name: NSNotification.Name("VideoSaveCompleted"), object: nil, userInfo: [
                            "success": false
                        ])
                    }
                }
                
                // Clean up temporary file
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
    
    private func showSuccessAndDismiss() {
        // Show success message with haptic feedback
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
        
        // Create success alert
        let alert = UIAlertController(
            title: "✅ Video Salvato",
            message: "Il video è stato salvato nella galleria con successo!",
            preferredStyle: .alert
        )
        
        // Add OK action that dismisses to home
        alert.addAction(UIAlertAction(title: "OK", style: .default) { [weak self] _ in
            // Return to HomeViewController
            self?.dismiss(animated: true)
        })
        
        // Present the alert
        present(alert, animated: true)
        
        // Auto-dismiss after 2 seconds if user doesn't tap OK
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            if alert.presentingViewController != nil {
                alert.dismiss(animated: true) {
                    self?.dismiss(animated: true)
                }
            }
        }
    }
    
    private func showBriefSuccessIndicator() {
        // Very brief success indicator like Tezza - just a quick visual confirmation
        let successView = UIView()
        successView.backgroundColor = UIColor.systemGreen.withAlphaComponent(0.9)
        successView.layer.cornerRadius = 8
        successView.translatesAutoresizingMaskIntoConstraints = false
        
        let label = UILabel()
        label.text = "Video Salvato ✓"
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.translatesAutoresizingMaskIntoConstraints = false
        
        successView.addSubview(label)
        view.addSubview(successView)
        
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: successView.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: successView.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: successView.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: successView.trailingAnchor, constant: -16),
            
            successView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            successView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -100),
            successView.heightAnchor.constraint(equalToConstant: 44)
        ])
        
        // Fade in quickly
        successView.alpha = 0
        UIView.animate(withDuration: 0.2) {
            successView.alpha = 1
        }
        
        // Fade out after brief display
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            UIView.animate(withDuration: 0.3, animations: {
                successView.alpha = 0
            }) { _ in
                successView.removeFromSuperview()
            }
        }
    }
    
    private func handleInstantSaveSuccess(outputURL: URL) {
        // Generate thumbnail quickly
        let thumbnail = generateVideoThumbnail(from: outputURL, at: 1.0) ?? UIImage()
        
        // Save to Photos Library instantly
        saveVideoToPhotosLibrary(url: outputURL)
        
        // Call completion callback immediately
        onVideoEdited?(outputURL, thumbnail)
        
        // Show success message
        showSaveSuccessAlert()
        
        print("⚡ INSTANT SAVE COMPLETED: Video processing finished instantly")
    }
    
    private func saveOriginalVideoDirectly() {
        print("🎬 DIRECT SAVE: Saving original video...")
        
        // Get the original video URL
        guard let assetURL = getOriginalVideoURL() else {
            hideProgressIndicator()
            showExportErrorAlert(message: "Cannot access original video")
            return
        }
        
        // Generate thumbnail immediately
        let thumbnail = generateVideoThumbnail(from: assetURL) ?? UIImage()
        
        // Call completion callback immediately
        DispatchQueue.main.async { [weak self] in
            self?.hideProgressIndicator()
            self?.onVideoEdited?(assetURL, thumbnail)
            
            // Show success and dismiss
            self?.showSaveSuccessAlert()
        }
    }
    
    private func saveFilteredVideoDirectly() {
        print("🎬 DIRECT SAVE: Creating filtered video...")
        
        // Quick export with current filter
        exportVideoWithFilters()
    }
    
    private func getOriginalVideoURL() -> URL? {
        // Try to get URL from AVAsset
        if let urlAsset = originalVideoAsset as? AVURLAsset {
            return urlAsset.url
        }
        
        // Fallback: create temporary file with current video
        return createTemporaryVideoFile()
    }
    
    private func createTemporaryVideoFile() -> URL? {
        // Create a temporary file URL
        let tempDirectory = FileManager.default.temporaryDirectory
        let tempURL = tempDirectory.appendingPathComponent("temp_video_\(UUID().uuidString).mp4")
        
        // For now, return the temp URL - this would need proper implementation
        // based on how the original video is stored
        return tempURL
    }

    // MARK: - Video Export Methods (Fallback)
    
    private func exportVideoWithFilters() {
        print("🎬 Starting video export with filters...")
        
        // Create export session
        guard let exportSession = createExportSession() else {
            hideProgressIndicator()
            showExportErrorAlert(message: "Failed to create export session")
            return
        }
        
        // Setup export session
        setupExportSession(exportSession)
        
        // Start export
        exportSession.exportAsynchronously { [weak self] in
            DispatchQueue.main.async {
                self?.handleExportCompletion(exportSession)
            }
        }
    }
    
    private func createExportSession() -> AVAssetExportSession? {
        guard let exportSession = AVAssetExportSession(
            asset: originalVideoAsset,
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            print("❌ Failed to create AVAssetExportSession")
            return nil
        }
        
        return exportSession
    }
    
    private func setupExportSession(_ exportSession: AVAssetExportSession) {
        // Set output file type
        exportSession.outputFileType = .mp4
        
        // Set quality settings for maximum quality
        exportSession.shouldOptimizeForNetworkUse = false
        exportSession.canPerformMultiplePassesOverSourceMediaData = true
        
        // Create output URL
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let outputURL = documentsPath.appendingPathComponent("edited_video_\(UUID().uuidString).mp4")
        exportSession.outputURL = outputURL
        
        // Apply video composition if filters are active
        if selectedFilterIndex > 0 || hasAnyVideoAdjustments() {
            exportSession.videoComposition = createFinalVideoComposition()
        }
        
        print("🎬 Export session configured with output URL: \(outputURL)")
    }
    
    private func createFinalVideoComposition() -> AVMutableVideoComposition? {
        guard let track = originalVideoAsset.tracks(withMediaType: .video).first else {
            return nil
        }
        
        let videoComposition = AVMutableVideoComposition()
        let naturalSize = track.naturalSize
        let transform = track.preferredTransform
        
        // Determine the correct size and transform
        let videoSize = naturalSize.applying(transform)
        let renderSize = CGSize(width: abs(videoSize.width), height: abs(videoSize.height))
        
        // Use original render size to maintain proper aspect ratio and avoid zoom
        videoComposition.renderSize = renderSize
        
        // 🎯 MANTIENI IL FRAME RATE ORIGINALE: Usa nominalFrameRate con timescale corretto
        // Per evitare arrotondamenti, usa un timescale alto (600 o 1000) durante l'esportazione
        let originalFrameRate = track.nominalFrameRate
        let fps = originalFrameRate > 0 ? originalFrameRate : 30.0
        
        // Usa timescale alto per preservare frame rate frazionari (es. 29.97, 23.976)
        // 600 è lo standard usato da iOS per video NTSC
        let timescale: CMTimeScale = 600
        let frameDurationValue = Int64(Double(timescale) / Double(fps))
        videoComposition.frameDuration = CMTime(value: frameDurationValue, timescale: timescale)
        
        print("🎬 Export - Original FPS: \(fps), Frame duration: \(frameDurationValue)/\(timescale)")
        print("🎬 Export - Calculated FPS: \(Double(timescale) / Double(frameDurationValue))")
        
        // Create custom video composition instruction with filter parameters
        let instruction = VideoFilterInstruction(
            timeRange: CMTimeRange(start: .zero, duration: originalVideoAsset.duration),
            sourceTrackID: track.trackID,
            videoTransform: transform,
            filterName: filterManager.filterName(at: selectedFilterIndex),
            filterIndex: selectedFilterIndex,
            brightness: brightness,
            contrast: contrast,
            saturation: saturation,
            blurIntensity: blurIntensity,
            exposure: exposure,
            shadows: shadows,
            highlights: highlights,
            temperature: temperature,
            tint: tint,
            filmGrainIntensity: filmGrainIntensity,
            filmGrainSize: filmGrainSize
            // grainType: selectedGrainType, // OLD GRAIN SYSTEM REMOVED
            // grainIntensity: grainIntensity // OLD GRAIN SYSTEM REMOVED
        )
        
        videoComposition.instructions = [instruction]
        
        // Custom compositor for Core Image filters
        videoComposition.customVideoCompositorClass = VideoFilterCompositor.self
        
        return videoComposition
    }
    
    private func hasAnyVideoAdjustments() -> Bool {
        return brightness != 0.0 || contrast != 1.0 || saturation != 1.0 ||
               blurIntensity > 0.0 || exposure != 0.0 || shadows != 0.0 || highlights != 0.0 ||
               temperature != 0.0 || tint != 0.0 || filmGrainIntensity > 0.0
               // || selectedGrainType != .none || grainIntensity > 0.0 // OLD GRAIN SYSTEM REMOVED
    }
    

    
    private func handleExportCompletion(_ exportSession: AVAssetExportSession) {
        hideProgressIndicator()
        
        switch exportSession.status {
        case .completed:
            print("✅ Video export completed successfully")
            handleExportSuccess(outputURL: exportSession.outputURL!)
            
        case .failed:
            print("❌ Video export failed: \(exportSession.error?.localizedDescription ?? "Unknown error")")
            showExportErrorAlert(message: exportSession.error?.localizedDescription ?? "Export failed")
            
        case .cancelled:
            print("⚠️ Video export was cancelled")
            showExportErrorAlert(message: "Export was cancelled")
            
        default:
            print("⚠️ Video export finished with unknown status: \(exportSession.status.rawValue)")
            showExportErrorAlert(message: "Export finished with unknown status")
        }
    }
    
    private func handleExportSuccess(outputURL: URL) {
        DispatchQueue.main.async {
            // Generate thumbnail for the video
            guard let thumbnail = self.generateVideoThumbnail(from: outputURL) else {
                self.showExportErrorAlert(message: "Failed to generate video thumbnail")
                return
            }
            
            // Call completion callback with video URL and thumbnail
            // HomeViewController will create the ImageItem internally
            self.onVideoEdited?(outputURL, thumbnail)
            
            // Provide haptic feedback
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            
            // Show success message and dismiss
            self.showSaveSuccessAlert()
        }
    }
    
    private func saveVideoToPhotosLibrary(url: URL) {
        // Check authorization
        PHPhotoLibrary.requestAuthorization { status in
            DispatchQueue.main.async {
                switch status {
                case .authorized, .limited:
                    // Save the video
                    PHPhotoLibrary.shared().performChanges({
                        PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
                    }) { success, error in
                        DispatchQueue.main.async {
                            if success {
                                print("✅ Video saved to Photos library successfully")
                                self.showSaveSuccessAlert()
                            } else {
                                print("❌ Failed to save video: \(error?.localizedDescription ?? "Unknown error")")
                                self.showSaveErrorAlert(message: error?.localizedDescription ?? "Failed to save video")
                            }
                        }
                    }
                    
                case .denied, .restricted:
                    self.showSaveErrorAlert(message: "Access to photo library is required to save videos")
                    
                case .notDetermined:
                    self.showSaveErrorAlert(message: "Photo library access not determined")
                    
                @unknown default:
                    self.showSaveErrorAlert(message: "Unknown photo library authorization status")
                }
            }
        }
    }
    
    private func showSaveSuccessAlert() {
        let alert = UIAlertController(
            title: "Video Salvato",
            message: "Il video è stato salvato nella tua galleria foto con successo!",
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
            self.dismiss(animated: true)
        })
        
        present(alert, animated: true)
    }
    
    private func showSaveErrorAlert(message: String) {
        let alert = UIAlertController(
            title: "Errore nel Salvataggio",
            message: message,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    private func showExportErrorAlert(message: String) {
        let alert = UIAlertController(
            title: "Errore nell'Export",
            message: message,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    // MARK: - Export UI Helpers
    
    private func showExportProgressIndicator() {
        // Create and show progress indicator
        let progressView = UIView()
        progressView.backgroundColor = UIColor.black.withAlphaComponent(0.8)
        progressView.layer.cornerRadius = 12
        progressView.tag = 9999 // Tag for easy removal
        progressView.translatesAutoresizingMaskIntoConstraints = false
        
        let activityIndicator = UIActivityIndicatorView(style: .large)
        activityIndicator.color = .white
        activityIndicator.startAnimating()
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        
        let label = UILabel()
        label.text = "Esportando video..."
        label.textColor = .white
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        
        progressView.addSubview(activityIndicator)
        progressView.addSubview(label)
        view.addSubview(progressView)
        
        NSLayoutConstraint.activate([
            progressView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            progressView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            progressView.widthAnchor.constraint(equalToConstant: 200),
            progressView.heightAnchor.constraint(equalToConstant: 100),
            
            activityIndicator.centerXAnchor.constraint(equalTo: progressView.centerXAnchor),
            activityIndicator.topAnchor.constraint(equalTo: progressView.topAnchor, constant: 20),
            
            label.centerXAnchor.constraint(equalTo: progressView.centerXAnchor),
            label.topAnchor.constraint(equalTo: activityIndicator.bottomAnchor, constant: 12),
            label.leadingAnchor.constraint(equalTo: progressView.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: progressView.trailingAnchor, constant: -12)
        ])
    }
    
    // MARK: - Filters Bar Setup
    
    private func setupFiltersBarWithManager() {
        print("🎨 Setting up filters bar for video with selectedIndex: \(selectedFilterIndex)...")
        
        // Create video-specific filters bar using the existing PhotoEditFiltersBarView
        let filtersBarView = createVideoFiltersBarView()
        let hostingController = UIHostingController(rootView: AnyView(filtersBarView))
        
        // Configure hosting controller
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        
        // Add to view hierarchy
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Set constraints for filters bar at bottom (moved lower)
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -10),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
        
        self.filtersBarHostingController = hostingController
        print("✅ Video filters bar setup completed with selectedIndex: \(selectedFilterIndex)")
    }
    
    private func createVideoFiltersBarView() -> PhotoEditFiltersBarView {
        print("🏗️ Creando VideoEditFiltersBarView con selectedFilterIndex: \(selectedFilterIndex)")
        return PhotoEditFiltersBarView(
            selectedIndex: Binding(
                get: { [weak self] in
                    let currentIndex = self?.selectedFilterIndex ?? 0
                    print("📖 VideoEditFiltersBarView binding GET called: \(currentIndex)")
                    return currentIndex
                },
                set: { [weak self] newIndex in
                    guard let self = self else { return }
                    print("📝 VideoEditFiltersBarView binding SET called: \(newIndex) (old: \(self.selectedFilterIndex))")
                    if self.selectedFilterIndex != newIndex {
                        print("✅ Updating selectedFilterIndex from \(self.selectedFilterIndex) to \(newIndex)")
                        self.selectedFilterIndex = newIndex
                        print("✅ selectedFilterIndex aggiornato a: \(self.selectedFilterIndex)")
                        self.applyVideoFilter(at: newIndex)
                        self.saveVideoSettings()
                    } else {
                        print("⚠️ Binding SET called but index is the same: \(newIndex)")
                    }
                }
            ),
            onFilterSelected: { [weak self] index in
                guard let self = self else { return }
                print("🎨 Video filter selected via callback: \(index)")
                
                // Check for valid index like PhotoEditViewController does
                guard index >= 0 && index < self.filters.count else {
                    print("❌ Indice filtro non valido: \(index)")
                    return
                }
                
                // Update selected filter index immediately
                self.selectedFilterIndex = index
                
                // Feedback aptico immediato
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
                
                // Aggiorna l'UI subito per responsività (same as PhotoEditViewController)
                self.filtersBarHostingController?.rootView = AnyView(self.createVideoFiltersBarView())
                
                // Apply filter and save settings
                self.selectVideoFilter(at: index)
            },
            onPremiumRequired: { [weak self] in
                guard let self = self else { return }
                print("💎 VideoEdit - Richiesto premium per cartella filtri")
                self.showPremiumRequiredForFoldersAlert()
            },
            isCurrentPhotoUnlocked: self.isCurrentVideoUnlocked
        )
    }
    
    private func selectVideoFilter(at index: Int) {
        NSLog("🎬 [VideoEdit] selectVideoFilter chiamato con indice: \(index), attuale: \(selectedFilterIndex)")
        
        // Save settings immediately when filter changes
        saveVideoSettings()
        
        // Pre-compile the filter for smooth video playback (VSCO-style optimization)
        if let filterName = filterManager.filterName(at: index) {
            VideoFilterCache.shared.preCompileFilter(named: filterName) { [weak self] success in
                if success {
                    print("🔥 VideoEdit: Filter '\(filterName)' pre-compiled for smooth video!")
                }
                
                // Apply filter to video player in real-time
                DispatchQueue.main.async {
                    self?.applyVideoFilter(at: index)
                }
            }
        } else {
            // Apply filter immediately for non-CUBE filters
            applyVideoFilter(at: index)
        }
        
        // Provide haptic feedback
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }
    
    private func applyVideoFilter(at index: Int) {
        // Performance optimized filter application with debouncing
        print("🎬 [VideoEdit] applyVideoFilter chiamato con indice: \(index)")
        print("🎬 [VideoEdit] 📱 Current selectedFilterIndex: \(selectedFilterIndex) -> updating to: \(index)")
        
        // Update selectedFilterIndex immediately for UI consistency
        selectedFilterIndex = index
        
        // Cancel previous debounce timer
        debounceTimer?.invalidate()
        
        // Store pending filter index
        pendingFilterIndex = index
        
        // Skip if same filter is already applied
        if index == lastAppliedFilterIndex && !isTransitioningFilter {
            print("🎬 [VideoEdit] ⚡ Filter already applied, skipping")
            return
        }
        
        // Prevenzione loop infinito
        guard !isApplyingFilter else {
            print("🎬 [VideoEdit] ⚠️  Prevenzione loop infinito - filtro già in applicazione")
            return
        }
        
        guard index >= 0 && index < filters.count else { 
            print("🎬 [VideoEdit] ❌ Invalid filter index: \(index), available: \(filters.count)")
            return 
        }
        
        // Debounce rapid filter changes for better performance
        debounceTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: false) { [weak self] _ in
            self?.applyFilterDebounced()
        }
    }
    
    private func applyFilterDebounced() {
        guard let index = pendingFilterIndex else { return }
        
        // Block filter application while filters are still loading
        if isLoadingFilters {
            print("⏸️ VideoEdit: Filter application blocked - filters still loading...")
            return
        }
        
        // Clear pending
        pendingFilterIndex = nil
        
        // Skip if already applied
        if index == lastAppliedFilterIndex && !isTransitioningFilter {
            return
        }
        
        isApplyingFilter = true
        isTransitioningFilter = true
        
        print("🎬 [VideoEdit] 🎨 Applying debounced video filter at index: \(index)")
        
        // Apply on background queue to avoid UI blocking
        filterApplicationQueue.async { [weak self] in
            guard let self = self else { return }
            
            DispatchQueue.main.async {
                if index == 0 {
                    // Remove all filters (normal)
                    print("🎬 [VideoEdit] 🔄 Removing video composition (normal filter)")
                    self.removeVideoCompositionOptimized()
                } else {
                    // Apply filter using video composition
                    print("🎬 [VideoEdit] 🔄 Creating video composition with filter")
                    self.createVideoCompositionWithFilterOptimized(at: index)
                }
                
                // Update tracking
                self.lastAppliedFilterIndex = index
                self.isApplyingFilter = false
                self.isTransitioningFilter = false
                
                // Save settings for retroactive editing
                self.saveVideoSettings()
                
                // Note: UI selection is automatically updated through binding - no need to manually refresh
            }
        }
    }
    
    private func removeVideoComposition() {
        NSLog("🔄 [VideoEdit] Removing video composition (normal filter)")
        // Force reset of video composition
        playerItem.videoComposition = nil
        
        // Force seek to refresh the player
        if let currentTime = player?.currentTime() {
            player?.seek(to: currentTime, toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }
    
    private func removeVideoCompositionOptimized() {
        print("🔄 [VideoEdit] Removing video composition (optimized)")
        
        // Clear cached composition for instant save
        preProcessedComposition = nil
        isCompositionReady = false
        print("⚡ Cleared cached composition - will rebuild on next filter application")
        
        // 🔧 CRITICAL FIX: Force player item replacement to ensure original video shows
        let currentTime = player?.currentTime() ?? .zero
        let wasPlaying = isPlaying
        
        print("🔄 [VideoEdit] Replacing player item to show original video")
        print("   📍 Current time: \(currentTime.seconds)s, was playing: \(wasPlaying)")
        
        // Remove observers from current player item
        playerItem?.removeObserver(self, forKeyPath: "status")
        
        // Temporarily pause if playing
        if wasPlaying {
            player?.pause()
            isPlaying = false
        }
        
        // Replace player item with fresh one from original asset
        let newPlayerItem = AVPlayerItem(asset: originalVideoAsset)
        player?.replaceCurrentItem(with: newPlayerItem)
        playerItem = newPlayerItem
        
        // Add observers to new player item
        playerItem?.addObserver(self, forKeyPath: "status", options: [.new], context: nil)
        
        // Seek to previous position and resume playback if needed
        player?.seek(to: currentTime, toleranceBefore: CMTime(seconds: 0.1, preferredTimescale: 600), toleranceAfter: CMTime(seconds: 0.1, preferredTimescale: 600)) { [weak self] finished in
            DispatchQueue.main.async {
                if finished && wasPlaying {
                    self?.player?.play()
                    self?.isPlaying = true
                }
                print("🔄 [VideoEdit] ✅ Player restored to original video at \(currentTime.seconds)s")
            }
        }
        
        // 🔧 FIX 4K: Force player layer update after removing composition
        DispatchQueue.main.async { [weak self] in
            self?.forcePlayerLayerUpdate()
        }
        
        print("🎬 [VideoEdit] ✅ Player item replaced with original - filter completely removed")
    }
    
    private func createVideoCompositionWithFilter(at index: Int) {
        NSLog("🎬 [VideoEdit] createVideoCompositionWithFilter chiamato con indice: \(index)")
        
        guard let filterName = filterManager.filterName(at: index) else {
            NSLog("🎬 [VideoEdit] ❌ No filter name found for index: \(index)")
            return
        }
        
        NSLog("🎬 [VideoEdit] 🎨 Creating video composition with filter: '\(filterName)' at index: \(index)")
        
        let videoComposition = AVMutableVideoComposition()
        
        // Set up basic composition properties
        if let track = originalVideoAsset.tracks(withMediaType: .video).first {
            let naturalSize = track.naturalSize
            let transform = track.preferredTransform
            
            // Determine the correct size and transform
            let videoSize = naturalSize.applying(transform)
            let renderSize = CGSize(width: abs(videoSize.width), height: abs(videoSize.height))
            
            NSLog("🎬 [VideoEdit] 🎨 Video composition setup:")
            NSLog("🎬 [VideoEdit]    📹 Natural size: \(naturalSize)")
            NSLog("🎬 [VideoEdit]    📹 Transform: \(transform)")
            NSLog("🎬 [VideoEdit]    📹 Render size: \(renderSize)")
            
            // Use original render size with high quality frame rate
            videoComposition.renderSize = renderSize
            
            // 🎯 MANTIENI IL FRAME RATE ORIGINALE: Usa nominalFrameRate con timescale corretto
            // Per evitare arrotondamenti, usa un timescale alto (600 o 1000) per il preview
            let originalFrameRate = track.nominalFrameRate
            let fps = originalFrameRate > 0 ? originalFrameRate : 30.0
            
            // Usa timescale alto per preservare frame rate frazionari (es. 29.97, 23.976)
            // 600 è lo standard usato da iOS per video NTSC
            let timescale: CMTimeScale = 600
            let frameDurationValue = Int64(Double(timescale) / Double(fps))
            videoComposition.frameDuration = CMTime(value: frameDurationValue, timescale: timescale)
            
            NSLog("🎬 [VideoEdit] Preview - Original FPS: \(fps), Frame duration: \(frameDurationValue)/\(timescale)")
            NSLog("🎬 [VideoEdit] Preview - Calculated FPS: \(Double(timescale) / Double(frameDurationValue))")
            
            // Create custom video composition instruction with filter parameters
            let filterInstruction = VideoFilterInstruction(
                timeRange: CMTimeRange(start: .zero, duration: originalVideoAsset.duration),
                sourceTrackID: track.trackID,
                videoTransform: transform,
                filterName: filterName,
                filterIndex: index,
                brightness: brightness,
                contrast: contrast,
                saturation: saturation,
                blurIntensity: blurIntensity,
                exposure: exposure,
                shadows: shadows,
                highlights: highlights,
                temperature: temperature,
                tint: tint,
                filmGrainIntensity: filmGrainIntensity,
                filmGrainSize: filmGrainSize
            )
            
            NSLog("🎬 [VideoEdit] ✅ Created VideoFilterInstruction:")
            NSLog("🎬 [VideoEdit]    🎯 Filter name: '\(filterName)'")
            NSLog("🎬 [VideoEdit]    🎯 Filter index: \(index)")
            NSLog("🎬 [VideoEdit]    📏 Time range: \(CMTimeRange(start: .zero, duration: originalVideoAsset.duration))")
            NSLog("🎬 [VideoEdit]    🆔 Track ID: \(track.trackID)")
            
            videoComposition.instructions = [filterInstruction]
            
            // Custom compositor for Core Image filters
            videoComposition.customVideoCompositorClass = VideoFilterCompositor.self
            
            // Apply the composition to the player
            NSLog("🎬 [VideoEdit] ✅ Applying video composition to player item")
            
            // Force clear any existing composition first
            playerItem.videoComposition = nil
            
            // Apply new composition
            playerItem.videoComposition = videoComposition
            
            // Force seek to refresh the player with new composition
            if let currentTime = player?.currentTime() {
                player?.seek(to: currentTime, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                    NSLog("🎬 [VideoEdit] ✅ Player refreshed with new composition")
                }
            }
            
        } else {
            NSLog("🎬 [VideoEdit] ❌ No video track found in asset")
        }
    }
    
    private func createVideoCompositionWithFilterOptimized(at index: Int) {
        print("🎬 [VideoEdit] createVideoCompositionWithFilterOptimized chiamato con indice: \(index)")
        
        guard let filterName = filterManager.filterName(at: index) else {
            print("🎬 [VideoEdit] ❌ No filter name found for index: \(index)")
            return
        }
        
        print("🎬 [VideoEdit] 🎨 Optimized: Creating video composition with filter: '\(filterName)'")
        
        let videoComposition = AVMutableVideoComposition()
        
        // Set up basic composition properties
        if let track = originalVideoAsset.tracks(withMediaType: .video).first {
            let naturalSize = track.naturalSize
            let transform = track.preferredTransform
            
            // 🔧 FIX 4K: Calcolo corretto delle dimensioni per video 4K e tutti i formati
            var renderSize: CGSize
            
            // Analizza il transform per determinare l'orientamento
            let isPortrait = transform.b != 0 || transform.c != 0
            
            if isPortrait {
                // Video portrait: scambia width e height
                renderSize = CGSize(width: naturalSize.height, height: naturalSize.width)
            } else {
                // Video landscape: usa dimensioni naturali
                renderSize = naturalSize
            }
            
            // Assicurati che le dimensioni siano positive e multiple di 2 (requisito video)
            renderSize.width = max(2, ceil(abs(renderSize.width) / 2) * 2)
            renderSize.height = max(2, ceil(abs(renderSize.height) / 2) * 2)
            
            print("🎬 [VideoEdit] 🎨 Video composition 4K-optimized:")
            print("🎬 [VideoEdit]    📹 Natural size: \(naturalSize)")
            print("🎬 [VideoEdit]    📹 Transform: \(transform)")
            print("🎬 [VideoEdit]    📹 Is portrait: \(isPortrait)")
            print("🎬 [VideoEdit]    📹 Final render size: \(renderSize)")
            
            // Use final render size to maintain video quality and proper 4K display
            videoComposition.renderSize = renderSize
            
            // 🎯 MANTIENI IL FRAME RATE ORIGINALE: Usa nominalFrameRate ma con timescale corretto
            // Per evitare arrotondamenti, usa un timescale alto (600 o 1000)
            let originalFrameRate = track.nominalFrameRate
            let fps = originalFrameRate > 0 ? originalFrameRate : 30.0
            
            // Usa timescale alto per preservare frame rate frazionari (es. 29.97, 23.976)
            // 600 è lo standard usato da iOS per video NTSC
            let timescale: CMTimeScale = 600
            let frameDurationValue = Int64(Double(timescale) / Double(fps))
            videoComposition.frameDuration = CMTime(value: frameDurationValue, timescale: timescale)
            
            print("🎬 [VideoEdit] Original FPS: \(fps), Frame duration: \(frameDurationValue)/\(timescale)")
            print("🎬 [VideoEdit] Calculated FPS: \(Double(timescale) / Double(frameDurationValue))")
            
            // Create custom video composition instruction with filter parameters
            let filterInstruction = VideoFilterInstruction(
                timeRange: CMTimeRange(start: .zero, duration: originalVideoAsset.duration),
                sourceTrackID: track.trackID,
                videoTransform: transform,
                filterName: filterName,
                filterIndex: index,
                brightness: brightness,
                contrast: contrast,
                saturation: saturation,
                blurIntensity: blurIntensity,
                exposure: exposure,
                shadows: shadows,
                highlights: highlights,
                temperature: temperature,
                tint: tint,
                // grainType: "none", // OLD GRAIN SYSTEM REMOVED
                // grainIntensity: 0.0, // OLD GRAIN SYSTEM REMOVED
                filmGrainIntensity: filmGrainIntensity,
                filmGrainSize: filmGrainSize
            )
            
            videoComposition.instructions = [filterInstruction]
            
            // Custom compositor for Core Image filters
            videoComposition.customVideoCompositorClass = VideoFilterCompositor.self
            
            // Apply the composition to the player - optimized transition
            print("🎬 [VideoEdit] ✅ Applying optimized video composition to player item")
            
            // 🔧 FIX: Apply new composition directly without clearing first to avoid flash/flicker
            // This prevents the momentary display of unfiltered video
            playerItem.videoComposition = videoComposition
            
            // ⚡ INSTANT SAVE OPTIMIZATION: Cache the composition for instant export
            preProcessedComposition = videoComposition
            isCompositionReady = true
            print("⚡ Composition cached for instant save - ready for Tezza-style export")
            
            // 🔧 FIX 4K: Force player layer update after composition change
            DispatchQueue.main.async { [weak self] in
                self?.forcePlayerLayerUpdate()
            }
            
            // NEVER seek during playback to prevent errors - only when paused
            if !isPlaying {
                if let currentTime = player?.currentTime() {
                    player?.seek(to: currentTime, toleranceBefore: CMTime(seconds: 0.1, preferredTimescale: 600), toleranceAfter: CMTime(seconds: 0.1, preferredTimescale: 600))
                }
            } else {
                print("🎬 [VideoEdit] ⚡ Applying filter during playback - no seek needed for seamless transition")
            }
            
        } else {
            print("🎬 [VideoEdit] ❌ No video track found in asset")
        }
    }
    
    private func generateVideoThumbnail(from videoURL: URL, at time: TimeInterval = 1.0) -> UIImage? {
        let asset = AVAsset(url: videoURL)
        let imageGenerator = AVAssetImageGenerator(asset: asset)
        imageGenerator.appliesPreferredTrackTransform = true
        
        let time = CMTime(seconds: time, preferredTimescale: 600)
        
        do {
            let cgImage = try imageGenerator.copyCGImage(at: time, actualTime: nil)
            return UIImage(cgImage: cgImage)
        } catch {
            print("❌ Error generating video thumbnail: \(error)")
            return nil
        }
    }

    // MARK: - Video Effects UI Setup
    
    /// Configura la pillola per gli strumenti video
    private func setupEffectsPillForVideo() {
        print("🎞️ [VideoEdit] Setting up effects pill for video...")
        
        effectsPillContainer = UIView()
        effectsPillContainer.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.25)
        effectsPillContainer.layer.cornerRadius = 25
        effectsPillContainer.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        effectsPillContainer.layer.borderWidth = 1
        effectsPillContainer.layer.shadowColor = UIColor.black.cgColor
        effectsPillContainer.layer.shadowOffset = CGSize(width: 0, height: 2)
        effectsPillContainer.layer.shadowRadius = 4
        effectsPillContainer.layer.shadowOpacity = 0.25
        effectsPillContainer.clipsToBounds = true
        effectsPillContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(effectsPillContainer)
        effectsPillContainer.isHidden = true  // Hidden after adding to view
        
        setupEffectsToolsButtonForVideo()
        
        // Constraints per posizionare la pillola al centro in alto tra cancel e save button
        NSLayoutConstraint.activate([
            effectsPillContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            effectsPillContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            effectsPillContainer.widthAnchor.constraint(equalToConstant: 148),
            effectsPillContainer.heightAnchor.constraint(equalToConstant: 50)
        ])
        
        print("🎞️ [VideoEdit] ✅ Effects pill setup completed - positioned at center top")
    }
    
    private func setupEffectsToolsButtonForVideo() {
        effectsToolsButton = UIButton(type: .system)
        effectsToolsButton.setImage(
            UIImage(systemName: "slider.horizontal.3")?.withConfiguration(
                UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)
            ),
            for: .normal
        )
        effectsToolsButton.setTitle("Strumenti".loc, for: .normal)
        effectsToolsButton.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        effectsToolsButton.tintColor = .white
        effectsToolsButton.setTitleColor(.white, for: .normal)
        effectsToolsButton.backgroundColor = UIColor.clear
        effectsToolsButton.titleEdgeInsets = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: -8)
        effectsToolsButton.imageEdgeInsets = UIEdgeInsets(top: 0, left: -4, bottom: 0, right: 4)
        effectsToolsButton.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        effectsToolsButton.addTarget(self, action: #selector(effectsToolsButtonTappedForVideo), for: .touchUpInside)
        effectsToolsButton.translatesAutoresizingMaskIntoConstraints = false
        effectsPillContainer.addSubview(effectsToolsButton)

        NSLayoutConstraint.activate([
            effectsToolsButton.topAnchor.constraint(equalTo: effectsPillContainer.topAnchor),
            effectsToolsButton.leadingAnchor.constraint(equalTo: effectsPillContainer.leadingAnchor),
            effectsToolsButton.trailingAnchor.constraint(equalTo: effectsPillContainer.trailingAnchor),
            effectsToolsButton.bottomAnchor.constraint(equalTo: effectsPillContainer.bottomAnchor)
        ])

        updateEffectsToolsButtonAppearanceForVideo()
    }
    
    @objc private func effectsToolsButtonTappedForVideo() {
        print("🎞️ [VideoEdit] Tools button tapped - tools visible: \(isEffectsToolsBarVisible)")

        if isEffectsToolsBarVisible {
            hideEffectsToolsBarForVideo(showFiltersBar: true)
            return
        }

        if isFilmGrainControlsVisible {
            hideFilmGrainControlsForVideo(showFiltersBar: false)
        }
        if isBlurIntensityBarVisible {
            hideBlurIntensityBarForVideo(showFiltersBar: false)
        }
        if isExposureIntensityBarVisible {
            hideExposureIntensityBarForVideo(showFiltersBar: false)
        }
        if isHighlightsIntensityBarVisible {
            hideHighlightsIntensityBarForVideo(showFiltersBar: false)
        }

        showEffectsToolsBarForVideo()
    }
    
    // MARK: - New Film Grain VSCO Controls for Video
    
    /// Mostra i controlli Film Grain con stile MOYA elegante per video
    private func showFilmGrainControlsForVideo() {
        guard filmGrainControlsHostingController == nil else { return }
        
        hideEffectsToolsBarForVideo(showFiltersBar: false)
        filtersBarHostingController?.view.isHidden = true
        
        let filmGrainControlsView = FilmGrainControlsViewWrapper(
            initialIntensity: filmGrainIntensity,
            initialSize: filmGrainSize,
            onIntensityChanged: { [weak self] newIntensity in
                self?.updateFilmGrainIntensityForVideo(newIntensity)
            },
            onSizeChanged: { [weak self] newSize in
                self?.updateFilmGrainSizeForVideo(newSize)
            },
            onClose: { [weak self] in
                self?.hideFilmGrainControlsForVideo(showFiltersBar: false)
                self?.showEffectsToolsBarForVideo()
            }
        )
        
        let hostingController = UIHostingController(rootView: filmGrainControlsView)
        hostingController.view.backgroundColor = .clear
        
        // Aggiungi alla vista principale con animazione di ingresso MOYA elegante
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true
        
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingAdjustmentPanelBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingAdjustmentPanelHeight)
        ])
        
        hostingController.view.alpha = 0
        hostingController.view.isHidden = false
        view.bringSubviewToFront(hostingController.view)

        UIView.animate(
            withDuration: 0.25,
            delay: 0.1,
            options: [.curveEaseIn],
            animations: {
                hostingController.view.alpha = 1.0
            },
            completion: nil
        )
        
        filmGrainControlsHostingController = hostingController
        isFilmGrainControlsVisible = true
        updateEffectsToolsButtonAppearanceForVideo()
        print("✅ Film Grain controls per video mostrati")
    }
    
    private func hideFilmGrainControlsForVideo(showFiltersBar: Bool = true) {
        guard let hostingController = filmGrainControlsHostingController else {
            isFilmGrainControlsVisible = false
            updateEffectsToolsButtonAppearanceForVideo()
            if showFiltersBar {
                filtersBarHostingController?.view.isHidden = false
            }
            return
        }

        UIView.animate(
            withDuration: 0.25,
            delay: 0,
            options: [.curveEaseOut],
            animations: {
                hostingController.view.alpha = 0.0
            },
            completion: { _ in
                hostingController.view.isHidden = true
                hostingController.view.alpha = 1.0
            }
        )
        
        isFilmGrainControlsVisible = false
        if showFiltersBar {
            DispatchQueue.main.async { [weak self] in
                self?.filtersBarHostingController?.view.isHidden = false
            }
        }
        updateEffectsToolsButtonAppearanceForVideo()
        print("✅ Film Grain controls per video nascosti - showFiltersBar: \(showFiltersBar)")
    }

    private func createEffectsToolsBarViewForVideo() -> PhotoEditEffectsToolsBarView {
        PhotoEditEffectsToolsBarView(
            grainActive: isFilmGrainControlsVisible || filmGrainIntensity > 0.0,
            blurActive: isBlurIntensityBarVisible || blurIntensity > 0.0,
            exposureActive: isExposureIntensityBarVisible || exposure != 0.0,
            highlightsActive: isHighlightsIntensityBarVisible || highlights != 0.0
        ) { [weak self] tool in
            self?.handleEffectsToolSelectionForVideo(tool)
        } onClose: { [weak self] in
            self?.hideEffectsToolsBarForVideo(showFiltersBar: true)
        }
    }

    private func setupEffectsToolsBarForVideo() {
        if let effectsToolsBarHostingController {
            effectsToolsBarHostingController.view.removeFromSuperview()
            effectsToolsBarHostingController.removeFromParent()
            self.effectsToolsBarHostingController = nil
        }

        let hostingController = UIHostingController(rootView: AnyView(createEffectsToolsBarViewForVideo()))
        hostingController.view.backgroundColor = .clear
        hostingController.view.isHidden = true

        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)

        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingSelectionBarBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingSelectionBarHeight)
        ])

        effectsToolsBarHostingController = hostingController
    }

    private func showEffectsToolsBarForVideo() {
        if effectsToolsBarHostingController == nil {
            setupEffectsToolsBarForVideo()
        } else {
            effectsToolsBarHostingController?.rootView = AnyView(createEffectsToolsBarViewForVideo())
        }

        guard let barView = effectsToolsBarHostingController?.view else { return }

        filtersBarHostingController?.view.isHidden = true
        isEffectsToolsBarVisible = true
        barView.isHidden = false
        barView.alpha = 0
        view.bringSubviewToFront(barView)

        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseIn]) {
            barView.alpha = 1
        }

        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func hideEffectsToolsBarForVideo(showFiltersBar: Bool = true) {
        guard let barView = effectsToolsBarHostingController?.view else {
            isEffectsToolsBarVisible = false
            updateEffectsToolsButtonAppearanceForVideo()
            if showFiltersBar {
                filtersBarHostingController?.view.isHidden = false
            }
            return
        }

        isEffectsToolsBarVisible = false

        UIView.animate(withDuration: 0.2, delay: 0, options: [.curveEaseOut]) {
            barView.alpha = 0
        } completion: { _ in
            barView.isHidden = true
            barView.alpha = 1

            if showFiltersBar {
                self.filtersBarHostingController?.view.isHidden = false
                if let filtersBar = self.filtersBarHostingController?.view {
                    self.view.bringSubviewToFront(filtersBar)
                }
            }
        }

        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func handleEffectsToolSelectionForVideo(_ tool: PhotoEditEffectsToolsBarView.Tool) {
        hideEffectsToolsBarForVideo(showFiltersBar: false)

        switch tool {
        case .grain:
            showFilmGrainControlsForVideo()
        case .blur:
            showBlurIntensityBarForVideo()
        case .exposure:
            showExposureIntensityBarForVideo()
        case .highlights:
            showHighlightsIntensityBarForVideo()
        }
    }

    private func setupBlurIntensityBarForVideo() {
        guard blurIntensityBarHostingController == nil else { return }

        let blurBarView = BlurIntensityBarView(
            intensity: Binding(
                get: { [weak self] in self?.blurIntensity ?? 0.0 },
                set: { [weak self] newValue in self?.blurIntensity = newValue }
            ),
            isVisible: .constant(true),
            onIntensityChanged: { [weak self] newIntensity in
                self?.handleBlurIntensityBarChangeForVideo(newIntensity)
            },
            onEditingChanged: nil,
            onBack: { [weak self] in
                self?.hideBlurIntensityBarForVideo(showFiltersBar: false)
                self?.showEffectsToolsBarForVideo()
            }
        )

        let hostingController = UIHostingController(rootView: blurBarView)
        hostingController.view.backgroundColor = .clear
        blurIntensityBarHostingController = hostingController

        view.addSubview(hostingController.view)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true

        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingAdjustmentPanelBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingAdjustmentPanelHeight)
        ])
    }

    private func showBlurIntensityBarForVideo() {
        setupBlurIntensityBarForVideo()
        guard let hostingController = blurIntensityBarHostingController else { return }

        filtersBarHostingController?.view.isHidden = true
        isBlurIntensityBarVisible = true
        hostingController.view.isHidden = false
        hostingController.view.alpha = 0
        view.bringSubviewToFront(hostingController.view)

        UIView.animate(withDuration: 0.25, delay: 0.1, options: [.curveEaseIn]) {
            hostingController.view.alpha = 1
        }

        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func hideBlurIntensityBarForVideo(showFiltersBar: Bool = true) {
        guard let hostingController = blurIntensityBarHostingController else {
            isBlurIntensityBarVisible = false
            updateEffectsToolsButtonAppearanceForVideo()
            if showFiltersBar {
                filtersBarHostingController?.view.isHidden = false
            }
            return
        }

        isBlurIntensityBarVisible = false

        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
            hostingController.view.alpha = 0
        } completion: { _ in
            hostingController.view.isHidden = true
            hostingController.view.alpha = 1

            if showFiltersBar {
                self.filtersBarHostingController?.view.isHidden = false
            }
        }

        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func setupExposureIntensityBarForVideo() {
        guard exposureIntensityBarHostingController == nil else { return }

        let exposureBarView = ExposureIntensityBarView(
            intensity: Binding(
                get: { [weak self] in self?.exposure ?? 0.0 },
                set: { [weak self] newValue in self?.exposure = newValue }
            ),
            isVisible: .constant(true),
            onIntensityChanged: { [weak self] newValue in
                self?.handleExposureIntensityBarChangeForVideo(newValue)
            },
            onEditingChanged: nil,
            onBack: { [weak self] in
                self?.hideExposureIntensityBarForVideo(showFiltersBar: false)
                self?.showEffectsToolsBarForVideo()
            }
        )

        let hostingController = UIHostingController(rootView: exposureBarView)
        hostingController.view.backgroundColor = .clear
        exposureIntensityBarHostingController = hostingController

        view.addSubview(hostingController.view)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true

        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingAdjustmentPanelBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingAdjustmentPanelHeight)
        ])
    }

    private func showExposureIntensityBarForVideo() {
        setupExposureIntensityBarForVideo()
        guard let hostingController = exposureIntensityBarHostingController else { return }

        filtersBarHostingController?.view.isHidden = true
        isExposureIntensityBarVisible = true
        hostingController.view.isHidden = false
        hostingController.view.alpha = 0
        view.bringSubviewToFront(hostingController.view)

        UIView.animate(withDuration: 0.25, delay: 0.1, options: [.curveEaseIn]) {
            hostingController.view.alpha = 1
        }

        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func hideExposureIntensityBarForVideo(showFiltersBar: Bool = true) {
        guard let hostingController = exposureIntensityBarHostingController else {
            isExposureIntensityBarVisible = false
            updateEffectsToolsButtonAppearanceForVideo()
            if showFiltersBar {
                filtersBarHostingController?.view.isHidden = false
            }
            return
        }

        isExposureIntensityBarVisible = false

        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
            hostingController.view.alpha = 0
        } completion: { _ in
            hostingController.view.isHidden = true
            hostingController.view.alpha = 1

            if showFiltersBar {
                self.filtersBarHostingController?.view.isHidden = false
            }
        }

        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func setupHighlightsIntensityBarForVideo() {
        guard highlightsIntensityBarHostingController == nil else { return }

        let highlightsBarView = HighlightsIntensityBarView(
            intensity: Binding(
                get: { [weak self] in self?.highlights ?? 0.0 },
                set: { [weak self] newValue in self?.highlights = newValue }
            ),
            isVisible: .constant(true),
            onIntensityChanged: { [weak self] newValue in
                self?.handleHighlightsIntensityBarChangeForVideo(newValue)
            },
            onEditingChanged: nil,
            onBack: { [weak self] in
                self?.hideHighlightsIntensityBarForVideo(showFiltersBar: false)
                self?.showEffectsToolsBarForVideo()
            }
        )

        let hostingController = UIHostingController(rootView: highlightsBarView)
        hostingController.view.backgroundColor = .clear
        highlightsIntensityBarHostingController = hostingController

        view.addSubview(hostingController.view)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        hostingController.view.isHidden = true

        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: floatingAdjustmentPanelBottomInset),
            hostingController.view.heightAnchor.constraint(equalToConstant: floatingAdjustmentPanelHeight)
        ])
    }

    private func showHighlightsIntensityBarForVideo() {
        setupHighlightsIntensityBarForVideo()
        guard let hostingController = highlightsIntensityBarHostingController else { return }

        filtersBarHostingController?.view.isHidden = true
        isHighlightsIntensityBarVisible = true
        hostingController.view.isHidden = false
        hostingController.view.alpha = 0
        view.bringSubviewToFront(hostingController.view)

        UIView.animate(withDuration: 0.25, delay: 0.1, options: [.curveEaseIn]) {
            hostingController.view.alpha = 1
        }

        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func hideHighlightsIntensityBarForVideo(showFiltersBar: Bool = true) {
        guard let hostingController = highlightsIntensityBarHostingController else {
            isHighlightsIntensityBarVisible = false
            updateEffectsToolsButtonAppearanceForVideo()
            if showFiltersBar {
                filtersBarHostingController?.view.isHidden = false
            }
            return
        }

        isHighlightsIntensityBarVisible = false

        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut]) {
            hostingController.view.alpha = 0
        } completion: { _ in
            hostingController.view.isHidden = true
            hostingController.view.alpha = 1

            if showFiltersBar {
                self.filtersBarHostingController?.view.isHidden = false
            }
        }

        updateEffectsToolsButtonAppearanceForVideo()
    }
    
    /// Aggiorna l'intensità del film grain con controlli MOYA eleganti per video
    private func updateFilmGrainIntensityForVideo(_ newIntensity: CGFloat) {
        print("🎞️ [MOYA VINTAGE VIDEO] updateFilmGrainIntensity chiamato: \(newIntensity)")
        filmGrainIntensity = newIntensity
        scheduleVideoAdjustmentRefresh()
        updateEffectsToolsButtonAppearanceForVideo()
        print("🎞️ Film Grain Intensity MOYA vintage per video aggiornata: \(newIntensity)")
    }
    
    /// Aggiorna la dimensione del film grain con controlli MOYA eleganti per video
    private func updateFilmGrainSizeForVideo(_ newSize: CGFloat) {
        print("🎞️ [MOYA VINTAGE VIDEO] updateFilmGrainSize chiamato: \(newSize)")
        filmGrainSize = newSize
        scheduleVideoAdjustmentRefresh()
        updateEffectsToolsButtonAppearanceForVideo()
        print("🎞️ Film Grain Size MOYA vintage per video aggiornata: \(newSize)")
    }

    private func handleBlurIntensityBarChangeForVideo(_ newIntensity: CGFloat) {
        blurIntensity = newIntensity
        scheduleVideoAdjustmentRefresh()
        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func handleExposureIntensityBarChangeForVideo(_ newValue: CGFloat) {
        exposure = newValue
        scheduleVideoAdjustmentRefresh()
        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func handleHighlightsIntensityBarChangeForVideo(_ newValue: CGFloat) {
        highlights = newValue
        scheduleVideoAdjustmentRefresh()
        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func scheduleVideoAdjustmentRefresh() {
        adjustmentTimer?.invalidate()
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: false) { [weak self] _ in
            self?.refreshVideoCompositionForCurrentState()
        }
        saveVideoSettings()
    }

    private func refreshVideoCompositionForCurrentState() {
        guard !isApplyingFilter else {
            print("🎞️ Refresh composizione saltato - un'applicazione e gia in corso")
            return
        }

        isApplyingFilter = true

        if selectedFilterIndex > 0 {
            createVideoCompositionWithFilterOptimized(at: selectedFilterIndex)
        } else if hasAnyVideoAdjustments() {
            createVideoCompositionWithFilmGrainOnly()
        } else {
            removeVideoCompositionOptimized()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.isApplyingFilter = false
        }
    }
    
    /// Aggiorna la composizione video con il nuovo sistema Film Grain VSCO
    private func updateVideoCompositionWithFilmGrain() {
        print("🎞️ updateVideoCompositionWithFilmGrain: intensità=\(filmGrainIntensity), dimensione=\(filmGrainSize), blur=\(blurIntensity), exposure=\(exposure), highlights=\(highlights)")
        refreshVideoCompositionForCurrentState()
    }
    
    /// Crea una composizione video con solo il film grain (senza filtro)
    private func createVideoCompositionWithFilmGrainOnly() {
        guard hasAnyVideoAdjustments() else {
            removeVideoCompositionOptimized()
            return
        }
        
        let composition = AVMutableVideoComposition()
        
        // Get video track per determinare le dimensioni reali e frame rate
        guard let videoTrack = currentVideoAsset.tracks(withMediaType: .video).first else {
            print("❌ Nessun track video trovato")
            return
        }
        
        // 🎯 MANTIENI IL FRAME RATE ORIGINALE: Usa nominalFrameRate con timescale corretto
        // Per evitare arrotondamenti, usa un timescale alto (600 o 1000) anche con film grain
        let originalFrameRate = videoTrack.nominalFrameRate
        let fps = originalFrameRate > 0 ? originalFrameRate : 30.0
        
        // Usa timescale alto per preservare frame rate frazionari (es. 29.97, 23.976)
        // 600 è lo standard usato da iOS per video NTSC
        let timescale: CMTimeScale = 600
        let frameDurationValue = Int64(Double(timescale) / Double(fps))
        composition.frameDuration = CMTime(value: frameDurationValue, timescale: timescale)
        
        print("🎞️ [FilmGrain] Original FPS: \(fps), Frame duration: \(frameDurationValue)/\(timescale)")
        print("🎞️ [FilmGrain] Calculated FPS: \(Double(timescale) / Double(frameDurationValue))")
        
        composition.renderSize = CGSize(width: 1080, height: 1920) // Default per video verticali
        
        let trackSize = videoTrack.naturalSize.applying(videoTrack.preferredTransform)
        let actualSize = CGSize(width: abs(trackSize.width), height: abs(trackSize.height))
        composition.renderSize = actualSize
        
        // Crea l'instruction usando VideoFilterInstruction (senza filtro, solo film grain)
        let filterInstruction = VideoFilterInstruction(
            timeRange: CMTimeRange(start: .zero, duration: currentVideoAsset.duration),
            sourceTrackID: videoTrack.trackID,
            videoTransform: videoTrack.preferredTransform,
            filterName: nil, // Nessun filtro colore
            filterIndex: 0,
            brightness: brightness,
            contrast: contrast,
            saturation: saturation,
            blurIntensity: blurIntensity,
            exposure: exposure,
            shadows: shadows,
            highlights: highlights,
            temperature: temperature,
            tint: tint,
            // grainType: selectedGrainType, // OLD GRAIN SYSTEM REMOVED
            // grainIntensity: grainIntensity, // OLD GRAIN SYSTEM REMOVED
            filmGrainIntensity: filmGrainIntensity,
            filmGrainSize: filmGrainSize
        )
        
        composition.instructions = [filterInstruction]
        
        // Usa il VideoFilterCompositor che ora gestisce anche il film grain
        composition.customVideoCompositorClass = VideoFilterCompositor.self
        
        // Applica la composizione al player
        playerItem.videoComposition = composition
        
        print("✅ Composizione video con regolazioni strumenti creata - grana: \(filmGrainIntensity), blur: \(blurIntensity), esposizione: \(exposure), alteLuci: \(highlights)")
    }
    
    /// Crea una composizione video con filtro E film grain combinati
    private func createVideoCompositionWithFilterAndFilmGrain(at filterIndex: Int) {
        print("🎞️ createVideoCompositionWithFilterAndFilmGrain: filterIndex=\(filterIndex), filmGrainIntensity=\(filmGrainIntensity)")
        
        // Usa la funzione esistente che ora include anche i parametri del film grain
        // Il VideoFilterCompositor gestirà sia il filtro che il film grain
        createVideoCompositionWithFilterOptimized(at: filterIndex)
        
        print("✅ Film Grain + Filter combinati usando VideoFilterCompositor")
    }
    
    // RIMOSSO: Metodo per i controlli grana
    /*
    private func showGrainIntensityBarForVideo() {
        print("🎞️ [VideoEdit] Showing grain intensity bar for video")
        
        isGrainIntensityBarVisible = true
        
        // Create or recreate the grain intensity bar
        recreateGrainIntensityBar()
        
        // Show with animation
        if let hostingController = grainIntensityBarHostingController {
            view.addSubview(hostingController.view)
            hostingController.view.translatesAutoresizingMaskIntoConstraints = false
            
            // Posiziona la grain bar SOTTO i controlli video ma più in basso
            NSLayoutConstraint.activate([
                hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
                hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20), // Posizionata in basso
                hostingController.view.heightAnchor.constraint(equalToConstant: 80)
            ])
            
            hostingController.view.alpha = 0
            UIView.animate(withDuration: 0.3) {
                hostingController.view.alpha = 1
            }
        }
    }
    */
    
    // RIMOSSO: Metodo per i controlli grana
    /*
    private func hideGrainIntensityBarForVideo(showFiltersBar: Bool = false) {
        print("🎞️ [VideoEdit] Hiding grain intensity bar for video - showFiltersBar: \(showFiltersBar)")
        
        isGrainIntensityBarVisible = false
        
        if let hostingController = grainIntensityBarHostingController {
            UIView.animate(withDuration: 0.3, animations: {
                hostingController.view.alpha = 0
            }) { _ in
                hostingController.view.removeFromSuperview()
            }
        }
        
        // Mostra la barra dei filtri se richiesto
        if showFiltersBar {
            DispatchQueue.main.async { [weak self] in
                self?.filtersBarHostingController?.view.isHidden = false
            }
        }
    }
    */
    
    private func updateEffectsToolsButtonAppearanceForVideo() {
        guard let effectsToolsButton = effectsToolsButton else { return }

        if isEffectsToolsBarVisible {
            effectsToolsBarHostingController?.rootView = AnyView(createEffectsToolsBarViewForVideo())
        }

        let isButtonActive = isEffectsToolsBarVisible ||
            isFilmGrainControlsVisible ||
            isBlurIntensityBarVisible ||
            isExposureIntensityBarVisible ||
            isHighlightsIntensityBarVisible ||
            filmGrainIntensity > 0.0 ||
            blurIntensity > 0.0 ||
            exposure != 0.0 ||
            highlights != 0.0

        if isButtonActive {
            effectsToolsButton.tintColor = .white
            effectsToolsButton.setTitleColor(.white, for: .normal)
            effectsToolsButton.backgroundColor = UIColor.white.withAlphaComponent(0.14)
            effectsToolsButton.layer.shadowColor = MOYAColors.buttons.cgColor
            effectsToolsButton.layer.shadowOffset = .zero
            effectsToolsButton.layer.shadowRadius = 8
            effectsToolsButton.layer.shadowOpacity = 0.25
        } else {
            effectsToolsButton.tintColor = .white.withAlphaComponent(0.92)
            effectsToolsButton.setTitleColor(.white.withAlphaComponent(0.92), for: .normal)
            effectsToolsButton.backgroundColor = .clear
            effectsToolsButton.layer.shadowOpacity = 0
        }

        effectsToolsButton.layer.cornerRadius = 22
        saveVideoSettings()
    }
    
    // MARK: - Video Grain Indicators
    
    // RIMOSSO: Metodo per i controlli grana
    /*
    private func showGrainIndicatorsForVideo() {
        hideGrainIndicatorsForVideo() // Rimuovi eventuali indicatori esistenti
        
        let container = UIView()
        container.backgroundColor = UIColor.clear
        view.addSubview(container)
        grainIndicatorsContainer = container
        
        container.translatesAutoresizingMaskIntoConstraints = false
        
        // Posiziona gli indicatori subito sopra la barra dell'intensità della grana
        NSLayoutConstraint.activate([
            container.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            container.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -120), // Sopra la barra intensità
            container.heightAnchor.constraint(equalToConstant: 32),
            container.widthAnchor.constraint(equalToConstant: CGFloat(FilmGrainType.allCases.count * 40))
        ])
        */
        
        // OLD GRAIN SYSTEM INDICATORS REMOVED
        /*
        // Crea gli indicatori personalizzati per ogni tipo di grana
        grainIndicators.removeAll()
        for (index, grainType) in FilmGrainType.allCases.enumerated() {
            let indicatorContainer = UIView()
            indicatorContainer.backgroundColor = UIColor.clear
            container.addSubview(indicatorContainer)
            
            let isSelected = grainType == selectedGrainType
            
            // Crea l'indicatore specifico per tipo
            if grainType == .none {
                // Indicatore speciale per "Nessuna grana" - cerchio barrato
                let circleView = UIView()
                circleView.layer.cornerRadius = 12
                circleView.layer.borderWidth = 2.5
                circleView.backgroundColor = UIColor.clear
                
                // Linea diagonale per indicare "disabilitato"
                let lineView = UIView()
                lineView.backgroundColor = isSelected ? MOYAColors.uiElements : UIColor.white.withAlphaComponent(0.6)
                lineView.layer.cornerRadius = 1
                lineView.transform = CGAffineTransform(rotationAngle: .pi / 4)
                
                if isSelected {
                    circleView.layer.borderColor = MOYAColors.uiElements.cgColor
                    circleView.backgroundColor = MOYAColors.uiElements.withAlphaComponent(0.2)
                } else {
                    circleView.layer.borderColor = UIColor.white.withAlphaComponent(0.5).cgColor
                }
                
                indicatorContainer.addSubview(circleView)
                indicatorContainer.addSubview(lineView)
                
                circleView.translatesAutoresizingMaskIntoConstraints = false
                lineView.translatesAutoresizingMaskIntoConstraints = false
                
                NSLayoutConstraint.activate([
                    circleView.widthAnchor.constraint(equalToConstant: 24),
                    circleView.heightAnchor.constraint(equalToConstant: 24),
                    circleView.centerXAnchor.constraint(equalTo: indicatorContainer.centerXAnchor),
                    circleView.centerYAnchor.constraint(equalTo: indicatorContainer.centerYAnchor),
                    
                    lineView.widthAnchor.constraint(equalToConstant: 18),
                    lineView.heightAnchor.constraint(equalToConstant: 2),
                    lineView.centerXAnchor.constraint(equalTo: circleView.centerXAnchor),
                    lineView.centerYAnchor.constraint(equalTo: circleView.centerYAnchor)
                ])
                
            } else {
                // Indicatori per i diversi tipi di grana - cerchi con pattern
                let baseCircle = UIView()
                baseCircle.layer.cornerRadius = 12
                baseCircle.layer.borderWidth = 2
                
                if isSelected {
                    baseCircle.backgroundColor = MOYAColors.uiElements
                    baseCircle.layer.borderColor = MOYAColors.buttons.cgColor
                } else {
                    baseCircle.backgroundColor = MOYAColors.mainText.withAlphaComponent(0.3)
                    baseCircle.layer.borderColor = UIColor.white.withAlphaComponent(0.4).cgColor
                }
                
                // Aggiungi pattern di punti per simulare la grana
                let dotCount = grainType == .ex1 || grainType == .og1 ? 3 : 5
                for i in 0..<dotCount {
                    let dot = UIView()
                    dot.backgroundColor = isSelected ? UIColor.white.withAlphaComponent(0.8) : UIColor.white.withAlphaComponent(0.5)
                    dot.layer.cornerRadius = 1
                    baseCircle.addSubview(dot)
                    
                    dot.translatesAutoresizingMaskIntoConstraints = false
                    
                    // Posiziona i punti in modo casuale ma coerente
                    let angle = Double(i) * (2.0 * Double.pi / Double(dotCount))
                    let radius: CGFloat = grainType == .ex1 || grainType == .og1 ? 4 : 6
                    let offsetX = cos(angle) * Double(radius)
                    let offsetY = sin(angle) * Double(radius)
                    
                    NSLayoutConstraint.activate([
                        dot.widthAnchor.constraint(equalToConstant: 2),
                        dot.heightAnchor.constraint(equalToConstant: 2),
                        dot.centerXAnchor.constraint(equalTo: baseCircle.centerXAnchor, constant: CGFloat(offsetX)),
                        dot.centerYAnchor.constraint(equalTo: baseCircle.centerYAnchor, constant: CGFloat(offsetY))
                    ])
                }
                
                indicatorContainer.addSubview(baseCircle)
                
                baseCircle.translatesAutoresizingMaskIntoConstraints = false
                NSLayoutConstraint.activate([
                    baseCircle.widthAnchor.constraint(equalToConstant: 24),
                    baseCircle.heightAnchor.constraint(equalToConstant: 24),
                    baseCircle.centerXAnchor.constraint(equalTo: indicatorContainer.centerXAnchor),
                    baseCircle.centerYAnchor.constraint(equalTo: indicatorContainer.centerYAnchor)
                ])
            }
            
            // Ombra elegante
            indicatorContainer.layer.shadowColor = UIColor.black.cgColor
            indicatorContainer.layer.shadowOffset = CGSize(width: 0, height: 2)
            indicatorContainer.layer.shadowRadius = 4
            indicatorContainer.layer.shadowOpacity = isSelected ? 0.3 : 0.15
            
            // Aggiungi gesture recognizer per il tap
            let tapGesture = UITapGestureRecognizer(target: self, action: #selector(grainIndicatorTappedForVideo(_:)))
            indicatorContainer.addGestureRecognizer(tapGesture)
            indicatorContainer.isUserInteractionEnabled = true
            indicatorContainer.tag = index // Usa il tag per identificare quale indicatore è stato tappato
            
            grainIndicators.append(indicatorContainer)
            
            indicatorContainer.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                indicatorContainer.widthAnchor.constraint(equalToConstant: 32),
                indicatorContainer.heightAnchor.constraint(equalToConstant: 32),
                indicatorContainer.centerYAnchor.constraint(equalTo: container.centerYAnchor),
                indicatorContainer.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: CGFloat(index * 40))
            ])
        }
        
        // Animazione di fade in elegante
        container.alpha = 0
        container.transform = CGAffineTransform(translationX: 0, y: 15)
        
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.3, options: [.curveEaseOut], animations: {
            container.alpha = 1
            container.transform = .identity
        })
        
        print("🎞️ [VideoEdit] ✅ Grain indicators shown with \(String.allCases.count) types")
    }
    */
    
    // RIMOSSO: Metodo per i controlli grana
    /*
    private func hideGrainIndicatorsForVideo() {
        guard let container = grainIndicatorsContainer else { return }
        
        UIView.animate(withDuration: 0.3, animations: {
            container.alpha = 0
            container.transform = CGAffineTransform(translationX: 0, y: -10)
        }) { _ in
            container.removeFromSuperview()
        }
        
        grainIndicatorsContainer = nil
        grainIndicators.removeAll()
        
        print("🎞️ [VideoEdit] ✅ Grain indicators hidden")
    }
    */
    
    @objc private func grainIndicatorTappedForVideo(_ gesture: UITapGestureRecognizer) {
        guard let tappedIndicator = gesture.view else { return }
        let tappedIndex = tappedIndicator.tag
        
        // OLD GRAIN SYSTEM REMOVED
        /*
        // Verifica che l'indice sia valido
        guard tappedIndex >= 0 && tappedIndex < FilmGrainType.allCases.count else { return }
        
        let newGrainType = FilmGrainType.allCases[tappedIndex]
        
        print("🎞️ [VideoEdit] Grain indicator tapped: \(newGrainType.displayName)")
        
        // Cambio del tipo di grana (questo resetterà l'intensità a 0)
        setGrainType(newGrainType)
        */
        
        print("🎞️ OLD GRAIN SYSTEM - This method is deprecated")
        // All old grain functionality removed
    }
}

// MARK: - Premium Support Methods
extension VideoEditViewController {
    
    // MARK: - Premium Support Methods (Using Global System)
    // Note: Premium unlock methods now use GlobalPremiumUnlockManager
    
    // MARK: - Premium Alert Methods
    
    private func showPremiumRequiredForFoldersAlert() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        
        // Backdrop con blur
        let backdrop = UIView(frame: view.bounds)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        backdrop.alpha = 0
        
        // Blur effect
        let blurEffect = UIBlurEffect(style: ThemeManager.shared.isDarkMode ? .systemMaterialDark : .systemMaterial)
        let blurView = UIVisualEffectView(effect: blurEffect)
        blurView.frame = backdrop.bounds
        blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backdrop.addSubview(blurView)
        
        view.addSubview(backdrop)
        
        // Container del popup
        let popupContainer = UIView()
        popupContainer.backgroundColor = MOYAColors.texture
        popupContainer.layer.cornerRadius = 20
        popupContainer.layer.shadowColor = UIColor.black.cgColor
        popupContainer.layer.shadowOffset = CGSize(width: 0, height: 10)
        popupContainer.layer.shadowRadius = 20
        popupContainer.layer.shadowOpacity = 0.3
        popupContainer.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(popupContainer)
        
        // Icona premium
        let premiumIcon = UILabel()
        premiumIcon.text = "🎬"  // Video-specific icon
        premiumIcon.font = UIFont.systemFont(ofSize: 40)
        premiumIcon.textAlignment = .center
        premiumIcon.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(premiumIcon)
        
        // Titolo
        let titleLabel = UILabel()
        titleLabel.text = "Premium Richiesto".loc
        if let playfairFont = UIFont(name: "PlayfairDisplay-Bold", size: 24) {
            titleLabel.font = playfairFont
        } else {
            titleLabel.font = UIFont.systemFont(ofSize: 24, weight: .bold)
        }
        titleLabel.textColor = MOYAColors.titleText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(titleLabel)
        
        // Messaggio
        let messageLabel = UILabel()
        messageLabel.text = "Folders Description".loc
        messageLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        messageLabel.textColor = MOYAColors.uiElements
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        popupContainer.addSubview(messageLabel)
        
        // Bottone Scopri Premium
        let premiumButton = createPremiumButton(
            title: "🌟 " + "Discover Premium".loc,
            subtitle: "Unlimited Access".loc,
            isHighlighted: true
        )
        premiumButton.tag = 1 // Tag per identificare il bottone premium
        premiumButton.addTarget(self, action: #selector(premiumFoldersButtonTapped(_:)), for: .touchUpInside)
        popupContainer.addSubview(premiumButton)
        
        // Bottone Guarda Pubblicità
        let adButton = createPremiumButton(
            title: "📱 " + "Watch Ad".loc,
            subtitle: "Unlock Premium for 3 Minutes".loc,  // New global unlock text
            isHighlighted: false
        )
        adButton.tag = 2 // Tag per identificare il bottone pubblicità
        adButton.addTarget(self, action: #selector(premiumFoldersButtonTapped(_:)), for: .touchUpInside)
        popupContainer.addSubview(adButton)
        
        // Bottone Annulla
        let cancelButton = UIButton(type: .system)
        cancelButton.setTitle("Annulla".loc, for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 17, weight: .medium)
        cancelButton.setTitleColor(MOYAColors.uiElements.withAlphaComponent(0.7), for: .normal)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.addTarget(self, action: #selector(dismissPremiumFoldersPopup(_:)), for: .touchUpInside)
        popupContainer.addSubview(cancelButton)
        
        // Layout constraints
        NSLayoutConstraint.activate([
            // Popup container
            popupContainer.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            popupContainer.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            popupContainer.widthAnchor.constraint(equalToConstant: 320),
            
            // Premium icon
            premiumIcon.topAnchor.constraint(equalTo: popupContainer.topAnchor, constant: 24),
            premiumIcon.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            
            // Title
            titleLabel.topAnchor.constraint(equalTo: premiumIcon.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Message
            messageLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            messageLabel.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            messageLabel.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            
            // Premium button
            premiumButton.topAnchor.constraint(equalTo: messageLabel.bottomAnchor, constant: 24),
            premiumButton.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            premiumButton.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            premiumButton.heightAnchor.constraint(equalToConstant: 56),
            
            // Ad button
            adButton.topAnchor.constraint(equalTo: premiumButton.bottomAnchor, constant: 12),
            adButton.leadingAnchor.constraint(equalTo: popupContainer.leadingAnchor, constant: 20),
            adButton.trailingAnchor.constraint(equalTo: popupContainer.trailingAnchor, constant: -20),
            adButton.heightAnchor.constraint(equalToConstant: 56),
            
            // Cancel button
            cancelButton.topAnchor.constraint(equalTo: adButton.bottomAnchor, constant: 16),
            cancelButton.centerXAnchor.constraint(equalTo: popupContainer.centerXAnchor),
            cancelButton.bottomAnchor.constraint(equalTo: popupContainer.bottomAnchor, constant: -20),
            cancelButton.heightAnchor.constraint(equalToConstant: 44)
        ])
        
        // Animazione di entrata
        popupContainer.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: []) {
            backdrop.alpha = 1
            popupContainer.transform = .identity
        }
        
        // Salva il riferimento per la dismissione
        backdrop.tag = 1001
        
        // Tap per chiudere
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissPremiumFoldersPopupGesture))
        backdrop.addGestureRecognizer(tapGesture)
    }
    
    // MARK: - Premium Button Creation
    
    private func createPremiumButton(title: String, subtitle: String?, isHighlighted: Bool) -> UIButton {
        let button = UIButton(type: .custom)
        button.backgroundColor = isHighlighted ? MOYAColors.buttons : MOYAColors.background
        button.layer.cornerRadius = 16
        button.layer.borderWidth = isHighlighted ? 0 : 1.5
        button.layer.borderColor = isHighlighted ? UIColor.clear.cgColor : MOYAColors.uiElements.withAlphaComponent(0.3).cgColor
        button.translatesAutoresizingMaskIntoConstraints = false
        
        // Container per il testo
        let textContainer = UIView()
        textContainer.isUserInteractionEnabled = false
        textContainer.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(textContainer)
        
        // Titolo principale
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = isHighlighted ? .white : MOYAColors.titleText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        textContainer.addSubview(titleLabel)
        
        var constraints = [
            textContainer.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            textContainer.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            titleLabel.topAnchor.constraint(equalTo: textContainer.topAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: textContainer.leadingAnchor),
            titleLabel.trailingAnchor.constraint(equalTo: textContainer.trailingAnchor)
        ]
        
        // Sottotitolo opzionale
        if let subtitle = subtitle {
            let subtitleLabel = UILabel()
            subtitleLabel.text = subtitle
            subtitleLabel.font = UIFont.systemFont(ofSize: 13, weight: .medium)
            subtitleLabel.textColor = isHighlighted ? UIColor.white.withAlphaComponent(0.8) : MOYAColors.uiElements.withAlphaComponent(0.7)
            subtitleLabel.textAlignment = .center
            subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
            textContainer.addSubview(subtitleLabel)
            
            constraints.append(contentsOf: [
                subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
                subtitleLabel.leadingAnchor.constraint(equalTo: textContainer.leadingAnchor),
                subtitleLabel.trailingAnchor.constraint(equalTo: textContainer.trailingAnchor),
                subtitleLabel.bottomAnchor.constraint(equalTo: textContainer.bottomAnchor)
            ])
        } else {
            constraints.append(titleLabel.bottomAnchor.constraint(equalTo: textContainer.bottomAnchor))
        }
        
        NSLayoutConstraint.activate(constraints)
        
        // Effetti touch
        button.addTarget(self, action: #selector(buttonTouchDown(_:)), for: .touchDown)
        button.addTarget(self, action: #selector(buttonTouchUp(_:)), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        
        return button
    }
    
    // MARK: - Premium Button Actions
    
    @objc private func buttonTouchDown(_ sender: UIButton) {
        UIView.animate(withDuration: 0.1) {
            sender.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
        }
    }
    
    @objc private func buttonTouchUp(_ sender: UIButton) {
        UIView.animate(withDuration: 0.1) {
            sender.transform = .identity
        }
    }
    
    @objc private func premiumFoldersButtonTapped(_ sender: UIButton) {
        switch sender.tag {
        case 1: // Premium button
            showPremiumFromVideoEdit()
        case 2: // Ad button
            showAdToUnlockFolders()
        default:
            break
        }
    }
    
    @objc private func dismissPremiumFoldersPopup(_ sender: UIButton) {
        dismissPremiumFoldersPopupByTag()
    }
    
    @objc private func dismissPremiumFoldersPopupGesture() {
        dismissPremiumFoldersPopupByTag()
    }
    
    private func dismissPremiumFoldersPopupByTag() {
        if let backdrop = view.subviews.first(where: { $0.tag == 1001 }) {
            UIView.animate(withDuration: 0.3, animations: {
                backdrop.alpha = 0
            }) { _ in
                backdrop.removeFromSuperview()
            }
        }
    }
    
    private func showPremiumFromVideoEdit() {
        // Dismiss current popup first
        dismissPremiumFoldersPopupByTag()
        
        // Show premium screen - placeholder for now
        print("🌟 Show premium screen from video edit")
        
        // You can implement this based on your app's premium screen navigation
        // For example:
        // if let premiumVC = PremiumViewController() {
        //     present(premiumVC, animated: true)
        // }
    }
    
    private func showAdToUnlockFolders() {
        // Dismiss current popup
        dismissPremiumFoldersPopupByTag()
        
        // Show ad loading
        showAdLoadingPopup()
        
        // Simulate ad loading and success
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            self.dismissAdLoadingPopup()
            self.unlockPremiumFoldersTemporarily()
        }
    }
    
    private func showAdLoadingPopup() {
        let backdrop = UIView(frame: view.bounds)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        backdrop.tag = 1002 // Different tag for ad loading popup
        view.addSubview(backdrop)
        
        let container = UIView()
        container.backgroundColor = MOYAColors.texture
        container.layer.cornerRadius = 20
        container.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(container)
        
        let activityIndicator = UIActivityIndicatorView(style: .large)
        activityIndicator.color = MOYAColors.titleText
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        activityIndicator.startAnimating()
        container.addSubview(activityIndicator)
        
        let label = UILabel()
        label.text = "Caricamento pubblicità..."
        label.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        label.textColor = MOYAColors.titleText
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        
        NSLayoutConstraint.activate([
            container.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            container.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            container.widthAnchor.constraint(equalToConstant: 200),
            container.heightAnchor.constraint(equalToConstant: 120),
            
            activityIndicator.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            activityIndicator.topAnchor.constraint(equalTo: container.topAnchor, constant: 24),
            
            label.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            label.topAnchor.constraint(equalTo: activityIndicator.bottomAnchor, constant: 16),
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16)
        ])
        
        backdrop.alpha = 0
        UIView.animate(withDuration: 0.3) {
            backdrop.alpha = 1
        }
    }
    
    private func dismissAdLoadingPopup() {
        if let backdrop = view.subviews.first(where: { $0.tag == 1002 }) {
            UIView.animate(withDuration: 0.3, animations: {
                backdrop.alpha = 0
            }) { _ in
                backdrop.removeFromSuperview()
            }
        }
    }
    
    private func unlockPremiumFoldersTemporarily() {
        // Usa il sistema globale di sblocco per 3 minuti
        GlobalPremiumUnlockManager.unlockPremiumGlobally()
        
        // Aggiorna lo stato locale
        self.isCurrentVideoUnlocked = true
        
        // Aggiorna la barra dei filtri per riflettere il nuovo stato
        if let hostingController = filtersBarHostingController {
            let newView = createVideoFiltersBarView()
            hostingController.rootView = AnyView(newView)
        }
        
        // Mostra popup di successo
        showUnlockSuccessPopup()
        
        print("🔓 Premium sbloccato GLOBALMENTE per 3 minuti per tutte le foto e video")
    }
    
    private func showUnlockSuccessPopup() {
        let backdrop = UIView(frame: view.bounds)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        backdrop.tag = 1003 // Different tag for success popup
        view.addSubview(backdrop)
        
        let container = UIView()
        container.backgroundColor = MOYAColors.texture
        container.layer.cornerRadius = 20
        container.translatesAutoresizingMaskIntoConstraints = false
        backdrop.addSubview(container)
        
        let successIcon = UILabel()
        successIcon.text = "✅"
        successIcon.font = UIFont.systemFont(ofSize: 40)
        successIcon.textAlignment = .center
        successIcon.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(successIcon)
        
        let titleLabel = UILabel()
        titleLabel.text = "Sblocco Completato!"
        titleLabel.font = UIFont.systemFont(ofSize: 20, weight: .bold)
        titleLabel.textColor = MOYAColors.titleText
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(titleLabel)
        
        let messageLabel = UILabel()
        messageLabel.text = "Hai accesso a tutti i filtri per 3 minuti"
        messageLabel.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        messageLabel.textColor = MOYAColors.uiElements
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(messageLabel)
        
        NSLayoutConstraint.activate([
            container.centerXAnchor.constraint(equalTo: backdrop.centerXAnchor),
            container.centerYAnchor.constraint(equalTo: backdrop.centerYAnchor),
            container.widthAnchor.constraint(equalToConstant: 280),
            
            successIcon.topAnchor.constraint(equalTo: container.topAnchor, constant: 24),
            successIcon.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            
            titleLabel.topAnchor.constraint(equalTo: successIcon.bottomAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            
            messageLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            messageLabel.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            messageLabel.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            messageLabel.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -24)
        ])
        
        backdrop.alpha = 0
        container.transform = CGAffineTransform(scaleX: 0.8, y: 0.8)
        
        UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.8, initialSpringVelocity: 0.5, options: []) {
            backdrop.alpha = 1
            container.transform = .identity
        }
        
        // Auto dismiss after 3 seconds
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            self.dismissUnlockSuccessPopup()
        }
        
        // Tap to dismiss
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(dismissUnlockSuccessPopup))
        backdrop.addGestureRecognizer(tapGesture)
    }
    
    @objc private func dismissUnlockSuccessPopup() {
        if let backdrop = view.subviews.first(where: { $0.tag == 1003 }) {
            UIView.animate(withDuration: 0.3, animations: {
                backdrop.alpha = 0
            }) { _ in
                backdrop.removeFromSuperview()
            }
        }
    }

}
