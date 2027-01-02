import SwiftUI

/// Semáforo (#131), read-only from SINU: the pensum as a canvas the student moves and zooms, with
/// each course painted by the semester it is taken in or by its status. KApp says only what it
/// knows: a course SINU gives no period gets no semester, and a status it does not know is said as
/// SINU wrote it (`SemaphoreStyle.text`). The canvas is a picture, so with VoiceOver or text at an
/// accessibility size the Lista opens instead; the student can switch whenever they want. While the university has not opened SINU the data is a test and the screen says so.
struct SemaphoreView: View {
    @Bindable var model: SemaphoreModel
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The height of Planear's panel, measured: the canvas and the Lista leave exactly that much room.
    @State private var panelHeight: CGFloat = 0
    /// The header shrinks once the canvas or the list is moved.
    @State private var headerCollapsed = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.barClearance) private var barClearance

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                SemaphoreHeader(
                    topInset: proxy.safeAreaInsets.top, tally: tally, showsLights: !model.planning,
                    collapsed: $headerCollapsed, light: $model.light
                )
                switch model.state {
                case .loading:
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                case .none:
                    notice {
                        NoticeCard(
                            asset: KAppDestination.semaphore.imageName, title: "Todavía no tienes semáforo",
                            message: "SINU no tiene tu avance en el pensum. Cuando lo tenga, aparecerá aquí solo."
                        )
                    }
                case .failed(let error):
                    notice { FailureCard(error: error) { Task { await model.reload() } } }
                case .loaded(let data):
                    loaded(data, bottomInset: barClearance)
                }
            }
            // The band runs under the status bar. The canvas needs its real height, and is told how
            // much of the bottom the floating bar takes.
            .frame(width: proxy.size.width, height: proxy.size.height + proxy.safeAreaInsets.top, alignment: .top)
            .ignoresSafeArea(edges: .top)
        }
        .background(KColor.background)
        .task { await model.load() }
    }

    private var tally: SemaphoreTally? {
        guard case .loaded(let data) = model.state else { return nil }
        return SemaphoreTally(items: data.items, planCredits: data.pensum.totalCredits)
    }

    private func notice<Card: View>(@ViewBuilder _ card: () -> Card) -> some View {
        ScrollView {
            card().padding(.horizontal, KMetrics.screenPadding).padding(.top, 16)
        }
        .refreshable { await model.reload() }
    }

    @ViewBuilder
    private func loaded(_ data: SemaphoreData, bottomInset: CGFloat) -> some View {
        let mode = SemaphoreMode.effective(preferred: model.preferredMode, accessibilitySize: typeSize.isAccessibilitySize, voiceOver: voiceOver)
        let reserve = model.planning ? panelHeight : 0
        Group {
            switch mode {
            case .canvas:
                VStack(spacing: 0) {
                    VStack(spacing: 8) {
                        controls(data, mode)
                        PlanBar(model: model, canvas: true)
                    }
                    .padding(.horizontal, KMetrics.screenPadding)
                    .padding(.vertical, 8)
                    .fixedSize(horizontal: false, vertical: true)
                    SemaphoreCanvasView(
                        data: data, colouring: model.colouring,
                        bottomInset: reserve > 0 ? reserve : bottomInset, memory: $model.memory,
                        light: model.light,
                        onMove: { headerCollapsed = true },
                        selected: model.selected, onSelect: { tapped($0, data) }, canChoose: model.shownPlan != nil, model: model,
                        onElective: { slot in model.select(nil); model.openElectivePicker(slot) }, warnings: data.warnings
                    )
                }
            case .list:
                SemaphoreListView(
                    data: data, onSelect: { tapped($0, data) },
                    hint: model.planning ? "Pone esta materia en el semestre elegido" : "Muestra lo que exige y lo que abre",
                    bottomExtra: max(reserve - bottomInset, 0), light: model.light,
                    onScroll: { scroll in
                        if scroll.atTop, scroll.interacting {
                            headerCollapsed = false
                        } else if scroll.interacting, scroll.offset > 40, scroll.content > scroll.viewport + 200 {
                            // Only a list with room to spare: shrinking must not leave it too short to scroll.
                            headerCollapsed = true
                        }
                    }
                ) {
                    controls(data, mode)
                    PlanBar(model: model, canvas: false)
                }
                .sheet(item: Binding(
                    get: { model.selected.flatMap(data.item) },
                    set: { if $0 == nil { model.select(nil) } }
                )) { item in
                    // Scrolls: with large type and several prerequisites the card is taller than the sheet.
                    ScrollView {
                        ChainCardView(
                            data: data, item: item, framed: false, canChoose: model.shownPlan != nil, model: model,
                            onElective: { model.openElectivePicker($0) }
                        ) { model.select(nil) }
                            .padding(.horizontal, KMetrics.screenPadding)
                            .padding(.vertical, 20)
                    }
                    .dynamicTypeSize(typeSize)
                    .presentationDetents([.fraction(0.4), .large])
                    .presentationBackground(KColor.surface)
                    // The Lista's card is itself a sheet: its picker opens over it.
                    .sheet(isPresented: pickerShown(data, over: true)) { picker(data) }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if model.planning, let pen = pen(data) {
                PlanPanel(model: model, entries: data.palette, pen: pen, canvas: mode == .canvas, barInset: bottomInset)
            }
        }
        .sheet(isPresented: pickerShown(data, over: false)) { picker(data) }
        .onPreferenceChange(PanelHeight.self) { panelHeight = $0 }
        // Every tap in Planear is said to VoiceOver, the good ones too; each has its own id, so a
        // repeated sentence is said again.
        .onChange(of: model.announcement) { _, said in
            // The words depend on the arrangement: only the canvas has a line to turn red.
            if let said { UIAccessibility.post(notification: .announcement, argument: said.text(canvas: mode == .canvas)) }
        }
    }

    /// The picker opens over the Lista's card when that is up, else over the screen.
    private func pickerShown(_ data: SemaphoreData, over card: Bool) -> Binding<Bool> {
        Binding(
            get: { model.electivePicker.flatMap(data.item) != nil && (model.selected != nil) == card },
            set: { if !$0 { model.electivePicker = nil } }
        )
    }

    @ViewBuilder
    private func picker(_ data: SemaphoreData) -> some View {
        if let slot = model.electivePicker.flatMap(data.item) {
            ElectivePickerView(model: model, data: data, slot: slot)
        }
    }

    /// The semester being painted: the one chosen, else the first the palette offers.
    private func pen(_ data: SemaphoreData) -> Int? {
        data.palette.first { $0.level == model.pen }?.level ?? data.palette.first?.level
    }

    /// A tap on the canvas or a row of the Lista: with Planear on it paints the course, otherwise it selects it.
    private func tapped(_ code: String?, _ data: SemaphoreData) {
        guard model.planning else { model.select(code); return }
        guard let code, let level = pen(data) else { return }
        Task { await model.paint(code, level: level) }
    }

    /// The test notice, the choice between canvas and list, and, for the canvas, what colours it.
    private func controls(_ data: SemaphoreData, _ mode: SemaphoreMode) -> some View {
        VStack(spacing: 8) {
            if let readAt = model.staleSince {
                StaleBanner(readAt: readAt, today: AppClock.now(), calendar: ScheduleCalendar())
            }
            if data.isTest {
                // One line while painting: the room is the canvas's.
                InlineMessage(
                    kind: .info,
                    text: model.planning
                        ? "Datos de prueba: no es tu historia real."
                        : "Datos de prueba: la universidad todavía no ha conectado SINU, así que nada de esto es tu historia académica real."
                )
            }
            Picker("Vista", selection: Binding(get: { mode }, set: { model.preferredMode = $0 })) {
                ForEach(SemaphoreMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if mode == .canvas && !model.planning {
                Picker("Colorear por", selection: $model.colouring) {
                    ForEach(CanvasColouring.allCases) { Text("Color: \($0.title.lowercased())").tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
    }
}

extension SemaphoreItem: Identifiable {
    var id: String { course.pensumItemCode }
}
