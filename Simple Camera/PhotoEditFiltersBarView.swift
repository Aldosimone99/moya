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
                VStack(spacing: 12) {
                    Text(friendlyFilterName(for: filters[selectedIndex]))
                        .font(.headline)
                        .foregroundColor(.white)
                        .padding(.top, 20)
                    
                    // Slider personalizzato con area di trascinamento estesa
                    VStack {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                // Background track
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color.white.opacity(0.3))
                                    .frame(height: 4)
                                
                                // Progress track
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color("FlashButtonColor"))
                                    .frame(width: geometry.size.width * filterIntensity, height: 4)
                                
                                // Cursore visibile
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 24, height: 24)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.black.opacity(0.2), lineWidth: 1)
                                    )
                                    .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                                    .offset(x: geometry.size.width * localIntensity - 12) // Usa localIntensity
                            }
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        let newValue = max(0, min(1, value.location.x / geometry.size.width))
                                        localIntensity = newValue
                                        filterIntensity = newValue
                                        onIntensityChanged?(newValue) // Chiamata diretta senza throttling
                                    }
                            )
                            .onTapGesture { location in
                                let newValue = max(0, min(1, location.x / geometry.size.width))
                                localIntensity = newValue // Aggiorna immediatamente la UI
                                filterIntensity = newValue
                                onIntensityChanged?(newValue)
                            }
                        }
                        .frame(height: 24)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(
                        Color(UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 0.8))
                    )
                    .cornerRadius(12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                    .padding(.horizontal, 16)
                    
                    Button(action: {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            showSlider = false
                            lastTappedIndex = nil
                        }
                    }) {
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.white)
                            .frame(width: 50, height: 50)
                            .background(
                                Circle()
                                    .fill(Color.black.opacity(0.6))
                                    .overlay(
                                        Circle().stroke(Color.white.opacity(0.3), lineWidth: 1)
                                    )
                            )
                            .shadow(color: Color.black.opacity(0.3), radius: 4, x: 0, y: 2)
                    }
                    .padding(.bottom, 20)
                }
                .frame(height: 140)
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
                                    Image(filterThumbnailNames[item.offset])
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 95, height: 75)
                                        .cornerRadius(8)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8)
                                                .stroke(Color.black, lineWidth: 1)
                                        )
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
                .frame(height: 100)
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
