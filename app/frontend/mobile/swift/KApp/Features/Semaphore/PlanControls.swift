import SwiftUI

/// Planear's controls over the canvas: the plan being looked at, the button that starts and ends
/// painting, Deshacer, and what the last tap came to.
struct PlanBar: View {
    @Bindable var model: SemaphoreModel
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        VStack(spacing: 8) {
            // At large text the three do not fit in a row: they stack instead of being cut.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { row }
                VStack(alignment: .leading, spacing: 8) { row }
            }
            if let notice = model.notice {
                InlineMessage(kind: notice.isFailure ? .error : .info, text: notice.text) { model.dismissNotice() }
            }
        }
        // What the last tap came to is said aloud when it arrives, not only when it is found.
        .onChange(of: model.notice) { _, notice in
            if let notice { UIAccessibility.post(notification: .announcement, argument: notice.text) }
        }
        .alert("Nuevo plan", isPresented: $naming) {
            TextField("Nombre del plan", text: $name)
            Button("Cancelar", role: .cancel) {}
            Button("Crear") { let given = name; Task { await model.createPlan(name: given) } }
        } message: {
            Text("Un plan es tu propio orden de las materias que te faltan. Tu pensum y tu semáforo no cambian.")
        }
    }

    @ViewBuilder
    private var row: some View {
        menu
        if model.planning {
            Button("Deshacer") { Task { await model.undoLast() } }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KColor.action)
                .frame(minHeight: 44)
                .disabled(model.undoSteps.isEmpty)
        }
        Spacer(minLength: 0)
        if model.planning {
            Button("Listo") { model.stopPlanning() }
                .buttonStyle(.borderedProminent).tint(KColor.actionFill)
                .frame(minHeight: 44)
        } else {
            Button("Planear") { Task { await model.startPlanning(defaultName: "Mi plan") } }
                .buttonStyle(.borderedProminent).tint(KColor.actionFill)
                .frame(minHeight: 44)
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
            if let shown = model.shownPlan {
                Button("Eliminar este plan", role: .destructive) { Task { await model.deletePlan(shown.id) } }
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

/// The semesters to paint with, within thumb reach, each with the credits it holds right now.
struct PlanPalette: View {
    let entries: [PaletteEntry]
    let pen: Int
    let onPick: (Int) -> Void
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let hint = "Elige un semestre y toca las materias para ponerlas ahí."

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // It floats over the screen, so it stops growing at a large size, like a bar; at an
            // accessibility size the sentence would cover the list, so VoiceOver says it from the
            // palette instead.
            if !typeSize.isAccessibilitySize {
                Text(Self.hint)
                    .font(.footnote)
                    .foregroundStyle(KColor.textSoft)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(KColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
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
