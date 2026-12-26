import SwiftUI

/// The words of "Mis reportes". A dismissed report carries the reason maintenance wrote, which only its author reads.
enum MyReportsText {
    static func note(_ note: MyReportsModel.Note) -> String {
        let body: String
        switch note.kind {
        case .unknown: body = "No pudimos confirmar si se retiró. Esto es lo último que pudimos leer."
        case .notWithdrawn: body = "No se retiró. Mira cómo quedó el reporte."
        case .refused(.conflict(let message)): body = "No pudimos retirarlo. \(message ?? "Mira cómo quedó el reporte.")"
        case .refused(.notFound): body = "Este reporte ya no está disponible. Volvimos a leer tus reportes."
        case .refused(.busy(let seconds)): body = "El servicio está ocupado. No se retiró. Vuelve a intentarlo en \(DamageReportProblem.wait(seconds))."
        case .refused: body = "No pudimos retirarlo. Puedes intentarlo otra vez."
        }
        return "\(note.categoryName): \(body)"
    }

    static let retireBody = "Dejará de aparecer para los demás. Mantenimiento conserva el texto en su historial. Solo puedes retirarlo mientras nadie más se haya sumado."
}

/// "Mis reportes": where each of my reports stands. Empty is only a `200` with none; a list that could not be read says so.
struct MyReportsSection: View {
    let model: MyReportsModel
    @State private var retiring: DamageReport?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let note = model.note { InlineMessage(kind: .error, text: MyReportsText.note(note)) }
            content
        }
        .task { await model.load() }
        .confirmationDialog("¿Retirar este reporte?", isPresented: Binding(get: { retiring != nil }, set: { if !$0 { retiring = nil } }), titleVisibility: .visible) {
            Button("Retirar reporte", role: .destructive) { if let report = retiring { Task { await model.withdraw(report) } } }
            Button("Conservarlo", role: .cancel) {}
        } message: { Text(MyReportsText.retireBody) }
    }

    @ViewBuilder
    private var content: some View {
        switch model.listing {
        case .loading:
            HStack(spacing: 10) { ProgressView(); Text("Leyendo tus reportes…").font(KType.body).foregroundStyle(KColor.textSoft) }
                .frame(maxWidth: .infinity, minHeight: 120).accessibilityElement(children: .combine)
        case .failed(let problem):
            NoticeCard(
                systemImage: problem == .offline ? "wifi.slash" : "exclamationmark.triangle", tint: KColor.error,
                title: "No pudimos leer tus reportes", message: "No sabemos si tienes alguno. No es lo mismo que no tener ninguno.",
                actionTitle: problem == .forbidden ? nil : "Volver a intentar"
            ) { Task { await model.load() } }
        case .loaded(let items, let next, let loadingMore, let moreProblem):
            if model.staleProblem != nil { InlineMessage(kind: .info, text: "No pudimos actualizar la lista. Esto es lo último que se leyó.") }
            if items.isEmpty {
                NoticeCard(systemImage: "tray", title: "Aún no has reportado nada", message: "Leímos tu lista y está vacía. Los reportes que envíes aparecerán aquí con su estado.")
            } else {
                ForEach(items) { report in
                    MyReportCard(report: report, busy: model.withdrawing.contains(report.id)) { retiring = report }
                }
                if moreProblem != nil { InlineMessage(kind: .error, text: "No pudimos leer más reportes. Lo que ves sigue ahí.") }
                if loadingMore {
                    HStack(spacing: 10) { ProgressView(); Text("Leyendo más reportes…").font(KType.body).foregroundStyle(KColor.textSoft) }.frame(minHeight: 44)
                } else if next != nil {
                    Button { Task { await model.loadMore() } } label: { Text("Ver más").font(KType.rowTitle).frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(.bordered)
                }
            }
        }
    }
}

private struct MyReportCard: View {
    let report: DamageReport
    let busy: Bool
    let retire: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(report.categoryName).font(KType.section).foregroundStyle(KColor.text)
                    Spacer(minLength: 8)
                    Text(DamageReportText.stateName(report.state)).font(KType.label).foregroundStyle(KColor.brandText)
                        .padding(.horizontal, 10).frame(minHeight: 26).background(KColor.brandText.opacity(0.12), in: Capsule())
                }
                Text(report.place.text).font(KType.body).foregroundStyle(KColor.textSoft)
                Text("Reportado el \(LostFoundText.foundOn(report.reportedOn)) · \(DamageReportText.people(report.affectedCount))").font(KType.meta).foregroundStyle(KColor.textSoft)
                if let text = report.description { Text(text).font(KType.body).foregroundStyle(KColor.text) }
                if let reason = report.dismissalReason {
                    Label { Text("Motivo: \(reason)").font(KType.body).foregroundStyle(KColor.text) } icon: { Image(systemName: "info.circle").foregroundStyle(KColor.brandText) }
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(KColor.brandText.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .accessibilityElement(children: .combine)
            // Offered only when the contract allows it: sent, and nobody else on it.
            if MyReportsModel.canWithdraw(report) {
                Button(action: retire) { Text(busy ? "Retirando…" : "Retirar reporte").font(KType.rowTitle).foregroundStyle(KColor.error).frame(maxWidth: .infinity, minHeight: 44) }
                    .disabled(busy)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .kCard(elevated: false)
    }
}
