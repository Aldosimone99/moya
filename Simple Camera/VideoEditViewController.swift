import UIKit
import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins
import AVFoundation
import AVKit
import MetalKit
import VideoToolbox

class VideoEditViewController: UIViewController {
    
    // MARK: - Properties
    
    private var originalVideoAsset: AVAsset
    private var currentVideoAsset: AVAsset
    private var videoPreviewView: UIView!
    private var playerLayer: AVPlayerLayer!
    private var player: AVPlayer!
    private var playerItem: AVPlayerItem!
    
    // Video controls
    private var playPauseButton: UIButton!
    private var progressSlider: UISlider!
    private var currentTimeLabel: UILabel!
    private var totalTimeLabel: UILabel!
    private var videoControlsContainer: UIView!
    
    // UI Elements (mirrored from PhotoEditViewController)
    private var applyButton: UIButton!
    private var cancelButton: UIButton!

    private var modeButtons: [UIButton] = []
    private var editModeSegmentedControl: UISegmentedControl!
    private var filtersBarHostingController: UIHostingController<AnyView>?
    private var toolsBarHostingController: UIHostingController<AnyView>?
    private var filtersToggleButton: UIButton!
    private var isFiltersVisible = false
    
    // Edit modes (simplified for video)
    enum EditMode: Int {
        case filters = 0
        case tools = 1
    }
    
    private var currentEditMode: EditMode = .filters
    private let context = CIContext()
    private var selectedFilterIndex = 0
    private let filterManager = FilterManager.shared
    private var filters: [String] { filterManager.filters }
    
    // Video-specific properties
    private var videoComposition: AVMutableVideoComposition?
    private var ciContext: CIContext!
    private var isExporting = false
    private var exportProgress: Float = 0.0
    
    // Callback for video editing completion
    var onVideoEdited: ((URL) -> Void)?
    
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
        
        // FORCE RED BACKGROUND FOR DEBUG VISIBILITY
        videoPreviewView.backgroundColor = UIColor.red
        videoPreviewView.layer.backgroundColor = UIColor.red.cgColor
        videoPreviewView.isHidden = false
        print("🔴 [DEBUG] RED BACKGROUND FORCED ON videoPreviewView")
        
        // Check view hierarchy
        print("📹 [VideoEdit] VideoPreviewView superview: \(videoPreviewView.superview != nil)")
        print("📹 [VideoEdit] VideoPreviewView frame: \(videoPreviewView.frame)")
        print("📹 [VideoEdit] VideoPreviewView bounds: \(videoPreviewView.bounds)")
        print("📹 [VideoEdit] VideoPreviewView hidden: \(videoPreviewView.isHidden)")
        print("📹 [VideoEdit] VideoPreviewView alpha: \(videoPreviewView.alpha)")
        
        // Test video asset info
        print("🎬 Video asset debug info:")
        print("   Duration: \(originalVideoAsset.duration)")
        print("   Playable: \(originalVideoAsset.isPlayable)")
        if let tracks = originalVideoAsset.tracks(withMediaType: .video).first {
            print("   Video track found: \(tracks)")
            print("   Natural size: \(tracks.naturalSize)")
        } else {
            print("   ❌ No video track found!")
        }
        
        // Start video playback
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            print("🎬 Starting video playback...")
            self?.player?.play()
            self?.isPlaying = true
            self?.updatePlayPauseButton()
            
            // Check player status
            if let item = self?.player?.currentItem {
                print("🎬 Player item status: \(item.status.rawValue)")
                print("🎬 Player item error: \(String(describing: item.error))")
            }
            
            // Double check red background
            self?.videoPreviewView.backgroundColor = UIColor.red
            print("🔴 [DEBUG] RED BACKGROUND CONFIRMED AFTER DELAY")
        }
        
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
        
        // Update player layer frame when view changes
        if let playerLayer = playerLayer {
            let newFrame = videoPreviewView.bounds
            if newFrame.width > 0 && newFrame.height > 0 {
                playerLayer.frame = newFrame
                print("🎬 Player layer frame updated to: \(playerLayer.frame)")
                print("🎬 VideoPreviewView bounds: \(videoPreviewView.bounds)")
            }
        }
    }
}

