import SwiftUI

/// Barra filtri dell'editor foto e video.
///
/// Prima pagina: "Normale", le pellicole base e le cartelle (PACK); in una cartella: "Indietro"
/// e i suoi filtri. Tutto viene dal catalogo tipizzato (`FilterCatalog`) e si identifica con
/// l'id del filtro, non con l'indice (F3/F4). Le card mostrano la foto col filtro e il nome
/// (F2, FC7). Un secondo tocco sul filtro selezionato apre lo slider dell'intensità (F1, F5),
/// se chi usa la barra lo supporta.
struct PhotoEditFiltersBarView: View {
    @Binding var selectedID: String?
    /// `nil`: niente slider dell'intensità (editor video)
    var intensity: Binding<CGFloat>?
    @ObservedObject var thumbnails: FilterThumbnailRenderer
    let onFilterSelected: (String?) -> Void
    /// Intensità cambiata; `true` quando il dito si stacca dallo slider
    var onIntensityChanged: ((CGFloat, Bool) -> Void)?

    @State private var openFolder: FilterCategory?
    @State private var isAdjustingIntensity = false

    enum BarItem: Identifiable {
        case none
        case back
        case folder(FilterCategory)
        case filter(FilterInfo)

        var id: String {
            switch self {
            case .none: return "none"
            case .back: return "back"
            case .folder(let category): return "folder." + category.rawValue
            case .filter(let info): return info.id
            }
        }
    }

    private var items: [BarItem] {
        if let openFolder {
            return [.back] + FilterCatalog.filters(in: openFolder).map(BarItem.filter)
        }
        return [.none] + FilterCatalog.filters(in: .base).map(BarItem.filter)
            + FilterCategory.folders.map(BarItem.folder)
    }

    private var selectedInfo: FilterInfo? { FilterCatalog.info(for: selectedID) }

    private func isSelected(_ item: BarItem) -> Bool {
        switch item {
        case .none: return selectedID == nil
        case .back: return false
        case .folder(let category): return selectedInfo?.category == category
        case .filter(let info): return info.id == selectedID
        }
    }

    /// Elemento da tenere in vista: il filtro selezionato, o la sua cartella
    private var focusedItemID: String? {
        let list = items
        if let selected = list.first(where: { if case .filter = $0 { return isSelected($0) }; return false }) {
            return selected.id
        }
        if let folder = list.first(where: { if case .folder = $0 { return isSelected($0) }; return false }) {
            return folder.id
        }
        return list.first?.id
    }

    var body: some View {
        Group {
            if isAdjustingIntensity, let intensity, let info = selectedInfo {
                intensityPanel(intensity, info: info)
                    .transition(.opacity)
            } else {
                filtersScroll
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isAdjustingIntensity)
        .onChange(of: selectedID) { _ in isAdjustingIntensity = false }
        .background(
            LinearGradient(colors: [.clear, Color.black.opacity(0.08), .clear], startPoint: .top, endPoint: .bottom)
        )
    }

    // MARK: - Filtri

    private var filtersScroll: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(items) { item in
                        card(for: item)
                            .id(item.id)
                            .onTapGesture { tapped(item) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 2)
            }
            .padding(.vertical, 6)
            .onAppear { scroll(proxy) }
            .onChange(of: selectedID) { _ in scroll(proxy) }
            .onChange(of: openFolder) { _ in scroll(proxy) }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard let target = focusedItemID else { return }
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.26)) {
                proxy.scrollTo(target, anchor: target == "back" ? .leading : .center)
            }
        }
    }

    @ViewBuilder
    private func card(for item: BarItem) -> some View {
        switch item {
        case .none:
            FilterThumbnailView(kind: .utility(systemImage: "arrow.uturn.backward", label: "Normale".loc),
                                isSelected: isSelected(item))
        case .back:
            FilterThumbnailView(kind: .utility(systemImage: "chevron.left", label: "Indietro".loc),
                                isSelected: false)
        case .folder(let category):
            FilterThumbnailView(kind: .folder(asset: category.folderThumbnail, label: category.title),
                                isSelected: isSelected(item))
        case .filter(let info):
            FilterThumbnailView(
                kind: .filter(info: info,
                              photo: thumbnails.images[info.id] ?? thumbnails.source,
                              canAdjust: intensity != nil),
                isSelected: isSelected(item)
            )
            .onAppear { thumbnails.request(info.id) }
            .onChange(of: thumbnails.source) { _ in thumbnails.request(info.id) }
        }
    }

    private func tapped(_ item: BarItem) {
        switch item {
        case .none:
            guard selectedID != nil else { return }
            selectedID = nil
            onFilterSelected(nil)
        case .back:
            openFolder = nil
        case .folder(let category):
            openFolder = category
        case .filter(let info):
            if info.id == selectedID {
                // Secondo tocco: intensità (prima tornava a "Normale", poco scopribile)
                if intensity != nil { isAdjustingIntensity = true }
            } else {
                selectedID = info.id
                onFilterSelected(info.id)
            }
        }
    }

    // MARK: - Intensità

    private func intensityPanel(_ intensity: Binding<CGFloat>, info: FilterInfo) -> some View {
        let value = Binding<Double>(
            get: { Double(intensity.wrappedValue) },
            set: { newValue in
                intensity.wrappedValue = CGFloat(newValue)
                onIntensityChanged?(CGFloat(newValue), false)
            }
        )
        return HStack(spacing: 16) {
            Button {
                isAdjustingIntensity = false
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(Color(red: 0.24, green: 0.21, blue: 0.18).opacity(0.92)))
                    .overlay(Circle().stroke(FilterThumbnailView.selectionColor.opacity(0.7), lineWidth: 1.2))
            }
            .accessibilityLabel(Text("Chiudi".loc))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(info.displayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Text("\(Int((intensity.wrappedValue * 100).rounded()))")
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                        .foregroundColor(FilterThumbnailView.selectionColor)
                }
                Slider(value: value, in: 0...1) { editing in
                    if !editing { onIntensityChanged?(intensity.wrappedValue, true) }
                }
                .tint(FilterThumbnailView.selectionColor)
                .accessibilityLabel(Text("Intensità".loc))
            }
        }
        .padding(.horizontal, 20)
        .frame(height: 120)
    }
}

