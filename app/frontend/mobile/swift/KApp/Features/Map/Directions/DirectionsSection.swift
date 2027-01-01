import SwiftUI

/// "Cómo llegar" on a space's card: a button that opens how exactly the map knows the room, the
/// "Sin escaleras" switch and the steps in order. Nothing is asked until it is opened. Each outcome
/// of the read is its own message; none is drawn as an empty list.
struct DirectionsSection: View {
    @Bindable var model: DirectionsModel
    private var open: Bool { model.isOpen }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !open {
                Button { model.show() } label: {
                    Label("Cómo llegar", systemImage: "location").font(KType.rowTitle).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(KColor.actionFill)
            } else {
                Toggle("Sin escaleras", isOn: Binding(get: { model.stepFree }, set: { on in Task { await model.setStepFree(on) } }))
                    .font(KType.body)
                    .frame(minHeight: 44)
                if case .found(let directions) = model.state, let said = directions.lines(stepFreeAsked: model.stepFree, wingName: model.wingName(of: directions)).stepFree {
                    // The answer about stairs goes with the switch, in normal contrast: it is what a person who cannot climb reads first.
                    Text(said).font(KType.body).foregroundStyle(KColor.text)
                }
                content
            }
        }
        .padding(.top, 8)
        .animation(nil, value: open)
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .found(let directions):
            let lines = directions.lines(stepFreeAsked: model.stepFree, wingName: model.wingName(of: directions))
            VStack(alignment: .leading, spacing: 10) {
                Text(lines.precision).font(KType.rowTitle)
                // What the map says of where the room is, as Android's Cómo llegar card does.
                if let wing = directions.destination.wing { place("Ala", model.wingName(of: directions) ?? wing) }
                if let address = directions.destination.address { place("Dirección", address) }
                ForEach(Array(lines.steps.enumerated()), id: \.offset) { index, text in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(index + 1).").font(KFont.text(.subheadline, weight: .bold)).frame(minWidth: 24, alignment: .leading)
                        Text(text).font(KType.body).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(KColor.background, in: RoundedRectangle(cornerRadius: KMetrics.rowRadius, style: .continuous))
        case .notOnMap:
            message("El mapa no tiene pasos para llegar a este salón.", retry: false)
        case .offline:
            message("Sin conexión no podemos darte los pasos. Conéctate e inténtalo de nuevo.", retry: true)
        case .failed:
            message("No pudimos consultar los pasos. Inténtalo de nuevo en un momento.", retry: true)
        }
    }

    private func place(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(KType.body).foregroundStyle(KColor.textSoft)
            Spacer(minLength: 16)
            Text(value).font(KFont.text(.subheadline, weight: .medium)).foregroundStyle(KColor.text).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func message(_ text: String, retry: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text).font(KType.body)
            if retry { Button("Reintentar") { Task { await model.load() } }.frame(minHeight: 44) }
        }
        .accessibilityElement(children: .contain)
    }
}
