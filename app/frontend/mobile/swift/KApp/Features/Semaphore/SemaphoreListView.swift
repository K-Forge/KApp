import SwiftUI

/// The semáforo as a list (#131): every semester a section, every course a row that says its name,
/// its status, its credits and its semester, with what it asks for before. For VoiceOver and for
/// large text, where a canvas that keeps one size of text cannot be read. Names are never cut, and
/// nothing is said that SINU did not say: a course with no semester has none, and what it asks for
/// is the pensum's own prerequisites.
struct SemaphoreListView<Header: View>: View {
    let data: SemaphoreData
    let onSelect: (String) -> Void
    /// What a row does when pressed, read by VoiceOver: it shows the card, or in Planear it moves the course.
    var hint = "Muestra lo que exige y lo que abre"
    /// Room at the bottom for what floats over the list, like Planear's palette.
    var bottomExtra: CGFloat = 0
    /// The light that is on in the header: the list keeps only its courses.
    var light: SemaphoreLight?
    /// Where the list stands, for the header above it.
    var onScroll: (BarScroll) -> Void = { _ in }
    /// The notice and the choice of view, which scroll away with the list so large text is not left
    /// with a screen they fill.
    @ViewBuilder var header: () -> Header

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                header()
                ForEach(data.levels.filter { !shown($0).isEmpty }, id: \.level) { level in
                    VStack(alignment: .leading, spacing: 8) {
                        // The credits of what is listed: with a light on, not those of the whole semester.
                        Text("Semestre \(romanSemester(level.level)) · \(SemaphoreStyle.credits(shown(level).reduce(0) { $0 + $1.course.credits }))")
                            .font(KType.section)
                            .foregroundStyle(KColor.text)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(shown(level), id: \.course.pensumItemCode) { item in
                            Button { onSelect(item.course.pensumItemCode) } label: {
                                Row(item: item, semester: data.semesters[item.course.pensumItemCode], data: data)
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(hint)
                        }
                    }
                }
            }
            .padding(.horizontal, KMetrics.screenPadding)
            .padding(.top, 4)
            .padding(.bottom, KMetrics.barContentPadding + bottomExtra)
            .background { ScrollWatcher { onScroll($0) } }
        }
    }

    private func shown(_ level: SemaphoreLevel) -> [SemaphoreItem] {
        level.items.filter { light == nil || light == SemaphoreLight($0.status) }
    }

    private struct Row: View {
        let item: SemaphoreItem
        let semester: Int?
        let data: SemaphoreData
        @Environment(\.colorScheme) private var scheme

        private var warnings: [String] { SemaphoreStyle.orderWarnings(item.course.pensumItemCode, in: data) }

        private var requires: [String] {
            (data.requires[item.course.pensumItemCode] ?? []).compactMap { data.item($0)?.displayName }
        }

        /// Only the mark takes the status colour: the words stay in the text colour, which always
        /// reads, and the shape of the mark says it too.
        private var tint: Color {
            switch item.status {
            case .passed: scheme == .dark ? Color(rgb: 0x6BBE6B) : KColor.passed
            case .inProgress: KColor.text
            case .failed: KColor.error
            case .eligible: KColor.subject
            default: KColor.textSoft
            }
        }

        var body: some View {
            let sem = SemesterColors.of(semester, dark: scheme == .dark)
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(semester == nil ? KColor.border : Color(rgb: sem.fill))
                    .frame(width: 5)
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.displayName)
                        .font(KType.rowTitle)
                        .foregroundStyle(KColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: SemaphoreStyle.listSymbol(item.status)).foregroundStyle(tint)
                        Text(SemaphoreStyle.text(item)).foregroundStyle(KColor.text)
                    }
                    .font(KType.link)
                    .fixedSize(horizontal: false, vertical: true)
                    Text(details)
                        .font(KType.meta)
                        .foregroundStyle(KColor.textSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    // A line out of order has no line to turn red here: the row says it, with the mark.
                    ForEach(warnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(KType.meta)
                            .foregroundStyle(KColor.error)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let elective = data.electiveText(item) {
                        Text("Electiva elegida: \(elective)")
                            .font(KType.meta)
                            .foregroundStyle(KColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                        if data.isNotOffered(item) {
                            Label(SemaphoreStyle.notOffered, systemImage: "exclamationmark.triangle.fill")
                                .font(KType.meta)
                                .foregroundStyle(KColor.error)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if !requires.isEmpty {
                        Text("Exige antes: \(requires.joined(separator: ", "))")
                            .font(KType.meta)
                            .foregroundStyle(KColor.textSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .kCard(radius: KMetrics.rowRadius)
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(SemaphoreStyle.accessibilityLabel(item, semester: semester) + data.electiveSpeech(item) + (requires.isEmpty ? "" : ", exige antes: \(requires.joined(separator: ", "))") + warnings.map { ". Atención: \($0)" }.joined())
        }

        private var details: String {
            var parts = [SemaphoreStyle.credits(item.course.credits)]
            if let semester { parts.append("semestre \(romanSemester(semester))") }
            return parts.joined(separator: " · ")
        }
    }
}
