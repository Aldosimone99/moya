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

    @State private var dragOffset: CGFloat = 0.0
    @State private var isDragging: Bool = false
    @State private var lastDragValue: DragGesture.Value? = nil
    @State private var showSlider: Bool = false
    @State private var lastTapDate: Date? = nil

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                // Styled MOYA close button, con area di click aumentata
                Button(action: {
                    print("🔍 DEBUG: MOYA-styled close button premuto - chiamando onCloseFilters")
                    withAnimation(.easeInOut(duration: 0.3)) {
                        DispatchQueue.main.async {
                            onCloseFilters?()
                        }
                    }
                }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(Color(MOYAColors.uiElements))
                        .padding(10)
                        .background(
                            Circle().fill(Color(MOYAColors.buttons))
                        )
                        .overlay(
                            Circle().stroke(Color(MOYAColors.uiElements), lineWidth: 1)
                        )
                        .shadow(color: Color(MOYAColors.uiElements).opacity(0.4), radius: 4, x: 0, y: 2)
                }
                .contentShape(Rectangle()) // Aumenta l'area di click
                .padding(.leading, 12)
                .padding(.top, 70)
                Spacer()
            }
            
            // Filtro scroll view
            buildFiltersScrollView()
            
            // Mostra la barra slider solo se il filtro è stato cliccato
            if showSlider {
                buildIntensitySlider()
            }
        }
        .onDisappear {
            // NUOVO: Cleanup per prevenire memory leak
            lastTapDate = nil
            lastDragValue = nil
        }
    }
    
    // Rimuovo buildSliderView perché ora lo slider viene mostrato sotto i filtri
    
    private func buildIntensitySlider() -> some View {
        HStack(spacing: 4) {
            Image(systemName: "circle.lefthalf.fill")
                .foregroundColor(Color(MOYAColors.uiElements).opacity(0.8))
            Slider(value: $filterIntensity, in: 0...1, step: 0.01) { editing in
                if !editing {
                    DispatchQueue.main.async {
                        onIntensityChanged?(filterIntensity)
                    }
                }
            }
            .tint(Color(MOYAColors.uiElements))
            .frame(height: 22)
            .accentColor(Color(MOYAColors.uiElements))
            Image(systemName: "circle.fill")
                .foregroundColor(Color(MOYAColors.uiElements).opacity(0.8))
        }
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.black)
                .shadow(color: Color(MOYAColors.uiElements).opacity(0.2), radius: 3, x: 0, y: 2)
        )
        .padding(.horizontal, 8)
        .padding(.top, -100) // applicato padding top -100
        .transition(.opacity)
    }
    
    // NUOVO: Spezza ogni item del filtro in un metodo separato - CORRETTO: Sicurezza memoria
    private func buildFilterItem(index: Int, screenCenter: CGFloat, scrollAction: @escaping (Int) -> Void) -> some View {
        GeometryReader { itemGeo in
            let itemCenter = itemGeo.frame(in: .named("scroll")).midX
            let distance = abs(itemCenter - screenCenter)
            let maxDistance: CGFloat = 250
            let scale = max(0.88, 1.20 - (distance / maxDistance) * 0.35)
            let opacity = max(0.65, 1.0 - (distance / maxDistance) * 0.4)

            Button(action: {
                // CORRETTO: Protezione contro indici non validi e accessi sicuri
                guard index >= 0 && index < filters.count else { 
                    print("⚠️ Indice filtro non valido: \(index)")
                    return 
                }
                // SICUREZZA: Esegui callback su main queue in modo sicuro
                DispatchQueue.main.async {
                    handleFilterTap(index: index, scrollAction: scrollAction)
                }
            }) {
                VStack(spacing: 8) {
                    // SICUREZZA: Protezione aggiuntiva per thumbnailNames
                    let thumbnailName = (index < filterThumbnailNames.count && index >= 0) ? 
                        filterThumbnailNames[index] : "placeholder"
                    
                    Image(thumbnailName)
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 120, height: 120)
                        .scaleEffect(index == selectedIndex ? 1.1 : 1.0)
                        .animation(.easeOut(duration: 0.2), value: selectedIndex)
                        .opacity(opacity)
                    
                    let abbreviation: String = {
                        let key = filters[index].replacingOccurrences(of: " ", with: "").lowercased()

                        // Mappa esplicita → abbreviazioni corte e sicure
                        let map: [String: String] = [
                            "analoggold200": "G200",
                            "kodakgold200": "G200",
                            "kodakektar": "EKT",
                            "analogektar100": "EKT",
                            "kodakportra400": "P400",
                            "analogportra400": "P400",
                            "kodakportra800": "P800",
                            "analogportra800": "P800",
                            "cine800t": "C800",
                            "cine800": "C800",
                            "monohp5": "HP5",
                            "ilfordhp5": "HP5",
                            "chrome92": "LC92",
                            "lomochrome92": "LC92",
                            "fujivelvia100": "V100",
                            "velvia100": "V100"
                        ]

                        if let abbr = map[key] {
                            return abbr
                        } else {
                            // fallback: prime 3 lettere + eventuali cifre finali
                            let letters = filters[index]
                                .components(separatedBy: CharacterSet.decimalDigits).joined()
                                .prefix(3).uppercased()
                            let numbers = filters[index]
                                .components(separatedBy: CharacterSet.decimalDigits.inverted).joined()
                            return letters + numbers
                        }
                    }()
                    Text(abbreviation)
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.8))
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
            }
            .buttonStyle(PlainButtonStyle())
        }
        .frame(width: 120, height: 140)
    }
    
    // NUOVO: Spezza la gestione del tap in un metodo separato - CORRETTO: Sicurezza memoria
    private func handleFilterTap(index: Int, scrollAction: @escaping (Int) -> Void) {
        print("DEBUG: Tapped filter index \(index)")
        guard index >= 0 && index < filters.count else { 
            print("DEBUG: Indice filtro non valido: \(index)")
            return 
        }
        
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()
        
        withAnimation(.easeOut(duration: 0.25)) {
            selectedIndex = index
            filterIntensity = 1.0
            print("DEBUG: Aggiornato selectedIndex a \(selectedIndex)")
            
            if let callback = onFilterSelected {
                DispatchQueue.main.async {
                    print("DEBUG: Invoco onFilterSelected con indice \(index)")
                    callback(index)
                }
            } else {
                print("DEBUG: onFilterSelected è nil")
            }
            
            DispatchQueue.main.async {
                print("DEBUG: Invoco scrollAction per indice \(index)")
                scrollAction(index)
            }
            
            // Imposta lo slider visibile dopo il click sul filtro
            showSlider = true
        }
        lastTapDate = Date()
    }

    // NUOVO: Spezza la vista scroll dei filtri in un metodo separato - CORRETTO: Ridotto spazio necessario
    private func buildFiltersScrollView() -> some View {
        GeometryReader { geo in
            let screenCenter = geo.size.width / 2
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(Array(filters.indices), id: \.self) { index in
                            if index >= 0 && index < filters.count {
                                buildFilterItem(index: index, screenCenter: screenCenter) { targetIndex in
                                    guard targetIndex >= 0 && targetIndex < filters.count else { 
                                        print("⚠️ ScrollAction: Indice non valido \(targetIndex)")
                                        return 
                                    }
                                    withAnimation(.easeOut(duration: 0.3)) {
                                        proxy.scrollTo(targetIndex, anchor: .center)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.leading, screenCenter - 60)
                    .padding(.trailing, screenCenter - 60)
                    .mask(
                        LinearGradient(
                            gradient: Gradient(stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .black, location: 0.1),
                                .init(color: .black, location: 0.9),
                                .init(color: .clear, location: 1)
                            ]),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                }
                .coordinateSpace(name: "scroll")
            }
        }
        .padding(.top, -10) // aggiornato: padding top ridotto per spostare i filtri un po' più in alto
        .padding(.bottom, 50)
        .frame(height: 220) // aggiornato: ridotta l'altezza per spostare la barra slider più in alto
    }
}
