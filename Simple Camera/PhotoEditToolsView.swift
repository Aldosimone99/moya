import SwiftUI

struct PhotoEditToolsView: View {
    @Binding var brightness: CGFloat
    @Binding var contrast: CGFloat
    @Binding var saturation: CGFloat
    @Binding var exposure: CGFloat
    @Binding var shadows: CGFloat

    var onBrightnessChanged: ((CGFloat) -> Void)?
    var onContrastChanged: ((CGFloat) -> Void)?
    var onSaturationChanged: ((CGFloat) -> Void)?
    var onExposureChanged: ((CGFloat) -> Void)?
    var onShadowsChanged: ((CGFloat) -> Void)?

    var onAdjustmentDragChanged: ((Bool) -> Void)? = nil

    // Aggiungi l'inizializzatore esplicito
    init(
        brightness: Binding<CGFloat>,
        contrast: Binding<CGFloat>,
        saturation: Binding<CGFloat>,
        exposure: Binding<CGFloat>,
        shadows: Binding<CGFloat>,
        onBrightnessChanged: ((CGFloat) -> Void)? = nil,
        onContrastChanged: ((CGFloat) -> Void)? = nil,
        onSaturationChanged: ((CGFloat) -> Void)? = nil,
        onExposureChanged: ((CGFloat) -> Void)? = nil,
        onShadowsChanged: ((CGFloat) -> Void)? = nil,
        onAdjustmentDragChanged: ((Bool) -> Void)? = nil
    ) {
        self._brightness = brightness
        self._contrast = contrast
        self._saturation = saturation
        self._exposure = exposure
        self._shadows = shadows
        self.onBrightnessChanged = onBrightnessChanged
        self.onContrastChanged = onContrastChanged
        self.onSaturationChanged = onSaturationChanged
        self.onExposureChanged = onExposureChanged
        self.onShadowsChanged = onShadowsChanged
        self.onAdjustmentDragChanged = onAdjustmentDragChanged
    }

    @State private var selectedTool: Tool = .brightness
    @State private var showSlider: Bool = false
    @State private var lastTapTime: Date = Date()
    @State private var adjustmentsEnabled: Bool = true
    @State private var isDragging: Bool = false
    @State private var localValue: CGFloat = 0.0
    @State private var lastUpdateTime: Date = Date()
    
    enum Tool: String, CaseIterable {
        case brightness = "Luminosità"
        case contrast = "Contrasto"
        case saturation = "Saturazione"
        case exposure = "Esposizione"
        case shadows = "Ombre"

