import SwiftUI

/// Semáforo (#131), read-only from SINU: the pensum as a canvas the student moves and zooms, with
/// each course painted by the semester it is taken in or by its status. KApp says only what it
/// knows: a course SINU gives no period gets no semester, and a status it does not know is said as
/// SINU wrote it (`SemaphoreStyle.text`). The canvas is a picture, so with VoiceOver or text at an
/// accessibility size the Lista opens instead; the student can switch whenever they want. While the university has not opened SINU the data is a test and the screen says so.
struct SemaphoreView: View {
    @Bindable var model: SemaphoreModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                BrandBand(title: "Semáforo", topInset: proxy.safeAreaInsets.top)
                switch model.state {
                case .loading:
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                case .none:
                    notice {
                        NoticeCard(
                            systemImage: "square.grid.2x2", title: "Todavía no tienes semáforo",
                            message: "SINU no tiene tu avance en el pensum. Cuando lo tenga, aparecerá aquí solo."
                        )
                    }
                case .failed(let error):
                    notice { FailureCard(error: error) { Task { await model.reload() } } }
                case .loaded(let data):
                    loaded(data, bottomInset: KMetrics.tabBarHeight + KMetrics.tabBarBottom)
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

    private func notice<Card: View>(@ViewBuilder _ card: () -> Card) -> some View {
        ScrollView {
            card().padding(.horizontal, KMetrics.screenPadding).padding(.top, 16)
        }
        .refreshable { await model.reload() }
    }

    @ViewBuilder
    private func loaded(_ data: SemaphoreData, bottomInset: CGFloat) -> some View {
        let mode = SemaphoreMode.effective(preferred: model.preferredMode, accessibilitySize: typeSize.isAccessibilitySize, voiceOver: voiceOver)
        switch mode {
        case .canvas:
            VStack(spacing: 0) {
                controls(data, mode)
                    .padding(.horizontal, KMetrics.screenPadding)
                    .padding(.vertical, 8)
                    .fixedSize(horizontal: false, vertical: true)
                SemaphoreCanvasView(
                    data: data, colouring: model.colouring,
                    bottomInset: bottomInset, memory: $model.memory,
                    selected: model.selected, onSelect: { model.select($0) }
                )
            }
        case .list:
            SemaphoreListView(data: data, onSelect: { model.select($0) }) { controls(data, mode) }
                .sheet(item: Binding(
                    get: { model.selected.flatMap(data.item) },
                    set: { if $0 == nil { model.select(nil) } }
                )) { item in
                    // Scrolls: with large type and several prerequisites the card is taller than the sheet.
                    ScrollView {
                        ChainCardView(data: data, item: item, framed: false) { model.select(nil) }
                            .padding(.horizontal, KMetrics.screenPadding)
                            .padding(.vertical, 20)
                    }
                    .dynamicTypeSize(typeSize)
                        .presentationDetents([.fraction(0.4), .large])
                        .presentationBackground(KColor.surface)
                }
        }
    }

    /// The test notice, the choice between canvas and list, and, for the canvas, what colours it.
    private func controls(_ data: SemaphoreData, _ mode: SemaphoreMode) -> some View {
        VStack(spacing: 8) {
            if data.isTest {
                InlineMessage(
                    kind: .info,
                    text: "Datos de prueba: la universidad todavía no ha conectado SINU, así que nada de esto es tu historia académica real."
                )
            }
            Picker("Vista", selection: Binding(get: { mode }, set: { model.preferredMode = $0 })) {
                ForEach(SemaphoreMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            if mode == .canvas {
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
