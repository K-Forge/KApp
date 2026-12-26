import SwiftUI

/// The words of damage reports. A state this build does not know is "Estado sin leer"; a category it does not know
/// shows the name the API sent. Another person's text is `nil` until maintenance validates it, and then it says so.
enum DamageReportText {
    static func stateName(_ state: ReportState) -> String {
        switch state {
        case .reported: "Enviado"
        case .validated: "Validado"
        case .inProgress: "En trabajo"
        case .resolved: "Resuelto"
        case .dismissed: "Descartado"
        case .withdrawn: "Retirado"
        case .unknown: "Estado sin leer"
        }
    }

    static let inReview = "Su texto está en revisión por mantenimiento"

    static func people(_ count: Int) -> String { count == 1 ? "1 persona afectada" : "\(count) personas afectadas" }

    static func rowLabel(_ report: DamageReport) -> String {
        let text = report.description ?? inReview
        return "\(report.categoryName). \(report.place.text). \(stateName(report.state)). Reportado el \(LostFoundText.foundOn(report.reportedOn)). \(people(report.affectedCount)). \(text)."
    }

    /// What a refused join says: the server's own sentence for a `409`, never a reason this app decided.
    static func notice(_ problem: DamageReportProblem) -> String {
        switch problem {
        case .notFound: "Este reporte ya no está disponible. Volvimos a leer los reportes de este lugar."
        case .conflict(let message): message ?? "No pudimos cambiar tu marca en este reporte. Volvimos a leer los reportes de este lugar."
        case .throttled(let seconds?): "Has cambiado muchas veces. Podrás intentarlo de nuevo en \(DamageReportProblem.wait(seconds)). Tu marca sigue como estaba."
        case .throttled(nil): "Has cambiado muchas veces. Inténtalo más tarde. Tu marca sigue como estaba."
        case .busy(let seconds): "El servicio está ocupado. Inténtalo de nuevo en \(DamageReportProblem.wait(seconds)). Tu marca sigue como estaba."
        case .forbidden: "Tu cuenta no puede usar los reportes de daños."
        case .signedOut: "Tu sesión expiró. Vuelve a ingresar."
        // The answer may have been lost on its way back: the change may have been applied. Joining and leaving are
        // idempotent, so asking again is safe.
        case .offline, .unavailable, .failed: "No supimos si tu cambio quedó. Puedes tocarlo otra vez: no te cuenta dos veces."
        default: "No pudimos cambiar tu marca. Puedes intentarlo otra vez."
        }
    }
}

/// "Reportar un daño" (#417), looking first: the person says where, the app reads the open reports there and offers
/// "Esto también me afecta". Sending a new report comes after, so this screen offers no way to send yet.
struct DamageReportsView: View {
    let model: DamageReportsModel
    let onClose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sending: Sending?
    @State private var tab: Tab = .report

    enum Tab: String, CaseIterable { case report = "Reportar", mine = "Mis reportes" }

    private struct Sending: Identifiable {
        let model: ReportSendModel
        let unchecked: Bool
        let id = UUID()
    }

    var body: some View {
        BandScreen(title: "Reportes de daños", onRefresh: { tab == .report ? await model.load() : await model.mine.load() }, trailing: { closeButton }) {
            VStack(alignment: .leading, spacing: 14) {
                tabPicker.padding(.top, 44)
                switch tab {
                case .report:
                    Text("Elige dónde está el daño para ver si ya lo reportaron.").font(KType.body).foregroundStyle(KColor.textSoft)
                    placeMenus
                    orphanNotice
                    content
                case .mine:
                    MyReportsSection(model: model.mine)
                }
            }
        }
        .task { await model.start() }
        .onChange(of: tab) { _, now in if now == .report { Task { await model.returnToReport() } } }
        .sheet(item: $sending, onDismiss: { Task { await model.load(); await model.mine.load() } }) { open in
            ReportSheet(reports: model, model: open.model, unchecked: open.unchecked) { seeMine in
                sending = nil
                if seeMine { tab = .mine }
            }
        }
    }

