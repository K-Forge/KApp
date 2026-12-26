import SwiftUI

/// Objetos perdidos, "Buscar" (#380): what is in storage, as the API lists it, with the category and
/// building filters read from the API and the map. Never a fixed name, never an empty list for a service
/// that did not answer. A member sees what it is, where and the day; the rest only Reception sees.
struct LostFoundView: View {
    let model: LostFoundModel
    let onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    enum Tab: String, CaseIterable { case search = "Buscar", claims = "Mis reclamos", handedIn = "Entregados" }
    @State private var tab: Tab
    /// The object being claimed, while its form is open.
    @State private var claiming: ClaimingItem?

    init(model: LostFoundModel, tab: Tab = .search, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
        _tab = State(initialValue: tab)
    }

    /// The hand-in form while it is open, with the model that owns its state.
    @State private var handingIn: HandingIn?

    private struct HandingIn: Identifiable {
        let model: HandInModel
        let id = UUID()
    }

    private struct ClaimingItem: Identifiable {
        let item: PublicItem
        let model: ClaimModel
        var id: String { item.id }
    }

    var body: some View {
        BandScreen(title: "Objetos perdidos", onRefresh: { await refresh() }, trailing: { closeButton }) {
            VStack(alignment: .leading, spacing: 14) {
                tabPicker.padding(.top, 44)
                switch tab {
                case .search:
                    Text("Aquí ves qué es, dónde y qué día. Lo demás solo lo ve Recepción: al reclamar, descríbelo con tus palabras.")
                        .font(KType.body)
                        .foregroundStyle(KColor.textSoft)
                    handInEntry
                    filters
                    content
                case .claims:
                    MyClaimsSection(model: model.claims)
                case .handedIn:
                    HandedInSection(model: model.handedIn)
                }
            }
        }
        .task { await model.start() }
        .sheet(item: $handingIn, onDismiss: { Task { await model.handedIn.load() } }) { open in
            HandInSheet(lost: model, model: open.model) { seeHandedIn in
                handingIn = nil
                if seeHandedIn { tab = .handedIn }
            }
        }
        .sheet(item: $claiming) { open in
            ClaimSheet(item: open.item, model: open.model) { seeMine in
                claiming = nil
                // A claim may have been sent, or may have arrived with a lost answer: read them again either way.
                Task { await model.claims.load() }
                if seeMine { tab = .claims }
            }
        }
    }

