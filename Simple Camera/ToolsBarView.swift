import SwiftUI

struct ToolsBarView: View {
    // Enum per gestire i diversi strumenti disponibili
    enum Tool: String, CaseIterable, Identifiable {
        case exposure = "Esposizione"
        case contrast = "Contrasto"
        case saturation = "Saturazione"
        case sharpness = "Nitidezza"
        case grain = "Grana"
        
        var id: String { self.rawValue }
        
        var icon: String {
            switch self {
            case .exposure:
                return "sun.max.fill"
            case .contrast:
                return "circle.lefthalf.filled"
            case .saturation:
                return "drop.fill"
            case .sharpness:
                return "viewfinder.circle.fill"
            case .grain:
                return "seal.fill"
            }
        }
    }
    
    // Stato interno per il tool attualmente selezionato
    @State private var selectedTool: Tool?
    
    // Add a tracking state to differentiate between dragging and finished adjustment
    @State private var isDraggingSlider = false
    
    // Add debouncing to make slider more responsive
    @State private var lastUpdateTime = Date()
    private let updateThreshold: TimeInterval = 0.05 // 50ms threshold for updates
    
    // Valori di input
    @Binding var exposureValue: Float
    @Binding var contrastValue: Float
    @Binding var saturationValue: Float
    @Binding var sharpnessValue: Float
    @Binding var grainValue: Float
    
    // Nuovo parametro opzionale per lo strumento inizialmente selezionato
    var initialSelectedTool: Tool?
    
    // MARK: - Initializer
    
    init(exposureValue: Binding<Float>, 
         contrastValue: Binding<Float>, 
         saturationValue: Binding<Float>, 
         sharpnessValue: Binding<Float>, 
         grainValue: Binding<Float>,
         initialSelectedTool: Tool? = nil) {
        
        self._exposureValue = exposureValue
        self._contrastValue = contrastValue
        self._saturationValue = saturationValue
        self._sharpnessValue = sharpnessValue
        self._grainValue = grainValue
        self.initialSelectedTool = initialSelectedTool
    }
    
    var body: some View {
        VStack(spacing: 10) {
            // Grid di bottoni degli strumenti
            toolsGridView
            
            // Se uno strumento è selezionato, mostra il relativo slider
            if let tool = selectedTool {
                sliderView(for: tool)
            }
        }
        .padding(.vertical, 10)
        .background(Color(MOYAColors.texture.withAlphaComponent(0.85)))
        .cornerRadius(15)
        .onAppear {
            // Usa lo strumento inzialmente specificato o default a .exposure
            selectedTool = initialSelectedTool ?? (hasNonZeroValues() ? detectMostSignificantTool() : .exposure)
        }
    }
    
    // Metodo per determinare se ci sono valori non zero
    private func hasNonZeroValues() -> Bool {
        return exposureValue != 0 || contrastValue != 0 || 
               saturationValue != 0 || sharpnessValue > 0 || grainValue > 0
    }
    
    // Determina quale strumento ha il valore più significativo
    private func detectMostSignificantTool() -> Tool {
        let values: [(Tool, Float)] = [
            (.exposure, abs(exposureValue)),
            (.contrast, abs(contrastValue)),
            (.saturation, abs(saturationValue)),
            (.sharpness, sharpnessValue),
            (.grain, grainValue)
        ]
        
        // Ordina per valore e restituisci il primo (più significativo)
        if let mostSignificant = values.sorted(by: { $0.1 > $1.1 }).first {
            return mostSignificant.0
        }
        
        return .exposure  // Default
    }
    
    // Vista della griglia degli strumenti
    private var toolsGridView: some View {
        HStack(spacing: 16) {
            Spacer()
            
            ForEach(Tool.allCases) { tool in
                toolButton(for: tool)
            }
            
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.top, 5)
    }
    
    // Visualizzazione dello slider per lo strumento selezionato
    @ViewBuilder
    private func sliderView(for tool: Tool) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(tool.rawValue)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color(MOYAColors.uiElements))
                
                Spacer()
                
                Text(formattedValue(currentValue(for: tool)))
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .foregroundColor(Color(MOYAColors.uiElements))
            }
            .padding(.horizontal, 20)
            
            customSlider(for: tool)
                .frame(height: 30)
                .padding(.horizontal, 20)
        }
    }
    
    // Crea un bottone per uno strumento specifico
    private func toolButton(for tool: Tool) -> some View {
        Button(action: {
            withAnimation(.easeInOut(duration: 0.2)) {
                if selectedTool == tool {
                    selectedTool = nil // Toggle off if already selected
                } else {
                    selectedTool = tool // Select the tool
                }
            }
        }) {
            VStack(spacing: 4) {
                Image(systemName: tool.icon)
                    .font(.system(size: 18))
                    .foregroundColor(selectedTool == tool ? Color(MOYAColors.uiElements) : Color(MOYAColors.uiElements.withAlphaComponent(0.8)))
                
                Text(tool.rawValue)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(selectedTool == tool ? Color(MOYAColors.uiElements) : Color(MOYAColors.uiElements.withAlphaComponent(0.8)))
            }
            .frame(width: 60, height: 40)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(selectedTool == tool ? Color(MOYAColors.uiElements.withAlphaComponent(0.2)) : Color.clear)
            )
        }
    }
    
    // Restituisce lo slider appropriato per lo strumento selezionato
    @ViewBuilder
    private func customSlider(for tool: Tool) -> some View {
        let binding = self.binding(for: tool)
        
        Slider(
            value: binding,
            in: -1...1,
            step: 0.01
        )
        .accentColor(Color(MOYAColors.uiElements))
        .onChange(of: binding.wrappedValue) { newValue in
            // Aggiungiamo un feedback aptico per migliorare l'esperienza utente
            let generator = UIImpactFeedbackGenerator(style: .light)
            generator.impactOccurred()
            
            // Il binding gestirà l'aggiornamento nel view controller
        }
    }
    
    // Return the appropriate binding based on selected tool - versione semplificata
    private func binding(for tool: Tool) -> Binding<Float> {
        switch tool {
        case .exposure:
            return $exposureValue
        case .contrast:
            return $contrastValue
        case .saturation:
            return $saturationValue
        case .sharpness:
            return $sharpnessValue
        case .grain:
            return $grainValue
        }
    }
    
    // Ottiene il valore corrente per lo strumento
    private func currentValue(for tool: Tool) -> Float {
        switch tool {
        case .exposure:
            return exposureValue
        case .contrast:
            return contrastValue
        case .saturation:
            return saturationValue
        case .sharpness:
            return sharpnessValue
        case .grain:
            return grainValue
        }
    }
    
    // Formatta i valori per la visualizzazione
    private func formattedValue(_ value: Float) -> String {
        // CORREZIONE: Usiamo notazione con segno + o - e due decimali per valori piccoli
        if abs(value) < 0.1 {
            // Per valori molto piccoli, mostra 2 decimali
            return String(format: value > 0 ? "+%.2f" : "%.2f", value)
        } else {
            // Per altri valori, mostra solo la percentuale
            return String(format: value > 0 ? "+%d" : "%d", Int(value * 100))
        }
    }
}