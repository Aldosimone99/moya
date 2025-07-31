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

// MARK: - FiltersBarView
struct CameraFiltersBarView: View {
    @Binding var selectedFilterIndex: Int
    let filters: [Filter]

    var body: some View {
        buildFiltersScrollView()
    }

    func buildFiltersScrollView() -> some View {
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: UIDevice.isMaxDevice ? 10 : 4) {
                ForEach(filters.indices, id: \.self) { index in
                    let filter = filters[index]
                    VStack {
                        Image(filter.thumbnailName)
                            .resizable()
                            .scaledToFill()
                            .frame(width: UIDevice.isMaxDevice ? 95 : 70, height: UIDevice.isMaxDevice ? 75 : 50)
                            .clipped()
                            .cornerRadius(8)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(selectedFilterIndex == index ? Color.yellow : Color.clear, lineWidth: 2)
                            )
                        Text(filter.name)
                            .font(.caption)
                            .foregroundColor(selectedFilterIndex == index ? .yellow : .white)
                        Rectangle()
                            .fill(Color.yellow)
                            .frame(height: 2)
                            .opacity(selectedFilterIndex == index ? 1 : 0)
                            .padding(.top, UIDevice.isMaxDevice ? 10 : 6)
                    }
                    .frame(width: UIDevice.isMaxDevice ? 105 : 75, height: UIDevice.isMaxDevice ? 120 : 75)
                    .onTapGesture {
                        selectedFilterIndex = index
                    }
                }
            }
            .padding(.horizontal, UIDevice.isMaxDevice ? 12 : 6)
        }
        .background(Color.black)
    }
}

// Dummy Filter struct for context
struct Filter {
    let name: String
    let thumbnailName: String
}