    /// Three segments do not fit at accessibility sizes: a menu there.
    @ViewBuilder
    private var tabPicker: some View {
        let picker = Picker("Ver", selection: $tab) {
            ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        if typeSize.isAccessibilitySize {
            picker.pickerStyle(.menu).tint(KColor.action).frame(minHeight: 44)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    private func refresh() async {
        switch tab {
        case .search: await model.load()
        case .claims: await model.claims.load()
        case .handedIn: await model.handedIn.load()
        }
    }

    /// "…o entrega lo que encontraste": the other way into lost and found, next to looking for what was lost.
    private var handInEntry: some View {
        Button { handingIn = HandingIn(model: model.handInModel()) } label: {
            HStack(spacing: 12) {
                Image(systemName: "hand.raised").font(.system(size: 18)).foregroundStyle(KColor.brandText)
                    .frame(width: 40, height: 40).background(KColor.brandText.opacity(0.12), in: Circle()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("¿Encontraste algo?").font(KType.rowTitle).foregroundStyle(KColor.text)
                    Text("Entrégalo a Recepción y regístralo aquí").font(KType.body).foregroundStyle(KColor.textSoft)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(KType.label).foregroundStyle(KColor.textSoft).accessibilityHidden(true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .kCard(elevated: false)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "chevron.down")
                .font(KType.rowTitle)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Volver")
    }

    // MARK: Filters

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Side by side to save height; stacked at accessibility sizes, where a name cut in half would not read.
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                FilterMenu(title: "Categoría", all: "Todas", value: model.categoryName, options: model.categories.names { $0.name }, codes: model.categories.codes { $0.code }) {
                    code in Task { await model.choose(category: code, building: model.filter.buildingCode) }
                }
                FilterMenu(title: "Edificio", all: "Todos", value: model.buildingName, options: model.buildings.names { $0.name }, codes: model.buildings.codes { $0.code }) {
                    code in Task { await model.choose(category: model.filter.categoryCode, building: code) }
                }
            }
            if model.categories == .failed || model.buildings == .failed {
                HStack {
                    Text("No pudimos leer las opciones.").font(KType.meta).foregroundStyle(KColor.textSoft)
                    Button("Reintentar") { Task { await model.loadOptions() } }.font(KType.meta).tint(KColor.action).frame(minHeight: 44)
                }
            }
        }
    }

    // MARK: States

    @ViewBuilder
    private var content: some View {
        switch model.listing {
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                Text("Leyendo lo que hay guardado…").font(KType.body).foregroundStyle(KColor.textSoft)
            }
            .frame(maxWidth: .infinity, minHeight: 120)
            .accessibilityElement(children: .combine)
        case .failed(let problem):
            failure(problem)
        case .loaded(let items, let next, let loadingMore, let moreProblem):
            if items.isEmpty {
                empty
            } else {
                VStack(spacing: 10) {
                    if model.staleProblem != nil {
                        InlineMessage(kind: .info, text: "No pudimos actualizar la lista. Esto es lo último que se leyó.")
                    }
                    ForEach(items) { item in ItemRow(item: item) { claiming = ClaimingItem(item: item, model: model.claimModel(for: item)) } }
                    if moreProblem != nil {
                        InlineMessage(kind: .error, text: "No pudimos leer más objetos. Lo que ves sigue ahí.")
                    }
                    if loadingMore {
                        HStack(spacing: 10) { ProgressView(); Text("Leyendo más objetos…").font(KType.body).foregroundStyle(KColor.textSoft) }
                            .frame(minHeight: 44)
                    } else if next != nil {
                        Button { Task { await model.loadMore() } } label: {
                            Text("Ver más").font(KType.rowTitle).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private var empty: some View {
        let filtered = model.filter != ItemFilter()
        return VStack(spacing: 10) {
            NoticeCard(
                systemImage: "tray",
                title: model.emptyTitle,
                message: filtered ? "Prueba con otro filtro." : "Cuando Recepción reciba algo, aparece aquí.",
                actionTitle: filtered ? "Quitar filtros" : nil,
                actionIsLink: true
            ) { Task { await model.clearFilters() } }
        }
    }

    private func failure(_ problem: LostFoundProblem) -> some View {
        let (icon, title, message): (String, String, String) = {
            switch problem {
            case .offline: ("wifi.slash", "Sin conexión", "No pudimos leer los objetos. Revisa tu conexión y vuelve a intentarlo.")
            case .unavailable: ("exclamationmark.triangle", "Objetos perdidos no está disponible", "Por ahora no podemos saber qué hay guardado. Eso no significa que no haya nada. Vuelve a intentarlo más tarde.")
            case .busy(let seconds): ("clock", "El servicio está ocupado", "Vuelve a intentarlo en \(LostFoundProblem.wait(seconds)).")
            case .forbidden: ("lock", "Tu cuenta no puede usar objetos perdidos", "Si crees que es un error, escribe a TI.")
            case .signedOut: ("person.crop.circle.badge.exclamationmark", "Tu sesión expiró", "Vuelve a ingresar.")
            default: ("exclamationmark.triangle", "No pudimos leerlo", "Algo falló de nuestro lado. Puedes intentarlo otra vez.")
            }
        }()
        return NoticeCard(
            systemImage: icon, tint: KColor.error, title: title, message: message,
            actionTitle: problem == .forbidden ? nil : "Reintentar"
        ) { Task { await model.load() } }
    }
}

private extension LostFoundModel.Options {
    func names(_ name: (Value) -> String) -> [String] { if case .loaded(let all) = self { all.map(name) } else { [] } }
    func codes(_ code: (Value) -> String) -> [String] { if case .loaded(let all) = self { all.map(code) } else { [] } }
}

/// A filter as a menu with "Todas" first. Its value is read aloud with its name ("Categoría: Llaves").
private struct FilterMenu: View {
    let title: String
    let all: String
    let value: String?
    let options: [String]
    let codes: [String]
    let choose: (String?) -> Void

    var body: some View {
        Menu {
            Button(all) { choose(nil) }
            ForEach(Array(zip(codes, options)), id: \.0) { code, name in Button(name) { choose(code) } }
        } label: {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(KType.label).foregroundStyle(KColor.textSoft)
                    Text(value ?? all).font(KType.rowTitle).foregroundStyle(KColor.text).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(KType.label).foregroundStyle(KColor.textSoft)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(KColor.surface, in: RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous))
        }
        .accessibilityLabel("\(title): \(value ?? all)")
    }
}

/// One object: what it is, where, and the day. One generic icon until the API sends per-category ones.
private struct ItemRow: View {
    let item: PublicItem
    let onClaim: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            info
            Button(action: onClaim) {
                Text("Reclamar").font(KType.rowTitle).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .tint(KColor.action)
            .accessibilityLabel("Reclamar. \(item.categoryName), \(item.place.text)")
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .kCard(elevated: false)
    }

    private var info: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "shippingbox")
                .font(.system(size: 18))
                .foregroundStyle(KColor.brandText)
                .frame(width: 40, height: 40)
                .background(KColor.brandText.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.categoryName).font(KType.section).foregroundStyle(KColor.text)
                Text(item.place.text).font(KType.body).foregroundStyle(KColor.textSoft)
                Text("Encontrado el \(LostFoundText.foundOn(item.foundOn))").font(KType.meta).foregroundStyle(KColor.textSoft)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.categoryName). \(item.place.text). Encontrado el \(LostFoundText.foundOn(item.foundOn)).")
    }
}
