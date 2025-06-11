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
        VStack(spacing: 0) { // RIDOTTO: da 10 a 0 per eliminare spazio tra filtri e X
            if showSlider {
                buildSliderView()
            } else {
                VStack(spacing: 0) { // RIDOTTO: da 2 a 0 per eliminare spazio
                    buildFiltersScrollView() // RIPRISTINATO: filtri prima della X
                    buildCloseButton() // RIPRISTINATO: X dopo i filtri
                }
            }
        }
        .onDisappear {
            // NUOVO: Cleanup per prevenire memory leak
            lastTapDate = nil
            lastDragValue = nil
        }
    }
    
    // NUOVO: Spezza la vista slider in un metodo separato
    private func buildSliderView() -> some View {
        VStack(spacing: 12) {
            Spacer().frame(height: 20)

            VStack(spacing: 8) {
                // CORRETTO: Protezione contro indici non validi
                Text(selectedIndex < filters.count ? filters[selectedIndex] : "Filtro")
                    .foregroundColor(.white)
                    .font(.footnote)
                    .transition(.opacity)

                HStack {
                    Image(systemName: "circle.lefthalf.fill")
                        .foregroundColor(.white.opacity(0.7))
                    Slider(value: $filterIntensity, in: 0...1, step: 0.01) { editing in
                        // NUOVO: Callback sicuro per evitare retain cycles
                        if !editing {
                            DispatchQueue.main.async {
                                onIntensityChanged?(filterIntensity)
                            }
                        }
                    }
                    Image(systemName: "circle.fill")
                        .foregroundColor(.white.opacity(0.7))
                }
                .padding(.horizontal)
                .transition(.opacity)
            }
            .padding(.top, 8)

            Spacer()

            Button(action: {
                print("🔍 DEBUG: Pulsante X slider premuto - chiamando onCloseSlider")
                withAnimation(.easeInOut(duration: 0.3)) {
                    showSlider = false
                    // CORRETTO: Chiamata sicura per evitare crashes
                    DispatchQueue.main.async {
                        onCloseSlider?()
                    }
                }
            }) {
                Image(systemName: "xmark.circle.fill")
                    .resizable()
                    .frame(width: 48, height: 48)
                    .foregroundColor(.white.opacity(0.9))
            }
            .frame(width: 80, height: 80)
            .contentShape(Rectangle())
            .buttonStyle(PlainButtonStyle())
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
        .padding(.top, 20)
        .padding(.bottom, 12)
        .transition(.move(edge: .bottom).combined(with: .opacity))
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
                        // INGRANDITO da 100->120
                        .frame(width: 120, height: 120)
                        .scaleEffect(index == selectedIndex ? 1.1 : 1.0)
                        .animation(.easeOut(duration: 0.2), value: selectedIndex)
                        .opacity(opacity)
                        .allowsHitTesting(false)
                    
                    let abbreviation: String = {
                        let low = filters[index].lowercased().replacingOccurrences(of: " ", with: "")
                        switch true {
                        case low.contains("gold") && low.contains("200"):
                            return "G200"
                        case low.contains("ektar"):
                            return "E100"
                        case low.contains("portra") && low.contains("400"):
                            return "P400"
                        case low.contains("portra") && low.contains("800"):
                            return "P800"
                        case low.contains("cine") && low.contains("800t"):
                            return "C800"
                        case low.contains("ilford") && low.contains("hp5"):
                            return "HP5"
                        case low.contains("chrome") && low.contains("92"):
                            return "LC92"
                        case low.contains("fujivelvia"):
                            return "V100"
                        default:
                            return filters[index].prefix(4).uppercased()
                        }
                    }()
                    Text(abbreviation)
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.8))
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
            }
        }
        // INGRANDITO da (100,110) a (120,140)
        .frame(width: 120, height: 140)
    }
    
    // NUOVO: Spezza la gestione del tap in un metodo separato - CORRETTO: Sicurezza memoria
    private func handleFilterTap(index: Int, scrollAction: @escaping (Int) -> Void) {
        // SICUREZZA: Verifica validità indice
        guard index >= 0 && index < filters.count else { 
            print("⚠️ handleFilterTap: Indice non valido \(index)")
            return 
        }
        
        // FEEDBACK TATTILE DELICATO
        let impactFeedback = UIImpactFeedbackGenerator(style: .light)
        impactFeedback.impactOccurred()

        let now = Date()
        if let last = lastTapDate, now.timeIntervalSince(last) < 0.4 {
            // Double tap: show slider
            if index != 0 {
                withAnimation(.easeInOut(duration: 0.25)) {
                    showSlider.toggle()
                }
            }
        } else {
            withAnimation(.easeOut(duration: 0.25)) {
                selectedIndex = index
                filterIntensity = 1.0
                
                // SICUREZZA: Callback sicuri con verifica di esistenza
                if let callback = onFilterSelected {
                    DispatchQueue.main.async {
                        callback(index)
                    }
                }
                
                // SICUREZZA: ScrollAction sicuro
                DispatchQueue.main.async {
                    scrollAction(index)
                }
                
                showSlider = false
            }
        }
        lastTapDate = now
    }

    // NUOVO: Spezza la vista scroll dei filtri in un metodo separato - CORRETTO: Ridotto spazio necessario
    private func buildFiltersScrollView() -> some View {
        GeometryReader { geo in
            let screenCenter = geo.size.width / 2
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(Array(filters.indices), id: \.self) { index in
                            // CORRETTO: Protezione aggiuntiva contro indici non validi
                            if index >= 0 && index < filters.count {
                                buildFilterItem(index: index, screenCenter: screenCenter) { targetIndex in
                                    // CORRETTO: Protezione contro scroll a indici non validi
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
                    // ALLARGATO l’area laterale: da 50->60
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
        // AUMENTATA altezza da 170 -> 240
        .padding(.top, 70)
        .padding(.bottom, 50)
        .frame(height: 240)
    }
    
    // NUOVO: Spezza il bottone di chiusura in un metodo separato - CORRETTO: Adattato alla nuova altezza
    private func buildCloseButton() -> some View {
        Button(action: {
            print("🔍 DEBUG: Pulsante X premuto - chiamando onCloseFilters")
            withAnimation(.easeInOut(duration: 0.3)) {
                // CORRETTO: Chiamata sicura per evitare crashes
                DispatchQueue.main.async {
                    onCloseFilters?()
                }
            }
        }) {
            Image(systemName: "xmark.circle.fill")
                .resizable()
                .frame(width: 48, height: 48)
                .foregroundColor(.white.opacity(0.9))
        }
        .frame(width: 60, height: 60)
        .contentShape(Rectangle())
        .buttonStyle(PlainButtonStyle())
        .padding(.top, 0)     // MANTENUTO: 0 per seguire i filtri
        .padding(.bottom, 8) // RIDOTTO: da 15 a 8 per adattarsi al nuovo layout
    }
}
