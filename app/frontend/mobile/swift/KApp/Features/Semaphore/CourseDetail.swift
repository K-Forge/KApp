import SwiftUI

/// One line of a course's detail: what it is and what SINU or the pensum says.
struct DetailRow: Equatable, Identifiable {
    let label: String
    let value: String
    var id: String { label }
}

/// What a course's detail says (#468, row 6), the same as Android's: SINU's own status, the period,
/// the grade, credits, weekly hours, area and, once SINU filled an elective slot, the slot. Only
/// what the contract gives; the grade and the status are SINU's and nothing here writes them.
enum CourseDetail {

    static let fromSinu = "El estado y la nota vienen de SINU. KApp no los cambia."

    /// `"20262"` is `"2026-2"`; anything else is said as it came.
    static func period(_ period: String) -> String {
        guard period.count == 5, period.allSatisfy(\.isNumber), let semester = period.last, semester == "1" || semester == "2" else { return period }
        return "\(period.prefix(4))-\(semester)"
    }

    /// A grade on the `0...50` scale as it is read: 41 is `"4,1"`.
    static func grade(_ grade: Int) -> String { "\(grade / 10),\(grade % 10)" }

    /// Weekly hours, whole or with a half: `4` is `"4"`, `4.5` is `"4,5"`. A decimal, never an integer.
    static func hours(_ hours: Double) -> String {
        hours.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(hours)) : String(hours).replacingOccurrences(of: ".", with: ",")
    }

    static func rows(_ item: SemaphoreItem, areas: [PensumArea]) -> [DetailRow] {
        var rows: [DetailRow] = []
        if let sinu = item.entry?.sinuStatus, !sinu.isEmpty { rows.append(DetailRow(label: "Estado en SINU", value: sinu)) }
        if let period = item.entry?.period { rows.append(DetailRow(label: "Periodo", value: Self.period(period))) }
        if let grade = item.entry?.grade { rows.append(DetailRow(label: "Nota", value: Self.grade(grade))) }
        rows.append(DetailRow(label: "Créditos", value: String(item.course.credits)))
        rows.append(DetailRow(label: "Horas por semana", value: hours(item.course.weeklyHours)))
        if let area = areas.first(where: { $0.code == item.course.area }) { rows.append(DetailRow(label: "Área", value: area.name)) }
        // Only once SINU filled the slot: the title is then the course, and this names the slot.
        if item.course.isElectiveSlot, item.entry?.resolvedName != nil {
            rows.append(DetailRow(label: "Espacio de electiva", value: CourseName.shown(item.course.name)))
        }
        return rows
    }
}

/// The sheet "Ver detalle" opens from a tapped course.
struct CourseDetailView: View {
    let data: SemaphoreData
    let item: SemaphoreItem
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.displayName)
                            .font(KType.subject)
                            .foregroundStyle(KColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        if let code = item.displayCode {
                            Text(code).font(KType.meta).foregroundStyle(KColor.textSoft)
                        }
                    }
                    Spacer(minLength: 8)
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(KColor.action)
                            .frame(width: KMetrics.buttonHeight, height: KMetrics.buttonHeight)
                    }
                    .accessibilityLabel("Cerrar")
                }
                Text(SemaphoreStyle.text(item))
                    .font(KType.rowTitle)
                    .foregroundStyle(KColor.text)
                    .padding(.bottom, 4)
                ForEach(CourseDetail.rows(item, areas: data.pensum.areas)) { row in
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                    layout {
                        Text(row.label).foregroundStyle(KColor.textSoft)
                        if !typeSize.isAccessibilitySize { Spacer(minLength: 12) }
                        Text(row.value).fontWeight(.medium).foregroundStyle(KColor.text)
                            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                    }
                    .font(KType.meta)
                    .padding(.vertical, 3)
                    .accessibilityElement(children: .combine)
                }
                Text(CourseDetail.fromSinu)
                    .font(KType.label)
                    .foregroundStyle(KColor.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
            .padding(.horizontal, KMetrics.screenPadding)
            .padding(.vertical, 20)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(KColor.surface)
    }
}