    /// The same control as lost and found's: segments, or a menu at accessibility sizes where two would not fit.
    @ViewBuilder
    private var tabPicker: some View {
        let picker = Picker("Ver", selection: $tab) { ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
        if typeSize.isAccessibilitySize { picker.pickerStyle(.menu).tint(KColor.action).frame(minHeight: 44) } else { picker.pickerStyle(.segmented) }
    }

    private func openForm(unchecked: Bool) { sending = Sending(model: model.sendModel(), unchecked: unchecked) }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "chevron.down").font(KType.rowTitle).foregroundStyle(.white).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Volver")
    }

    // MARK: Place

    private var placeMenus: some View {
        VStack(spacing: 8) {
            PickerField(
                placeholder: "Elige un edificio", value: model.selectedBuilding?.name,
                options: model.buildingOptions.map { ($0.code, $0.name) }, failed: model.buildings == .failed, disabled: false,
                retry: { Task { await model.retryBuildings() } }
            ) { code in Task { await model.choose(building: code) } }
            if let building = model.selectedBuilding, !building.floors.isEmpty {
                PickerField(
                    placeholder: "Piso (opcional)", value: model.floorName,
                    options: building.floors.sorted { $0.level < $1.level }.map { ($0.code, $0.name) }, failed: false, disabled: false,
                    clearTitle: "Todo el edificio", retry: {}
                ) { code in Task { await model.choose(building: building.code, floor: code) } }
            }
            if model.place.floorCode != nil { spaceMenu }
        }
    }

    @ViewBuilder
    private var spaceMenu: some View {
        switch model.spaces {
        case .none, .loading:
            HStack(spacing: 8) { ProgressView(); Text("Leyendo los espacios del piso…").font(KType.meta).foregroundStyle(KColor.textSoft) }.frame(minHeight: 44)
        case .failed:
            HStack {
                Text("No pudimos leer los espacios de este piso. Puedes seguir con todo el piso.").font(KType.meta).foregroundStyle(KColor.textSoft)
                Button("Reintentar") { Task { await model.retrySpaces() } }.font(KType.meta).tint(KColor.action).frame(minHeight: 44)
            }
        case .loaded(let all):
            PickerField(
                placeholder: "Espacio (opcional)", value: model.spaceName,
                options: all.sorted { $0.name < $1.name }.map { ($0.code, $0.name) }, failed: false, disabled: false,
                clearTitle: "Todo el piso", retry: {}
            ) { code in Task { await model.choose(building: model.place.buildingCode, floor: model.place.floorCode, space: code) } }
        }
    }

    // MARK: Reports

    /// The refusal of a join whose report is no longer in the list (closed, dismissed, withdrawn): its card is gone, so the
    /// notice is drawn above the list, with the category, whatever the list is showing.
    @ViewBuilder
    private var orphanNotice: some View {
        if let notice = model.notice, model.place.buildingCode != nil {
            let shown: Bool = { if case .loaded(let items, _, _, _) = model.listing { items.contains { $0.id == notice.reportId } } else { false } }()
            if !shown { InlineMessage(kind: .error, text: "\(notice.categoryName): \(DamageReportText.notice(notice.problem))") }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.listing {
        case .needsPlace:
            EmptyView()
        case .loading:
            HStack(spacing: 10) { ProgressView(); Text("Leyendo los reportes de este lugar…").font(KType.body).foregroundStyle(KColor.textSoft) }
                .frame(maxWidth: .infinity, minHeight: 120).accessibilityElement(children: .combine)
        case .failed(let problem):
            failure(problem)
        case .loaded(let items, let next, let loadingMore, let moreProblem):
            VStack(spacing: 10) {
                if model.place.spaceCode != nil {
                    Button("Ver todo el piso") { Task { await model.seeWholeFloor() } }.font(KType.link).tint(KColor.action).frame(minHeight: 44)
                }
                if model.staleProblem != nil {
                    InlineMessage(kind: .info, text: "No pudimos actualizar la lista. Esto es lo último que se leyó.")
                }
                if items.isEmpty {
                    NoticeCard(
                        systemImage: "tray", title: "No hay reportes abiertos en \(placeText)",
                        message: "Leímos la lista de ese lugar y está vacía. Los reportes de otros lugares no se cuentan aquí."
                    )
                } else {
                    ForEach(items) { report in
                        ReportCard(report: report, busy: model.changing.contains(report.id), blocked: model.changeBlocked,
                                   notice: model.notice?.reportId == report.id ? model.notice?.problem : nil) { Task { await model.toggle(report) } }
                    }
                }
                if moreProblem != nil { InlineMessage(kind: .error, text: "No pudimos leer más reportes. Lo que ves sigue ahí.") }
                if loadingMore {
                    HStack(spacing: 10) { ProgressView(); Text("Leyendo más reportes…").font(KType.body).foregroundStyle(KColor.textSoft) }.frame(minHeight: 44)
                } else if next != nil {
                    Button { Task { await model.loadMore() } } label: { Text("Ver más").font(KType.rowTitle).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.bordered)
                }
                // After "Ver más": nobody can say "none is mine" without being able to see the rest first.
                PrimaryButton(title: items.isEmpty ? "Reportar un daño" : "Ninguno es el mío · Reportar uno nuevo", height: typeSize.isAccessibilitySize ? 76 : KMetrics.buttonHeight) { openForm(unchecked: false) }
            }
        }
    }

    private var placeText: String {
        [model.spaceName, model.floorName, model.selectedBuilding?.name].compactMap { $0 }.joined(separator: ", ")
    }

    private func failure(_ problem: DamageReportProblem) -> some View {
        let (icon, title, message): (String, String, String) = {
            switch problem {
            case .offline: ("wifi.slash", "No pudimos ver los reportes de aquí", "Sin conexión no sabemos si ya lo reportaron.")
            case .busy(let seconds): ("clock", "El servicio está ocupado", "Vuelve a intentarlo en \(DamageReportProblem.wait(seconds)).")
            case .forbidden: ("lock", "Tu cuenta no puede reportar daños", "Si crees que es un error, escribe a TI.")
            case .signedOut: ("person.crop.circle.badge.exclamationmark", "Tu sesión expiró", "Vuelve a ingresar.")
            default: ("exclamationmark.triangle", "No pudimos ver los reportes de aquí", "No sabemos si ya lo reportaron. Eso no significa que no haya ninguno.")
            }
        }()
        return VStack(spacing: 8) {
            NoticeCard(systemImage: icon, tint: KColor.error, title: title, message: message, actionTitle: problem == .forbidden ? nil : "Volver a mirar") { Task { await model.load() } }
            // Not knowing is not "no reports": the form says so before it lets a new one go.
            if problem != .forbidden && problem != .signedOut {
                Button("Reportar de todos modos") { openForm(unchecked: true) }.font(KType.link).tint(KColor.action).frame(minHeight: 44)
            }
        }
    }
}

