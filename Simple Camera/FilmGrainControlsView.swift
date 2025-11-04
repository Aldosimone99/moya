//
//  FilmGrainControlsView.swift
//  Simple Camera
//

import SwiftUI

#if canImport(UIKit)
import UIKit

/// Vista SwiftUI per controlli Film Grain estesi con Intensità e Dimensione
struct FilmGrainControlsView: View {
    
    @Binding var intensity: CGFloat
    @Binding var grainSize: CGFloat  
    @Binding var isVisible: Bool
    
    let onIntensityChanged: (CGFloat) -> Void
    let onSizeChanged: (CGFloat) -> Void
    
    @State private var isDraggingIntensity = false
    @State private var isDraggingSize = false
    @State private var selectedControl: ControlType = .intensity
    
    enum ControlType: String, CaseIterable {
        case intensity = "Intensità"
        case size = "Dimensione"
        
        var icon: String {
            switch self {
            case .intensity:
                return "dial.low"
            case .size:
                return "circle.dotted"
            }
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if isVisible {
                grainControlsContent
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeOut(duration: 0.2), value: isVisible)
    }
    
    private var grainControlsContent: some View {
        VStack(spacing: 12) {
            controlTypeSelector
            currentSliderView
            grainInfoView
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.black.opacity(0.8))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.white.opacity(0.2), lineWidth: 1)
                )
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
    }
    
    @ViewBuilder
    private var controlTypeSelector: some View {
        HStack(spacing: 0) {
            ForEach(ControlType.allCases, id: \.self) { controlType in
                Button(action: { selectControl(controlType) }) {
                    HStack(spacing: 6) {
                        Image(systemName: controlType.icon)
                            .font(.system(size: 14, weight: .medium))
                        Text(controlType.rawValue)
                            .font(.system(size: 14, weight: .medium))
                    }
                    .foregroundColor(selectedControl == controlType ? .black : .white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(selectedControl == controlType ? Color.white : Color.clear)
                    )
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.1)))
    }
    
    @ViewBuilder
    private var currentSliderView: some View {
        switch selectedControl {
        case .intensity:
            intensitySliderView
        case .size:
            sizeSliderView
        }
    }
    
    @ViewBuilder
    private var intensitySliderView: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "dial.low").foregroundColor(.orange)
                Text("Intensità").foregroundColor(.white).font(.system(size: 16, weight: .medium))
                Spacer()
                Text("\(Int(intensity * 100))%").foregroundColor(.orange).font(.system(size: 16, weight: .semibold)).monospacedDigit()
            }
            
            // Slider standard di SwiftUI per il debugging
            Slider(value: $intensity, in: 0.0...1.0, step: 0.01) { editing in
                print("🎛️ [DEBUG] Intensity slider changed: \(intensity), editing: \(editing)")
                isDraggingIntensity = editing
                onIntensityChanged(intensity) // Sempre chiamare per feedback in tempo reale
                if !editing {
                    triggerHapticFeedback(.light)
                }
            }
            .accentColor(.orange)
        }
    }
    
    @ViewBuilder
    private var sizeSliderView: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "circle.dotted").foregroundColor(.blue)
                Text("Dimensione").foregroundColor(.white).font(.system(size: 16, weight: .medium))
                Spacer()
                Text(grainSizeLabel).foregroundColor(.blue).font(.system(size: 16, weight: .semibold))
            }
            
            // Slider standard di SwiftUI per il debugging  
            Slider(value: $grainSize, in: 0.5...2.5, step: 0.1) { editing in
                print("🎛️ [DEBUG] Size slider changed: \(grainSize), editing: \(editing)")
                isDraggingSize = editing
                onSizeChanged(grainSize) // Sempre chiamare per feedback in tempo reale
                if !editing {
                    triggerHapticFeedback(.selection)
                }
            }
            .accentColor(.blue)
        }
    }
    
    @ViewBuilder
    private var grainInfoView: some View {
        HStack {
            HStack(spacing: 4) {
                Image(systemName: "sparkles").foregroundColor(.yellow).font(.caption)
                Text("Texture: \(currentTextureType)").foregroundColor(.white.opacity(0.7)).font(.caption)
            }
            Spacer()
            if intensity > 0.0 || grainSize != 1.0 {
                Button(action: resetGrain) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.counterclockwise")
                        Text("Reset")
                    }
                    .foregroundColor(.red)
                    .font(.caption)
                }
            }
        }
    }
    
    private var grainSizeLabel: String {
        switch grainSize {
        case ..<0.9: return "Fine"
        case 0.9..<1.4: return "Media"
        case 1.4..<2.0: return "Grossa"
        default: return "Max"
        }
    }
    
    private var currentTextureType: String {
        return grainSizeLabel
    }
    
    private func selectControl(_ controlType: ControlType) {
        guard selectedControl != controlType else { return }
        selectedControl = controlType
        triggerHapticFeedback(.selection)
    }
    
    private func resetGrain() {
        intensity = 0.0
        grainSize = 1.0
        onIntensityChanged(0.0)
        onSizeChanged(1.0)
        triggerHapticFeedback(.success)
    }
    
    private func triggerHapticFeedback(_ type: HapticType) {
        DispatchQueue.main.async {
            switch type {
            case .light:
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
            case .selection:
                let generator = UISelectionFeedbackGenerator()
                generator.selectionChanged()
            case .success:
                let generator = UINotificationFeedbackGenerator()
                generator.notificationOccurred(.success)
            }
        }
    }
    
    enum HapticType {
        case light, selection, success
    }
}

