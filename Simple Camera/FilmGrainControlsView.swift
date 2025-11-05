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
        VStack(spacing: 16) {
            controlTypeSelector
            currentSliderView
            grainInfoView
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(UIColor(red: 239/255, green: 237/255, blue: 233/255, alpha: 0.95))) // MOYAColors.texture
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color(UIColor(red: 122/255, green: 92/255, blue: 80/255, alpha: 0.4)), lineWidth: 1.5) // MOYAColors.uiElements
                )
                .shadow(color: Color(UIColor(red: 122/255, green: 92/255, blue: 80/255, alpha: 0.3)), radius: 8, x: 0, y: 4)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 24)
    }
    
    @ViewBuilder
    private var controlTypeSelector: some View {
        HStack(spacing: 4) {
            ForEach(ControlType.allCases, id: \.self) { controlType in
                Button(action: { selectControl(controlType) }) {
                    HStack(spacing: 8) {
                        Image(systemName: controlType.icon)
                            .font(.system(size: 15, weight: .semibold))
                        Text(controlType.rawValue)
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundColor(selectedControl == controlType ? 
                        Color(UIColor(red: 29/255, green: 29/255, blue: 29/255, alpha: 1.0)) : // MOYAColors.mainText (dark)
                        Color(UIColor(red: 122/255, green: 92/255, blue: 80/255, alpha: 1.0))   // MOYAColors.uiElements
                    )
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(selectedControl == controlType ? 
                                Color(UIColor(red: 215/255, green: 167/255, blue: 160/255, alpha: 1.0)) : // MOYAColors.buttons (rosa polvere)
                                Color.clear
                            )
                            .shadow(
                                color: selectedControl == controlType ? 
                                    Color(UIColor(red: 215/255, green: 167/255, blue: 160/255, alpha: 0.4)) :
                                    Color.clear,
                                radius: selectedControl == controlType ? 4 : 0,
                                x: 0, y: 2
                            )
                    )
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(UIColor(red: 122/255, green: 92/255, blue: 80/255, alpha: 0.15))) // MOYAColors.uiElements trasparente
        )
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
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "dial.low")
                    .foregroundColor(Color(UIColor(red: 215/255, green: 167/255, blue: 160/255, alpha: 1.0))) // MOYAColors.buttons
                    .font(.system(size: 17, weight: .semibold))
                Text("Intensità")
                    .foregroundColor(Color(UIColor(red: 90/255, green: 62/255, blue: 53/255, alpha: 1.0))) // MOYAColors.titleText
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                Spacer()
                Text("\(Int(intensity * 100))%")
                    .foregroundColor(Color(UIColor(red: 215/255, green: 167/255, blue: 160/255, alpha: 1.0))) // MOYAColors.buttons
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            
            // Slider MOYA style con colori vintage
            Slider(value: $intensity, in: 0.0...1.0, step: 0.01) { editing in
                print("🎛️ [MOYA] Intensity slider changed: \(intensity), editing: \(editing)")
                isDraggingIntensity = editing
                onIntensityChanged(intensity) // Sempre chiamare per feedback in tempo reale
                if !editing {
                    triggerHapticFeedback(.light)
                }
            }
            .accentColor(Color(UIColor(red: 215/255, green: 167/255, blue: 160/255, alpha: 1.0))) // MOYAColors.buttons
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(UIColor(red: 122/255, green: 92/255, blue: 80/255, alpha: 0.1))) // MOYAColors.uiElements trasparente
                    .frame(height: 44)
            )
        }
    }
    
    @ViewBuilder
    private var sizeSliderView: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "circle.dotted")
                    .foregroundColor(Color(UIColor(red: 122/255, green: 92/255, blue: 80/255, alpha: 1.0))) // MOYAColors.uiElements
                    .font(.system(size: 17, weight: .semibold))
                Text("Dimensione")
                    .foregroundColor(Color(UIColor(red: 90/255, green: 62/255, blue: 53/255, alpha: 1.0))) // MOYAColors.titleText
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                Spacer()
                // Etichetta elegante per la dimensione
                Text(grainSizeDescription)
                    .foregroundColor(Color(UIColor(red: 122/255, green: 92/255, blue: 80/255, alpha: 0.8))) // MOYAColors.uiElements trasparente
                    .font(.system(size: 15, weight: .medium, design: .rounded))
            }
            
            // Slider MOYA style con colori vintage  
            Slider(value: Binding(
                get: { 2.5 - grainSize },
                set: { grainSize = 2.5 - $0 }
            ), in: 0.5...2.0, step: 0.01) { editing in
                print("🎛️ [MOYA] Size slider changed: \(grainSize), editing: \(editing)")
                isDraggingSize = editing
                onSizeChanged(grainSize) // Sempre chiamare per feedback in tempo reale
                if !editing {
                    triggerHapticFeedback(.selection)
                }
            }
            .accentColor(Color(UIColor(red: 122/255, green: 92/255, blue: 80/255, alpha: 1.0))) // MOYAColors.uiElements
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(UIColor(red: 215/255, green: 167/255, blue: 160/255, alpha: 0.1))) // MOYAColors.buttons trasparente
                    .frame(height: 44)
            )
        }
    }
    
    /// Descrizione elegante per la dimensione della grana in stile MOYA
    private var grainSizeDescription: String {
        switch grainSize {
        case 0.5...0.8:
            return "Fine"
        case 0.8...1.2:
            return "Naturale"
        case 1.2...1.6:
            return "Marcata"
        case 1.6...2.0:
            return "Intensa"
        default:
            return "Naturale"
        }
    }
    
    @ViewBuilder
    private var grainInfoView: some View {
        HStack {
            // Info elegante sull'effetto corrente
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .foregroundColor(Color(UIColor(red: 215/255, green: 167/255, blue: 160/255, alpha: 0.7)))
                    .font(.system(size: 14, weight: .medium))
                Text("Film Grain")
                    .foregroundColor(Color(UIColor(red: 90/255, green: 62/255, blue: 53/255, alpha: 0.8)))
                    .font(.system(size: 14, weight: .medium, design: .rounded))
            }
            
            Spacer()
            
            if intensity > 0.0 || grainSize != 1.0 {
                Button(action: resetGrain) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Reset")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                    }
                    .foregroundColor(Color(UIColor(red: 215/255, green: 167/255, blue: 160/255, alpha: 1.0))) // MOYAColors.buttons
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(UIColor(red: 215/255, green: 167/255, blue: 160/255, alpha: 0.15)))
                    )
                }
            }
        }
    }
    
    // Rimossa funzione grainSizeLabel (non più necessaria)
    
    // Rimossa funzione currentTextureType (non più necessaria)
    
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
