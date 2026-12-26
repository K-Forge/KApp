import SwiftUI

/// What a tapped course says: its name, its status, credits and semester, what it asks for before
/// it and how many courses come after it. Low on the canvas so the lit chain stays visible above
/// it, and a sheet over the Lista. Everything is the pensum's own: the names of the prerequisites
/// and the count of what it opens come from its `prerequisites`, nothing from a name or a code.
struct ChainCardView: View {
    let data: SemaphoreData
    let item: SemaphoreItem
    /// On the canvas the card carries its own border; a sheet already has its own surface.
    var framed = true
    /// For an elective slot SINU has not filled: what it has, and the way to the bank.
    var canChoose = false
    var model: SemaphoreModel?
    var onElective: (String) -> Void = { _ in }
    let onClose: () -> Void
    @State private var showingDetail = false

    var body: some View {
        let code = item.course.pensumItemCode
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.displayName)
                        .font(KType.subject)
                        .foregroundStyle(KColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(SemaphoreStyle.summary(item, semester: data.semesters[code]))
                        .font(KType.meta)
                        .foregroundStyle(KColor.textSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KColor.action)
                        .frame(width: KMetrics.buttonHeight, height: KMetrics.buttonHeight)
                }
                .accessibilityLabel("Cerrar")
            }
            Text(SemaphoreStyle.requires(data.requiredNames(code)))
                .font(KType.meta)
                .foregroundStyle(KColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(SemaphoreStyle.opens(data.opens(code)))
                .font(KType.rowTitle)
                .foregroundStyle(KColor.text)
            Button("Ver detalle") { showingDetail = true }
                .font(KType.rowTitle)
                .foregroundStyle(KColor.action)
                .frame(minHeight: KMetrics.buttonHeight, alignment: .leading)
                .accessibilityHint("Periodo, nota, créditos y horas de esta materia")
            if data.takesAnElective(item) {
                ElectiveCardSection(data: data, item: item, canChoose: canChoose, model: model) { onElective(code) }
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 8)
        .frame(maxWidth: 460, alignment: .leading)
        .background(framed ? KColor.surface : Color.clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            if framed { RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(KColor.border, lineWidth: 1) }
        }
        .accessibilityElement(children: .contain)
        .sheet(isPresented: $showingDetail) { CourseDetailView(data: data, item: item) }
    }
}
