import UIKit
import SwiftUI

// Helper per rilevare se il dispositivo è un iPhone Max (es: 14 Pro Max, 15 Pro Max, ecc.)
extension UIDevice {
    static var isMaxDevice: Bool {
        let maxModels = ["iPhone14,3", "iPhone14,4", "iPhone15,2", "iPhone15,3", "iPhone16,2", "iPhone16,3"]
        let model = UIDevice.current.modelIdentifier
        return maxModels.contains(where: { model.contains($0) })
    }
    // Recupera l'identificatore del modello (es: iPhone15,3)
    var modelIdentifier: String {
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafePointer(to: &systemInfo.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(validatingUTF8: $0) ?? ""
            }
        }
    }
}

// MARK: - CameraFiltersBarView
struct CameraFiltersBarView: View {
    @Binding var selectedFilterIndex: Int
    let filters: [Filter]
    let onFilterSelected: ((Int) -> Void)?
    
    @State private var currentView: ViewMode = .normal
    
    enum ViewMode {
        case normal      // Mostra filtri normali + cartelle
        case film        // Mostra solo filtri Film
    }
    
    // Struttura per rappresentare gli elementi della barra (filtri + cartelle)
    struct BarItem {
        let id: String
        let displayName: String
        let thumbnailName: String
        let filterIndex: Int?  // nil per le cartelle
        let isFolder: Bool
        let folderType: ViewMode?
    }
    
    // Lista completa dei filtri film disponibili
    private let filmFilters = [
        "Film 1", "Film 2", "Film 3", "Film 4", "Film 5",
        "Film 6", "Film 7", "Film 8", "Film 9", "Film 10"
    ]
    
    private let filmThumbnails = [
        "film1", "film2", "film3", "film4", "film5",
        "film6", "film7", "film8", "film9", "film10"
    ]

    var body: some View {
        buildFiltersScrollView()
    }
    
    // Ottiene gli elementi da mostrare nella barra in base al view mode
    private func getBarItems() -> [BarItem] {
        switch currentView {
        case .normal:
            // Filtri normali + cartella Film
            var items: [BarItem] = []
            
            // Aggiungi i filtri normali della camera
            for (index, filter) in filters.enumerated() {
                items.append(BarItem(
                    id: filter.name,
                    displayName: filter.name,
                    thumbnailName: filter.thumbnailName,
                    filterIndex: index,
                    isFolder: false,
                    folderType: nil
                ))
            }
            
            // Aggiungi la cartella Film
            items.append(BarItem(
                id: "filmFolder",
                displayName: "Film",
                thumbnailName: "film",
                filterIndex: nil,
                isFolder: true,
                folderType: .film
            ))
            
            return items
            
        case .film:
            // Bottone "Indietro" + filtri Film
            var items: [BarItem] = []
            
            // Bottone Indietro
            items.append(BarItem(
                id: "backButton",
                displayName: "Indietro",
                thumbnailName: "arrow.left.circle.fill",
                filterIndex: nil,
                isFolder: true,
                folderType: .normal
            ))
            
            // Filtri Film
            for (index, filmFilter) in filmFilters.enumerated() {
                items.append(BarItem(
                    id: filmFilter,
                    displayName: filmFilter,
                    thumbnailName: filmThumbnails[index],
                    filterIndex: filters.count + index, // Indice che continua dopo i filtri normali
                    isFolder: false,
                    folderType: nil
                ))
            }
            
            return items
        }
    }

    func buildFiltersScrollView() -> some View {
        let barItems = getBarItems()
        
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: UIDevice.isMaxDevice ? 10 : 4) {
                ForEach(barItems.indices, id: \.self) { index in
                    let item = barItems[index]
                    VStack {
                        if item.isFolder && item.id == "backButton" {
                            // Bottone Indietro speciale
                            Image(systemName: "arrow.left.circle.fill")
                                .font(.system(size: UIDevice.isMaxDevice ? 45 : 30))
                                .foregroundColor(.white)
                                .frame(width: UIDevice.isMaxDevice ? 95 : 70, height: UIDevice.isMaxDevice ? 75 : 50)
                        } else {
                            // Filtro normale o cartella
                            Image(item.thumbnailName)
                                .resizable()
                                .scaledToFill()
                                .frame(width: UIDevice.isMaxDevice ? 95 : 70, height: UIDevice.isMaxDevice ? 75 : 50)
                                .clipped()
                                .cornerRadius(8)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(
                                            (!item.isFolder && item.filterIndex == selectedFilterIndex) ? Color.yellow : Color.clear,
                                            lineWidth: 2
                                        )
                                )
                        }
                        
                        Text(item.displayName)
                            .font(.caption)
                            .foregroundColor(
                                (!item.isFolder && item.filterIndex == selectedFilterIndex) ? .yellow : .white
                            )
                        
                        Rectangle()
                            .fill(Color.yellow)
                            .frame(height: 2)
                            .opacity((!item.isFolder && item.filterIndex == selectedFilterIndex) ? 1 : 0)
                            .padding(.top, UIDevice.isMaxDevice ? 10 : 6)
                    }
                    .frame(width: UIDevice.isMaxDevice ? 105 : 75, height: UIDevice.isMaxDevice ? 120 : 75)
                    .onTapGesture {
                        if item.isFolder {
                            // Gestione cartelle e bottone indietro
                            if let folderType = item.folderType {
                                withAnimation(.easeInOut(duration: 0.3)) {
                                    currentView = folderType
                                }
                            }
                        } else {
                            // Selezione filtro
                            if let filterIndex = item.filterIndex {
                                selectedFilterIndex = filterIndex
                                onFilterSelected?(filterIndex)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, UIDevice.isMaxDevice ? 12 : 6)
        }
        .background(Color.black)
    }
}

// Filter struct for context
struct Filter {
    let name: String
    let thumbnailName: String
}
