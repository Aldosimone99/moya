//
//  FilmGrainView.swift
//  Simple Camera
//
//  Created by FilmGrain System on 04/11/2024.
//

import SwiftUI

#if canImport(UIKit)
import UIKit

// MARK: - Film Grain Demo View (SwiftUI)

/// Vista demo SwiftUI per testare e regolare l'effetto Film Grain
/// Fornisce un'interfaccia completa con slider per intensità e dimensione, e haptic feedback
@available(iOS 15.0, *)
struct FilmGrainView: View {
    
    // MARK: - Properties
    
    /// Immagine originale da elaborare
    let originalImage: UIImage
    
    /// Immagine risultante con effetto applicato
    @State private var processedImage: UIImage
    
    /// Intensità della grana (0.0-1.0)
    @State private var intensity: Double = 0.35
    
    /// Dimensione della grana (0.5-2.5)
    @State private var grainSize: Double = 1.0
    
    /// Modalità di blending selezionata
    @State private var blendMode: FilmGrainBlendMode = .overlay
    
    /// Se aggiungere rumore dinamico
    @State private var addDynamicNoise: Bool = true
    
    /// Se mostrare i controlli avanzati
    @State private var showAdvancedControls: Bool = false
    
    /// Se è in corso l'elaborazione
    @State private var isProcessing: Bool = false
    
    /// Sessione live per performance ottimali
    @State private var liveSession: FilmGrainProcessor.LiveSession?
    
    /// Debounce timer per evitare troppe elaborazioni
    @State private var debounceTimer: Timer?
    
    // MARK: - Haptic Feedback
    
    private let lightHaptic = UIImpactFeedbackGenerator(style: .light)
    private let selectionHaptic = UISelectionFeedbackGenerator()
    
    // MARK: - Initialization
    
    init(image: UIImage) {
        self.originalImage = image
        self._processedImage = State(initialValue: image)
    }
    
    // MARK: - Body
    
