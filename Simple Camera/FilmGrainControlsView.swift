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
    let onEditingChanged: ((Bool) -> Void)?
    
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

    init(
        intensity: Binding<CGFloat>,
        grainSize: Binding<CGFloat>,
        isVisible: Binding<Bool>,
        onIntensityChanged: @escaping (CGFloat) -> Void,
        onSizeChanged: @escaping (CGFloat) -> Void,
        onEditingChanged: ((Bool) -> Void)? = nil
    ) {
        self._intensity = intensity
        self._grainSize = grainSize
        self._isVisible = isVisible
        self.onIntensityChanged = onIntensityChanged
        self.onSizeChanged = onSizeChanged
        self.onEditingChanged = onEditingChanged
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
        PhotoEditControlPanel(horizontalPadding: 18, verticalPadding: 14) {
            VStack(spacing: 16) {
                controlTypeSelector
                currentSliderView
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
    }
    
    @ViewBuilder
    private var controlTypeSelector: some View {
        HStack(spacing: 4) {
            ForEach(ControlType.allCases, id: \.self) { controlType in
                Button(action: { selectControl(controlType) }) {
                    HStack(spacing: 8) {
                        Image(systemName: controlType.icon)
                            .font(.system(size: 13, weight: .semibold))
                        Text(controlType.rawValue.loc)
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundColor(selectedControl == controlType ? 
                        PhotoEditControlPalette.accent :
                        PhotoEditControlPalette.title
                    )
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(selectedControl == controlType ? 
                                PhotoEditControlPalette.accentSoft :
                                Color.clear
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(selectedControl == controlType ? PhotoEditControlPalette.accent.opacity(0.18) : Color.clear, lineWidth: 1)
                    )
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.045))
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
            PhotoEditControlHeader(
                icon: "dial.low",
                title: "Intensità".loc,
                value: "\(Int(intensity * 100))%"
            )
            
            PhotoEditValueSlider(
                value: $intensity,
                range: 0.0...1.0,
                step: 0.01,
                onEditingChanged: { editing in
                    isDraggingIntensity = editing
                    onEditingChanged?(editing)
                    if !editing {
                        triggerHapticFeedback(.light)
                    }
                },
                onValueChanged: { newValue in
                    onIntensityChanged(newValue)
                }
            )
        }
    }
    
    @ViewBuilder
    private var sizeSliderView: some View {
        VStack(spacing: 12) {
            PhotoEditControlHeader(
                icon: "circle.dotted",
                title: "Dimensione".loc,
                value: ""
            )
            
            PhotoEditValueSlider(
                value: Binding(
                get: { 1.13 - grainSize },  // Inverte: sinistra=grossa(0.75), destra=fine(0.38)
                set: { grainSize = 1.13 - $0 }
            ),
                range: 0.38...0.75,
                step: 0.01,
                accent: Color(MOYAColors.uiElements),
                onEditingChanged: { editing in
                    isDraggingSize = editing
                    onEditingChanged?(editing)
                    if !editing {
                        triggerHapticFeedback(.selection)
                    }
                },
                onValueChanged: { _ in
                    onSizeChanged(grainSize)
                }
            )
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
    let onEditingChanged: ((Bool) -> Void)?
    
    init(
        initialIntensity: CGFloat,
        initialSize: CGFloat,
        onIntensityChanged: @escaping (CGFloat) -> Void,
        onSizeChanged: @escaping (CGFloat) -> Void,
        onClose: (() -> Void)? = nil,
        onEditingChanged: ((Bool) -> Void)? = nil
    ) {
        self._intensity = State(initialValue: initialIntensity)
        self._grainSize = State(initialValue: initialSize)
        self.onIntensityChanged = onIntensityChanged
        self.onSizeChanged = onSizeChanged
        self.onClose = onClose
        self.onEditingChanged = onEditingChanged
    }
    
    var body: some View {
        ZStack(alignment: .topLeading) {
            // Controlli principali come sfondo
            VStack(spacing: 0) {
                // Spazio per il bottone di chiusura
                if onClose != nil {
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: CloseButtonView.reservedHeight)
                }
                
                // Controlli principali
                FilmGrainControlsView(
                    intensity: $intensity,
                    grainSize: $grainSize,
                    isVisible: $isVisible,
                    onIntensityChanged: onIntensityChanged,
                    onSizeChanged: onSizeChanged,
                    onEditingChanged: onEditingChanged
                )
            }
            
            // Bottone di chiusura in primo piano
            if let onClose = onClose {
                CloseButtonView(action: onClose)
                    .frame(width: CloseButtonView.layoutSize, height: CloseButtonView.layoutSize)
                    .padding(.top, CloseButtonView.topInset)
                    .padding(.leading, CloseButtonView.leadingInset)
                    .zIndex(1000) // Portalo in primo piano
            }
        }
    }
}

/// Bottone indietro SwiftUI nativo per garantire touch affidabile
struct CloseButtonView: View {
    static let layoutSize: CGFloat = 36
    static let reservedHeight: CGFloat = 56
    static let topInset: CGFloat = 20
    static let leadingInset: CGFloat = 18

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
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(PhotoEditControlPalette.title)
                .frame(width: Self.layoutSize, height: Self.layoutSize)
                .background(
                    Circle()
                        .fill(Color.black.opacity(0.16))
                        .background(
                            Circle()
                                .fill(.ultraThinMaterial)
                        )
                        .overlay(
                            ZStack {
                                Circle()
                                    .stroke(PhotoEditControlPalette.buttonStroke.opacity(0.88), lineWidth: 1)

                                Circle()
                                    .inset(by: 0.8)
                                    .stroke(Color.white.opacity(0.05), lineWidth: 0.45)
                            }
                        )
                        .shadow(
                            color: Color.black.opacity(0.16),
                            radius: 8,
                            x: 0,
                            y: 4
                        )
                )
                .scaleEffect(isPressed ? 0.94 : 1.0)
                .opacity(isPressed ? 0.76 : 1.0)
        }
        .frame(width: Self.layoutSize, height: Self.layoutSize)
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
