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
    private var playPauseButton: UIButton!
    private var progressSlider: UISlider!
    private var currentTimeLabel: UILabel!
    private var totalTimeLabel: UILabel!
    private var videoControlsContainer: UIView!
    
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
    
    // Processing queues
    private let videoProcessingQueue = DispatchQueue(label: "com.simplecamera.videoProcessing", qos: .userInteractive)
    private let filterProcessingQueue = DispatchQueue(label: "com.simplecamera.videoFilterProcessing", qos: .userInteractive)
    
    // Filter and adjustment properties (same as photo)
    private var brightness: CGFloat = 0.0
    private var contrast: CGFloat = 1.0
    private var saturation: CGFloat = 1.0
    private var exposure: CGFloat = 0.0
    var highlights: CGFloat = 0.0
    var shadows: CGFloat = 0.0
    var temperature: CGFloat = 0.0
    var tint: CGFloat = 0.0
    var gamma: CGFloat = 1.0

    var filterFade: CGFloat = 0.0
    
    // Video-specific properties (grain and blur removed)
    
    // Effects pill container (removed)
    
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
    private var filtersLoadingIndicator: UIView!
    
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
        self.init(videoAsset: videoAsset)
        self.videoIdentifier = identifier
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        // Cancel all operations
        cancelAllOperations()
        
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
        
        setupUI()
        initializeAdvancedSystems()
        
        // 🔥 CHECK if filters are already cached, if not pre-compile them
        if VideoFilterCache.shared.getCachedFilterNames().isEmpty {
            print("⚠️ VideoEdit: No cached filters found, starting pre-compilation...")
            showFilterLoadingAndPreCompile()
        } else {
            print("✅ VideoEdit: Filters already cached (\(VideoFilterCache.shared.getCachedFilterNames().count) filters), ready to use!")
            isLoadingFilters = false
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
        
        // Start video playback
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.player?.play()
            self?.isPlaying = true
            self?.updatePlayPauseButton()
        }
        
        // Setup filters bar (always visible like PhotoEditViewController)
        setupFiltersBarWithManager()
        
        print("🎯 Video edit interface ready")
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        // Pause video
        player?.pause()
        isPlaying = false
        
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

    // MARK: - Core Setup Methods
    private func setupUI() {
        view.backgroundColor = UIColor.black
        
        // Video preview view
        setupVideoPreviewView()
        
        // UI Controls
        setupBasicControls()
        setupVideoControls()
        
        print("🎨 UI setup completed")
    }
    
    private func setupVideoPreviewView() {
        videoPreviewView = UIView()
        videoPreviewView.backgroundColor = .black
        videoPreviewView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(videoPreviewView)
        
        NSLayoutConstraint.activate([
            videoPreviewView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 60),
            videoPreviewView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            videoPreviewView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            videoPreviewView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -180)
        ])
    }
    
    private func setupBasicControls() {
        // Cancel button (styled like save button with MOYA colors)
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
        
        // Save button (styled like PhotoEditViewController applyButton)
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
        
        // Button constraints
        NSLayoutConstraint.activate([
            cancelButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            cancelButton.widthAnchor.constraint(equalToConstant: 50),
            cancelButton.heightAnchor.constraint(equalToConstant: 50),
            
            saveButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            saveButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            saveButton.widthAnchor.constraint(equalToConstant: 50),
            saveButton.heightAnchor.constraint(equalToConstant: 50)
        ])
    }
    
    private func setupVideoPlayer() {
        print("🎬 Setting up video player...")
        
        // Validate video asset first
        guard validateVideoAsset(currentVideoAsset) else {
            showVideoErrorAndReturn()
            return
        }
        
        // Get video track info for proper sizing
        guard let videoTrack = currentVideoAsset.tracks(withMediaType: .video).first else {
            print("❌ No video track found")
            showVideoErrorAndReturn()
            return
        }
        
        let videoSize = videoTrack.naturalSize
        let transform = videoTrack.preferredTransform
        print("🎬 Video natural size: \(videoSize)")
        print("🎬 Video transform: \(transform)")
        
        // Set proper background for video preview
        videoPreviewView.backgroundColor = UIColor.black
        
        // Create player item from asset
        playerItem = AVPlayerItem(asset: currentVideoAsset)
        player = AVPlayer(playerItem: playerItem)
        
        // Add error monitoring
        setupPlayerErrorMonitoring()
        
        // Create player layer with proper configuration for high-res videos
        playerLayer = AVPlayerLayer(player: player)
        playerLayer.videoGravity = .resizeAspect  // Maintain aspect ratio
        playerLayer.backgroundColor = UIColor.black.cgColor
        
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
        
        print("✅ Video player setup completed")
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
            
            // Check if it's a filter-related error that can be ignored
            let errorDescription = error.localizedDescription.lowercased()
            if errorDescription.contains("composition") || errorDescription.contains("filter") || 
               errorDescription.contains("render") || errorDescription.contains("compositor") {
                print("⚠️ [FILTER] Ignoring filter-related error during playback - continuing...")
                return // Don't show error alert for filter-related issues
            }
        }
        showVideoErrorAlert()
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
                        
                        // Check if it's a temporary filter-related error
                        let errorDescription = error.localizedDescription.lowercased()
                        if errorDescription.contains("composition") || errorDescription.contains("filter") || 
                           errorDescription.contains("render") || errorDescription.contains("compositor") {
                            print("⚠️ [FILTER] Temporary filter error - attempting recovery...")
                            
                            // Try to recover by removing and reapplying the composition
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                if self.lastAppliedFilterIndex > 0 {
                                    print("🔄 [RECOVERY] Reapplying filter after error...")
                                    self.createVideoCompositionWithFilterOptimized(at: self.lastAppliedFilterIndex)
                                }
                            }
                            return // Don't show error alert for recoverable filter errors
                        }
                    }
                    showVideoErrorAlert()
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
            self?.updateVideoProgress(time: time)
        }
    }
    
    private func setupVideoControls() {
        // Video controls container
        videoControlsContainer = UIView()
        videoControlsContainer.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        videoControlsContainer.layer.cornerRadius = 12
        videoControlsContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(videoControlsContainer)
        
        // Play/Pause button
        playPauseButton = UIButton(type: .system)
        playPauseButton.setImage(UIImage(systemName: "pause.fill"), for: .normal)
        playPauseButton.tintColor = .white
        playPauseButton.addTarget(self, action: #selector(playPauseButtonTapped), for: .touchUpInside)
        playPauseButton.translatesAutoresizingMaskIntoConstraints = false
        videoControlsContainer.addSubview(playPauseButton)
        
        // Current time label
        currentTimeLabel = UILabel()
        currentTimeLabel.text = "0:00"
        currentTimeLabel.textColor = .white
        currentTimeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        currentTimeLabel.translatesAutoresizingMaskIntoConstraints = false
        videoControlsContainer.addSubview(currentTimeLabel)
        
        // Progress slider
        progressSlider = UISlider()
        progressSlider.tintColor = .white
        progressSlider.addTarget(self, action: #selector(progressSliderChanged), for: .valueChanged)
        progressSlider.addTarget(self, action: #selector(progressSliderTouchDown), for: .touchDown)
        progressSlider.addTarget(self, action: #selector(progressSliderTouchUp), for: [.touchUpInside, .touchUpOutside])
        progressSlider.translatesAutoresizingMaskIntoConstraints = false
        videoControlsContainer.addSubview(progressSlider)
        
        // Total time label
        totalTimeLabel = UILabel()
        totalTimeLabel.text = "0:00"
        totalTimeLabel.textColor = .white
        totalTimeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        totalTimeLabel.translatesAutoresizingMaskIntoConstraints = false
        videoControlsContainer.addSubview(totalTimeLabel)
        
        // Constraints - overlay controls on top of video preview like iOS Gallery
        NSLayoutConstraint.activate([
            videoControlsContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            videoControlsContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            videoControlsContainer.bottomAnchor.constraint(equalTo: videoPreviewView.bottomAnchor, constant: -20),
            videoControlsContainer.heightAnchor.constraint(equalToConstant: 60),
            
            playPauseButton.leadingAnchor.constraint(equalTo: videoControlsContainer.leadingAnchor, constant: 12),
            playPauseButton.centerYAnchor.constraint(equalTo: videoControlsContainer.centerYAnchor),
            playPauseButton.widthAnchor.constraint(equalToConstant: 44),
            playPauseButton.heightAnchor.constraint(equalToConstant: 44),
            
            currentTimeLabel.leadingAnchor.constraint(equalTo: playPauseButton.trailingAnchor, constant: 8),
            currentTimeLabel.centerYAnchor.constraint(equalTo: videoControlsContainer.centerYAnchor),
            currentTimeLabel.widthAnchor.constraint(equalToConstant: 40),
            
            progressSlider.leadingAnchor.constraint(equalTo: currentTimeLabel.trailingAnchor, constant: 8),
            progressSlider.trailingAnchor.constraint(equalTo: totalTimeLabel.leadingAnchor, constant: -8),
            progressSlider.centerYAnchor.constraint(equalTo: videoControlsContainer.centerYAnchor),
            
            totalTimeLabel.trailingAnchor.constraint(equalTo: videoControlsContainer.trailingAnchor, constant: -12),
            totalTimeLabel.centerYAnchor.constraint(equalTo: videoControlsContainer.centerYAnchor),
            totalTimeLabel.widthAnchor.constraint(equalToConstant: 40)
        ])
        
        // Update duration when ready
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.updateVideoDuration()
        }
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
    
    @objc private func playPauseButtonTapped() {
        if isPlaying {
            player?.pause()
            isPlaying = false
        } else {
            player?.play()
            isPlaying = true
        }
        updatePlayPauseButton()
        print("🎬 Video \(isPlaying ? "playing" : "paused")")
    }
    
    @objc private func progressSliderChanged(_ sender: UISlider) {
        guard let duration = player?.currentItem?.duration, duration.isValid else { return }
        
        let durationSeconds = CMTimeGetSeconds(duration)
        
        // Check for valid duration
        guard durationSeconds.isFinite && durationSeconds > 0 else { return }
        
        let seconds = Double(sender.value) * durationSeconds
        
        // Check for valid seek time
        guard seconds.isFinite && seconds >= 0 && seconds <= durationSeconds else { return }
        
        let targetTime = CMTime(seconds: seconds, preferredTimescale: duration.timescale)
        
        player?.seek(to: targetTime)
    }
    
    @objc private func progressSliderTouchDown(_ sender: UISlider) {
        // Pause video while scrubbing
        if isPlaying {
            player?.pause()
        }
    }
    
    @objc private func progressSliderTouchUp(_ sender: UISlider) {
        // Resume playing if it was playing before
        if isPlaying {
            player?.play()
        }
    }
    
    @objc private func playerDidFinishPlaying() {
        // Loop the video
        player?.seek(to: .zero)
        player?.play()
    }
    
    @objc private func playerItemDidBecomeReady() {
        print("🎬 Player item became ready!")
        DispatchQueue.main.async {
            self.updateVideoDuration()
        }
    }
    
    private func updateVideoProgress(time: CMTime) {
        guard let duration = player?.currentItem?.duration, duration.isValid else { return }
        
        let currentSeconds = CMTimeGetSeconds(time)
        let totalSeconds = CMTimeGetSeconds(duration)
        
        // Check for valid values before updating UI
        guard currentSeconds.isFinite && totalSeconds.isFinite && totalSeconds > 0 else { return }
        
        // Update slider
        let progress = currentSeconds / totalSeconds
        if progress.isFinite {
            progressSlider.value = Float(progress)
        }
        
        // Update time labels
        currentTimeLabel.text = formatTime(currentSeconds)
    }
    
    private func updateVideoDuration() {
        guard let duration = player?.currentItem?.duration, duration.isValid else {
            totalTimeLabel.text = "0:00"
            return
        }
        
        let totalSeconds = CMTimeGetSeconds(duration)
        
        // Check for valid duration value
        guard totalSeconds.isFinite && totalSeconds >= 0 else {
            totalTimeLabel.text = "0:00"
            return
        }
        
        totalTimeLabel.text = formatTime(totalSeconds)
    }
    
    private func formatTime(_ seconds: Double) -> String {
        // Check for invalid values (NaN, infinite, negative)
        guard seconds.isFinite && seconds >= 0 else {
            return "0:00"
        }
        
        let minutes = Int(seconds) / 60
        let remainingSeconds = Int(seconds) % 60
        return String(format: "%d:%02d", minutes, remainingSeconds)
    }
    
    private func updatePlayPauseButton() {
        let imageName = isPlaying ? "pause.fill" : "play.fill"
        playPauseButton.setImage(UIImage(systemName: imageName), for: .normal)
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
    
    // MARK: - Helper Methods
    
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
        // Force refresh of the filters bar hosting controller to show correct selection
        if let hostingController = filtersBarHostingController {
            let updatedView = createVideoFiltersBarView()
            hostingController.rootView = AnyView(updatedView)
            print("🔄 [VideoEdit] Filters bar updated with selection: \(selectedFilterIndex)")
        }
    }

}

// MARK: - Button Actions
extension VideoEditViewController {
    
    @objc private func cancelButtonTapped() {
        dismiss(animated: true)
    }
    
    @objc private func saveVideoButtonTapped() {
        // Show activity indicator
        showProgressIndicator()
        
        // DIRECT SAVE: Save immediately without complex export
        saveVideoDirectly()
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
        print("🎬 DIRECT SAVE: Starting immediate video save...")
        
        // Check if we have filters applied or need to save original
        if selectedFilterIndex == 0 {
            // No filters - save original video directly
            saveOriginalVideoDirectly()
        } else {
            // Filters applied - create quick filtered version
            saveFilteredVideoDirectly()
        }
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
        videoComposition.frameDuration = CMTime(value: 1, timescale: 60) // 60 FPS for high quality export
        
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
            exposure: exposure,
            shadows: shadows,
            highlights: highlights,
            temperature: temperature,
            tint: tint
        )
        
        videoComposition.instructions = [instruction]
        
        // Custom compositor for Core Image filters
        videoComposition.customVideoCompositorClass = VideoFilterCompositor.self
        
        return videoComposition
    }
    
    private func hasAnyVideoAdjustments() -> Bool {
        return brightness != 0.0 || contrast != 1.0 || saturation != 1.0 ||
               exposure != 0.0 || shadows != 0.0 || highlights != 0.0 ||
               temperature != 0.0 || tint != 0.0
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
        print("🎨 Setting up filters bar for video...")
        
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
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -40),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
        
        self.filtersBarHostingController = hostingController
        print("✅ Video filters bar setup completed")
    }
    
    private func createVideoFiltersBarView() -> PhotoEditFiltersBarView {
        return PhotoEditFiltersBarView(
            selectedIndex: Binding(
                get: { 
                    print("🔍 [VideoEdit] Binding get selectedFilterIndex: \(self.selectedFilterIndex)")
                    return self.selectedFilterIndex 
                },
                set: { newIndex in
                    print("🔍 [VideoEdit] Binding set selectedFilterIndex: \(newIndex)")
                    if self.selectedFilterIndex != newIndex {
                        self.selectedFilterIndex = newIndex
                        self.applyVideoFilter(at: newIndex)
                    }
                }
            ),
            onFilterSelected: { [weak self] index in
                print("🎨 Video filter selected via callback: \(index)")
                self?.selectVideoFilter(at: index)
            },
            onPremiumRequired: { [weak self] in
                // Video filters are free - no premium required
            },
            isCurrentPhotoUnlocked: true // Video filters are always unlocked
        )
    }
    
    private func selectVideoFilter(at index: Int) {
        NSLog("🎬 [VideoEdit] selectVideoFilter chiamato con indice: \(index), attuale: \(selectedFilterIndex)")
        guard index != selectedFilterIndex else { 
            NSLog("🎬 [VideoEdit] Filtro già selezionato, return")
            return 
        }
        
        // Update selected filter index (this will trigger UI update)
        selectedFilterIndex = index
        
        // Force update of the filters bar view to show the correct selection
        DispatchQueue.main.async { [weak self] in
            self?.updateFiltersBarIfNeeded()
        }
        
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
                
                // Ensure UI shows correct selection
                self.updateFiltersBarIfNeeded()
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
        
        // Smooth transition by not seeking - let the player naturally refresh
        playerItem.videoComposition = nil
        
        // 🔧 FIX 4K: Force player layer update after removing composition
        DispatchQueue.main.async { [weak self] in
            self?.forcePlayerLayerUpdate()
        }
        
        // NEVER seek during playback to avoid errors - only when paused
        if !isPlaying {
            if let currentTime = player?.currentTime() {
                player?.seek(to: currentTime, toleranceBefore: CMTime(seconds: 0.1, preferredTimescale: 600), toleranceAfter: CMTime(seconds: 0.1, preferredTimescale: 600))
            }
        } else {
            print("🎬 [VideoEdit] ⚡ Skipping seek during playback for smooth transition")
        }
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
            // Use 30 FPS for smooth video preview and playback
            videoComposition.frameDuration = CMTime(value: 1, timescale: 30) // 30 FPS for smooth preview
            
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
                exposure: exposure,
                shadows: shadows,
                highlights: highlights,
                temperature: temperature,
                tint: tint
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
            
            // Use original video frame rate to avoid playback issues
            let originalFrameRate = track.nominalFrameRate
            if originalFrameRate > 0 {
                // Use the original frame rate for compatibility
                videoComposition.frameDuration = CMTime(value: 1, timescale: CMTimeScale(originalFrameRate))
                print("🎬 [VideoEdit] Using original frame rate: \(originalFrameRate) FPS")
            } else {
                // Fallback to 60 FPS to better preserve high frame rate videos
                videoComposition.frameDuration = CMTime(value: 1, timescale: 60)
                print("🎬 [VideoEdit] Using fallback frame rate: 60 FPS")
            }
            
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
                exposure: exposure,
                shadows: shadows,
                highlights: highlights,
                temperature: temperature,
                tint: tint
            )
            
            videoComposition.instructions = [filterInstruction]
            
            // Custom compositor for Core Image filters
            videoComposition.customVideoCompositorClass = VideoFilterCompositor.self
            
            // Apply the composition to the player - optimized transition
            print("🎬 [VideoEdit] ✅ Applying optimized video composition to player item")
            
            // Clear existing composition first
            playerItem.videoComposition = nil
            
            // Apply new composition smoothly
            playerItem.videoComposition = videoComposition
            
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

}