        var icon: String {
            switch self {
            case .brightness: return "sun.max"
            case .contrast: return "circle.lefthalf.filled"
            case .saturation: return "paintbrush"
            case .exposure: return "camera.aperture"
            case .shadows: return "moon.stars"
            }
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if showSlider {
                VStack(spacing: 0) {
                    HStack {
                        // Bottone per salvare le modifiche
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                showSlider = false
                            }
                        }) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 24))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(
                                    Circle()
                                        .fill(Color.black.opacity(0.6))
                                        .overlay(
                                            Circle().stroke(Color.white.opacity(0.3), lineWidth: 1)
                                        )
                                )
                                .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                        }
                        .padding(.leading, 16)
                        
                        Spacer()
                        
                        // Nome dello strumento centrato
                        Text(selectedTool.rawValue)
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                        
                        Spacer()
                        
                        // Bottone reset per rimuovere modifiche
                        Button(action: {
                            resetCurrentTool()
                        }) {
                            Image(systemName: "arrow.counterclockwise.circle.fill")
                                .font(.system(size: 20))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(
                                    Circle()
                                        .fill(Color.black.opacity(0.6))
                                        .overlay(
                                            Circle().stroke(Color.white.opacity(0.3), lineWidth: 1)
                                        )
                                )
                                .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                        }
                        .padding(.trailing, 16)
                    }
                    .padding(.top, 20)
                    
                    Spacer(minLength: 10)
                    
                    // Slider per lo strumento selezionato
                    VStack {
                        ZStack {
                            // Sfondo con tick stile Moya
                            GeometryReader { geometry in
                                let width = geometry.size.width
                                let tickCount = 21
                                let tickSpacing = width / CGFloat(tickCount - 1)
                                let centerIndex = tickCount / 2

                                // Estrai la view dei tick in una variabile separata per aiutare il compilatore
                                let ticksView: AnyView = {
                                    AnyView(
                                        HStack(spacing: 0) {
                                            ForEach(0..<tickCount, id: \.self) { i in
                                                Rectangle()
                                                    .fill(i == centerIndex ? Color.white.opacity(0.5) : Color.white.opacity(0.25))
                                                    .frame(width: 1, height: i % 5 == 0 ? 22 : 12)
                                                    .padding(.horizontal, i == 0 || i == tickCount-1 ? 0 : tickSpacing/2)
                                            }
                                        }
                                    )
                                }()

                                ZStack(alignment: .leading) {
                                    ticksView
                                        .frame(height: 24)
                                    // Indicatore mobile: linea verticale gialla
                                    let effectiveValue: CGFloat = isDragging ? localValue : normalizedValue
                                    let indicatorX = max(0, min(width, effectiveValue * width))
                                    Rectangle()
                                        .fill(Color.yellow)
                                        .frame(width: 3, height: 32)
                                        .cornerRadius(1.5)
                                        .position(x: indicatorX, y: 16)
                                        .shadow(color: Color.yellow.opacity(0.25), radius: 2, x: 0, y: 1)
                                }
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { value in
                                            let x = min(max(0, value.location.x), width)
                                            let newValue = x / width
                                            if !isDragging {
                                                isDragging = true
                                                // NOTIFICA INIZIO DRAG
                                                onAdjustmentDragChanged?(true)
                                            }
                                            withAnimation(.linear(duration: 0.08)) {
                                                localValue = newValue
                                            }
                                            let now = Date()
                                            if now.timeIntervalSince(lastUpdateTime) > 0.016 {
                                                updateSelectedTool(with: denormalizeValue(newValue))
                                                lastUpdateTime = now
                                            }
                                        }
                                        .onEnded { value in
                                            let x = min(max(0, value.location.x), width)
                                            let newValue = x / width
                                            isDragging = false
                                            localValue = newValue
                                            updateSelectedTool(with: denormalizeValue(newValue))
                                            callFinalCallback()
                                            // NOTIFICA FINE DRAG
                                            onAdjustmentDragChanged?(false)
                                        }
                                )
                            }
                            .frame(height: 32)
                        }
                        .frame(height: 32)
                    }
                    .padding(.horizontal, 30)
                    .padding(.vertical, 12)
                    .background(
                        Color(UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 0.8))
                    )
                    .cornerRadius(15)
                    .overlay(
                        RoundedRectangle(cornerRadius: 15)
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                    .padding(.horizontal, 16)
                    
                    Spacer()
                }
                .frame(height: 130)
                .offset(y: -10)
                .transition(.opacity)
            } else {
                // Lista degli strumenti
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Tool.allCases, id: \.self) { tool in
                            Button(action: {
                                handleToolTap(tool: tool)
                            }) {
                                VStack(spacing: 4) {
                                    Image(systemName: tool.icon)
                                        .font(.system(size: 18))
                                        .foregroundColor(isToolModified(tool) && adjustmentsEnabled ? .white : 
                                                       isToolModified(tool) && !adjustmentsEnabled ? Color.gray : .white)
                                        .frame(width: 70, height: 70)
                                        .background(
                                            Circle()
                                                .fill(selectedTool == tool ? Color.yellow.opacity(0.3) : 
                                                     isToolModified(tool) && !adjustmentsEnabled ? Color.red.opacity(0.3) :
                                                     Color.black.opacity(0.6))
                                                .overlay(
                                                    Circle().stroke(Color.white.opacity(0.3), lineWidth: 1)
                                                )
                                        )
                                        .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                                    
                                    Text(tool.rawValue)
                                        .font(.caption)
                                        .foregroundColor(.white)
                                }
                            }
                            .frame(width: 105, height: 95)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .frame(height: 100)
                .transition(.opacity)
            }
        }
        .background(Color(red: 0.08, green: 0.08, blue: 0.09)) // #141416 - stesso colore del controller
    }
    
    private func handleToolTap(tool: Tool) {
        let currentTime = Date()
        let timeSinceLastTap = currentTime.timeIntervalSince(lastTapTime)
        
        if selectedTool == tool && timeSinceLastTap < 0.5 {
            // Doppio tap - attiva/disattiva le regolazioni
            adjustmentsEnabled.toggle()
            let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
            impactFeedback.impactOccurred()
        } else {
            // Singolo tap - seleziona strumento
            selectedTool = tool
            
            withAnimation(.easeInOut(duration: 0.3)) {
                showSlider = true
            }
        }
        
        lastTapTime = currentTime
    }
    
    // Computed property per verificare se ci sono modifiche
    private var hasModifications: Bool {
        return brightness != 0.0 || contrast != 1.0 || saturation != 1.0 || exposure != 0.0 || shadows != 0.0
    }
    
    // Computed property per verificare se uno strumento è stato modificato
    private func isToolModified(_ tool: Tool) -> Bool {
        switch tool {
        case .brightness: return brightness != 0.0
        case .contrast: return contrast != 1.0
        case .saturation: return saturation != 1.0
        case .exposure: return exposure != 0.0
        case .shadows: return shadows != 0.0
        }
    }
    
    private var currentValue: CGFloat {
        switch selectedTool {
        case .brightness: return brightness
        case .contrast: return contrast
        case .saturation: return saturation
        case .exposure: return exposure
        case .shadows: return shadows
        }
    }
    
    private var normalizedValue: CGFloat {
        switch selectedTool {
        case .brightness: return (brightness + 0.3) / 0.6
        case .contrast: return (contrast - 0.7) / 0.6
        case .saturation: return (saturation - 0.7) / 0.6
        case .exposure: return (exposure + 0.5) / 1.0
        case .shadows: return shadows
        }
    }
    
    private func denormalizeValue(_ normalized: CGFloat) -> CGFloat {
        switch selectedTool {
        case .brightness: return (normalized * 0.6) - 0.3
        case .contrast: return (normalized * 0.6) + 0.7
        case .saturation: return (normalized * 0.6) + 0.7
        case .exposure: return (normalized * 1.0) - 0.5
        case .shadows: return min(max(normalized, 0), 1)
        }
    }

    private func updateSelectedTool(with value: CGFloat) {
        switch selectedTool {
        case .brightness:
            brightness = value
            onBrightnessChanged?(value)
        case .contrast:
            contrast = value
            onContrastChanged?(value)
        case .saturation:
            saturation = value
            onSaturationChanged?(value)
        case .exposure:
            exposure = value
            onExposureChanged?(value)
        case .shadows:
            shadows = value
            onShadowsChanged?(value)
        }
    }
    
    private func callFinalCallback() {
        // Chiama il callback finale solo quando si finisce di modificare
        switch selectedTool {
        case .brightness:
            onBrightnessChanged?(brightness)
        case .contrast:
            onContrastChanged?(contrast)
        case .saturation:
            onSaturationChanged?(saturation)
        case .exposure:
            onExposureChanged?(exposure)
        case .shadows:
            onShadowsChanged?(shadows)
        }
    }
    
    private func resetCurrentTool() {
        // Reset del valore corrente ai valori di default
        switch selectedTool {
        case .brightness:
            brightness = 0.0
            onBrightnessChanged?(0.0)
        case .contrast:
            contrast = 1.0
            onContrastChanged?(1.0)
        case .saturation:
            saturation = 1.0
            onSaturationChanged?(1.0)
        case .exposure:
            exposure = 0.0
            onExposureChanged?(0.0)
        case .shadows:
            shadows = 0.0
            onShadowsChanged?(0.0)
        }

        // Reset dello stato di dragging e valore locale per aggiornare visivamente lo slider
        isDragging = false
        localValue = 0.0
    }
}