// MARK: - Card

struct FilterThumbnailView: View {
    enum Kind {
        case utility(systemImage: String, label: String)
        case folder(asset: String, label: String)
        /// `photo`: miniatura dalla foto (col filtro, o senza finché non è pronta);
        /// `nil` = immagine statica dell'asset
        case filter(info: FilterInfo, photo: UIImage?, canAdjust: Bool)
    }

    let kind: Kind
    let isSelected: Bool

    static let selectionColor = Color(red: 0.95, green: 0.78, blue: 0.28)
    private let analogHighlightColor = Color(red: 0.82, green: 0.61, blue: 0.33)
    private let cardSize = CGSize(width: 90, height: 74)

    private var isUtility: Bool {
        if case .utility = kind { return true }
        return false
    }

    private var cardOffset: CGFloat { isSelected && !isUtility ? -5 : 0 }

    private var accessibilityName: String {
        switch kind {
        case .utility(_, let label), .folder(_, let label): return label
        case .filter(let info, _, _): return info.displayName
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            switch kind {
            case .utility(let systemImage, _):
                utilityButton(systemImage)
            case .folder(let asset, _):
                styledCard(Image(asset).resizable()) { packBadge }
            case .filter(let info, let photo, let canAdjust):
                if let photo {
                    styledCard(Image(uiImage: photo).resizable()) {
                        caption(info.displayName, showsAdjust: canAdjust && isSelected)
                    }
                } else {
                    styledCard(Image(info.thumbnailAsset).resizable()) { EmptyView() }
                }
            }

            Capsule()
                .fill(isSelected && !isUtility ? Self.selectionColor : Color.clear)
                .frame(width: isSelected ? 30 : 18, height: 3.5)
                .animation(.easeInOut(duration: 0.2), value: isSelected)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityName))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .frame(height: 108)
    }

    private func styledCard<Overlay: View>(_ image: Image, @ViewBuilder overlay: () -> Overlay) -> some View {
        ZStack {
            image
                .aspectRatio(contentMode: .fill)
                .frame(width: cardSize.width, height: cardSize.height)
                .clipped()
            overlay()
                .frame(width: cardSize.width, height: cardSize.height)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .fill(LinearGradient(
                    colors: [Color.white.opacity(isSelected ? 0.06 : 0.015), .clear,
                             Color.black.opacity(isSelected ? 0.12 : 0.08)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                .allowsHitTesting(false)
        )
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(cardBorderColor, lineWidth: isSelected ? 1.8 : 1.0))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isSelected ? analogHighlightColor.opacity(0.45) : Color.clear, lineWidth: 0.8)
                .padding(1.3)
        )
        .shadow(color: isSelected ? Color(red: 0.65, green: 0.49, blue: 0.22).opacity(0.22) : .black.opacity(0.16),
                radius: isSelected ? 14 : 5, x: 0, y: isSelected ? 7 : 2)
        .scaleEffect(isSelected ? 1.025 : 1.0)
        .offset(y: cardOffset)
        .animation(.spring(response: 0.25, dampingFraction: 0.78), value: isSelected)
    }

    /// Nome del filtro sulla miniatura (FC7) e, sul filtro selezionato, l'indicazione che un
    /// altro tocco apre l'intensità
    private func caption(_ text: String, showsAdjust: Bool) -> some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if showsAdjust {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .padding(5)
                        .background(Circle().fill(Color.black.opacity(0.45)))
                        .padding(5)
                }
            }
            Spacer(minLength: 0)
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 6)
                .padding(.bottom, 5)
                .padding(.top, 12)
                .frame(maxWidth: .infinity)
                .background(LinearGradient(colors: [.clear, Color.black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
        }
    }

    private var packBadge: some View {
        VStack {
            HStack {
                Text("PACK")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(Color(red: 0.98, green: 0.92, blue: 0.78))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(
                        Capsule().fill(LinearGradient(
                            colors: [Color(red: 0.23, green: 0.18, blue: 0.11).opacity(0.92), Color.black.opacity(0.62)],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
                    .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 0.8))
                Spacer()
            }
            Spacer()
        }
        .padding(8)
    }

    private var cardBorderColor: Color {
        if isSelected { return Self.selectionColor }
        if case .folder = kind { return Color(red: 0.74, green: 0.66, blue: 0.54).opacity(0.24) }
        return Color(red: 0.72, green: 0.67, blue: 0.58).opacity(0.14)
    }

    private func utilityButton(_ systemImage: String) -> some View {
        Circle()
            .fill(LinearGradient(
                colors: [Color(red: 0.24, green: 0.21, blue: 0.18).opacity(isSelected ? 0.98 : 0.88),
                         Color(red: 0.12, green: 0.12, blue: 0.13).opacity(0.92)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 50, height: 50)
            .overlay(Circle().stroke(isSelected ? Self.selectionColor.opacity(0.7)
                                     : Color(red: 0.76, green: 0.72, blue: 0.66).opacity(0.24), lineWidth: 1.2))
            .overlay(Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white))
            .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 3)
            .offset(y: 2)
    }
}
