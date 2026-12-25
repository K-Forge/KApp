import SwiftUI

/// The plan being looked at and the button that starts Planear. While painting on the canvas,
/// Deshacer and Listo sit on this row, where nothing scrolls away; in the Lista they are in
/// `PlanPanel`, which stays on screen however far the list is scrolled.
struct PlanBar: View {
    @Bindable var model: SemaphoreModel
    let canvas: Bool
    @State private var naming = false
    @State private var name = ""
    @State private var deleting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // At large text they do not fit in a row: they stack, aligned with the rest, not cut.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { row }
                VStack(alignment: .leading, spacing: 8) { row }
            }
            if !model.planning, let notice = model.notice {
                InlineMessage(kind: notice.isFailure ? .error : .info, text: notice.text(canvas: true)) { model.dismissNotice() }
                if notice.isElectiveChange, !model.undoSteps.isEmpty {
                    Button("Deshacer") { Task { await model.undoLast() } }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(KColor.action)
                        .frame(minHeight: 44)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .alert("Nuevo plan", isPresented: $naming) {
            TextField("Nombre del plan", text: $name)
            Button("Cancelar", role: .cancel) {}
            Button("Crear") { let given = name; Task { await model.createPlan(name: given) } }
        } message: {
            Text("Un plan es tu propio orden de las materias que te faltan. Tu pensum y tu semáforo no cambian.")
        }
        .confirmationDialog(
            "¿Eliminar «\(model.shownPlan?.name ?? "")»?", isPresented: $deleting, titleVisibility: .visible
        ) {
            Button("Eliminar plan", role: .destructive) {
                if let shown = model.shownPlan { Task { await model.deletePlan(shown.id) } }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("No se puede deshacer. Tu pensum y tu semáforo no cambian.")
        }
    }

    @ViewBuilder
    private var row: some View {
        menu
        if !model.planning {
            Button("Planear") { Task { await model.startPlanning(defaultName: "Mi plan") } }
                .buttonStyle(.borderedProminent).tint(KColor.actionFill)
                .frame(minHeight: 44)
        } else if canvas {
            Spacer(minLength: 0)
            PlanActions(model: model)
        }
    }

    private var menu: some View {
        Menu {
            Button { model.showOriginal() } label: {
                if model.shownPlan == nil { Label("Pensum", systemImage: "checkmark") } else { Text("Pensum") }
            }
            ForEach(model.plans) { plan in
                Button { model.showPlan(plan.id) } label: {
                    if plan.id == model.shownPlan?.id { Label(plan.name, systemImage: "checkmark") } else { Text(plan.name) }
                }
            }
            Divider()
            Button("Nuevo plan") { name = ""; naming = true }
            if model.shownPlan != nil {
                Button("Eliminar este plan", role: .destructive) { deleting = true }
            }
        } label: {
            Text((model.shownPlan.map { "Plan: \($0.name)" } ?? "Pensum") + " ▾")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KColor.brandText)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(KColor.surface, in: Capsule())
                .overlay(Capsule().stroke(KColor.border, lineWidth: 1))
        }
        .accessibilityLabel("Plan que se muestra")
        .accessibilityValue(model.shownPlan?.name ?? "Pensum")
    }
}

/// Deshacer and Listo, with the room the student needs to hit them.
struct PlanActions: View {
    @Bindable var model: SemaphoreModel

    var body: some View {
        Button("Deshacer") { Task { await model.undoLast() } }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(KColor.action)
            .frame(minHeight: 44)
            .disabled(model.undoSteps.isEmpty)
        Button("Listo") { model.stopPlanning() }
            .buttonStyle(.borderedProminent).tint(KColor.actionFill)
            .frame(minHeight: 44)
    }
}

/// The semesters to paint with, within thumb reach, each with the credits it holds right now.
struct PlanPalette: View {
    let entries: [PaletteEntry]
    let pen: Int
    let onPick: (Int) -> Void
    @Environment(\.colorScheme) private var scheme
    private static let hint = "Elige un semestre y toca las materias para ponerlas ahí."

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(entries) { entry in
                        let colour = SemesterColors.of(entry.semester, dark: scheme == .dark)
                        let chosen = entry.level == pen
                        let name = entry.semester.map(romanSemester) ?? "–"
                        Button { onPick(entry.level) } label: {
                            VStack(spacing: 0) {
                                Text(name).font(.headline.weight(.bold))
                                Text("\(entry.credits) cr").font(.caption)
                            }
                            .foregroundStyle(Color(rgb: colour.onFill))
                            .frame(minWidth: 64, minHeight: 56)
                            .padding(.horizontal, 6)
                            .background(Color(rgb: colour.fill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(chosen ? KColor.action : KColor.border, lineWidth: chosen ? 4 : 1)
                            )
                        }
                        .accessibilityLabel("Semestre \(name), \(entry.credits) créditos")
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 2).padding(.vertical, 4)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Semestres para planear")
            .accessibilityHint(Self.hint)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// What floats at the bottom while Planear is on: what the last tap came to (or what to do, before
/// the first), Deshacer and Listo in the Lista, and the palette. Opaque, so the rows behind it do not read between its buttons, and it reports its
/// height so the canvas and the Lista leave exactly that much room.
struct PlanPanel: View {
    @Bindable var model: SemaphoreModel
    let entries: [PaletteEntry]
    let pen: Int
    /// The canvas has lines; the Lista marks the row instead, and the notice says so.
    let canvas: Bool
    /// What the floating tab bar takes: the panel runs behind it, so nothing shows in the gap.
    let barInset: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let notice = model.notice {
                InlineMessage(kind: notice.isFailure ? .error : .info, text: notice.panelText(canvas: canvas)) { model.dismissNotice() }
            } else if model.undoSteps.isEmpty {
                // Until the first tap: what to do. It goes with it.
                Text("Elige un semestre y toca las materias para ponerlas ahí.")
                    .font(.footnote)
                    .foregroundStyle(KColor.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let slot = model.electiveToChoose, case .loaded(let data) = model.state, let item = data.item(slot) {
                // Never forced: the slot is already where the student put it.
                Button("Elegir la electiva de «\(item.displayName)»") { model.openElectivePicker(slot) }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(KColor.action)
                    .frame(minHeight: 44, alignment: .leading)
            }
            if !canvas {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { buttons }
                    VStack(alignment: .leading, spacing: 4) { buttons }
                }
            }
            PlanPalette(entries: entries, pen: pen) { model.choosePen($0) }
        }
        // A panel that floats stops growing at a large size, like a bar; at an accessibility size the
        // row of the Lista carries the full sentence at the student's own size.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, KMetrics.screenPadding)
        .padding(.top, 10)
        .padding(.bottom, barInset + 4)
        .background(KColor.background.shadow(.drop(color: .black.opacity(0.12), radius: 6, y: -2)), ignoresSafeAreaEdges: [])
        .background(GeometryReader { Color.clear.preference(key: PanelHeight.self, value: $0.size.height) })
    }

    @ViewBuilder
    private var buttons: some View {
        Button("Deshacer") { Task { await model.undoLast() } }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(KColor.action)
            .frame(minHeight: 44)
            .disabled(model.undoSteps.isEmpty)
        Spacer(minLength: 0)
        Button("Listo") { model.stopPlanning() }
            .buttonStyle(.borderedProminent).tint(KColor.actionFill)
            .frame(minHeight: 44)
    }
}

struct PanelHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
