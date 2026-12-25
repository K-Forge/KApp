import SwiftUI

/// Semáforo (#131), read-only from SINU: the pensum as a canvas the student moves and zooms, with
/// each course painted by the semester it is taken in or by its status. KApp says only what it
/// knows: a course SINU gives no period gets no semester, and a status it does not know is shown as
/// SINU wrote it. While the university has not opened SINU the data is a test and the screen says so.
struct SemaphoreView: View {
    @Bindable var model: SemaphoreModel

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

    private func loaded(_ data: SemaphoreData, bottomInset: CGFloat) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                if data.isTest {
                    InlineMessage(
                        kind: .info,
                        text: "Datos de prueba: la universidad todavía no ha conectado SINU, así que nada de esto es tu historia académica real."
                    )
                }
                Picker("Colorear por", selection: $model.colouring) {
                    ForEach(CanvasColouring.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            .padding(.horizontal, KMetrics.screenPadding)
            .padding(.vertical, 8)

            SemaphoreCanvasView(
                data: data, colouring: model.colouring,
                bottomInset: bottomInset, memory: $model.memory
            )
        }
    }
}
