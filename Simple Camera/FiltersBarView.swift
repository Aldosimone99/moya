import SwiftUI
import UIKit
import CoreImage

struct FiltersBarView: View {
    let filters: [String]
    let filterThumbnailNames: [String]
    @Binding var selectedIndex: Int
    @Binding var filterIntensity: CGFloat
    var onFilterSelected: ((Int) -> Void)?
    var onIntensityChanged: ((CGFloat) -> Void)?
    var onCloseSlider: (() -> Void)?
    var onCloseFilters: (() -> Void)?
    
    @State private var internalSelectedIndex: Int = 0
    
    // AGGIUNGI: proprietà per l'immagine da filtrare e callback per immagine filtrata
    var inputImage: UIImage?
    var onFilteredImage: ((UIImage?) -> Void)?

    var body: some View {
        ZStack {
            VStack(spacing: 12) {
                // Barra filtri principale
                buildFiltersScrollView()
                
                // OVERLAY: Barra intensità sempre visibile quando c'è un filtro selezionato
                if selectedIndex > 0 {
                    VStack(spacing: 8) {
                        // Barra slider per intensità
                        VStack {
                            Slider(value: Binding(
                                get: { filterIntensity },
                                set: { newValue in
                                    filterIntensity = newValue
                                    onIntensityChanged?(newValue)
                                    
                                    // Feedback haptico ridotto
                                    let impactFeedback = UIImpactFeedbackGenerator(style: .rigid)
                                    impactFeedback.impactOccurred()
                                }
                            ), in: 0...1)
                            .accentColor(Color(MOYAColors.uiElements))
                            .frame(height: 16)
                        }
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(
                            Color(UIColor(red: 0.1, green: 0.1, blue: 0.1, alpha: 0.6))
                        )
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.white.opacity(0.2), lineWidth: 1)
                        )
                        .padding(.horizontal, 16)
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
                
                // NUOVO: Bottone per uscire dalla barra filtri
                HStack {
                    Spacer()
                    
                    Button(action: {
                        onCloseFilters?()
                    }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.white)
                            .frame(width: 50, height: 50)
                            .background(
                                Circle()
                                    .fill(Color(MOYAColors.uiElements).opacity(0.25))
                                    .overlay(
                                        Circle()
                                            .stroke(Color.white.opacity(0.25), lineWidth: 1)
                                    )
                            )
                            .shadow(color: Color.black.opacity(0.25), radius: 4, x: 0, y: 2)
                    }
                    
                    Spacer()
                }
                .padding(.top, 4)
            }
        }
        .background(Color.black)
        .onAppear {
            print("🔍 DEBUG FiltersBarView onAppear: selectedIndex = \(selectedIndex), filters.count = \(filters.count)")
            print("🔍 DEBUG FiltersBarView filtri: \(filters)")
            print("🔍 DEBUG FiltersBarView thumbnails: \(filterThumbnailNames)")
        }
        .onChange(of: selectedIndex) { newValue in
            print("🔍 DEBUG FiltersBarView onChange: selectedIndex = \(newValue)")
        }
    }
    
    private func handleFilterTap(index: Int) {
        print("🔍 DEBUG handleFilterTap: index = \(index)")
        
        selectedIndex = index
        if index == 0 {
            filterIntensity = 1.0 // Reset intensità quando si rimuove il filtro
            // AGGIUNGI: ripristina immagine originale
            onFilteredImage?(inputImage)
        } else if filters.indices.contains(index - 1), filters[index - 1] == "Cinematic 1" {
            // Applica Cinematic1Filter
            if let inputImage = inputImage {
                let filteredUIImage = Cinematic1Filter.shared.apply(to: inputImage)
                onFilteredImage?(filteredUIImage)
            } else {
                onFilteredImage?(nil)
            }
        } else {
            // ...eventuale logica per altri filtri...
            onFilteredImage?(inputImage) // fallback
        }
        
        print("🔍 DEBUG handleFilterTap: selectedIndex impostato a = \(selectedIndex)")
        onFilterSelected?(index)
    }

    private func buildFiltersScrollView() -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                // Bottone per rimuovere filtro
                Button(action: {
                    selectedIndex = 0
                    internalSelectedIndex = 0  // Aggiorna anche lo stato interno
                    filterIntensity = 1.0
                    // AGGIUNGI: ripristina immagine originale
                    onFilteredImage?(inputImage)
                    onFilterSelected?(0)
                }) {
                    VStack {
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.white)
                            .frame(width: 70, height: 70)
                            .background(Circle().fill(Color.black.opacity(0.6)))
                        Text("Rimuovi".loc)
                            .font(.caption)
                            .foregroundColor(.white)
                    }
                }
                .frame(width:105, height:105)

                // FILTRI
                ForEach(Array(filters.enumerated()), id: \.offset) { index, name in
                    Button(action: {
                        let uiIndex = index + 1            // 1-based index
                        print("🟡 DEBUG Button action: index=\(index), uiIndex=\(uiIndex), selectedIndex prima=\(selectedIndex)")
                        
                        selectedIndex = uiIndex
                        internalSelectedIndex = uiIndex  // Aggiorna anche lo stato interno
                        print("🟡 DEBUG Button action: selectedIndex dopo=\(selectedIndex), internalSelectedIndex=\(internalSelectedIndex)")
                        
                        // AGGIUNGI: gestisci selezione Cinematic 1
                        handleFilterTap(index: uiIndex)
                    }) {
                        VStack(spacing: 0) {
                            // AGGIUNGI: usa l'icona "cinematic1" se il filtro è Cinematic 1
                            if name == "Cinematic 1" {
                                Image("cinematic1")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 95, height: 75)
                                    .cornerRadius(8)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black, lineWidth: 1))
                            } else {
                                Image(filterThumbnailNames[index])
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 95, height: 75)
                                    .cornerRadius(8)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black, lineWidth: 1))
                            }
                            
                            // Pallino giallo per indicare selezione
                            Circle()
                                .fill(internalSelectedIndex == index + 1 ? Color.yellow : Color.clear)
                                .frame(width: 12, height: 12)
                                .padding(.top, 8)
                                .onAppear {
                                    print("🔴 DEBUG Pallino filtro \(index): internalSelectedIndex=\(internalSelectedIndex), dovrebbe essere giallo? \(internalSelectedIndex == index + 1)")
                                }
                        }
                        .frame(width: 105, height: 120)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 80) // RIDOTTO DRASTICAMENTE: da 120 a 80 per alzare molto i filtri
        .background(Color.black)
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

#if DEBUG
struct FiltersBarView_Previews: PreviewProvider {
    @State static var selectedIndex: Int = 0
    @State static var filterIntensity: CGFloat = 1.0

    static var previews: some View {
        FiltersBarView(
            filters: [
                "Kodak Ektar",
                "KodakGold200",
                "KodakPortra400",
                "KodakPortra800",
                "CineStill800T",
                "Ilford HP5",
                "Fuji Velvia",
                "Cinematic 1" // AGGIUNTO: Cinematic 1
            ],
            filterThumbnailNames: [
                "kodakektar",
                "kodakgold200",
                "kodakportra400",
                "kodakportra800",
                "cinestill800t",
                "ilfordhp5",
                "fujivelvia",
                "cinematic1" // AGGIUNTO: Cinematic 1 thumbnail
            ],
            selectedIndex: $selectedIndex,
            filterIntensity: $filterIntensity
        )
        .background(Color.black)
        .previewLayout(.sizeThatFits)
    }
}
#endif

