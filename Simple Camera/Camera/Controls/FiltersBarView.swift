import SwiftUI

/// La barra dei filtri della fotocamera: una striscia di pellicola sopra l'otturatore.
///
/// Ogni fotogramma è l'inquadratura di adesso con quel filtro. Le famiglie sono linguette, senza
/// cartelle da aprire e chiudere; ogni striscia comincia dal fotogramma senza filtro. Un secondo
/// tocco sul filtro attivo lo toglie.
struct FiltersBarView: View {
    static let frameSize = CGSize(width: 64, height: 76)
    static let height: CGFloat = 164

    @ObservedObject var thumbnails: CameraFilterThumbnails
    let onSelect: (String?) -> Void

    @State private var category = FilterCategory.base
    @State private var selectedID: String?

    private static let noneID = "none"
    private static let accent = Color(MOYAColors.cameraAccent)
    /// Le scritte sul bordo della pellicola.
    private static let edgePrint = Color(red: 0.93, green: 0.72, blue: 0.47)
    private static let filmBase = Color(red: 0.07, green: 0.06, blue: 0.055)

    private var filters: [FilterInfo] { FilterCatalog.filters(in: category) }

    var body: some View {
        VStack(spacing: 0) {
            tabs
            strip
        }
        .frame(height: Self.height)
        .background(Self.filmBase.opacity(0.78).background(.ultraThinMaterial))
    }

    // MARK: Famiglie

    private var tabs: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 22) {
                    ForEach([FilterCategory.base] + FilterCategory.folders) { item in tab(item).id(item) }
                }
                .padding(.horizontal, 20)
            }
            .onChange(of: category) { item in withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(item, anchor: .center) } }
        }
        .frame(height: 44)
    }

    private func tab(_ item: FilterCategory) -> some View {
        let isOpen = item == category
        return Button {
            guard !isOpen else { return }
            UISelectionFeedbackGenerator().selectionChanged()
            category = item
        } label: {
            HStack(spacing: 5) {
                Text(item.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white.opacity(isOpen ? 1 : 0.62))
                // Dove sta il filtro attivo, anche mentre se ne guarda un'altra
                if FilterCatalog.info(for: selectedID)?.category == item {
                    Circle().fill(Self.accent).frame(width: 5, height: 5)
                }
            }
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }

    // MARK: Striscia

    private var strip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 6) {
                    frame(id: nil, caption: "Normale".loc, name: "Normale".loc, image: thumbnails.original).id(Self.noneID)
                    ForEach(filters) { info in
                        frame(id: info.id, caption: caption(info), name: info.displayName,
                              image: thumbnails.images[info.id])
                            .id(info.id)
                            .onAppear { thumbnails.appeared(info.id) }
                            .onDisappear { thumbnails.disappeared(info.id) }
                    }
                }
                .padding(.horizontal, 16)
                .background(alignment: .top) { FilmPerforations().padding(.top, 2) }
            }
            .onChange(of: category) { _ in
                proxy.scrollTo(filters.contains { $0.id == selectedID } ? selectedID ?? Self.noneID : Self.noneID, anchor: .center)
            }
            .onChange(of: selectedID) { id in
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(id ?? Self.noneID, anchor: .center) }
            }
        }
        .frame(height: Self.height - 44)
    }

    /// Nella linguetta "Cinematic" basta il numero, come sui fotogrammi di un rullino.
    private func caption(_ info: FilterInfo) -> String {
        let prefix = info.category.title + " "
        return info.displayName.hasPrefix(prefix) ? String(info.displayName.dropFirst(prefix.count)) : info.displayName
    }

    private func frame(id: String?, caption: String, name: String, image: UIImage?) -> some View {
        let isSelected = id == selectedID
        return Button { select(isSelected ? nil : id) } label: {
            VStack(spacing: 5) {
                ZStack {
                    Color.white.opacity(0.08)
                    if let image { Image(uiImage: image).resizable().scaledToFill() }
                }
                .frame(width: Self.frameSize.width, height: Self.frameSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(isSelected ? Self.accent : .clear, lineWidth: 2.5)
                        .padding(-2.5)
                )
                Text(caption)
                    .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                    .foregroundColor(isSelected ? Self.accent : Self.edgePrint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(width: Self.frameSize.width, height: 16)
            }
            .padding(.top, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func select(_ id: String?) {
        guard id != selectedID else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        selectedID = id
        onSelect(id)
    }
}

/// I fori di trascinamento lungo il bordo della pellicola; scorrono con i fotogrammi.
private struct FilmPerforations: View {
    var body: some View {
        Canvas { context, size in
            for x in stride(from: CGFloat(4), to: size.width, by: 14) {
                let hole = CGRect(x: x, y: 0, width: 8, height: 5.5)
                context.fill(Path(roundedRect: hole, cornerRadius: 1.5), with: .color(.white.opacity(0.2)))
            }
        }
        .frame(height: 5.5)
        .accessibilityHidden(true)
    }
}
