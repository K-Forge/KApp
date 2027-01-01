import SwiftUI

/// The floor as a list: what VoiceOver and large text read instead of the drawing. Every space of
/// the floor is here, drawn or not, with its name and type; one that is not on the plan yet says so.
/// Rows wrap, never cut, and are at least 44 points tall.
struct FloorListView: View {
    let plan: FloorPlan
    var selected: String?
    /// What the floating tab bar takes at the bottom, so the last row is never under it.
    var bottomInset: CGFloat = 0
    var onSelect: (FloorSpace) -> Void = { _ in }

    @State private var query: String
    @State private var showUnidentified = false

    init(plan: FloorPlan, selected: String? = nil, bottomInset: CGFloat = 0, query: String = "",
         onSelect: @escaping (FloorSpace) -> Void = { _ in }) {
        self.plan = plan
        self.selected = selected
        self.bottomInset = bottomInset
        self.onSelect = onSelect
        _query = State(initialValue: query)
    }

    /// What was typed without the spaces around it: a blank search is no search.
    private var typed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let sections = FloorListing.sections(plan, query: typed)
        List {
            if sections.isEmpty {
                Text(plan.spaces.isEmpty ? "Este piso todavía no tiene espacios." : "No encontramos ningún espacio con «\(typed)».")
                    .font(KType.body)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            }
            ForEach(sections, id: \.id) { section in
                self.block(section)
            }
            Color.clear.frame(height: bottomInset).listRowBackground(Color.clear).accessibilityHidden(true)
        }
        .listStyle(.insetGrouped)
        // Fixed under the title, so with large text it never floats over a row.
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar por nombre, número o tipo")
    }

    @ViewBuilder
    private func block(_ section: FloorListing.Section) -> some View {
        if section.unidentified {
            DisclosureGroup(isExpanded: expanded) {
                rows(section)
            } label: {
                Text("\(section.title) (\(section.rows.count))").font(KType.section)
            }
        } else {
            SwiftUI.Section(section.title) { rows(section) }
        }
    }

    /// Open while searching, so a match among the unidentified is not hidden; closed otherwise.
    private var expanded: Binding<Bool> {
        Binding(get: { showUnidentified || !typed.isEmpty }, set: { showUnidentified = $0 })
    }

    private func rows(_ section: FloorListing.Section) -> some View {
        ForEach(section.rows) { row in
            Button {
                if let space = plan.spaces.first(where: { $0.code == row.id }) { onSelect(space) }
            } label: {
                FloorRow(row: row, floor: plan.name, selected: selected == row.id)
            }
            .buttonStyle(PressStyle())
        }
    }
}

private struct FloorRow: View {
    let row: FloorListing.Row
    let floor: String
    let selected: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.title).font(KType.rowTitle)
                if let name = row.name { Text(name).font(KType.body) }
                if let kind = row.kind { Text(kind).font(KType.body).foregroundStyle(.secondary) }
                if !row.drawn {
                    Text("Todavía no está dibujado en el plano").font(KType.meta).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            if selected { Image(systemName: "checkmark").foregroundStyle(KColor.actionFill).accessibilityHidden(true) }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    /// "Nombre, tipo, en Piso 1, todavía no está dibujado en el plano".
    private var spoken: String {
        [row.title, row.name, row.kind, "en \(floor)", row.drawn ? nil : "todavía no está dibujado en el plano"]
            .compactMap { $0 }.joined(separator: ", ")
    }
}
