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
    
    @State private var selectedTool: Tool = .brightness
    @State private var showSlider: Bool = false
    @State private var lastTapTime: Date = Date()
    @State private var adjustmentsEnabled: Bool = true
    @State private var currentOffset: CGFloat = 0.0
    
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
                        
                        // Nome dello strumento centrato
                        Text(selectedTool.rawValue)
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                        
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
                    
                    Spacer(minLength: 10)
                    
                    // Controlli + e - per lo strumento selezionato
                    VStack {
                        HStack(spacing: 16) {
                            // Bottone -
                            Button(action: {
                                decreaseValue()
                            }) {
                                Image(systemName: "minus.circle.fill")
                                    .font(.system(size: 28))
                                    .foregroundColor(.white)
                            }
                            
                            Spacer()
                            
                            // Schema di linee con indicatore
                            HStack(spacing: 0) {
                                // Valore minimo
                                Text(String(format: "%.1f", minValue))
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.5))
                                    .frame(width: 40)
                                
                                // Barra con linee ingrandita
                                GeometryReader { geometry in
                                    HStack(spacing: 4) {
                                        ForEach(0..<15, id: \.self) { index in
                                            Rectangle()
                                                .fill(Color.white.opacity(0.3))
                                                .frame(width: 3, height: index % 3 == 0 ? 20 : 14)
                                        }
                                    }
                                    .frame(width: geometry.size.width, height: geometry.size.height)
                                    .overlay(
                                        // Barra gialla che si muove
                                        Rectangle()
                                            .fill(Color.yellow)
                                            .frame(width: 4, height: 24)
                                            .position(
                                                x: geometry.size.width / 2 + currentOffset,
                                                y: geometry.size.height / 2
                                            )
                                            .animation(.easeInOut(duration: 0.2), value: currentOffset)
                                    )
                                }
                                .frame(width: 180, height: 24)
                                
                                // Valore massimo
                                Text(String(format: "%.1f", maxValue))
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.5))
                                    .frame(width: 40)
                            }
                            
                            // Debug: mostra valore corrente
                            Text("Val: \(String(format: "%.1f", displayValue))")
                                .font(.caption2)
                                .foregroundColor(.yellow)
                                .padding(.top, 4)
                            
                            Spacer()
                            
                            // Bottone +
                            Button(action: {
                                increaseValue()
                            }) {
                                Image(systemName: "plus.circle.fill")
                                    .font(.system(size: 28))
                                    .foregroundColor(.white)
                            }
                        }
                        .padding(.horizontal, 40)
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
    
    // Computed property per verificare se ci sono modifiche
    private var hasModifications: Bool {
        return brightness != 0.0 || contrast != 1.0 || saturation != 1.0 || exposure != 0.0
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
    
    private var minValue: CGFloat {
        switch selectedTool {
        case .brightness: return -0.3
        case .contrast: return 0.7
        case .saturation: return 0.7
        case .exposure: return -0.5
        }
    }
    
    private var maxValue: CGFloat {
        switch selectedTool {
        case .brightness: return 0.3
        case .contrast: return 1.3
        case .saturation: return 1.3
        case .exposure: return 0.5
        }
    }
    
    private func updateIndicatorOffset() {
        let range = maxValue - minValue
        let defaultValue: CGFloat = {
            switch selectedTool {
            case .brightness: return 0.0
            case .contrast: return 1.0
            case .saturation: return 1.0
            case .exposure: return 0.0
            }
        }()
        
        let normalizedCurrent = (displayValue - minValue) / range
        let normalizedDefault = (defaultValue - minValue) / range
        
        // Calcola la posizione basata sulle 15 linee dello schema
        let totalLines = 15
        let lineSpacing: CGFloat = 4 // spacing tra le linee
        let lineWidth: CGFloat = 3 // larghezza di ogni linea
        
        // Larghezza effettiva dell'HStack delle linee
        let actualLinesWidth = CGFloat(totalLines) * lineWidth + CGFloat(totalLines - 1) * lineSpacing
        
        // Trova la linea più vicina per ogni posizione
        let currentLineIndex = round(normalizedCurrent * CGFloat(totalLines - 1))
        let defaultLineIndex = round(normalizedDefault * CGFloat(totalLines - 1))
        
        // Calcola l'offset dalla posizione della linea di default alla linea corrente
        // Partiamo dal centro dell'HStack delle linee e ci spostiamo
        let defaultLinePosition = CGFloat(defaultLineIndex) * (lineWidth + lineSpacing) - actualLinesWidth / 2 + lineWidth / 2
        let currentLinePosition = CGFloat(currentLineIndex) * (lineWidth + lineSpacing) - actualLinesWidth / 2 + lineWidth / 2
        
        currentOffset = currentLinePosition - defaultLinePosition
        print("🔄 Line \(Int(currentLineIndex)) selected, offset: \(currentOffset)")
    }
    
    private var displayValue: CGFloat {
        switch selectedTool {
        case .brightness: return brightness
        case .contrast: return contrast  
        case .saturation: return saturation
        case .exposure: return exposure
        }
    }
    
    private func increaseValue() {
        print("📈 increaseValue called for \(selectedTool)")
        let step: CGFloat = 0.1
        switch selectedTool {
        case .brightness:
            brightness = min(0.3, brightness + step)
            print("📈 Brightness increased to: \(brightness)")
            onBrightnessChanged?(brightness)
        case .contrast:
            contrast = min(1.3, contrast + step)
            print("📈 Contrast increased to: \(contrast)")
            onContrastChanged?(contrast)
        case .saturation:
            saturation = min(1.3, saturation + step)
            print("📈 Saturation increased to: \(saturation)")
            onSaturationChanged?(saturation)
        case .exposure:
            exposure = min(0.5, exposure + step)
            print("📈 Exposure increased to: \(exposure)")
            onExposureChanged?(exposure)
        }
        updateIndicatorOffset()
    }
    
    private func decreaseValue() {
        print("📉 decreaseValue called for \(selectedTool)")
        let step: CGFloat = 0.1
        switch selectedTool {
        case .brightness:
            brightness = max(-0.3, brightness - step)
            print("📉 Brightness decreased to: \(brightness)")
            onBrightnessChanged?(brightness)
        case .contrast:
            contrast = max(0.7, contrast - step)
            print("📉 Contrast decreased to: \(contrast)")
            onContrastChanged?(contrast)
        case .saturation:
            saturation = max(0.7, saturation - step)
            print("📉 Saturation decreased to: \(saturation)")
            onSaturationChanged?(saturation)
        case .exposure:
            exposure = max(-0.5, exposure - step)
            print("📉 Exposure decreased to: \(exposure)")
            onExposureChanged?(exposure)
        }
        updateIndicatorOffset()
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