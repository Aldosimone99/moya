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
    
    // Video controls
    // Removed time indicator - using tap for play/pause and long press for before/after preview
    
    // UI Elements (simplified from PhotoEditViewController)
    private var cancelButton: UIButton!
    private var saveButton: UIButton!
    private var filtersBarHostingController: UIHostingController<AnyView>?
    private let context = CIContext()
    private var selectedFilterIndex = 0
    /// Miniature dei filtri generate da un fotogramma del video
    private let filterThumbnails = FilterThumbnailRenderer()
    private var filterThumbnailGenerator: AVAssetImageGenerator?
    private let filterManager = FilterManager.shared
    private var filters: [String] { filterManager.filters }
    

    // Video-specific properties
    private var ciContext: CIContext!
    
    // Performance optimization properties
    
    // Callback for video editing completion
    /// `true` se il video in galleria è stato sostituito.
    var onVideoEdited: ((URL, UIImage) -> Bool)?
    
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
        /// Id del filtro: l'indice cambia se si aggiungono o riordinano filtri (assente nei
        /// salvataggi vecchi)
        let filterName: String?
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
    
    // Cancellation and operations
    private var currentFilterOperation: DispatchWorkItem?
    private var currentAdjustmentOperation: DispatchWorkItem?
    private var adjustmentTimer: Timer?
    
    // Loading indicators
    private var isLoadingFilters = false
    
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
        
        // I filtri caricano la loro LUT al primo uso: niente pre-caricamento
        isLoadingFilters = false
        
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
        
        // Filtro, grana e regolazioni salvate (anche senza filtro), poi lo stato del pulsante Strumenti
        refreshVideoCompositionForCurrentState()
        updateEffectsToolsButtonAppearanceForVideo()
        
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
                            self.refreshVideoCompositionForCurrentState()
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
        // Prima/dopo solo se c'è un filtro o una regolazione
        guard !currentParameters.isNeutral else { return }
        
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
        refreshVideoCompositionForCurrentState()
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

    // Helper per ottenere il frame corrente del video come CIImage
    private func getCurrentVideoFrame() -> CIImage? {
        guard let playerItem = playerItem else { return nil }
        
        // Per ora creiamo un'immagine di test. In una implementazione completa,
        // dovremmo estrarre un frame dal video asset
        let size = CGSize(width: 1920, height: 1080)
        let ciImage = CIImage(color: CIColor.black).cropped(to: CGRect(origin: .zero, size: size))
        return ciImage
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
            selectedFilterIndex = settings.filterName.flatMap { filterManager.filterIndex(for: $0) }
                ?? (settings.filterIndex < filters.count ? settings.filterIndex : 0)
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
    
    private func currentVideoSettings() -> VideoSettings {
        VideoSettings(
            filterIndex: selectedFilterIndex,
            filterName: selectedFilterIndex > 0 ? filterManager.filterName(at: selectedFilterIndex) : nil,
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
    }

    private func saveVideoSettings(_ settings: VideoSettings) {
        guard let settingsKey = videoSettingsKey else { return }
        do {
            UserDefaults.standard.set(try JSONEncoder().encode(settings), forKey: settingsKey)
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
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        saveVideoInstantly()
    }

    // MARK: - Direct Video Save (Immediate)

    /// Chiude subito l'editor: l'avanzamento e l'esito li mostra la Home, sul video in galleria.
    private func saveVideoInstantly() {
        saveInBackground(asset: currentVideoAsset, parameters: currentParameters, settings: currentVideoSettings())
        dismiss(animated: true)
    }

    /// Le impostazioni si salvano solo a video sostituito: annullando, o se l'esportazione fallisce,
    /// restano quelle che corrispondono al file in galleria.
    /// `self` resta in vita fino alla fine, perché `onVideoEdited` arriva dopo la chiusura.
    private func saveInBackground(asset: AVAsset, parameters: VideoEditParameters, settings: VideoSettings) {
        let sourceURL = (asset as? AVURLAsset)?.url
        if let sourceURL { saveOriginalVideoForRetroactivity(sourceURL: sourceURL) }

        var userInfo: [String: Any] = [:]
        userInfo["identifier"] = videoIdentifier
        NotificationCenter.default.post(name: .init("VideoSaveStarted"), object: nil, userInfo: userInfo)

        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let finish: (Result<URL, Error>) -> Void = { result in
            var success = false
            if case .success(let url) = result {
                if let thumbnail = Self.thumbnail(of: url) {
                    success = true
                    if self.onVideoEdited?(url, thumbnail) == true { self.saveVideoSettings(settings) }
                } else {
                    try? FileManager.default.removeItem(at: url)
                }
            }
            userInfo["success"] = success
            NotificationCenter.default.post(name: .init("VideoSaveCompleted"), object: nil, userInfo: userInfo)
        }

        if parameters.isNeutral, let sourceURL {
            // Nessuna modifica: torna il file originale, senza ricodificarlo
            let fileExtension = sourceURL.pathExtension.isEmpty ? "mov" : sourceURL.pathExtension
            let outputURL = documentsURL.appendingPathComponent("elegant_original_\(UUID().uuidString).\(fileExtension)")
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result { try FileManager.default.copyItem(at: sourceURL, to: outputURL) }.map { outputURL }
                DispatchQueue.main.async { finish(result) }
            }
        } else {
            // In galleria arriva solo il file completo: se l'app viene chiusa a metà, i pezzi restano tra i temporanei
            let name = "elegant_filtered_\(UUID().uuidString).mp4"
            let temporaryURL = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            VideoEditExporter.export(asset, parameters: parameters, to: temporaryURL) { result in
                finish(result.flatMap { url in
                    Result {
                        let outputURL = documentsURL.appendingPathComponent(name)
                        try FileManager.default.moveItem(at: url, to: outputURL)
                        return outputURL
                    }
                })
            }
        }
    }

    private static func thumbnail(of url: URL) -> UIImage? {
        let asset = AVAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let seconds = CMTimeGetSeconds(asset.duration)
        let time = CMTime(seconds: seconds.isFinite ? min(1, seconds / 2) : 0, preferredTimescale: 600)
        return (try? generator.copyCGImage(at: time, actualTime: nil)).map { UIImage(cgImage: $0) }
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
        loadFilterThumbnailSource()
        return PhotoEditFiltersBarView(
            selectedID: Binding(
                get: { [weak self] in
                    guard let self, self.selectedFilterIndex > 0 else { return nil }
                    return self.filterManager.filterName(at: self.selectedFilterIndex)
                },
                set: { _ in }  // la selezione passa da onFilterSelected
            ),
            intensity: nil,
            thumbnails: filterThumbnails,
            onFilterSelected: { [weak self] id in
                guard let self = self else { return }
                let index = id.flatMap { self.filterManager.filterIndex(for: $0) } ?? 0
                self.selectedFilterIndex = index

                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()

                // La barra legge la selezione dal binding: va ricreata per vederla
                self.filtersBarHostingController?.rootView = AnyView(self.createVideoFiltersBarView())
                self.selectVideoFilter(at: index)
            }
        )
    }

    /// Fotogramma del video per le miniature della barra filtri (una volta, in background)
    private func loadFilterThumbnailSource() {
        guard filterThumbnailGenerator == nil else { return }
        let generator = AVAssetImageGenerator(asset: originalVideoAsset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 600, height: 600)
        filterThumbnailGenerator = generator
        let seconds = CMTimeGetSeconds(originalVideoAsset.duration)
        let time = CMTime(seconds: seconds.isFinite ? min(1.0, seconds / 2) : 0, preferredTimescale: 600)
        generator.generateCGImageAsynchronously(for: time) { [weak self] cgImage, _, _ in
            guard let cgImage else { return }
            DispatchQueue.main.async {
                self?.filterThumbnails.setSource(UIImage(cgImage: cgImage))
            }
        }
    }

    private func selectVideoFilter(at index: Int) {
        // Carica la LUT in background, poi applica il filtro al player
        if index > 0, let filterName = filterManager.filterName(at: index) {
            LUTFilterCache.shared.preload(filterNamed: filterName) { [weak self] _ in
                // Nel frattempo può essere stato scelto un altro filtro
                guard self?.selectedFilterIndex == index else { return }
                self?.scheduleVideoCompositionRefresh()
            }
        } else {
            scheduleVideoCompositionRefresh()
        }
    }

    private func removeVideoCompositionOptimized() {
        print("🔄 [VideoEdit] Removing video composition (optimized)")
        
        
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
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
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
        var active = Set<PhotoEditEffectsToolsBarView.Tool>()
        if isFilmGrainControlsVisible || filmGrainIntensity > 0.0 { active.insert(.grain) }
        if isBlurIntensityBarVisible || blurIntensity > 0.0 { active.insert(.blur) }
        if isExposureIntensityBarVisible || exposure != 0.0 { active.insert(.adjustment(.exposure)) }
        if isHighlightsIntensityBarVisible || highlights != 0.0 { active.insert(.adjustment(.highlights)) }
        return PhotoEditEffectsToolsBarView(
            tools: [.adjustment(.exposure), .adjustment(.highlights), .grain, .blur],
            activeTools: active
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
        case .adjustment(.highlights):
            showHighlightsIntensityBarForVideo()
        case .adjustment:
            showExposureIntensityBarForVideo()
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
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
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
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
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
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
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
        scheduleVideoCompositionRefresh()
        updateEffectsToolsButtonAppearanceForVideo()
        print("🎞️ Film Grain Intensity MOYA vintage per video aggiornata: \(newIntensity)")
    }
    
    /// Aggiorna la dimensione del film grain con controlli MOYA eleganti per video
    private func updateFilmGrainSizeForVideo(_ newSize: CGFloat) {
        print("🎞️ [MOYA VINTAGE VIDEO] updateFilmGrainSize chiamato: \(newSize)")
        filmGrainSize = newSize
        scheduleVideoCompositionRefresh()
        updateEffectsToolsButtonAppearanceForVideo()
        print("🎞️ Film Grain Size MOYA vintage per video aggiornata: \(newSize)")
    }

    private func handleBlurIntensityBarChangeForVideo(_ newIntensity: CGFloat) {
        blurIntensity = newIntensity
        scheduleVideoCompositionRefresh()
        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func handleExposureIntensityBarChangeForVideo(_ newValue: CGFloat) {
        exposure = newValue
        scheduleVideoCompositionRefresh()
        updateEffectsToolsButtonAppearanceForVideo()
    }

    private func handleHighlightsIntensityBarChangeForVideo(_ newValue: CGFloat) {
        highlights = newValue
        scheduleVideoCompositionRefresh()
        updateEffectsToolsButtonAppearanceForVideo()
    }

    /// Aspetta che il dito si fermi un attimo: ogni cambio di composizione ha un costo.
    private func scheduleVideoCompositionRefresh() {
        adjustmentTimer?.invalidate()
        adjustmentTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: false) { [weak self] _ in
            self?.refreshVideoCompositionForCurrentState()
        }
    }

    /// Filtro e regolazioni come sono adesso, per l'anteprima e per l'esportazione
    private var currentParameters: VideoEditParameters {
        VideoEditParameters(
            filterName: selectedFilterIndex > 0 ? filterManager.filterName(at: selectedFilterIndex) : nil,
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
        )
    }

    /// Porta il player allo stato attuale. Lavora sempre sui valori correnti, quindi si può
    /// chiamare quante volte si vuole.
    private func refreshVideoCompositionForCurrentState() {
        guard let playerItem = playerItem else { return }
        guard let composition = VideoEditComposition.make(for: currentVideoAsset, parameters: currentParameters) else {
            if playerItem.videoComposition != nil { removeVideoCompositionOptimized() }
            return
        }

        playerItem.videoComposition = composition
        forcePlayerLayerUpdate()

        // In pausa il fotogramma va ridisegnato; in riproduzione ci pensa il successivo
        if !isPlaying, let player = player {
            let tolerance = CMTime(seconds: 0.1, preferredTimescale: 600)
            player.seek(to: player.currentTime(), toleranceBefore: tolerance, toleranceAfter: tolerance)
        }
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

        // Qui non si salva: gira anche durante setupUI, prima che le impostazioni siano state lette
        effectsToolsButton.layer.cornerRadius = 22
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