    var body: some View {
        NavigationView {
            GeometryReader { geometry in
                VStack(spacing: 20) {
                    
                    // MARK: - Image Preview
                    imagePreviewSection(geometry: geometry)
                    
                    // MARK: - Main Controls
                    mainControlsSection
                    
                    // MARK: - Advanced Controls
                    if showAdvancedControls {
                        advancedControlsSection
                    }
                    
                    // MARK: - Action Buttons
                    actionButtonsSection
                    
                    Spacer()
                }
                .padding()
            }
            .navigationTitle("Film Grain")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                setupLiveSession()
                applyGrainEffect()
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
    
    // MARK: - View Components
    
    @ViewBuilder
    private func imagePreviewSection(geometry: GeometryProxy) -> some View {
        VStack(spacing: 12) {
            // Preview Image
            Group {
                if isProcessing {
                    ZStack {
                        Image(uiImage: processedImage)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .opacity(0.6)
                        
                        ProgressView()
                            .scaleEffect(1.5)
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    }
                } else {
                    Image(uiImage: processedImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                }
            }
            .frame(maxHeight: geometry.size.height * 0.4)
            .background(Color.black)
            .cornerRadius(12)
            .shadow(radius: 10)
            
            // Image Info
            HStack {
                Text("Risoluzione: \(Int(processedImage.size.width))×\(Int(processedImage.size.height))")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                if intensity > 0 {
                    Label("Grana attiva", systemImage: "sparkles")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
            }
        }
    }
    
    @ViewBuilder
    private var mainControlsSection: some View {
        VStack(spacing: 20) {
            // Intensity Slider
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Intensità", systemImage: "dial.low")
                        .font(.headline)
                    
                    Spacer()
                    
                    Text("\(Int(intensity * 100))%")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }
                
                Slider(value: $intensity, in: 0.0...1.0, step: 0.01) {
                    Text("Intensità")
                } minimumValueLabel: {
                    Text("0%")
                        .font(.caption2)
                } maximumValueLabel: {
                    Text("100%")
                        .font(.caption2)
                }
                .accentColor(.orange)
                .onChange(of: intensity) { _ in
                    onIntensityChanged()
                }
            }
            
            // Size Slider
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Dimensione", systemImage: "circle.dotted")
                        .font(.headline)
                    
                    Spacer()
                    
                    Text(grainSizeLabel)
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                
                Slider(value: $grainSize, in: 0.5...2.5, step: 0.1) {
                    Text("Dimensione")
                } minimumValueLabel: {
                    Text("Fine")
                        .font(.caption2)
                } maximumValueLabel: {
                    Text("Grossa")
                        .font(.caption2)
                }
                .accentColor(.blue)
                .onChange(of: grainSize) { _ in
                    onGrainSizeChanged()
                }
            }
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private var advancedControlsSection: some View {
        VStack(spacing: 16) {
            Divider()
            
            // Blend Mode Picker
            VStack(alignment: .leading, spacing: 8) {
                Label("Modalità di Blending", systemImage: "layers")
                    .font(.headline)
                
                Picker("Blend Mode", selection: $blendMode) {
                    ForEach(FilmGrainBlendMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(SegmentedPickerStyle())
                .onChange(of: blendMode) { _ in
                    onBlendModeChanged()
                }
            }
            
            // Dynamic Noise Toggle
            HStack {
                Label("Rumore Dinamico", systemImage: "waveform")
                    .font(.headline)
                
                Spacer()
                
                Toggle("", isOn: $addDynamicNoise)
                    .onChange(of: addDynamicNoise) { _ in
                        onDynamicNoiseChanged()
                    }
            }
        }
        .padding(.horizontal)
    }
    
    @ViewBuilder
    private var actionButtonsSection: some View {
        VStack(spacing: 12) {
            // Advanced Controls Toggle
            Button(action: toggleAdvancedControls) {
                HStack {
                    Image(systemName: showAdvancedControls ? "chevron.up" : "chevron.down")
                    Text(showAdvancedControls ? "Nascondi Controlli Avanzati" : "Mostra Controlli Avanzati")
                }
                .font(.subheadline)
                .foregroundColor(.blue)
            }
            
            // Preset Buttons
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(FilmGrainPreset.allCases, id: \.self) { preset in
                        presetButton(preset)
                    }
                }
                .padding(.horizontal)
            }
            
            // Reset Button
            Button(action: resetToOriginal) {
                HStack {
                    Image(systemName: "arrow.counterclockwise")
                    Text("Ripristina Originale")
                }
                .font(.subheadline)
                .foregroundColor(.red)
            }
            .disabled(intensity == 0.0)
        }
    }
    
    @ViewBuilder
    private func presetButton(_ preset: FilmGrainPreset) -> some View {
        Button(action: { applyPreset(preset) }) {
            VStack(spacing: 4) {
                Image(systemName: preset.iconName)
                    .font(.title2)
                
                Text(preset.displayName)
                    .font(.caption)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(Color.blue.opacity(0.1))
            .cornerRadius(8)
        }
        .foregroundColor(.blue)
    }
    
    // MARK: - Computed Properties
    
    private var grainSizeLabel: String {
        switch grainSize {
        case ..<0.9:
            return "Fine"
        case 0.9..<1.4:
            return "Media"
        case 1.4..<2.0:
            return "Grossa"
        default:
            return "Molto Grossa"
        }
    }
    
    // MARK: - Methods
    
    private func setupLiveSession() {
        let config = FilmGrainConfig(
            intensity: intensity,
            size: grainSize,
            blendMode: blendMode,
            addDynamicNoise: addDynamicNoise
        )
        
        liveSession = FilmGrainProcessor.shared.makeLiveSession(for: originalImage, config: config)
    }
    
    private func onIntensityChanged() {
        lightHaptic.impactOccurred()
        
        // Usa la live session per aggiornamenti ultra-fluidi dell'intensità
        if let session = liveSession {
            if let result = session.render(intensity: intensity) {
                processedImage = result
            }
        } else {
            debouncedGrainUpdate()
        }
    }
    
    private func onGrainSizeChanged() {
        selectionHaptic.selectionChanged()
        debouncedGrainUpdate()
    }
    
    private func onBlendModeChanged() {
        selectionHaptic.selectionChanged()
        applyGrainEffect()
    }
    
    private func onDynamicNoiseChanged() {
        selectionHaptic.selectionChanged()
        applyGrainEffect()
    }
    
    private func debouncedGrainUpdate() {
        debounceTimer?.invalidate()
        debounceTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: false) { _ in
            applyGrainEffect()
        }
    }
    
    private func applyGrainEffect() {
        guard !isProcessing else { return }
        
        let config = FilmGrainConfig(
            intensity: intensity,
            size: grainSize,
            blendMode: blendMode,
            addDynamicNoise: addDynamicNoise
        )
        
        isProcessing = true
        
        // Ricostruisci la live session se necessario
        if liveSession == nil || grainSize != 1.0 { // Se size è cambiata
            setupLiveSession()
        }
        
        originalImage.withFilmGrainAsync(config) { [self] result in
            DispatchQueue.main.async {
                self.isProcessing = false
                if let result = result {
                    self.processedImage = result
                }
            }
        }
    }
    
    private func applyPreset(_ preset: FilmGrainPreset) {
        selectionHaptic.selectionChanged()
        
        let config = preset.config
        
        withAnimation(.easeInOut(duration: 0.3)) {
            intensity = config.intensity
            grainSize = config.size
            blendMode = config.blendMode
            addDynamicNoise = config.addDynamicNoise
        }
        
        // Applica l'effetto dopo l'animazione
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            applyGrainEffect()
        }
    }
    
    private func toggleAdvancedControls() {
        withAnimation(.easeInOut(duration: 0.3)) {
            showAdvancedControls.toggle()
        }
        selectionHaptic.selectionChanged()
    }
    
    private func resetToOriginal() {
        let notificationHaptic = UINotificationFeedbackGenerator()
        notificationHaptic.notificationOccurred(.success)
        
        withAnimation(.easeInOut(duration: 0.5)) {
            intensity = 0.0
            grainSize = 1.0
            blendMode = .overlay
            addDynamicNoise = true
            processedImage = originalImage
        }
    }
}

// MARK: - Preview

@available(iOS 15.0, *)
struct FilmGrainView_Previews: PreviewProvider {
    static var previews: some View {
        if let sampleImage = UIImage(systemName: "photo")?.withRenderingMode(.alwaysOriginal) {
            FilmGrainView(image: sampleImage)
                .preferredColorScheme(.dark)
        } else {
            Text("Anteprima non disponibile")
        }
    }
}

#endif