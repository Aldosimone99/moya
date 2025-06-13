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
                    
                    // Slider per regolare l'intensità
                    HStack {
                        Image(systemName: "circle.lefthalf.fill")
                            .foregroundColor(.white)
                        Slider(value: $filterIntensity, in: 0...1, step: 0.01, onEditingChanged: { editing in
                            if !editing {
                                onIntensityChanged?(filterIntensity)
                            }
                        })
                        .accentColor(.white)
                        Image(systemName: "circle.fill")
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(Color.black)
                    .cornerRadius(12)
                    .padding(.horizontal, 16)
                    
                    // Bottone per tornare ai filtri
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            showSlider = false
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
                                VStack {
                                    Image(filterThumbnailNames[item.offset])
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 80, height: 80)
                                        .cornerRadius(12)
                                        .shadow(radius: selectedIndex == item.offset ? 6 : 0)
                                    
                                    Text(abbreviation(for: item.element))
                                        .font(.caption)
                                        .foregroundColor(.white)
                                }
                                .background(selectedIndex == item.offset ? Color.white.opacity(0.3) : Color.clear)
                                .cornerRadius(12)
                            }
                            .frame(width: 100, height: 100) // RIDOTTO: da 120x120 a 100x100 per avvicinare i filtri
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .frame(height: 100) // ALTEZZA BARRA: ridotta da 120 a 100 per una barra ancora più compatta
                .transition(.opacity)
            }
        }
        .background(Color.black)
    }
    
    // NUOVO: Gestisce la logica del tap singolo/doppio
    private func handleFilterTap(index: Int) {
        if selectedIndex == index && lastTappedIndex == index {
            // Secondo tap sullo stesso filtro già selezionato - mostra slider
            withAnimation(.easeInOut(duration: 0.3)) {
                showSlider.toggle()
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
