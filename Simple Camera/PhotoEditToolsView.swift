import SwiftUI

struct PhotoEditToolsView: View {
    @Binding var brightness: CGFloat
    @Binding var contrast: CGFloat
    @Binding var saturation: CGFloat
    @Binding var exposure: CGFloat
    
    var onBrightnessChanged: ((CGFloat) -> Void)?
    var onContrastChanged: ((CGFloat) -> Void)?
    var onSaturationChanged: ((CGFloat) -> Void)?
    var onExposureChanged: ((CGFloat) -> Void)?
    var onFinalAdjustment: (() -> Void)? // Nuovo callback per qualità finale
    
    @State private var selectedTool: Tool = .brightness
    @State private var showSlider: Bool = false
    @State private var lastTapTime: Date = Date()
    @State private var adjustmentsEnabled: Bool = true
    @State private var currentOffset: CGFloat = 0.0
    @State private var lastDragUpdate: Date = Date()
    @State private var currentLineIndex: Int = 12 // Centro delle 25 linee (indice 12)
    @State private var dragThrottleTimer: Timer? // Timer per throttling del drag
    
    enum Tool: String, CaseIterable {
        case brightness = "Luminosità"
        case contrast = "Contrasto"
        case saturation = "Saturazione"
        case exposure = "Esposizione"
        
        var icon: String {
            switch self {
            case .brightness: return "sun.max"
            case .contrast: return "circle.lefthalf.filled"
            case .saturation: return "paintbrush"
            case .exposure: return "camera.aperture"
            }
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            if showSlider {
                VStack(spacing: 0) {
                    HStack {
                        // Bottone X per annullare e tornare alla vista principale
                        Button(action: {
                            // Reset ai valori precedenti e torna alla vista principale
                            resetCurrentTool()
                            withAnimation(.easeInOut(duration: 0.3)) {
                                showSlider = false
                            }
                        }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                        }
                        .frame(width: 44, height: 44) // Area di tocco più grande
                        .background(
                            Circle()
                                .fill(Color.black.opacity(0.6))
                                .overlay(
                                    Circle().stroke(Color.white.opacity(0.3), lineWidth: 1)
                                )
                        )
                        .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                        .contentShape(Circle()) // Assicura che l'intera area sia toccabile
                        .padding(.leading, 16)
                        
                        Spacer()
                        
                        // Nome dello strumento centrato con bordino stile MOYA
                        Text(selectedTool.rawValue)
                            .font(.headline)
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 20)
                                    .fill(Color.black.opacity(0.6))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20)
                                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                                    )
                            )
                            .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                        
                        Spacer()
                        
