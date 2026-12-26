import SwiftUI

/// Mapa: a building, one of its floors, and that floor as the plano or the Lista. It paints what the
/// API answered and nothing more: a floor not read says it is loading or could not be read, never
/// that it is empty, and a space that is not on the plan says so.
struct MapView: View {
    @Bindable var model: MapModel
    /// Nil for a role that cannot report: the space's card then offers no report.
    var damageReports: DamageReportsModel?
    /// A visitor's pass says when it ends; nil for everyone else.
    var passEnd: VisitorPassEnd?
    /// A visitor's way out: Mapa is all they have, so "Salir" sits on its band. Nil for everyone else.
    var onLeavePass: (() -> Void)?
    @State private var reporting = false
    @State private var confirmingLeave = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var detent: PresentationDetent = .fraction(0.4)
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    /// The code worked once: leaving is for good, and the sentence says so before it is done.
    static let leaveWarning = "Tu código de visitante ya se usó: para volver a entrar necesitas uno nuevo de Recepción."

    private var bottomInset: CGFloat { KMetrics.tabBarHeight + KMetrics.tabBarBottom }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                BrandBand(title: "Mapa", topInset: proxy.safeAreaInsets.top) {
                    if onLeavePass != nil {
                        Button { confirmingLeave = true } label: {
                            Text("Salir").font(KType.link).foregroundStyle(.white)
                                .frame(minWidth: 44, minHeight: 44)
                                // The band is chrome: a word that grew with the text would push the title out.
                                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        }
                        .accessibilityLabel("Salir del mapa")
                        .accessibilityHint("Pide confirmación")
                    }
                }
                content
            }
            // The band runs under the status bar; the plano gets its real height.
            .frame(width: proxy.size.width, height: proxy.size.height + proxy.safeAreaInsets.top, alignment: .top)
            .ignoresSafeArea(edges: .top)
        }
        .background(KColor.background)
        .confirmationDialog("¿Salir del mapa?", isPresented: $confirmingLeave, titleVisibility: .visible) {
            Button("Salir", role: .destructive) { onLeavePass?() }
            Button("Seguir en el mapa", role: .cancel) {}
        } message: {
            Text(MapView.leaveWarning)
        }
        .task { await model.appeared() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.buildings {
        case .loading:
            ProgressView("Cargando el mapa…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let error):
            notice { FailureCard(error: error) { Task { await model.reload() } } }
        case .loaded(let all) where all.isEmpty:
            notice { NoticeCard(systemImage: "map", title: "El mapa todavía no tiene edificios", message: "Cuando los tenga, los verás aquí.") }
        case .loaded:
            VStack(spacing: 0) {
                CampusSearchField(model: model)
                if model.search.state == .idle {
                    if let passEnd { InlineMessage(kind: .info, text: "Tu pase de visitante termina \(passEnd.tomorrow ? "mañana" : "hoy") a las \(passEnd.time).").padding(.horizontal, KMetrics.screenPadding) }
                    if let notice = model.openNotice { InlineMessage(kind: .error, text: notice).padding(.horizontal, KMetrics.screenPadding) }
                    pickers
                    floor
                } else {
                    CampusSearchResults(model: model, bottomInset: bottomInset)
                }
            }
        }
    }

    private func notice<Card: View>(@ViewBuilder _ card: () -> Card) -> some View {
        ScrollView { card().padding(.horizontal, KMetrics.screenPadding).padding(.top, 16) }
            .refreshable { await model.reload() }
    }

    // MARK: Choosing

    private var pickers: some View {
        // Side by side to leave the plano its height; stacked only at accessibility sizes, where a
        // name wrapped in half a row would not fit.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return VStack(spacing: 8) {
            if case .loaded(let all) = model.buildings {
                if model.buildingsStale {
                    InlineMessage(kind: .error, text: "No pudimos actualizar los edificios. Mostramos los que ya habíamos leído.")
                }
                layout {
                    Menu {
                        Picker("Edificio", selection: Binding(get: { model.buildingCode ?? "" }, set: { code in Task { await model.choose(building: code) } })) {
                            ForEach(all) { Text(BuildingText.menuTitle($0)).tag($0.code) }
                        }
                    } label: { chooser("Edificio", model.building?.name ?? "", details: model.building.map(BuildingText.detailLines) ?? []) }
                    if !model.floors.isEmpty {
                        Menu {
                            Picker("Piso", selection: Binding(get: { model.floorCode ?? "" }, set: { code in Task { await model.choose(floor: code) } })) {
                                ForEach(model.floors) { Text($0.name).tag($0.code) }
                            }
                        } label: { chooser("Piso", model.floors.first { $0.code == model.floorCode }?.name ?? "") }
                    }
                }
            }
        }
        .padding(.horizontal, KMetrics.screenPadding)
        .padding(.vertical, 8)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func chooser(_ title: String, _ value: String, details: [String] = []) -> some View {
        HStack {
            // Stacked, so with large text the name wraps on whole words instead of breaking inside one.
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(KType.meta).foregroundStyle(KColor.textSoft)
                Text(value).font(KType.rowTitle).foregroundStyle(KColor.text).multilineTextAlignment(.leading)
                ForEach(details, id: \.self) { Text($0).font(KType.meta).foregroundStyle(KColor.textSoft).multilineTextAlignment(.leading) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.up.chevron.down").foregroundStyle(KColor.textSoft).accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(minHeight: 44)
        .background(KColor.surface, in: RoundedRectangle(cornerRadius: KMetrics.rowRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(details.isEmpty ? "\(title): \(value)" : "\(title): \(value). \(details.joined(separator: ", "))")
    }

    // MARK: The floor

    @ViewBuilder
    private var floor: some View {
        switch model.floor {
        case .none:
            notice { NoticeCard(systemImage: "building.2", title: "Este edificio todavía no tiene pisos en el mapa", message: "Cuando los tenga, podrás elegirlos aquí.") }
        case .loading:
            ProgressView("Cargando el piso…").frame(maxWidth: .infinity, maxHeight: .infinity)
        case .notFound:
            notice {
                NoticeCard(
                    systemImage: "questionmark.square.dashed", title: "Este piso ya no está en el mapa",
                    message: "Elige otro piso o vuelve a cargar los edificios.", actionTitle: "Volver a cargar",
                    action: { Task { await model.reload() } }
                )
            }
        case .failed(let error):
            notice { FailureCard(error: error) { Task { await model.retryFloor() } } }
        case .loaded(let reading):
            loaded(reading)
        }
    }

    @ViewBuilder
    private func loaded(_ reading: FloorReading) -> some View {
        let plan = reading.plan
        let mode = MapMode.effective(preferred: model.chosenMode, accessibilitySize: typeSize.isAccessibilitySize, voiceOver: voiceOver, drawn: !plan.placed.isEmpty)
        VStack(spacing: 8) {
            if let saved = reading.savedAt {
                VStack(alignment: .leading, spacing: 4) {
                    InlineMessage(kind: .info, text: "Sin conexión: este es el piso guardado el \(saved.formatted(.dateTime.day().month(.wide).hour().minute())).")
                    HStack {
                        Button("Reintentar") { Task { await model.refresh() } }
                            .frame(minHeight: 44)
                            .disabled(model.refreshing)
                        if model.refreshing { ProgressView().padding(.leading, 8) }
                    }
                }
                .padding(.horizontal, KMetrics.screenPadding)
            }
            if !plan.placed.isEmpty {
                Picker("Vista", selection: Binding(get: { mode }, set: { model.setMode($0) })) {
                    ForEach(MapMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, KMetrics.screenPadding)
            }
            if plan.spaces.isEmpty {
                notice { NoticeCard(systemImage: "square.dashed", title: "Este piso todavía no tiene espacios", message: "Cuando los tenga, los verás aquí.") }
            } else {
                switch mode {
                case .canvas:
                    FloorCanvasView(plan: plan, selected: model.selected, focus: model.focus, bottomInset: bottomInset) { model.select($0) }
                case .list:
                    FloorListView(plan: plan, selected: model.selected, bottomInset: bottomInset) { model.select($0) }
                }
            }
        }
        .sheet(isPresented: Binding(get: { model.space != nil }, set: { if !$0 { model.select(nil) } })) {
            if let space = model.space {
                SpaceCard(space: space, floor: plan.name, building: model.building?.name, directions: model.directions(for: space), onReport: reportHere(space)) { model.select(nil) }
                    // From the sheet itself, so coming back leaves the same floor and the same space open.
                    .fullScreenCover(isPresented: $reporting) {
                        if let damageReports { DamageReportsView(model: damageReports) { reporting = false }.inFullScreenCover() }
                    }
                    .dynamicTypeSize(typeSize)
                    .presentationDetents([.fraction(0.4), .medium, .large], selection: $detent)
                    .onAppear { detent = model.directionsOpen ? .medium : .fraction(0.4) }
                    .presentationBackground(KColor.surface)
            }
        }
    }
}

extension MapView {
    /// "Reportar un daño aquí": opens the open reports of this very space first (looking comes before sending), with building,
    /// floor and space already chosen.
    fileprivate func reportHere(_ space: FloorSpace) -> (() -> Void)? {
        guard let damageReports, let building = model.buildingCode, let floor = model.floorCode else { return nil }
        return {
            // At once: the screen shows "Leyendo…" itself, and never the list of the place before.
            damageReports.open(building: building, floor: floor, space: space.code)
            reporting = true
        }
    }
}

/// The card of a space: what the map says about it, and that it is not on the plan when it is not.
struct SpaceCard: View {
    let space: FloorSpace
    let floor: String
    let building: String?
    /// How to get there; nil when the building of the card is not known.
    var directions: DirectionsModel?
    /// Nil when the role cannot report damage.
    var onReport: (() -> Void)?
    let onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(FloorLabels.text(space) ?? space.name).font(KType.section).accessibilityAddTraits(.isHeader)
                if space.doorCode != nil, !space.name.isEmpty, space.name != FloorLabels.text(space) {
                    Text(space.name).font(KType.body)
                }
                if let kind = space.typeName, !kind.isEmpty { Text(kind).font(KType.body).foregroundStyle(KColor.textSoft) }
                Text([building, floor].compactMap { $0 }.joined(separator: " · ")).font(KType.meta).foregroundStyle(KColor.textSoft)
                if !space.aliases.isEmpty {
                    Text("También se conoce como \(space.aliases.joined(separator: ", "))").font(KType.body)
                }
                if space.shape.count < 3 {
                    InlineMessage(kind: .info, text: "Este espacio todavía no está dibujado en el plano.")
                }
                if let directions { DirectionsSection(model: directions) }
                if let onReport {
                    Button(action: onReport) { Label("Reportar un daño aquí", systemImage: "wrench.and.screwdriver").frame(maxWidth: .infinity, minHeight: 44) }
                        .buttonStyle(.bordered).tint(KColor.action).padding(.top, 4)
                }
                Button("Cerrar", action: onClose)
                    .frame(minHeight: 44)
                    .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, KMetrics.screenPadding)
            .padding(.vertical, 20)
        }
    }
}


/// How a building is said in Mapa's menu: its levels, and its address when the map has one. The
/// same as Android's building list.
enum BuildingText {
    /// "1 nivel", "6 niveles".
    static func levels(_ count: Int) -> String { count == 1 ? "1 nivel" : "\(count) niveles" }

    /// "Edificio Central · 6 niveles": the menu's row.
    static func menuTitle(_ building: Building) -> String { "\(building.name) · \(levels(building.floors.count))" }

    /// Under the chosen building, one line each: its address (when it has one) and its levels.
    static func detailLines(_ building: Building) -> [String] {
        [building.address, levels(building.floors.count)].compactMap { $0 }
    }
}
