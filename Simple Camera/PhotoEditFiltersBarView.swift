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
    @State private var localIntensity: CGFloat = 1.0 // Variabile locale per l'interfaccia
    
    var body: some View {
        VStack(spacing: 0) {
            if showSlider {
                VStack(spacing: 0) {
                    HStack {
                        // Bottone per tornare indietro in alto a sinistra
                        Button(action: {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                showSlider = false
                                lastTappedIndex = nil
                            }
                        }) {
                            Image(systemName: "arrow.uturn.backward.circle.fill")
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
                        
                        // CENTRATO: Nome del filtro perfettamente al centro
                        Text(friendlyFilterName(for: filters[selectedIndex]))
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                        
                        Spacer()
                        
                        // AGGIUNTO: Spacer invisibile per bilanciare il bottone a sinistra
                        Color.clear
                            .frame(width: 40, height: 40)
                            .padding(.trailing, 16)
                    }
                    .padding(.top, 20) // AUMENTATO: da 5 a 15 per spostare più in basso
                    
                    Spacer(minLength: 10) // AGGIUNTO: Spacer per separare dal slider
                    
                    // Barra centrale per lo slider - posizionata separatamente
                    VStack {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                // Background track
                                RoundedRectangle(cornerRadius: 6) // RIDOTTO: da 8 a 6
                                    .fill(Color.white.opacity(0.3))
                                    .frame(height: 12) // RIDOTTO: da 16 a 12
                                
                                // Progress track
                                RoundedRectangle(cornerRadius: 6) // RIDOTTO: da 8 a 6
                                    .fill(Color("FlashButtonColor"))
                                    .frame(width: geometry.size.width * filterIntensity, height: 12) // RIDOTTO: da 16 a 12
                                
                                // Cursore visibile
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 24, height: 24) // RIDOTTO: da 28 a 24
                                    .overlay(
                                        Circle()
                                            .stroke(Color.black.opacity(0.2), lineWidth: 1.5) // RIDOTTO: da 2 a 1.5
                                    )
                                    .shadow(color: Color.black.opacity(0.4), radius: 4, x: 0, y: 2) // RIDOTTO: radius da 6 a 4, y da 3 a 2
                                    .offset(x: geometry.size.width * localIntensity - 12) // AGGIUSTATO: da -14 a -12
                            }
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        let newValue = max(0, min(1, value.location.x / geometry.size.width))
                                        localIntensity = newValue
                                        filterIntensity = newValue
                                        onIntensityChanged?(newValue)
                                    }
                            )
                            .onTapGesture { location in
                                let newValue = max(0, min(1, location.x / geometry.size.width))
                                localIntensity = newValue
                                filterIntensity = newValue
                                onIntensityChanged?(newValue)
                            }
                        }
                        .frame(height: 24) // RIDOTTO: da 28 a 24
                    }
                    .padding(.horizontal, 30)
                    .padding(.vertical, 12) // RIDOTTO: da 15 a 12
                    .background(
                        Color(UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 0.8))
                    )
                    .cornerRadius(15) // RIDOTTO: da 18 a 15
                    .overlay(
                        RoundedRectangle(cornerRadius: 15) // RIDOTTO: da 18 a 15
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                    .padding(.horizontal, 16)
                    
                    Spacer()
                }
                .frame(height: 130) // AUMENTATO: da 120 a 130 per accomodare la barra più alta
                .offset(y: -10) // AGGIUNTO: offset negativo per spostare tutto verso l'alto
                .transition(.opacity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        Button(action: {
                            selectedIndex = 0
                            showSlider = false
                            lastTappedIndex = nil
                            onFilterSelected?(0)
                        }) {
                            VStack {
                                Image(systemName: "arrow.uturn.backward.circle.fill")
                                    .font(.system(size: 28))
                                    .foregroundColor(.white)
                                    .frame(width: 70, height: 70)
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
                        .frame(width: 100, height: 100)
                        
                        ForEach(Array(filters.enumerated()).filter { $0.element != "Normale" }, id: \.offset) { item in
                            Button(action: {
                                handleFilterTap(index: item.offset)
                            }) {
                                VStack(spacing: 4) {
                                    // Mostra l'icona "cinematic1" se il filtro è Cinematic 1
                                    if item.element == "Cinematic 1" {
                                        Image("cinematic1")
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 95, height: 75)
                                            .cornerRadius(8)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .stroke(Color.black, lineWidth: 1)
                                            )
                                    } else {
                                        Image(filterThumbnailNames[item.offset])
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 95, height: 75)
                                            .cornerRadius(8)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8)
                                                    .stroke(Color.black, lineWidth: 1)
                                            )
                                    }
                                    if selectedIndex == item.offset {
                                        Circle()
                                            .fill(Color.yellow)
                                            .frame(width: 10, height: 10)
                                    }
                                }
                            }
                            .frame(width: 105, height: 95)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .frame(height: 100) // RIPRISTINATO: torna a 100 come era originariamente
                .transition(.opacity)
            }
        }
        .background(Color.black)
        .onAppear {
            localIntensity = filterIntensity // Sincronizza all'apertura
        }
    }
    
    private func handleFilterTap(index: Int) {
        if selectedIndex == index && lastTappedIndex == index {
            withAnimation(.easeInOut(duration: 0.3)) {
                showSlider = true
            }
        } else {
            selectedIndex = index
            showSlider = false
            lastTappedIndex = index
            // Applica il filtro Cinematic 1 tramite Cinematic1Filter.swift
            onFilterSelected?(index)
        }
    }
    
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
}

struct PhotoEditFiltersBarView_Previews: PreviewProvider {
    static var previews: some View {
        StatefulPreviewWrapper((0, CGFloat(1.0))) { binding in
            PhotoEditFiltersBarView(
                filters: ["Normale", "Kodak Ektar", "KodakGold200", "Cinematic 1"], // Assicurati che Cinematic 1 sia qui
                filterThumbnailNames: ["normale", "kodakektar", "kodakgold200", "cinematic1"], // E qui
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
