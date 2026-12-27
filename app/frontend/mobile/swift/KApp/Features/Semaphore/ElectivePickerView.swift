import SwiftUI

/// This semester's elective bank for one slot, to choose from. With no plan shown it is only to
/// read: there is nothing to choose into. Choosing never moves the slot. A bank that could not be
/// read says so and offers to try again, which is not the same as SINU having published none.
struct ElectivePickerView: View {
    @Bindable var model: SemaphoreModel
    let data: SemaphoreData
    let slot: SemaphoreItem
    @Environment(\.dismiss) private var dismiss

    private var canChoose: Bool { model.shownPlan != nil }
    private var chosen: String? { slot.chosenElective?.sinuCode }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Electivas de este semestre")
                        .font(KType.subject).foregroundStyle(KColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Button("Listo") { dismiss() }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(KColor.action)
                        .frame(minHeight: 44)
                }
                // Where the student is: what a choice came to (a failed save too), and Deshacer.
                ElectiveResult(model: model)
                Text("Para «\(slot.displayName)». " + (canChoose
                     ? "La materia sigue en su semestre; solo eliges cuál va en ella."
                     : "Elige un plan para poder escoger una."))
                    .font(KType.meta).foregroundStyle(KColor.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
                if data.isNotOffered(slot), let text = data.electiveText(slot) {
                    Label("«\(text)»: \(SemaphoreStyle.notOffered)", systemImage: "exclamationmark.triangle.fill")
                        .font(KType.meta).foregroundStyle(KColor.error)
                        .fixedSize(horizontal: false, vertical: true)
                }
                bankList
                if canChoose, chosen != nil {
                    Button("Quitar la electiva") { choose(nil) }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(KColor.action)
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, KMetrics.screenPadding)
            .padding(.vertical, 20)
        }
        .background(KColor.surface)
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private var bankList: some View {
        switch model.bank {
        case .notAsked, .loading:
            ProgressView("Leyendo las electivas…").frame(maxWidth: .infinity, minHeight: 80)
        case .failed:
            VStack(alignment: .leading, spacing: 8) {
                Label("No pudimos leer las electivas. Esto no quiere decir que no haya.", systemImage: "wifi.exclamationmark")
                    .font(KType.link).foregroundStyle(KColor.error)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Intentar otra vez") { Task { await model.loadBank() } }
                    .buttonStyle(.borderedProminent).tint(KColor.actionFill).frame(minHeight: 44)
            }
        case .ready:
            let offerings = data.offerings(for: slot.course.pensumItemCode) ?? []
            if let empty = data.noOfferingsText(for: slot) {
                Text(empty)
                    .font(KType.link).foregroundStyle(KColor.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(offerings) { offering in row(offering) }
        }
    }

    private func row(_ offering: ElectiveOffering) -> some View {
        let isChosen = offering.sinuCode == chosen
        return Button { choose(offering.sinuCode) } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isChosen ? KColor.action : KColor.textSoft)
                VStack(alignment: .leading, spacing: 2) {
                    Text(CourseName.shown(offering.name)).font(KType.rowTitle).foregroundStyle(KColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(offering.sinuCode) · \(SemaphoreStyle.credits(offering.credits))")
                        .font(KType.meta).foregroundStyle(KColor.textSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .kCard(radius: KMetrics.rowRadius)
        }
        .buttonStyle(.plain)
        .disabled(!canChoose)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(CourseName.shown(offering.name)), \(offering.sinuCode), \(SemaphoreStyle.credits(offering.credits))" + (isChosen ? ", elegida" : ""))
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(canChoose ? "La pone en «\(slot.displayName)»" : "")
    }

    private func choose(_ code: String?) {
        let slotCode = slot.course.pensumItemCode
        // The picker stays: a save that fails is said here, and the result has its Deshacer.
        Task { await model.chooseElective(code, for: slotCode) }
    }
}

extension PlanNotice {
    /// What choosing or taking away an elective came to: it has its own Deshacer outside Planear.
    var isElectiveChange: Bool {
        switch self {
        case .electiveChosen, .electiveCleared: true
        default: false
        }
    }

    /// Notices that belong to choosing an elective, to show next to it.
    var isElectiveResult: Bool {
        switch self {
        case .electiveChosen, .electiveCleared, .undone, .notSaved, .refused: true
        default: false
        }
    }
}

/// The result of choosing an elective, shown where the student is (the picker, the card), with
/// Deshacer. Works outside Planear: the step is kept whether or not Planear was ever on.
struct ElectiveResult: View {
    @Bindable var model: SemaphoreModel

    var body: some View {
        if let notice = model.notice, notice.isElectiveResult {
            VStack(alignment: .leading, spacing: 2) {
                InlineMessage(kind: notice.isFailure ? .error : .info, text: notice.text(canvas: true)) { model.dismissNotice() }
                if notice.isElectiveChange, !model.undoSteps.isEmpty {
                    Button("Deshacer") { Task { await model.undoLast() } }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(KColor.action)
                        .frame(minHeight: 44)
                }
            }
        }
    }
}

/// The slot's elective on its card: which one, whether it is still offered, and the way to choose.
struct ElectiveCardSection: View {
    let data: SemaphoreData
    let item: SemaphoreItem
    let canChoose: Bool
    var model: SemaphoreModel?
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let model { ElectiveResult(model: model) }
            Text(data.electiveText(item).map { "Electiva elegida: \($0)" } ?? "Electiva: ninguna todavía")
                .font(KType.meta).foregroundStyle(KColor.text)
                .fixedSize(horizontal: false, vertical: true)
            if data.isNotOffered(item) {
                Label(SemaphoreStyle.notOffered, systemImage: "exclamationmark.triangle.fill")
                    .font(KType.meta).foregroundStyle(KColor.error)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(canChoose ? "Elegir una electiva" : "Ver las electivas de este semestre", action: onOpen)
                .font(.subheadline.weight(.semibold)).foregroundStyle(KColor.action)
                .frame(minHeight: 44, alignment: .leading)
        }
    }
}
