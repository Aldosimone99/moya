import SwiftUI
import UIKit

struct FiltersBarView: View {
    let filters: [String]
    let filterThumbnailNames: [String]
    @Binding var selectedIndex: Int
    @Binding var filterIntensity: CGFloat
    var onFilterSelected: ((Int) -> Void)?
    var onIntensityChanged: ((CGFloat) -> Void)?
    var onCloseSlider: (() -> Void)?
    var onCloseFilters: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            // Barra filtri principale
            buildFiltersScrollView()
            
            // CORRETTO: Barra intensità sempre visibile quando c'è un filtro selezionato
            if selectedIndex > 0 {
                VStack(spacing: 8) {
                    // CORRETTO: Calcola il nome del filtro correttamente
                    let filterIndex = selectedIndex - 1 // Converti da UI index (1-based) a array index (0-based)
                    let filterName = (filterIndex >= 0 && filterIndex < filters.count) ? filters[filterIndex] : ""
                    
                    // Nome del filtro selezionato
                    Text(friendlyFilterName(for: filterName))
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.8))
                    
                    // Barra slider per intensità
                    VStack {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                // Background track
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color.white.opacity(0.3))
                                    .frame(height: 8)
                                
                                // Progress track
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(Color(MOYAColors.uiElements))
                                    .frame(width: geometry.size.width * filterIntensity, height: 8)
                                
                                // Cursore
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 16, height: 16)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.black.opacity(0.2), lineWidth: 1)
                                    )
                                    .shadow(color: Color.black.opacity(0.3), radius: 2, x: 0, y: 1)
                                    .offset(x: geometry.size.width * filterIntensity - 8)
                            }
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { value in
                                        let newValue = max(0, min(1, value.location.x / geometry.size.width))
                                        filterIntensity = newValue
                                        onIntensityChanged?(newValue)
                                    }
                            )
                            .onTapGesture { location in
                                let newValue = max(0, min(1, location.x / geometry.size.width))
                                filterIntensity = newValue
                                onIntensityChanged?(newValue)
                            }
                        }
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
        .background(Color.black)
        .onAppear {
            print("🔍 DEBUG FiltersBarView onAppear: selectedIndex = \(selectedIndex), filters.count = \(filters.count)")
        }
        .onChange(of: selectedIndex) { newValue in
            print("🔍 DEBUG FiltersBarView onChange: selectedIndex = \(newValue)")
        }
    }
    
    private func handleFilterTap(index: Int) {
        print("🔍 DEBUG handleFilterTap: index = \(index)")
        
        // CORRETTO: Usa direttamente l'indice passato senza modificarlo
        selectedIndex = index
        if index == 0 {
            filterIntensity = 1.0 // Reset intensità quando si rimuove il filtro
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
                    filterIntensity = 1.0
                    onFilterSelected?(0)
                }) {
                    VStack {
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(.white)
                            .frame(width: 70, height: 70)
                            .background(Circle().fill(Color.black.opacity(0.6)))
                        Text("Rimuovi")
                            .font(.caption)
                            .foregroundColor(.white)
                    }
                }
                .frame(width:105, height:105)

                // FILTRI
                ForEach(Array(filters.enumerated()), id: \.offset) { index, name in
                    Button(action: {
                        let uiIndex = index + 1            // 1-based index
                        selectedIndex = uiIndex
                        onFilterSelected?(uiIndex)
                    }) {
                        ZStack(alignment: .bottom) {
                            Image(filterThumbnailNames[index])
                                .resizable()
                                .scaledToFit()
                                .frame(width: 95, height: 75)
                                .cornerRadius(8)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.black, lineWidth: 1))

                            if selectedIndex == index + 1 {
                                Circle()
                                    .fill(Color.yellow)
                                    .frame(width: 12, height: 12)
                                    .shadow(color: .black.opacity(0.4), radius: 1, x: 0, y: 1)
                                    .offset(y: 10)
                                    .zIndex(1)
                            }
                        }
                        .frame(width:105, height:120)    // lascia spazio per il cerchio
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 135)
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