                        // Bottone checkmark per confermare e tornare alla vista principale
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                showSlider = false
                            }
                        }) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.white)
                        }
                        .frame(width: 44, height: 44) // Area di tocco più grande
                        .background(
                            Circle()
                                .fill(Color.black.opacity(0.6))
                                .overlay(
                                    Circle().stroke(Color.white.opacity(0.3), lineWidth: 1)
                                )
                        )
                        .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                        .contentShape(Circle()) // Assicura che l'intera area sia toccabile
                        .padding(.trailing, 16)
                    }
                    .padding(.top, 20)
                    
                    Spacer()
                    
                    // Area di controllo touch per lo strumento selezionato - Stile iOS 18 compatto
                    VStack(spacing: 15) {
                        // Slider con linee discrete come iOS 18 - versione compatta
                        ZStack {
                            // Background trasparente per il touch
                            Rectangle()
                                .fill(Color.clear)
                                .frame(width: 250, height: 40)
                            
                            // Linee verticali discrete - più piccole
                            HStack(spacing: 6) {
                                ForEach(0..<25, id: \.self) { index in
                                    Rectangle()
                                        .fill(getLineColor(for: index))
                                        .frame(width: 1.5, height: getLineHeightCompact(for: index))
                                        .animation(.easeInOut(duration: 0.2), value: currentLineIndex)
                                }
                            }
                        }
                        .frame(width: 270, height: 45)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    handleDiscreteDragChanged(value: value)
                                }
                                .onEnded { value in
                                    handleDragEnded(value: value)
                                }
                        )
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        Color(UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 0.8))
                    )
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.2), lineWidth: 0.5)
                    )
                    .shadow(color: Color.black.opacity(0.2), radius: 2, x: 0, y: 1)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 20)
                }
                .frame(height: 100) // RIDOTTO: da 130 a 100
                .offset(y: -10)
                .transition(.opacity)
            } else {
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
        .background(Color.black)
    }
    
    // Funzione pubblica per tornare alla vista principale
    func returnToMainView() {
        withAnimation(.easeInOut(duration: 0.3)) {
            showSlider = false
        }
    }
    
    private func handleToolTap(tool: Tool) {
        let currentTime = Date()
        let timeSinceLastTap = currentTime.timeIntervalSince(lastTapTime)
        
        if selectedTool == tool && timeSinceLastTap < 0.5 && showSlider {
            // Doppio tap quando già nel tool - attiva/disattiva le regolazioni
            adjustmentsEnabled.toggle()
            let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
            impactFeedback.impactOccurred()
        } else {
            // Singolo tap - seleziona strumento e mostra slider
            selectedTool = tool
            withAnimation(.easeInOut(duration: 0.3)) {
                showSlider = true
            }
            // Aggiorna l'offset quando selezioni un nuovo tool
            updateIndicatorOffset()
        }
        
        lastTapTime = currentTime
    }
    
    // NUOVO: Ottiene il colore per ogni linea
    private func getLineColor(for index: Int) -> Color {
        if index == currentLineIndex {
            return .yellow // Linea attiva in giallo
        } else if index == 12 {
            return .white.opacity(0.8) // Linea centrale in bianco
        } else {
            return .white.opacity(0.4) // Altre linee in grigio chiaro
        }
    }
    
    // NUOVO: Ottiene l'altezza per ogni linea
    private func getLineHeight(for index: Int) -> CGFloat {
        if index == currentLineIndex {
            return 35 // Linea attiva più alta
        } else if index == 12 {
            return 30 // Linea centrale alta
        } else if index % 4 == 0 {
            return 25 // Linee principali
        } else {
            return 15 // Linee secondarie
        }
    }
    
    // NUOVO: Ottiene l'altezza per ogni linea - versione compatta
    private func getLineHeightCompact(for index: Int) -> CGFloat {
        if index == currentLineIndex {
            return 25 // Linea attiva più alta ma compatta
        } else if index == 12 {
            return 20 // Linea centrale compatta
        } else if index % 4 == 0 {
            return 18 // Linee principali compatte
        } else {
            return 12 // Linee secondarie più piccole
        }
    }
    
    // Computed property per verificare se uno strumento è stato modificato
    private func isToolModified(_ tool: Tool) -> Bool {
        switch tool {
        case .brightness: return brightness != 0.0
        case .contrast: return contrast != 1.0
        case .saturation: return saturation != 1.0
        case .exposure: return exposure != 0.0
        }
    }
    
    private var displayValue: CGFloat {
        switch selectedTool {
        case .brightness:
            // Converti da CoreImage a iOS range per la UI
            return (brightness / 0.3) * 100
        case .contrast:
            // Converti da CoreImage a iOS range per la UI
            return ((contrast - 1.0) / 0.3) * 100
        case .saturation:
            // Converti da CoreImage a iOS range per la UI
            return ((saturation - 1.0) / 0.3) * 100
        case .exposure:
            // Converti da CoreImage a iOS range per la UI
            return (exposure / 0.5) * 100
        }
    }
    
    private var minValue: CGFloat {
        switch selectedTool {
        case .brightness: return -100
        case .contrast: return -100
        case .saturation: return -100
        case .exposure: return -100
        }
    }
    
    private var maxValue: CGFloat {
        switch selectedTool {
        case .brightness: return 100
        case .contrast: return 100
        case .saturation: return 100
        case .exposure: return 100
        }
    }
    
    // NUOVO: Gestisce il drag tra linee discrete con feedback IMMEDIATO (come iOS/VSCO)
    private func handleDiscreteDragChanged(value: DragGesture.Value) {
        let translation = value.translation
        let sliderWidth: CGFloat = 250  // Larghezza ridotta per versione compatta
        let lineSpacing: CGFloat = sliderWidth / 24 // 25 linee = 24 spazi
        
        // Calcola la nuova posizione della linea basata sul movimento
        let movement = translation.width
        let lineMovement = Int(round(movement / lineSpacing))
        let startLineIndex = 12 // Linea centrale di partenza
        
        // Calcola il nuovo indice della linea
        let newLineIndex = max(0, min(24, startLineIndex + lineMovement))
        
        if newLineIndex != currentLineIndex {
            currentLineIndex = newLineIndex
            
            // Calcola il valore basato sulla posizione della linea
            let normalizedPosition = CGFloat(currentLineIndex) / 24.0
            let range = maxValue - minValue
            let newValue = minValue + (normalizedPosition * range)
            
            // Aggiorna il valore localmente
            updateToolValueSilently(newValue)
            
            // FEEDBACK IMMEDIATO senza throttling (come iOS/VSCO)
            switch selectedTool {
            case .brightness:
                onBrightnessChanged?(brightness)
            case .contrast:
                onContrastChanged?(contrast)
            case .saturation:
                onSaturationChanged?(saturation)
            case .exposure:
                onExposureChanged?(exposure)
            }
        }
    }
    
    private func handleDragEnded(value: DragGesture.Value) {
        // Applica la qualità finale quando il drag finisce
        onFinalAdjustment?()
        
        // Feedback haptico al termine del drag
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
    }
    
    // NUOVO: Aggiorna i valori convertendo da iOS range (-100 a +100) a CoreImage range
    private func updateToolValueSilently(_ value: CGFloat) {
        switch selectedTool {
        case .brightness:
            // iOS: -100 to +100 → CoreImage: -0.3 to +0.3
            brightness = (value / 100.0) * 0.3
        case .contrast:
            // iOS: -100 to +100 → CoreImage: 0.7 to 1.3 (0 = 1.0)
            contrast = 1.0 + (value / 100.0) * 0.3
        case .saturation:
            // iOS: -100 to +100 → CoreImage: 0.7 to 1.3 (0 = 1.0)
            saturation = 1.0 + (value / 100.0) * 0.3
        case .exposure:
            // iOS: -100 to +100 → CoreImage: -0.5 to +0.5
            exposure = (value / 100.0) * 0.5
        }
    }
    
    private func updateIndicatorOffset() {
        // Per il sistema di linee discrete, calcola quale linea dovrebbe essere evidenziata
        let range = maxValue - minValue
        let normalizedValue = (displayValue - minValue) / range
        
        // Converti in indice di linea (0-24)
        currentLineIndex = Int(round(normalizedValue * 24.0))
        currentLineIndex = max(0, min(24, currentLineIndex))
        
        print("🔄 Line index updated to: \(currentLineIndex) for value: \(displayValue)")
    }
    
    private func updateToolValue(_ value: CGFloat) {
        switch selectedTool {
        case .brightness:
            brightness = max(-0.3, min(0.3, value))
            onBrightnessChanged?(brightness)
        case .contrast:
            contrast = max(0.7, min(1.3, value))
            onContrastChanged?(contrast)
        case .saturation:
            saturation = max(0.7, min(1.3, value))
            onSaturationChanged?(saturation)
        case .exposure:
            exposure = max(-0.5, min(0.5, value))
            onExposureChanged?(exposure)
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
        }
    }
}

struct PhotoEditToolsView_Previews: PreviewProvider {
    static var previews: some View {
        StatefulPreviewWrapper((CGFloat(0), CGFloat(1), CGFloat(1), CGFloat(0))) { binding in
            PhotoEditToolsView(
                brightness: Binding(
                    get: { binding.wrappedValue.0 },
                    set: { binding.wrappedValue.0 = $0 }
                ),
                contrast: Binding(
                    get: { binding.wrappedValue.1 },
                    set: { binding.wrappedValue.1 = $0 }
                ),
                saturation: Binding(
                    get: { binding.wrappedValue.2 },
                    set: { binding.wrappedValue.2 = $0 }
                ),
                exposure: Binding(
                    get: { binding.wrappedValue.3 },
                    set: { binding.wrappedValue.3 = $0 }
                )
            )
        }
        .previewLayout(.sizeThatFits)
    }
}