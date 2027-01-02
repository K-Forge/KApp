import SwiftUI

/// Mapa's search at the foot of the screen: a round magnifying glass until it is touched, and then the field with
/// its shortcuts over it. Closing it brings the glass back.
struct CampusSearchField: View {
    @Bindable var model: MapModel
    var onFocus: (Bool) -> Void = { _ in }
    @FocusState private var focused: Bool
    /// Touched, or asked for from elsewhere. A search under way keeps the field open by itself.
    @State private var open = false
    /// The field is to take the keyboard as soon as it is on screen.
    @State private var wantsFocus = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let glassSide: CGFloat = 64

    var body: some View {
        let search = model.search
        let expanded = open || search.state != .idle || !search.query.isEmpty || search.type != nil
        ZStack {
            if expanded {
                field(search)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.2, anchor: .bottom).combined(with: .opacity))
            } else {
                glass
                    .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.25), value: expanded)
        .padding(.horizontal, KMetrics.screenPadding)
        .padding(.vertical, 8)
        .task { await search.loadShortcuts() }
        .onChange(of: search.focusRequests) { if search.takeFocusRequest() { ask() } }
        .task {
            // A beat for the tab to be on screen: a field that is not there yet cannot take the keyboard.
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled, search.takeFocusRequest() { ask() }
        }
        .onChange(of: search.closeRequests) { close() }
        .onChange(of: focused) { _, now in
            onFocus(now)
            // The keyboard put away with nothing looked for: back to the glass.
            if !now, search.state == .idle, search.query.isEmpty, search.type == nil { open = false }
        }
    }

    private func ask() {
        open = true
        wantsFocus = true
    }

    private func close() {
        focused = false
        wantsFocus = false
        open = false
    }

    private var glass: some View {
        Button(action: ask) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: Self.glassSide, height: Self.glassSide)
                .background(KColor.actionFill, in: Circle())
                .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Buscar un salón, un lugar o un servicio")
    }

    private func field(_ search: CampusSearchModel) -> some View {
        // The field sits at the foot of the screen, so what it offers goes above it.
        VStack(spacing: 8) {
            if !search.shortcuts.isEmpty, focused || search.state != .idle {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(search.shortcuts) { shortcut in
                            let on = search.type == shortcut.typeCode
                            Button { focused = false; search.toggle(shortcut.typeCode) } label: {
                                Label(shortcut.name, systemImage: shortcut.symbol)
                                    .font(KType.body)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 44)
                                    .foregroundStyle(on ? Color.white : KColor.text)
                                    .background(on ? KColor.actionFill : KColor.surface, in: Capsule())
                            }
                            .buttonStyle(PressStyle())
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(KColor.textSoft).accessibilityHidden(true)
                TextField("Buscar un salón, un lugar o un servicio", text: Binding(get: { search.query }, set: { search.onQuery($0) }))
                    .font(KType.body)
                    .focused($focused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .frame(minHeight: 44)
                if !search.query.isEmpty || search.type != nil {
                    Button { search.clear() } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(KColor.textSoft).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Borrar la búsqueda")
                }
                Button { search.clear(); close() } label: {
                    Image(systemName: "chevron.down").font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(KColor.textSoft).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Cerrar la búsqueda")
            }
            .padding(.leading, 14)
            .background(KColor.surface, in: RoundedRectangle(cornerRadius: KMetrics.rowRadius, style: .continuous))
        }
        .task(id: wantsFocus) {
            guard wantsFocus else { return }
            // The field has to be on screen before it can take the keyboard.
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            focused = true
            wantsFocus = false
        }
    }
}

/// What the search found, under its field: the answer, or what is missing from it, said as it is.
struct CampusSearchResults: View {
    @Bindable var model: MapModel
    var bottomInset: CGFloat = 0

    var body: some View {
        let search = model.search
        switch search.state {
        case .idle:
            EmptyView()
        case .tooShort:
            message("Escribe al menos 2 letras o números para buscar.")
        case .loading:
            ProgressView("Buscando…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case .empty:
            message("No encontramos nada con eso. La búsqueda entiende palabras completas: prueba con la palabra o el número completo.")
        case .offline:
            scroll { FailureCard(error: .offline) { search.retry() } }
        case .failed:
            scroll { FailureCard(error: .server(status: 500)) { search.retry() } }
        case .results(let items, let total, let hasMore, _, let loadingMore, let moreFailed):
            List {
                SwiftUI.Section {
                    ForEach(items) { item in
                        Button { search.close(); Task { await model.open(item) } } label: { ResultRow(result: item) }
                            .buttonStyle(PressStyle())
                            .onAppear { if item.id == items.last?.id, hasMore { search.loadMore() } }
                    }
                    if loadingMore { ProgressView().frame(maxWidth: .infinity) }
                    if moreFailed {
                        Button("No pudimos traer más. Reintentar") { search.loadMore() }.frame(minHeight: 44)
                    }
                } header: {
                    Text(Self.count(shown: items.count, of: total)).font(KType.meta)
                }
                Color.clear.frame(height: bottomInset).listRowBackground(Color.clear).accessibilityHidden(true)
            }
            .listStyle(.insetGrouped)
        }
    }

    /// "Mostrando 20 de 143": how many of the matches are on the list, as Android says it.
    static func count(shown: Int, of total: Int) -> String { "Mostrando \(shown) de \(total)" }

    private func message(_ text: String) -> some View {
        scroll { Text(text).font(KType.body).foregroundStyle(KColor.textSoft).frame(maxWidth: .infinity, alignment: .leading) }
    }

    private func scroll<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView { content().padding(.horizontal, KMetrics.screenPadding).padding(.top, 8) }
    }
}

private struct ResultRow: View {
    let result: SearchResult

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(result.title).font(KType.rowTitle)
            if let detail { Text(detail).font(KType.body) }
            Text("\(result.buildingName) · \(result.floorName)").font(KType.body).foregroundStyle(.secondary)
            if !result.placed {
                Text("Todavía no está dibujado en el plano").font(KType.meta).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// The name and the type, each only when it adds something to the title.
    private var detail: String? {
        let parts = [result.doorCode != nil ? result.name : nil, result.typeName].compactMap { $0 }
            .filter { $0.compare(result.title, options: [.caseInsensitive, .diacriticInsensitive]) != .orderedSame }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
