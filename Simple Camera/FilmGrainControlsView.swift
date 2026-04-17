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
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(MOYAColors.texture.withAlphaComponent(0.95)))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color(MOYAColors.uiElements.withAlphaComponent(0.4)), lineWidth: 1.5)
                )
                .shadow(color: Color(MOYAColors.uiElements.withAlphaComponent(0.3)), radius: 8, x: 0, y: 4)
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
                        Color(MOYAColors.mainText) :
                        Color(MOYAColors.uiElements)
                    )
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(selectedControl == controlType ? 
                                Color(MOYAColors.buttons) :
                                Color.clear
                            )
                            .shadow(
                                color: selectedControl == controlType ? 
                                    Color(MOYAColors.buttons.withAlphaComponent(0.4)) :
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
                .fill(Color(MOYAColors.uiElements.withAlphaComponent(0.15)))
        )
    }
    
    @ViewBuilder
    private var currentSliderView: some View {
        Group {
            switch selectedControl {
            case .intensity:
                intensitySliderView
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.95).combined(with: .opacity),
                        removal: .scale(scale: 1.05).combined(with: .opacity)
                    ))
            case .size:
                sizeSliderView
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.95).combined(with: .opacity),
                        removal: .scale(scale: 1.05).combined(with: .opacity)
                    ))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: selectedControl)
    }
    
    @ViewBuilder
    private var intensitySliderView: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "dial.low")
                    .foregroundColor(Color(MOYAColors.buttons))
                    .font(.system(size: 17, weight: .semibold))
                Text("Intensità")
                    .foregroundColor(Color(MOYAColors.titleText))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                Spacer()
                Text("\(Int(intensity * 100))%")
                    .foregroundColor(Color(MOYAColors.buttons))
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            
            // Slider MOYA style con colori vintage
            Slider(value: $intensity, in: 0.0...1.0, step: 0.01) { editing in  // Limitato a 1.0 massimo
                print("🎛️ [MOYA] Intensity slider changed: \(intensity), editing: \(editing)")
                isDraggingIntensity = editing
                onIntensityChanged(intensity) // Sempre chiamare per feedback in tempo reale
                if !editing {
                    triggerHapticFeedback(.light)
                }
            }
            .accentColor(Color(MOYAColors.buttons))
        }
    }
    
    @ViewBuilder
    private var sizeSliderView: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "circle.dotted")
                    .foregroundColor(Color(MOYAColors.uiElements))
                    .font(.system(size: 17, weight: .semibold))
                Text("Dimensione")
                    .foregroundColor(Color(MOYAColors.titleText))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                Spacer()
            }
            
            // Slider MOYA style con colori vintage - DIREZIONE INVERTITA
            Slider(value: Binding(
                get: { 1.13 - grainSize },  // Inverte: sinistra=grossa(0.75), destra=fine(0.38)
                set: { grainSize = 1.13 - $0 }
            ), in: 0.38...0.75, step: 0.01) { editing in  // Range 0.38...0.75 invertito
                print("🎛️ [MOYA] Size slider changed: \(grainSize), editing: \(editing)")
                isDraggingSize = editing
                onSizeChanged(grainSize) // Sempre chiamare per feedback in tempo reale
                if !editing {
                    triggerHapticFeedback(.selection)
                }
            }
            .accentColor(Color(MOYAColors.uiElements))
        }
    }
    
    // Rimossa funzione grainSizeLabel (non più necessaria)
    
    // Rimossa funzione currentTextureType (non più necessaria)
    
    private func selectControl(_ controlType: ControlType) {
        guard selectedControl != controlType else { return }
        
        withAnimation(.spring(response: 0.5, dampingFraction: 0.8, blendDuration: 0.1)) {
            selectedControl = controlType
        }
        
        triggerHapticFeedback(.selection)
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
                grainSize: .constant(0.55),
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
    let onClose: (() -> Void)?
    
    init(initialIntensity: CGFloat, initialSize: CGFloat, onIntensityChanged: @escaping (CGFloat) -> Void, onSizeChanged: @escaping (CGFloat) -> Void, onClose: (() -> Void)? = nil) {
        self._intensity = State(initialValue: initialIntensity)
        self._grainSize = State(initialValue: initialSize)
        self.onIntensityChanged = onIntensityChanged
        self.onSizeChanged = onSizeChanged
        self.onClose = onClose
    }
    
    var body: some View {
        ZStack(alignment: .topTrailing) {
            // Controlli principali come sfondo
            VStack(spacing: 0) {
                // Spazio per il bottone di chiusura
                if onClose != nil {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: 70)
                }
                
                // Controlli principali
                FilmGrainControlsView(
                    intensity: $intensity,
                    grainSize: $grainSize,
                    isVisible: $isVisible,
                    onIntensityChanged: onIntensityChanged,
                    onSizeChanged: onSizeChanged
                )
            }
            
            // Bottone di chiusura in primo piano
            if let onClose = onClose {
                CloseButtonView(action: onClose)
                    .frame(width: 40, height: 40) // Forza le dimensioni in SwiftUI
                    .padding(.top, 35) // Sposta il bottone più in basso per allinearlo con l'area di touch
                    .padding(.trailing, 20)
                    .zIndex(1000) // Portalo in primo piano
            }
        }
    }
}

/// Bottone indietro SwiftUI nativo per garantire touch affidabile
struct CloseButtonView: View {
    let action: () -> Void
    @State private var isPressed = false
    
    var body: some View {
        Button(action: {
            // Feedback tattile
            let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
            impactFeedback.impactOccurred()
            
            action()
        }) {
            Image(systemName: "chevron.left")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Color(MOYAColors.uiElements))
                .frame(width: 40, height: 40)
                .background(
                    Circle()
                        .fill(Color(MOYAColors.texture.withAlphaComponent(0.95)))
                        .overlay(
                            Circle()
                                .stroke(Color(MOYAColors.uiElements.withAlphaComponent(0.4)), lineWidth: 1.5)
                        )
                        .shadow(
                            color: Color(MOYAColors.uiElements.withAlphaComponent(0.25)),
                            radius: 6,
                            x: 0,
                            y: 3
                        )
                )
                .scaleEffect(isPressed ? 0.95 : 1.0)
                .opacity(isPressed ? 0.6 : 1.0)
        }
        .frame(width: 40, height: 40) // Forza le dimensioni esterne
        .buttonStyle(PlainButtonStyle()) // Rimuove lo stile di default
        .onLongPressGesture(minimumDuration: 0, maximumDistance: .infinity, pressing: { pressing in
            withAnimation(.easeInOut(duration: 0.1)) {
                isPressed = pressing
            }
        }, perform: {})
    }
}

/// Bottone con feedback tattile per SwiftUI
struct TactileButton<Content: View>: View {
    let action: () -> Void
    let content: () -> Content
    @State private var isPressed = false
    
    init(action: @escaping () -> Void, @ViewBuilder content: @escaping () -> Content) {
        self.action = action
        self.content = content
    }
    
    var body: some View {
        content()
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.easeInOut(duration: 0.1), value: isPressed)
            .onTapGesture {
                // Feedback tattile
                let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                impactFeedback.impactOccurred()
                
                action()
            }
            .onLongPressGesture(minimumDuration: 0, maximumDistance: .infinity, pressing: { pressing in
                isPressed = pressing
            }, perform: {})
    }
}

#endif