// MARK: - Core Setup Methods
extension VideoEditViewController {
    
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
            videoPreviewView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            videoPreviewView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            videoPreviewView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            videoPreviewView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -150)
        ])
    }
    
    private func setupBasicControls() {
        // Apply button
        applyButton = UIButton(type: .system)
        applyButton.setTitle("Salva", for: .normal)
        applyButton.setTitleColor(.white, for: .normal)
        applyButton.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .medium)
        applyButton.backgroundColor = UIColor.systemBlue
        applyButton.layer.cornerRadius = 25
        applyButton.addTarget(self, action: #selector(saveButtonTapped), for: .touchUpInside)
        applyButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(applyButton)
        
        // Cancel button
        cancelButton = UIButton(type: .system)
        cancelButton.setTitle("✕", for: .normal)
        cancelButton.setTitleColor(.white, for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 18, weight: .medium)
        cancelButton.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        cancelButton.layer.cornerRadius = 20
        cancelButton.addTarget(self, action: #selector(cancelButtonTapped), for: .touchUpInside)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(cancelButton)
        
        // Filters toggle button
        filtersToggleButton = UIButton(type: .system)
        filtersToggleButton.setImage(UIImage(systemName: "camera.filters"), for: .normal)
        filtersToggleButton.tintColor = .white
        filtersToggleButton.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        filtersToggleButton.layer.cornerRadius = 20
        filtersToggleButton.addTarget(self, action: #selector(filtersToggleButtonTapped), for: .touchUpInside)
        filtersToggleButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(filtersToggleButton)
        
        // Button constraints
        NSLayoutConstraint.activate([
            cancelButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            cancelButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            cancelButton.widthAnchor.constraint(equalToConstant: 40),
            cancelButton.heightAnchor.constraint(equalToConstant: 40),
            
            filtersToggleButton.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            filtersToggleButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            filtersToggleButton.widthAnchor.constraint(equalToConstant: 40),
            filtersToggleButton.heightAnchor.constraint(equalToConstant: 40),
            
            applyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            applyButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            applyButton.widthAnchor.constraint(equalToConstant: 80),
            applyButton.heightAnchor.constraint(equalToConstant: 50)
        ])
    }
    
    private func setupVideoPlayer() {
        print("🎬 Setting up video player...")
        print("🎬 VideoPreviewView bounds: \(videoPreviewView.bounds)")
        
        // Validate video asset first
        guard validateVideoAsset(currentVideoAsset) else {
            showVideoErrorAndReturn()
            return
        }
        
        // FORCE RED BACKGROUND FOR VISIBILITY TEST
        videoPreviewView.backgroundColor = UIColor.red
        videoPreviewView.layer.backgroundColor = UIColor.red.cgColor
        videoPreviewView.isHidden = false
        videoPreviewView.alpha = 1.0
        print("🔴 [DEBUG] FORCED RED BACKGROUND ON videoPreviewView")
        
        // Create player item from asset
        playerItem = AVPlayerItem(asset: currentVideoAsset)
        player = AVPlayer(playerItem: playerItem)
        
        // Add error monitoring
        setupPlayerErrorMonitoring()
        
        // Create player layer
        playerLayer = AVPlayerLayer(player: player)
        playerLayer.videoGravity = .resizeAspect
        playerLayer.backgroundColor = UIColor.blue.cgColor // Blu per distinguere dal rosso
        playerLayer.borderColor = UIColor.yellow.cgColor  // Bordo giallo per visibilità
        playerLayer.borderWidth = 3.0
        
        // Force layout update first
        view.layoutIfNeeded()
        
        // Set explicit frame - use a safe default if bounds are zero
        let previewFrame = videoPreviewView.bounds
        if previewFrame.width > 0 && previewFrame.height > 0 {
            playerLayer.frame = previewFrame
        } else {
            // Use a default frame if bounds aren't ready
            let defaultFrame = CGRect(x: 0, y: 0, width: view.bounds.width, height: view.bounds.height - 200)
            playerLayer.frame = defaultFrame
            print("🎬 Using default frame: \(defaultFrame)")
        }
        
        // ADD THE LAYER
        videoPreviewView.layer.addSublayer(playerLayer)
        
        print("🎬 Player layer added with frame: \(playerLayer.frame)")
        print("🎬 VideoPreviewView frame: \(videoPreviewView.frame)")
        print("🎬 VideoPreviewView bounds: \(videoPreviewView.bounds)")
        print("🎬 VideoPreviewView layer count after adding: \(videoPreviewView.layer.sublayers?.count ?? 0)")
        
        // Add time observer
        setupTimeObserver()
        
        // Setup player notifications
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(playerDidFinishPlaying),
            name: .AVPlayerItemDidPlayToEndTime,
            object: playerItem
        )
        
        // Force another layout update after adding the layer
        DispatchQueue.main.async {
            if self.videoPreviewView.bounds.width > 0 {
                self.playerLayer.frame = self.videoPreviewView.bounds
                print("🎬 Updated player layer frame: \(self.playerLayer.frame)")
            }
            
            // TRIPLE CHECK: Ensure all visual elements are set
            self.videoPreviewView.backgroundColor = UIColor.red
            self.videoPreviewView.isHidden = false
            print("🔴 [DEBUG] TRIPLE CONFIRMED RED BACKGROUND")
        }
        
        print("✅ Video player setup completed")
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
        
        // Constraints
        NSLayoutConstraint.activate([
            videoControlsContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            videoControlsContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            videoControlsContainer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -80),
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
        // Create mode buttons container
        let modeButtonsContainer = UIView()
        modeButtonsContainer.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        modeButtonsContainer.layer.cornerRadius = 25
        modeButtonsContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(modeButtonsContainer)
        
        // Create mode buttons (only filters and tools)
        let filtersButton = createEditModeButton(title: "Filtri", image: "camera.filters", mode: .filters)
        let toolsButton = createEditModeButton(title: "Strumenti", image: "slider.horizontal.3", mode: .tools)
        
        modeButtons = [filtersButton, toolsButton]
        
        // Add buttons to container
        let stackView = UIStackView(arrangedSubviews: modeButtons)
        stackView.axis = .horizontal
        stackView.distribution = .fillEqually
        stackView.spacing = 0
        stackView.translatesAutoresizingMaskIntoConstraints = false
        modeButtonsContainer.addSubview(stackView)
        
        // Constraints (adjusted width for 2 buttons)
        NSLayoutConstraint.activate([
            modeButtonsContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            modeButtonsContainer.bottomAnchor.constraint(equalTo: videoControlsContainer.topAnchor, constant: -16),
            modeButtonsContainer.heightAnchor.constraint(equalToConstant: 50),
            modeButtonsContainer.widthAnchor.constraint(equalToConstant: 120),
            
            stackView.topAnchor.constraint(equalTo: modeButtonsContainer.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: modeButtonsContainer.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: modeButtonsContainer.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: modeButtonsContainer.bottomAnchor)
        ])
        
        // Select filters mode by default
        updateModeButtonsAppearance()
    }
    
    private func createEditModeButton(title: String, image: String, mode: EditMode) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setImage(UIImage(systemName: image), for: .normal)
        button.titleLabel?.font = UIFont.systemFont(ofSize: 10, weight: .medium)
        button.tintColor = .white
        button.setTitleColor(.white, for: .normal)
        
        // Layout
        button.titleEdgeInsets = UIEdgeInsets(top: 28, left: -20, bottom: 0, right: 0)
        button.imageEdgeInsets = UIEdgeInsets(top: -10, left: 0, bottom: 0, right: 0)
        
        button.tag = mode.rawValue
        button.addTarget(self, action: #selector(editModeButtonTapped), for: .touchUpInside)
        
        return button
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
    
    private func updateFiltersVisibility() {
        if isFiltersVisible {
            // Show filters bar
            setupFiltersBarWithManager()
            // Update button appearance
            filtersToggleButton.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.8)
            filtersToggleButton.setImage(UIImage(systemName: "camera.filters.fill"), for: .normal)
        } else {
            // Hide filters bar
            hideAllEditBars()
            // Update button appearance
            filtersToggleButton.backgroundColor = UIColor.black.withAlphaComponent(0.6)
            filtersToggleButton.setImage(UIImage(systemName: "camera.filters"), for: .normal)
        }
    }
    
    private func updateUIForCurrentMode() {
        print("🔄 Updating UI for current mode: \(currentEditMode)")
        
        // Don't automatically show bars - only show when toggle is active
        if !isFiltersVisible {
            hideAllEditBars()
            return
        }
        
        // Hide all existing bars
        hideAllEditBars()
        
        switch currentEditMode {
        case .filters:
            setupFiltersBarWithManager()
        case .tools:
            setupToolsBar()
        }
        
        // Update mode buttons appearance
        updateModeButtonsAppearance()
    }
    
    private func updateModeButtonsAppearance() {
        for (index, button) in modeButtons.enumerated() {
            if index == currentEditMode.rawValue {
                button.backgroundColor = UIColor.white.withAlphaComponent(0.2)
                button.layer.cornerRadius = 8
            } else {
                button.backgroundColor = UIColor.clear
                button.layer.cornerRadius = 0
            }
        }
    }
    
    // MARK: - Helper Methods
    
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
    
    private func hideAllEditBars() {
        filtersBarHostingController?.view.removeFromSuperview()
        filtersBarHostingController = nil
        
        toolsBarHostingController?.view.removeFromSuperview()
        toolsBarHostingController = nil
    }
    

}

// MARK: - Button Actions
extension VideoEditViewController {
    
    @objc private func cancelButtonTapped() {
        dismiss(animated: true)
    }
    
    @objc private func saveButtonTapped() {
        // Export video with applied filters
        exportVideoWithFilters()
    }
    
    @objc private func editModeButtonTapped(_ sender: UIButton) {
        let newMode = EditMode(rawValue: sender.tag) ?? .filters
        if newMode != currentEditMode {
            currentEditMode = newMode
            updateUIForCurrentMode()
        }
    }
    
    @objc private func filtersToggleButtonTapped() {
        isFiltersVisible.toggle()
        updateFiltersVisibility()
    }
    

    
    // MARK: - Placeholder Methods (to be implemented)
    
    private func exportVideoWithFilters() {
        print("🎬 Starting video export with filters...")
        
        // Show progress indicator
        showExportProgressIndicator()
        
        // Create export session
        guard let exportSession = createExportSession() else {
            hideExportProgressIndicator()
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
        
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30) // 30 FPS
        
        // Create video composition instruction
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: originalVideoAsset.duration)
        
        // Create layer instruction for the video track
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
        layerInstruction.setTransform(transform, at: .zero)
        
        instruction.layerInstructions = [layerInstruction]
        videoComposition.instructions = [instruction]
        
        // Custom compositor for Core Image filters
        videoComposition.customVideoCompositorClass = VideoFilterCompositor.self
        
        // Pass filter and adjustment information
        let filterInfo: [String: Any] = [
            "filterName": filterManager.filterName(at: selectedFilterIndex) ?? "",
            "filterIndex": selectedFilterIndex,
            "brightness": brightness,
            "contrast": contrast,
            "saturation": saturation,
            "exposure": exposure,
            "shadows": shadows,
            "highlights": highlights,
            "temperature": temperature,
            "tint": tint
        ]
        
        instruction.setValue(filterInfo, forKey: "filterInfo")
        
        return videoComposition
    }
    
    private func hasAnyVideoAdjustments() -> Bool {
        return brightness != 0.0 || contrast != 1.0 || saturation != 1.0 ||
               exposure != 0.0 || shadows != 0.0 || highlights != 0.0 ||
               temperature != 0.0 || tint != 0.0
    }
    
    private func handleExportCompletion(_ exportSession: AVAssetExportSession) {
        hideExportProgressIndicator()
        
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
        // Call completion callback
        onVideoEdited?(outputURL)
        
        // Show success feedback
        showExportSuccessAlert(outputURL: outputURL)
        
        // Provide haptic feedback
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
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
    
    private func hideExportProgressIndicator() {
        view.subviews.first { $0.tag == 9999 }?.removeFromSuperview()
    }
    
    private func showExportSuccessAlert(outputURL: URL) {
        let alert = UIAlertController(
            title: "🎉 Export Completato",
            message: "Il video è stato salvato con successo!",
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "Salva nella Libreria", style: .default) { _ in
            self.saveVideoToLibrary(url: outputURL)
        })
        
        alert.addAction(UIAlertAction(title: "Condividi", style: .default) { _ in
            self.shareVideo(url: outputURL)
        })
        
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        
        present(alert, animated: true)
    }
    
    private func showExportErrorAlert(message: String) {
        let alert = UIAlertController(
            title: "❌ Errore Export",
            message: message,
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    private func saveVideoToLibrary(url: URL) {
        // Save to photo library (requires permission)
        print("💾 Saving video to photo library: \(url)")
        // Implementation depends on photo library permissions
    }
    
    private func shareVideo(url: URL) {
        let activityController = UIActivityViewController(
            activityItems: [url],
            applicationActivities: nil
        )
        
        // For iPad
        if let popover = activityController.popoverPresentationController {
            popover.sourceView = applyButton
            popover.sourceRect = applyButton.bounds
        }
        
        present(activityController, animated: true)
    }
    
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
        
        // Set constraints
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -160),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
        
        self.filtersBarHostingController = hostingController
        print("✅ Video filters bar setup completed")
    }
    
    private func createVideoFiltersBarView() -> PhotoEditFiltersBarView {
        return PhotoEditFiltersBarView(
            selectedIndex: Binding(
                get: { self.selectedFilterIndex },
                set: { newIndex in
                    self.selectedFilterIndex = newIndex
                    self.applyVideoFilter(at: newIndex)
                }
            ),
            onFilterSelected: { [weak self] index in
                print("🎨 Video filter selected: \(index)")
                self?.selectVideoFilter(at: index)
            },
            onPremiumRequired: { [weak self] in
                print("💎 Premium required for video filter")
                self?.showPremiumRequiredAlert()
            },
            isCurrentPhotoUnlocked: false // For video we'll handle premium differently
        )
    }
    
    private func selectVideoFilter(at index: Int) {
        guard index != selectedFilterIndex else { return }
        
        print("🎬 Selecting video filter at index: \(index)")
        selectedFilterIndex = index
        
        // Apply filter to video player in real-time
        applyVideoFilter(at: index)
        
        // Provide haptic feedback
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
    }
    
    private func applyVideoFilter(at index: Int) {
        guard index >= 0 && index < filters.count else { return }
        
        print("🎨 Applying video filter at index: \(index)")
        
        if index == 0 {
            // Remove all filters (normal)
            removeVideoComposition()
        } else {
            // Apply filter using video composition
            createVideoCompositionWithFilter(at: index)
        }
    }
    
    private func removeVideoComposition() {
        print("🔄 Removing video composition (normal filter)")
        playerItem.videoComposition = nil
    }
    
    private func createVideoCompositionWithFilter(at index: Int) {
        guard let filterName = filterManager.filterName(at: index) else {
            print("❌ No filter name found for index: \(index)")
            return
        }
        
        print("🎨 Creating video composition with filter: \(filterName)")
        
        let videoComposition = AVMutableVideoComposition()
        
        // Set up basic composition properties
        if let track = originalVideoAsset.tracks(withMediaType: .video).first {
            let naturalSize = track.naturalSize
            let transform = track.preferredTransform
            
            // Determine the correct size and transform
            let videoSize = naturalSize.applying(transform)
            let renderSize = CGSize(width: abs(videoSize.width), height: abs(videoSize.height))
            
            videoComposition.renderSize = renderSize
            videoComposition.frameDuration = CMTime(value: 1, timescale: 30) // 30 FPS
            
            // Create video composition instruction
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = CMTimeRange(start: .zero, duration: originalVideoAsset.duration)
            
            // Create layer instruction for the video track
            let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
            layerInstruction.setTransform(transform, at: .zero)
            
            instruction.layerInstructions = [layerInstruction]
            videoComposition.instructions = [instruction]
            
            // Custom compositor for Core Image filters
            videoComposition.customVideoCompositorClass = VideoFilterCompositor.self
            
            // Pass filter information to compositor
            let filterInfo: [String: Any] = [
                "filterName": filterName,
                "filterIndex": index,
                "brightness": brightness,
                "contrast": contrast,
                "saturation": saturation,
                "exposure": exposure,
                "shadows": shadows,
                "highlights": highlights,
                "temperature": temperature,
                "tint": tint
            ]
            
            instruction.setValue(filterInfo, forKey: "filterInfo")
            
            // Apply the composition to the player
            playerItem.videoComposition = videoComposition
            
            print("✅ Video composition created and applied")
        } else {
            print("❌ No video track found in asset")
        }
    }
    
    private func showPremiumRequiredAlert() {
        let alert = UIAlertController(
            title: "Premium Required",
            message: "This filter requires a premium subscription.",
            preferredStyle: .alert
        )
        
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
    
    private func setupToolsBar() {
        print("🔧 Setting up tools bar for video...")
        
        // Create tools bar view (similar to photo editing)
        let toolsBarView = createVideoToolsBarView()
        let hostingController = UIHostingController(rootView: AnyView(toolsBarView))
        
        // Configure hosting controller
        hostingController.view.backgroundColor = UIColor.clear
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        
        // Add to view hierarchy
        addChild(hostingController)
        view.addSubview(hostingController.view)
        hostingController.didMove(toParent: self)
        
        // Set constraints
        NSLayoutConstraint.activate([
            hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -160),
            hostingController.view.heightAnchor.constraint(equalToConstant: 100)
        ])
        
        self.toolsBarHostingController = hostingController
        print("✅ Video tools bar setup completed")
    }
    
    private func createVideoToolsBarView() -> PhotoEditToolsView {
        return PhotoEditToolsView(
            brightness: Binding(
                get: { self.brightness },
                set: { self.brightness = $0; self.updateVideoWithAdjustments() }
            ),
            contrast: Binding(
                get: { self.contrast },
                set: { self.contrast = $0; self.updateVideoWithAdjustments() }
            ),
            saturation: Binding(
                get: { self.saturation },
                set: { self.saturation = $0; self.updateVideoWithAdjustments() }
            ),
            exposure: Binding(
                get: { self.exposure },
                set: { self.exposure = $0; self.updateVideoWithAdjustments() }
            ),
            shadows: Binding(
                get: { self.shadows },
                set: { self.shadows = $0; self.updateVideoWithAdjustments() }
            ),
            highlights: Binding(
                get: { self.highlights },
                set: { self.highlights = $0; self.updateVideoWithAdjustments() }
            )
        )
    }
    
    private func updateVideoWithAdjustments() {
        // Update video composition with new adjustment values
        if selectedFilterIndex > 0 || hasAnyVideoAdjustments() {
            createVideoCompositionWithFilter(at: selectedFilterIndex)
        } else {
            removeVideoComposition()
        }
    }
    

    

}