/// Slider personalizzato per controlli precisi in stile VSCO
struct CustomSlider: View {
    @Binding var value: CGFloat
    let range: ClosedRange<CGFloat>
    let step: CGFloat
    let trackColor: Color
    let thumbColor: Color
    @Binding var isDragging: Bool
    let onValueChanged: (CGFloat) -> Void
    
    @State private var lastDragValue: CGFloat = 0
    
    var body: some View {
        GeometryReader { geometry in
            let trackWidth = geometry.size.width
            let thumbSize: CGFloat = 24
            let thumbPosition = CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound)) * (trackWidth - thumbSize)
            
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(trackColor).frame(height: 4)
                RoundedRectangle(cornerRadius: 2).fill(thumbColor).frame(width: thumbPosition + thumbSize/2, height: 4)
                Circle()
                    .fill(thumbColor)
                    .frame(width: thumbSize, height: thumbSize)
                    .scaleEffect(isDragging ? 1.2 : 1.0)
                    .offset(x: thumbPosition)
                    .gesture(
                        DragGesture()
                            .onChanged { gesture in
                                if !isDragging {
                                    isDragging = true
                                    lastDragValue = value
                                }
                                let newPosition = min(max(0, gesture.location.x - thumbSize/2), trackWidth - thumbSize)
                                let newValue = range.lowerBound + (newPosition / (trackWidth - thumbSize)) * (range.upperBound - range.lowerBound)
                                let steppedValue = round(newValue / step) * step
                                let clampedValue = min(max(range.lowerBound, steppedValue), range.upperBound)
                                if abs(clampedValue - value) >= step {
                                    value = clampedValue
                                    onValueChanged(clampedValue)
                                }
                            }
                            .onEnded { _ in
                                isDragging = false
                            }
                    )
            }
        }
        .frame(height: 24)
        .animation(.easeOut(duration: 0.1), value: isDragging)
    }
}

struct FilmGrainControlsView_Previews: PreviewProvider {
    static var previews: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            FilmGrainControlsView(
                intensity: .constant(0.35),
                grainSize: .constant(1.2),
                isVisible: .constant(true),
                onIntensityChanged: { _ in },
                onSizeChanged: { _ in }
            )
        }
        .preferredColorScheme(.dark)
    }
}

/// Wrapper per gestire i binding reattivi da UIKit
struct FilmGrainControlsViewWrapper: View {
    @State private var intensity: CGFloat
    @State private var grainSize: CGFloat
    @State private var isVisible: Bool = true
    
    let onIntensityChanged: (CGFloat) -> Void
    let onSizeChanged: (CGFloat) -> Void
    
    init(initialIntensity: CGFloat, initialSize: CGFloat, onIntensityChanged: @escaping (CGFloat) -> Void, onSizeChanged: @escaping (CGFloat) -> Void) {
        self._intensity = State(initialValue: initialIntensity)
        self._grainSize = State(initialValue: initialSize)
        self.onIntensityChanged = onIntensityChanged
        self.onSizeChanged = onSizeChanged
    }
    
    var body: some View {
        FilmGrainControlsView(
            intensity: $intensity,
            grainSize: $grainSize,
            isVisible: $isVisible,
            onIntensityChanged: onIntensityChanged,
            onSizeChanged: onSizeChanged
        )
    }
}

#endif
