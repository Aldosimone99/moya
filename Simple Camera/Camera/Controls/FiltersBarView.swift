import SwiftUI

/// La barra dei filtri della fotocamera: le pellicole base, poi le cartelle. Un secondo tocco sul
/// filtro attivo lo toglie.
struct FiltersBarView: View {
    let onSelect: (String?) -> Void
    let onClose: () -> Void

    /// La cartella aperta; `.base` è la prima pagina.
    @State private var category = FilterCategory.base
    @State private var selectedID: String?

    private enum Item: Identifiable {
        case none, back
        case filter(FilterInfo)
        case folder(FilterCategory)

        var id: String {
            switch self {
            case .none: return "none"
            case .back: return "back"
            case .filter(let info): return info.id
            case .folder(let category): return "folder-\(category.id)"
            }
        }
    }

    private var items: [Item] {
        let filters = FilterCatalog.filters(in: category).map(Item.filter)
        return category == .base ? [.none] + filters + FilterCategory.folders.map(Item.folder) : [.back] + filters
    }

    private var selected: FilterInfo? { FilterCatalog.info(for: selectedID) }

    var body: some View {
        VStack(spacing: 6) {
            header
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(items) { item in
                            card(for: item)
                                .onTapGesture { tapped(item) }
                                .accessibilityAddTraits(isSelected(item) ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 10)
                }
                .onChange(of: category) { _ in scroll(proxy) }
                .onChange(of: selectedID) { _ in scroll(proxy) }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.black.opacity(0.28))
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.ultraThinMaterial))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Color.white.opacity(0.12), lineWidth: 1))
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    /// Il filtro attivo (o "Filtri") e la chiusura.
    private var header: some View {
        HStack(spacing: 12) {
            Text(selected?.displayName ?? "Filtri".loc)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(selected == nil ? .white.opacity(0.7) : CameraFilterThumbnailCardView.selectionColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white.opacity(0.12)))
                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
            }
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityLabel("Chiudi".loc)
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
    }

    private func card(for item: Item) -> CameraFilterThumbnailCardView {
        switch item {
        case .none:
            return .init(caption: "Normale".loc, content: .symbol("arrow.uturn.backward"), isSelected: isSelected(item))
        case .back:
            return .init(caption: "Indietro".loc, content: .symbol("chevron.left"), isSelected: false)
        case .filter(let info):
            return .init(caption: info.displayName, content: .image(info.thumbnailAsset, isFolder: false), isSelected: isSelected(item))
        case .folder(let category):
            return .init(caption: category.title, content: .image(category.folderThumbnail, isFolder: true), isSelected: isSelected(item))
        }
    }

    private func isSelected(_ item: Item) -> Bool {
        switch item {
        case .none: return selectedID == nil
        case .back: return false
        case .filter(let info): return info.id == selectedID
        case .folder(let category): return selected?.category == category
        }
    }

    private func tapped(_ item: Item) {
        switch item {
        case .back: category = .base
        case .folder(let folder): category = folder
        case .none: select(nil)
        case .filter(let info): select(info.id == selectedID ? nil : info.id)
        }
    }

    private func select(_ id: String?) {
        selectedID = id
        onSelect(id)
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        guard let target = items.first(where: { isSelected($0) }) ?? items.first else { return }
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.26)) { proxy.scrollTo(target.id, anchor: .center) }
        }
    }
}

private struct CameraFilterThumbnailCardView: View {
    enum Content {
        case symbol(String)
        case image(String, isFolder: Bool)
    }

    let caption: String
    let content: Content
    let isSelected: Bool

    private var isUtilityButton: Bool {
        if case .symbol = content { return true }
        return false
    }

    private var isFolder: Bool {
        if case .image(_, let isFolder) = content { return isFolder }
        return false
    }

    static let selectionColor = Color(red: 0.95, green: 0.78, blue: 0.28)
    private var selectionColor: Color { Self.selectionColor }

    private var analogHighlightColor: Color {
        Color(red: 0.82, green: 0.61, blue: 0.33)
    }

    private var cardSize: CGSize {
        CGSize(width: 84, height: 68)
    }

    private var cardOffset: CGFloat {
        isSelected && !isUtilityButton ? -5 : 0
    }

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                switch content {
                case .symbol(let name): utilityButtonView(symbol: name)
                case .image(let name, _): mediaCardView(thumbnailName: name)
                }
            }

            Text(caption)
                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                .foregroundColor(isSelected && !isUtilityButton ? selectionColor : .white.opacity(0.78))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(width: cardSize.width)
        }
        .frame(width: cardSize.width)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption)
    }

    private func mediaCardView(thumbnailName: String) -> some View {
        ZStack {
            Image(thumbnailName)
                .resizable()
                .aspectRatio(1.2, contentMode: .fill)
                .frame(width: cardSize.width, height: cardSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(isSelected ? 0.06 : 0.015),
                                    Color.clear,
                                    Color.black.opacity(isSelected ? 0.12 : 0.08)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(cardBorderColor, lineWidth: isSelected ? 1.8 : 1.0)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(
                            isSelected ? analogHighlightColor.opacity(0.45) : Color.clear,
                            lineWidth: 0.8
                        )
                        .padding(1.3)
                )
                .shadow(
                    color: isSelected ? Color(red: 0.65, green: 0.49, blue: 0.22).opacity(0.22) : .black.opacity(0.16),
                    radius: isSelected ? 14 : 5,
                    x: 0,
                    y: isSelected ? 7 : 2
                )
                .scaleEffect(isSelected ? 1.025 : 1.0)
                .offset(y: cardOffset)
                .animation(.spring(response: 0.25, dampingFraction: 0.78), value: isSelected)

            if isFolder {
                VStack {
                    HStack {
                        Text("PACK")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundColor(Color(red: 0.98, green: 0.92, blue: 0.78))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [
                                                Color(red: 0.23, green: 0.18, blue: 0.11).opacity(0.92),
                                                Color.black.opacity(0.62)
                                            ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            )
                            .overlay(
                                Capsule()
                                    .stroke(Color.white.opacity(0.08), lineWidth: 0.8)
                            )
                        Spacer()
                    }
                    Spacer()
                }
                .padding(8)
                .frame(width: cardSize.width, height: cardSize.height)
                .offset(y: cardOffset)
                .animation(.spring(response: 0.25, dampingFraction: 0.78), value: isSelected)
            }
        }
    }

    private var cardBorderColor: Color {
        if isSelected {
            return selectionColor
        }

        if isFolder {
            return Color(red: 0.74, green: 0.66, blue: 0.54).opacity(0.24)
        }

        return Color(red: 0.72, green: 0.67, blue: 0.58).opacity(0.14)
    }

    private func utilityButtonView(symbol: String) -> some View {
        Circle()
            .fill(
                LinearGradient(
                    colors: [
                        Color(red: 0.24, green: 0.21, blue: 0.18).opacity(isSelected ? 0.98 : 0.88),
                        Color(red: 0.12, green: 0.12, blue: 0.13).opacity(0.92)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 56, height: 56)
            .frame(height: cardSize.height)
            .overlay(
                Circle()
                    .stroke(
                        isSelected ? selectionColor.opacity(0.7) : Color(red: 0.76, green: 0.72, blue: 0.66).opacity(0.24),
                        lineWidth: 1.2
                    )
            )
            .overlay(
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
            )
            .shadow(color: .black.opacity(0.18), radius: 6, x: 0, y: 3)
            .offset(y: 2)
    }
}
