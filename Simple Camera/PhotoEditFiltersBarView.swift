import SwiftUI

struct PhotoEditFiltersBarView: View {
    let filters: [String]
    let filterThumbnailNames: [String]
    @Binding var selectedIndex: Int
    @Binding var filterIntensity: CGFloat
    var onFilterSelected: ((Int) -> Void)?
    var onIntensityChanged: ((CGFloat) -> Void)?
    
    @State private var showSlider: Bool = false
    @State private var lastTappedIndex: Int? = nil
    @State private var localIntensity: CGFloat = 1.0 // NUOVO: valore locale per lo slider
    @State private var intensityTimer: Timer? // NUOVO: timer per debouncing
    
    var body: some View {
        VStack(spacing: 0) {
            if showSlider {
                // NUOVO: Vista slider che sostituisce i filtri
                VStack(spacing: 12) {
                    // Nome del filtro selezionato con nome user-friendly
                    Text(friendlyFilterName(for: filters[selectedIndex]))
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.top, 20)
                    
                    // CORRETTO: Slider per regolare l'intensità con debouncing migliorato
                    HStack {
                        Image(systemName: "circle.lefthalf.fill")
                            .foregroundColor(.white)
                        Slider(value: $localIntensity, in: 0...1, step: 0.01)
                        .accentColor(.white)
                        .onChange(of: localIntensity) { newValue in
                            let roundedValue = round(newValue * 100) / 100 // Arrotonda il valore a due decimali
                            filterIntensity = roundedValue
                            if let onIntensityChanged = onIntensityChanged {
                                onIntensityChanged(roundedValue) // Notifica il cambiamento
                                print("🎚️ [SLIDER] Intensità aggiornata e propagata: \(roundedValue)") // DEBUG: Log per verifica
                            } else {
                                print("⚠️ [SLIDER] onIntensityChanged non è definito!") // DEBUG: Log per errore
                            }
                        }
                        Image(systemName: "circle.fill")
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(Color.black)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                    
                    // CORRETTO: Bottone per tornare ai filtri
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            showSlider = false
                            lastTappedIndex = nil
                        }
                    }) {
                        Text("Torna ai filtri")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.8))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 16)
                            .background(Color.white.opacity(0.2))
                            .cornerRadius(8)
                    }
                    .padding(.bottom, 20)
                }
                .frame(height: 140)
                .transition(.opacity)
                .onAppear {
                    // Sincronizza il valore locale con quello globale all'apertura dello slider
                    localIntensity = filterIntensity
                    print("🎚️ [SLIDER] Intensità iniziale sincronizzata: \(filterIntensity)") // DEBUG: Log per verifica
                }
                .onDisappear {
                    // NUOVO: Pulisci il timer quando la vista scompare
                    intensityTimer?.invalidate()
                }
            } else {
                // Vista filtri originale
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) { // CORRETTO: spacing positivo di 4 pixel
                        // MODIFICATO: Bottone per rimuovere il filtro con stile MOYA
                        Button(action: {
                            selectedIndex = 0 // Riporta a "Normale"
                            showSlider = false
                            lastTappedIndex = nil
                            onFilterSelected?(0)
                        }) {
                            VStack {
                                Image(systemName: "arrow.uturn.backward.circle.fill")
                                    .font(.system(size: 28)) // RIDOTTO: da 32 a 28
                                    .foregroundColor(.white)
                                    .frame(width: 70, height: 70) // RIDOTTO: da 80x80 a 70x70
                                    .background(
                                        Circle()
                                            .fill(Color.black.opacity(0.6))
                                            .overlay(
                                                Circle().stroke(Color.white.opacity(0.3), lineWidth: 1)
                                            )
                                    )
                                    .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                                
                                Text("Rimuovi")
                                    .font(.caption)
                                    .foregroundColor(.white)
                            }
                            .padding(.top, 3)
                            .background(Color.clear)
                            .cornerRadius(12)
                        }
                        .frame(width: 100, height: 100) // CORRETTO: aumentato da 90x90 a 100x100 per evitare il taglio del cerchio
                        
                        // MODIFICATO: Visualizza solo i filtri che non sono "Normale" con cerchi più grandi
                        ForEach(Array(filters.enumerated()).filter { $0.element != "Normale" }, id: \.offset) { item in
                            Button(action: {
                                handleFilterTap(index: item.offset)
                            }) {
                                VStack(spacing: 4) { // MODIFICATO: Aggiunto spacing tra immagine e puntino
                                    Image(filterThumbnailNames[item.offset])
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 95, height: 75) // MODIFICATO: Ingrandite leggermente le dimensioni
                                        .cornerRadius(8) // Angoli smussati
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8) // Bordino nero
                                                .stroke(Color.black, lineWidth: 1)
                                        )
                                    if selectedIndex == item.offset {
                                        Circle() // Puntino giallo sotto l'icona del filtro
                                            .fill(Color.yellow)
                                            .frame(width: 10, height: 10)
                                    }
                                }
                            }
                            .frame(width: 105, height: 95) // MODIFICATO: Ingrandite leggermente le dimensioni del contenitore
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .frame(height: 100) // ALTEZZA BARRA: ridotta da 120 a 100 per una barra ancora più compatta
                .transition(.opacity)
            }
        }
        .background(Color.black)
        .onChange(of: filterIntensity) { newValue in
            // NUOVO: Aggiorna il valore locale quando cambia dall'esterno
            localIntensity = newValue
        }
    }
    
    // NUOVO: Gestisce la logica del tap singolo/doppio
    private func handleFilterTap(index: Int) {
        if selectedIndex == index && lastTappedIndex == index {
            // Secondo tap sullo stesso filtro già selezionato - mostra slider
            withAnimation(.easeInOut(duration: 0.3)) {
                showSlider = true
                localIntensity = filterIntensity // NUOVO: Sincronizza prima di mostrare
            }
        } else {
            // Primo tap o tap su filtro diverso - applica filtro
            selectedIndex = index
            showSlider = false
            lastTappedIndex = index
            onFilterSelected?(index)
        }
    }
    
    // NUOVO: Converte i nomi dei filtri in nomi user-friendly
    private func friendlyFilterName(for filter: String) -> String {
        switch filter {
    case "Kodak Ektar":
        return "Analog Ektar"
    case "KodakGold200":
        return "Analog Gold 200"
    case "KodakPortra400":
        return "Analog Portra 400"
    case "KodakPortra800":
        return "Analog Portra 800"
    case "CineStill800T":
        return "Analog Cine 800T"
    case "Ilford HP5":
        return "Analog Mono HP5"
    case "Fuji Velvia":
        return "Analog Velvia 100"
    default:
        return filter
    }
    }
    
    private func abbreviation(for filter: String) -> String {
        let key = filter.replacingOccurrences(of: " ", with: "").lowercased()
        let map: [String: String] = [
            "kodakektar": "EKT",
            "kodakgold200": "G200",
            "kodakportra400": "P400",
            "kodakportra800": "P800",
            "cinestill800t": "C800",
            "ilfordhp5": "HP5",
            "fujivelvia": "V100"
        ]
        return map[key] ?? String(filter.prefix(3)).uppercased()
    }
}

struct PhotoEditFiltersBarView_Previews: PreviewProvider {
    static var previews: some View {
        StatefulPreviewWrapper((0, CGFloat(1.0))) { binding in
            PhotoEditFiltersBarView(
                filters: ["Normale", "Kodak Ektar", "KodakGold200"],
                filterThumbnailNames: ["normale", "kodakektar", "kodakgold200"],
                selectedIndex: binding.0,
                filterIntensity: binding.1
            )
        }
        .previewLayout(.sizeThatFits)
    }
}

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
