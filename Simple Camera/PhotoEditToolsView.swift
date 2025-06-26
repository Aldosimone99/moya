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
    var onCropSelected: (() -> Void)?
    
    @State private var selectedTool: Tool = .brightness
    @State private var showSlider: Bool = false
    @State private var showCropOptions: Bool = false
    @State private var selectedAspectRatio: AspectRatio = .free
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
        case crop = "Ritaglia"
        
        var icon: String {
            switch self {
            case .brightness: return "sun.max"
            case .contrast: return "circle.lefthalf.filled"
            case .saturation: return "paintbrush"
            case .exposure: return "camera.aperture"
            case .crop: return "crop"
            }
        }
    }
    
    // Enum per le proporzioni di ritaglio
    enum AspectRatio: String, CaseIterable {
        case free = "Libero"
        case original = "Originale"
        case square = "1:1"
        case portrait = "4:5"
        case landscape = "5:4"
        case wide = "16:9"
        case ultraWide = "21:9"
        case story = "9:16"
        
        var ratio: CGFloat? {
            switch self {
            case .free: return nil
            case .original: return nil
            case .square: return 1.0
            case .portrait: return 4.0/5.0
            case .landscape: return 5.0/4.0
            case .wide: return 16.0/9.0
            case .ultraWide: return 21.0/9.0
            case .story: return 9.0/16.0
            }
        }
        
        var icon: String {
            switch self {
            case .free: return "crop"
            case .original: return "crop.rotate"
            case .square: return "square"
            case .portrait: return "rectangle.portrait"
            case .landscape: return "rectangle"
            case .wide: return "rectangle.wide"
            case .ultraWide: return "rectangle.ultra.wide"
            case .story: return "rectangle.portrait.fill"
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
                        Slider(value: Binding(
                            get: { 
                                isDragging ? localValue : normalizedValue
                            },
                            set: { newValue in
                                if !isDragging {
                                    isDragging = true
                                    localValue = newValue
                                } else {
                                    localValue = newValue
                                }
                                // Throttle gli aggiornamenti per migliorare le prestazioni
                                let now = Date()
                                if now.timeIntervalSince(lastUpdateTime) > 0.016 { // ~60 FPS
                                    updateSelectedTool(with: denormalizeValue(newValue))
                                    lastUpdateTime = now
                                }
                            }
                        ), in: 0...1, onEditingChanged: { editing in
                            if editing && !isDragging {
                                isDragging = true
                                localValue = normalizedValue
                            } else if !editing && isDragging {
                                isDragging = false
                                // Chiama solo i callback alla fine del drag
                                callFinalCallback()
                            }
                        })
                        .accentColor(Color("FlashButtonColor"))
                        .frame(height: 16)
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
            } else if showCropOptions {
                // Opzioni di ritaglio
                VStack(spacing: 12) {
                    Text("Formato")
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.top, 16)
                    
                    // Selettore proporzioni
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 16) {
                            ForEach(AspectRatio.allCases, id: \.self) { ratio in
                                Button(action: {
                                    selectedAspectRatio = ratio
                                }) {
                                    VStack(spacing: 4) {
                                        Image(systemName: ratio.icon)
                                            .font(.system(size: 20))
                                            .foregroundColor(selectedAspectRatio == ratio ? .yellow : .white)
                                        
                                        Text(ratio.rawValue)
                                            .font(.caption)
                                            .foregroundColor(selectedAspectRatio == ratio ? .yellow : .white)
                                    }
                                }
                                .frame(width: 60, height: 60)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(selectedAspectRatio == ratio ? Color.yellow.opacity(0.2) : Color.clear)
                                )
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                    .frame(height: 80)
                    
                    // Bottone per chiudere le opzioni crop
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            showCropOptions = false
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
                    .padding(.bottom, 16)
                }
                .background(Color.black.opacity(0.9))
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
        .background(Color.black)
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
            
            if tool == .crop {
                // Per il crop mostra le opzioni di proporzione
                withAnimation(.easeInOut(duration: 0.3)) {
                    showCropOptions = true
                    showSlider = false
                }
                onCropSelected?()
            } else {
                // Per gli altri strumenti mostra lo slider
                withAnimation(.easeInOut(duration: 0.3)) {
                    showSlider = true
                    showCropOptions = false
                }
            }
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
        case .crop: return false // Il crop non ha uno stato "modificato" tradizionale
        }
    }
    
    private var currentValue: CGFloat {
        switch selectedTool {
        case .brightness: return brightness
        case .contrast: return contrast
        case .saturation: return saturation
        case .exposure: return exposure
        case .crop: return 0.0 // Il crop non usa valori numerici
        }
    }
    
    private var normalizedValue: CGFloat {
        // Normalizza i valori per il range 0-1 dello slider con range più sottili stile VSCO
        switch selectedTool {
        case .brightness: return (brightness + 0.3) / 0.6 // da -0.3,0.3 a 0,1
        case .contrast: return (contrast - 0.7) / 0.6 // da 0.7-1.3 a 0,1
        case .saturation: return (saturation - 0.7) / 0.6 // da 0.7-1.3 a 0,1
        case .exposure: return (exposure + 0.5) / 1.0 // da -0.5,0.5 a 0,1
        case .crop: return 0.5 // Il crop non usa slider
        }
    }
    
    private func denormalizeValue(_ normalized: CGFloat) -> CGFloat {
        // Converte dal range 0-1 dello slider ai valori reali con range più sottili stile VSCO
        switch selectedTool {
        case .brightness: return (normalized * 0.6) - 0.3 // da 0,1 a -0.3,0.3
        case .contrast: return (normalized * 0.6) + 0.7 // da 0,1 a 0.7,1.3
        case .saturation: return (normalized * 0.6) + 0.7 // da 0,1 a 0.7,1.3
        case .exposure: return (normalized * 1.0) - 0.5 // da 0,1 a -0.5,0.5
        case .crop: return 0.0 // Il crop non usa slider
        }
    }
    
    private func updateSelectedTool(with value: CGFloat) {
        // Aggiorna i binding in tempo reale per feedback visivo immediato
        switch selectedTool {
        case .brightness:
            brightness = value
        case .contrast:
            contrast = value
        case .saturation:
            saturation = value
        case .exposure:
            exposure = value
        case .crop:
            break // Il crop non usa valori numerici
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
        case .crop:
            break // Il crop ha la sua gestione separata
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
        case .crop:
            break // Il crop non ha valori da resettare
        }
        
        // Reset dello stato di dragging e valore locale per aggiornare visivamente lo slider
        isDragging = false
        localValue = 0.0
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