// AGGIUNGI QUESTO PRIMA DEL PREVIEW PROVIDER (in fondo al file, ma fuori dalla struct principale)
struct StatefulPreviewWrapper<Value, Content: View>: View {
    @State var value: Value
    var content: (Binding<Value>) -> Content

    init(_ initialValue: Value, content: @escaping (Binding<Value>) -> Content) {
        _value = State(initialValue: initialValue)
        self.content = content
    }

    var body: some View {
        content($value)
    }
}

struct PhotoEditToolsView_Previews: PreviewProvider {
    static var previews: some View {
        StatefulPreviewWrapper((0.0, 1.0, 1.0, 0.0, 0.0)) { binding in
            PhotoEditToolsView(
                brightness: .constant(binding.wrappedValue.0),
                contrast: .constant(binding.wrappedValue.1),
                saturation: .constant(binding.wrappedValue.2),
                exposure: .constant(binding.wrappedValue.3),
                shadows: .constant(binding.wrappedValue.4),
                onBrightnessChanged: { _ in },
                onContrastChanged: { _ in },
                onSaturationChanged: { _ in },
                onExposureChanged: { _ in },
                onShadowsChanged: { _ in },
                onAdjustmentDragChanged: { _ in }
            )
        }
        .previewLayout(.sizeThatFits)
    }
}