/// One open report: what, where, the day, how many people, and its text or the fact that it is being reviewed.
private struct ReportCard: View {
    let report: DamageReport
    let busy: Bool
    let blocked: Bool
    let notice: DamageReportProblem?
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(report.categoryName).font(KType.section).foregroundStyle(KColor.text)
                    if report.mine { Text("· tuyo").font(KType.meta).foregroundStyle(KColor.textSoft) }
                    Spacer(minLength: 8)
                    Text(DamageReportText.stateName(report.state)).font(KType.label).foregroundStyle(KColor.brandText)
                        .padding(.horizontal, 10).frame(minHeight: 26).background(KColor.brandText.opacity(0.12), in: Capsule())
                }
                Text(report.place.text).font(KType.body).foregroundStyle(KColor.textSoft)
                Text("Reportado el \(LostFoundText.foundOn(report.reportedOn)) · \(DamageReportText.people(report.affectedCount))").font(KType.meta).foregroundStyle(KColor.textSoft)
                if let text = report.description {
                    Text(text).font(KType.body).foregroundStyle(KColor.text)
                } else {
                    Label(DamageReportText.inReview, systemImage: "eye").font(KType.body).foregroundStyle(KColor.text)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(DamageReportText.rowLabel(report))
            if let notice { InlineMessage(kind: .error, text: DamageReportText.notice(notice)) }
            if report.mine {
                Text("Es tu reporte: ya cuentas en él.").font(KType.meta).foregroundStyle(KColor.textSoft)
            } else if report.state.isOpen {
                action
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .kCard(elevated: false)
    }

    @ViewBuilder
    private var action: some View {
        if report.affectedByMe {
            Label("Ya cuentas en este reporte", systemImage: "checkmark").font(KType.rowTitle).foregroundStyle(KColor.text)
            Button(action: toggle) { Text(busy ? "Quitándome…" : "Quitarme").font(KType.rowTitle).frame(maxWidth: .infinity, minHeight: 44) }
                .buttonStyle(.bordered).tint(KColor.action).disabled(busy || blocked)
        } else {
            Button(action: toggle) { Text(busy ? "Sumándome…" : "Esto también me afecta").font(KType.rowTitle).frame(maxWidth: .infinity, minHeight: 44) }
                .buttonStyle(.bordered).tint(KColor.action).disabled(busy || blocked)
        }
    }
}
