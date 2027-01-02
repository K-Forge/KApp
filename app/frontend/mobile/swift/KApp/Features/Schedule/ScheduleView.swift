import SwiftUI

/// Horario (#133), from docs/api/schedule.openapi.yaml 2.0.2.
///
/// Inicio's band, card and class rows, as on Android. One week is read and drawn four ways: a day,
/// two days side by side, the seven days one under the other, or the month with a dot under each
/// day that has classes. A class with no room says so in its row instead of leaving the place
/// blank. Tapping a class shows its room, from the map. Nothing here changes the timetable.
struct ScheduleView: View {
    let model: ScheduleModel
    /// "Cómo llegar": the room of a class, opened on Mapa.
    var onDirections: (SpaceTarget) -> Void = { _ in }

    /// The whole timetable was read: the person has one, whatever this week answered.
    private var hasTimetable: Bool {
        if case .loaded = model.schedule { true } else { false }
    }

    var body: some View {
        BandScreen(title: "Horario", onRefresh: { await model.reload() }) {
            switch model.week {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 168)
                    .kCard(elevated: true)
            case .none:
                // The way to another week stays: a week without a timetable must not be a dead end.
                WeekCard(model: model)
                if model.view == .month, hasTimetable {
                    Views(model: model)
                } else {
                    let words = ScheduleText.noWeek(hasTimetable: hasTimetable)
                    NoticeCard(systemImage: "calendar", title: words.title, message: words.message)
                        .padding(.top, 12)
                }
            case .failed(let error):
                FailureCard(error: error) { Task { await model.load() } }
            case .loaded:
                if let readAt = model.staleSince {
                    StaleBanner(readAt: readAt, today: model.today, calendar: model.calendar)
                        .padding(.bottom, 12)
                }
                if model.refreshFailed {
                    InlineMessage(kind: .error, text: ScheduleText.refreshFailed)
                        .padding(.bottom, 12)
                }
                WeekCard(model: model)
                if case .loaded(let whole) = model.schedule, whole.isTest {
                    InlineMessage(kind: .info, text: "Horario de prueba: aún no está conectado a SINU.")
                        .padding(.top, 12)
                }
                Views(model: model)
            }
        }
        .task { await model.load() }
        .sheet(item: Binding(get: { model.openClass }, set: { if $0 == nil { model.close() } })) { occurrence in
            ClassSheet(model: model, occurrence: occurrence, onDirections: onDirections)
                .presentationDetents([.medium, .large])
        }
    }
}

extension ClassOccurrence: Identifiable {
    var id: String { "\(sectionCode)-\(startTime)-\(room ?? "")" }
}

/// The range shown, the arrows to the last and the next, and the four views in one control.
private struct WeekCard: View {
    let model: ScheduleModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The chosen view's fill slides from one to the other.
    @Namespace private var fill

    private var title: String {
        if model.view == .month { return ScheduleText.monthTitle(model.month, model.calendar) }
        let start = model.weekStart
        let end = model.calendar.adding(days: 6, to: start)
        return ScheduleText.range(start, end, model.calendar)
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                arrow("chevron.left", label: model.view == .month ? "Mes anterior" : "Semana anterior") {
                    await model.previous()
                }
                VStack(spacing: 2) {
                    Text(title)
                        .font(KType.subject)
                        .foregroundStyle(KColor.text)
                        .multilineTextAlignment(.center)
                        .contentTransition(.numericText())
                    // Hoy is an action, and it is only there when something else is open.
                    if !model.isOnToday {
                        Button { Task { await model.goToToday() } } label: {
                            Label("Hoy", systemImage: "arrow.uturn.backward")
                                .font(KType.fieldLabel)
                                .foregroundStyle(KColor.action)
                                .padding(.horizontal, 12)
                                .frame(minWidth: KMetrics.buttonHeight, minHeight: KMetrics.buttonHeight)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityHint("Vuelve al día de hoy")
                        .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity)
                arrow("chevron.right", label: model.view == .month ? "Mes siguiente" : "Semana siguiente") {
                    await model.next()
                }
            }
            views
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .kCard(elevated: true)
        .animation(reduceMotion ? nil : .snappy, value: model.view)
        .animation(reduceMotion ? nil : .snappy, value: title)
        .sensoryFeedback(.selection, trigger: model.view)
    }

    /// One row; two rows of two when the letter is large, and one under another when it is very large.
    @ViewBuilder private var views: some View {
        let kinds = Array(ScheduleViewKind.allCases)
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 4) { ForEach(kinds) { segment($0) } }
            } else if typeSize >= .xxLarge {
                VStack(spacing: 4) {
                    HStack(spacing: 4) { ForEach(kinds.prefix(2)) { segment($0) } }
                    HStack(spacing: 4) { ForEach(kinds.dropFirst(2)) { segment($0) } }
                }
            } else {
                HStack(spacing: 4) { ForEach(kinds) { segment($0) } }
            }
        }
        .padding(4)
        .background(KColor.background)
        .clipShape(RoundedRectangle(cornerRadius: KMetrics.tileRadius, style: .continuous))
    }

    private func segment(_ kind: ScheduleViewKind) -> some View {
        let selected = kind == model.view
        return Button { model.show(kind) } label: {
            Text(kind.title)
                .font(KType.link)
                .lineLimit(1)
                // The selected view is not an action, so it is not pink: the brand purple, filled.
                .foregroundStyle(selected ? Color.white : KColor.text)
                .frame(maxWidth: .infinity, minHeight: KMetrics.buttonHeight)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous)
                            .fill(KColor.selectedFill)
                            .matchedGeometryEffect(id: "view", in: fill)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(KColor.action)
                .frame(width: KMetrics.buttonHeight, height: KMetrics.buttonHeight)
                .background(Circle().fill(KColor.action.opacity(0.10)))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

/// What sits under the card: the view that was chosen.
private struct Views: View {
    let model: ScheduleModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch model.view {
            case .day:
                DayStrip(model: model)
                DayArea(model: model, days: [model.selectedDay])
            case .twoDays:
                DayStrip(model: model)
                // The chosen day and the next; from Sunday, Saturday and Sunday, so it stays in the week.
                let first = min(model.selectedDay, 5)
                DayArea(model: model, days: [first, first + 1])
            case .week:
                let withClasses = (0..<7).filter { !model.classes(onWeekday: $0).isEmpty }
                ForEach(withClasses, id: \.self) { day in
                    Text(heading(day))
                        .font(KType.section)
                        .foregroundStyle(KColor.text)
                        .padding(.top, 18)
                        .accessibilityAddTraits(.isHeader)
                    DayColumn(classes: model.classes(onWeekday: day), compact: false, model: model, weekday: day)
                }
                if withClasses.isEmpty {
                    Text("Sin clases esta semana.")
                        .font(KType.body)
                        .foregroundStyle(KColor.textSoft)
                        .padding(.top, 18)
                }
            case .month:
                MonthCalendar(model: model)
            }
        }
        .padding(.top, 4)
    }

    private func heading(_ day: Int) -> String {
        let date = model.calendar.adding(days: day, to: model.weekStart)
        return "\(ScheduleText.weekdays[day]) \(model.calendar.dayOfMonth(date))"
    }
}

/// The seven days of the week on screen, to pick the one the day views start on. All seven fit:
/// when large text leaves no room for them, the strip scrolls rather than cutting the last one.
private struct DayStrip: View {
    let model: ScheduleModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The chosen day's fill slides from one day to the next.
    @Namespace private var fill

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // The strip scrolls: the chosen day is brought into sight, Sunday included.
                ScrollViewReader { scroller in
                    ScrollView(.horizontal, showsIndicators: false) { row.padding(.horizontal, 2) }
                        .onAppear { scroller.scrollTo(model.selectedDay, anchor: .center) }
                        .onChange(of: model.selectedDay) { _, day in
                            withAnimation(reduceMotion ? nil : .snappy) { scroller.scrollTo(day, anchor: .center) }
                        }
                }
            } else {
                row
            }
        }
        .padding(.top, 12)
        .animation(reduceMotion ? nil : .snappy, value: model.selectedDay)
        .sensoryFeedback(.selection, trigger: model.selectedDay)
    }

    private var row: some View {
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { day in
                let selected = day == model.selectedDay
                let date = model.calendar.adding(days: day, to: model.weekStart)
                let isToday = model.calendar.isSameDay(date, model.today)
                Button { model.select(day: day) } label: {
                    VStack(spacing: 2) {
                        Text(ScheduleText.weekdayShort[day]).font(KType.label).lineLimit(1).minimumScaleFactor(0.8)
                        Text("\(model.calendar.dayOfMonth(date))").font(KType.rowTitle)
                        // Today is marked with a dot, not a colour: it has to read without colour.
                        Circle().fill(isToday ? (selected ? Color.white : KColor.brandText) : Color.clear).frame(width: 5, height: 5).padding(.bottom, 4)
                    }
                    .foregroundStyle(selected ? Color.white : KColor.text)
                    .frame(minWidth: typeSize.isAccessibilitySize ? 76 : 44, maxWidth: .infinity, minHeight: KMetrics.buttonHeight + 10)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous)
                        shape.fill(KColor.surface)
                        if selected { shape.fill(KColor.selectedFill).matchedGeometryEffect(id: "day", in: fill) }
                    }
                }
                .buttonStyle(PressStyle())
                .id(day)
                .accessibilityLabel("\(ScheduleText.weekdays[day]) \(model.calendar.dayOfMonth(date))\(isToday ? ", hoy" : "")")
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
    }
}

struct DayColumn: View {
    let classes: [ClassOccurrence]
    let compact: Bool
    let model: ScheduleModel
    /// The weekday of this column (0 is Monday), to know whether it is today.
    var weekday: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(warnings, id: \.target.id) { warning in
                InlineMessage(kind: .info, text: warning.text)
            }
            if classes.isEmpty {
                Text("Sin clases")
                    .font(KType.body)
                    .foregroundStyle(KColor.textSoft)
            }
            ForEach(classes) { occurrence in
                ClassRow(model: model, occurrence: occurrence, compact: compact)
            }
        }
        .padding(.top, 10)
        .task(id: classes.map(\.id)) { await model.walks.ensure(day: classes) }
        .task(id: RoomNames.askKey(classes)) { await model.rooms.ensure(day: classes) }
        .task(id: classes.map(\.id)) { await model.nameBuildings(of: classes) }
    }

    /// "Es probable que llegues tarde": the gap before a class is shorter than the walk to its building.
    private var warnings: [Leave.Warning] {
        Leave.warnings(classes, walks: model.walks.minutes, nowMinute: weekday.flatMap { model.nowMinute(onWeekday: $0) })
    }
}

/// One class on its subject's colour rail, the colour the API assigns. The room line is always
/// there: "Sin salón asignado" in italics when SINU has none for that stretch.
private struct ClassRow: View {
    let model: ScheduleModel
    let occurrence: ClassOccurrence
    let compact: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button { model.open(occurrence) } label: {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(Color(apiHex: occurrence.color))
                    .frame(width: 5)
                // The hours in their own column; above the name when it is narrow or the letter is large.
                let stacked = compact || typeSize.isAccessibilitySize
                let layout = stacked
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                layout {
                    times(stacked: stacked)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(CourseName.shown(occurrence.courseName))
                            .font(compact ? KFont.fixed(13, weight: .semibold) : KType.rowTitle)
                            .foregroundStyle(KColor.text)
                            .lineLimit(compact ? 3 : 2)
                            .multilineTextAlignment(.leading)
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            if occurrence.room != nil, !compact {
                                Image(systemName: "mappin")
                                    .font(.system(size: 13, weight: .bold))
                                    .accessibilityHidden(true)
                            }
                            Text(compact ? roomLine : model.shortRoomLine(of: occurrence))
                                .accessibilityLabel(roomLine)
                                .font(KType.label)
                                .italic(occurrence.room == nil)
                                // A long place goes to another line instead of being cut.
                                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(KColor.textSoft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !compact {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(KColor.iconIdle)
                        .padding(.trailing, 12)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 64)
            .kCard(radius: KMetrics.rowRadius)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }

    @ViewBuilder private func times(stacked: Bool) -> some View {
        if stacked {
            Text("\(occurrence.startTime) – \(occurrence.endTime)")
                .font(KFont.text(.caption, weight: .semibold))
                .foregroundStyle(KColor.textSoft)
        } else {
            VStack(alignment: .trailing, spacing: 2) {
                Text(occurrence.startTime)
                    .font(KType.rowTitle)
                    .foregroundStyle(KColor.text)
                Text(occurrence.endTime)
                    .font(KType.label)
                    .foregroundStyle(KColor.textSoft)
            }
            .monospacedDigit()
            .fixedSize()
        }
    }

    private var roomLine: String {
        model.roomLine(of: occurrence, compact: compact)
    }
}

/// The words of a class's sheet that are built, not literal: the same as Android's.
enum ClassSheetText {
    /// What the sheet says when the room cannot be placed: Android's sentences.
    static let noRoom = "SINU todavía no tiene un salón asignado para esta clase en estas fechas."
    static let notMapped = "Esta sede todavía no está en el mapa."
    static let notOnMap = "Este salón todavía no está en el mapa."
    static let failed = "No pudimos buscar el salón en el mapa."

    /// "17070 · grupo 51".
    static func codeAndGroup(code: String, group: String) -> String { "\(code) · grupo \(group)" }
}

/// The Mes view: the month in rows of seven, a dot under each day with classes, one per class up
/// to three, and today in the brand's colour. Tapping a day opens it in Día.
private struct MonthCalendar: View {
    let model: ScheduleModel

    var body: some View {
        let marks = model.monthMarks
        VStack(spacing: 4) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { day in
                    Text(ScheduleText.weekdayShort[day])
                        .font(KType.label)
                        .foregroundStyle(KColor.textSoft)
                        .frame(maxWidth: .infinity)
                }
            }
            ForEach(Array(model.calendar.monthGrid(model.month).enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { column in
                        if let date = row[column] {
                            cell(date, classes: marks[date] ?? 0)
                        } else {
                            Color.clear.frame(maxWidth: .infinity, minHeight: 48)
                        }
                    }
                }
            }
        }
        .padding(.top, 12)
    }

    private func cell(_ date: Date, classes: Int) -> some View {
        let isToday = model.calendar.isSameDay(date, model.today)
        let day = model.calendar.dayOfMonth(date)
        return Button { Task { await model.openDay(date) } } label: {
            VStack(spacing: 3) {
                Text("\(day)")
                    .font(KFont.text(.subheadline, weight: classes > 0 || isToday ? .semibold : .regular))
                    .foregroundStyle(isToday ? Color.white : KColor.text)
                HStack(spacing: 3) {
                    ForEach(0..<min(classes, 3), id: \.self) { _ in
                        Circle().fill(isToday ? Color.white : KColor.subject).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 8)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(isToday ? KColor.selectedFill : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(ScheduleText.monthDay(date, classes: classes, isToday: isToday, model.calendar))
    }
}

/// A class and where it is: what it takes to get there in sight (hour, room, building, who teaches and
/// "Cómo llegar"), the rest folded under "Más".
struct ClassSheet: View {
    let model: ScheduleModel
    let occurrence: ClassOccurrence
    var onDirections: (SpaceTarget) -> Void = { _ in }

    @Environment(\.dynamicTypeSize) private var typeSize

    /// The map's answer for the room, when it has one.
    private var space: SpaceDetail? {
        if case .ready(let space) = model.room { space } else { nil }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(CourseName.shown(occurrence.courseName))
                    .font(KType.subject)
                    .foregroundStyle(KColor.text)
                    .accessibilityAddTraits(.isHeader)
                let blocks = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 8))
                blocks {
                    block("clock", "Hora", "\(occurrence.startTime) – \(occurrence.endTime)")
                    if let room = RoomText.shown(
                        room: occurrence.room, doorCode: space?.doorCode,
                        name: space?.name ?? model.rooms.name(for: occurrence)
                    ) {
                        block("door.left.hand.open", "Salón", room)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                if let space {
                    line("building.2", "Edificio y piso", "\(space.building.name) · \(space.floor.name)")
                } else {
                    line("building.2", "Sede", model.place(of: occurrence))
                }
                line("person", "Docente", occurrence.professor)
                status
                more
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(KColor.background)
    }

    /// Why there is no way to get there, or the way.
    @ViewBuilder private var status: some View {
        switch model.room {
        case .noRoom:
            note(ClassSheetText.noRoom)
        case .notMapped:
            note(ClassSheetText.notMapped)
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .notOnMap:
            note(ClassSheetText.notOnMap)
        case .failed:
            note(ClassSheetText.failed)
            Button("Reintentar") { model.open(occurrence) }.frame(minHeight: 44)
        case .ready(let space):
            // UNKNOWN must not be shown as either answer: most rooms are not checked yet.
            switch space.effectiveAccessibility {
            case "STEP_FREE": line("figure.roll", "Acceso", "Sin escaleras")
            case "STAIRS_ONLY": line("figure.stairs", "Acceso", "Solo por escaleras")
            default: EmptyView()
            }
            if let text = space.note { note(text) }
            // Only when the map itself answered with this room: it opens the building and floor the map names.
            Button { onDirections(space.target) } label: {
                Label("Cómo llegar", systemImage: "location.fill")
                    .font(KType.rowTitle)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(KColor.actionFill)
        }
    }

    private var more: some View {
        DisclosureGroup("Más") {
            VStack(alignment: .leading, spacing: 0) {
                detail("Grupo", ClassSheetText.codeAndGroup(code: occurrence.sinuCode, group: occurrence.group))
                detail("Duración", occurrence.blocks == 1 ? "1 bloque de 45 min" : "\(occurrence.blocks) bloques de 45 min")
                if let space {
                    // Not again when the block above already says it.
                    if let name = space.name, space.doorCode != nil || !RoomText.isRoomCode(occurrence.room ?? "") {
                        detail("Nombre", name)
                    }
                    if let type = space.typeName { detail("Tipo", type) }
                    if let capacity = space.capacity { detail("Capacidad", "\(capacity)") }
                }
            }
            .padding(.top, 4)
        }
        .font(KType.link)
        .tint(KColor.brandText)
    }

    /// The two things looked for first, large, each under its icon.
    private func block(_ symbol: String, _ label: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 18))
                .foregroundStyle(KColor.brandText)
            Text(value)
                .font(KType.subject)
                .foregroundStyle(KColor.text)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .kCard(radius: KMetrics.rowRadius)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }

    private func line(_ symbol: String, _ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(KColor.brandText)
                .frame(width: 24)
            Text(value)
                .font(KType.body)
                .foregroundStyle(KColor.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }

    private func detail(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(KType.body).foregroundStyle(KColor.textSoft)
            Spacer(minLength: 16)
            Text(value)
                .font(KFont.text(.subheadline, weight: .medium))
                .foregroundStyle(KColor.text)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 3)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(KType.body)
            .italic()
            .foregroundStyle(KColor.textSoft)
    }
}

/// The words of Horario that depend on the calendar, as Colombia writes them.
enum ScheduleText {
    /// What a week the server has no timetable for says: one thing to who has a timetable, another to who has none.
    static func noWeek(hasTimetable: Bool) -> (title: String, message: String) {
        hasTimetable
            ? ("Sin horario para esta semana", "No llegó un horario para esta semana. Con las flechas puedes ver otra.")
            : ("Todavía no tienes horario", "SINU no tiene un horario tuyo para este periodo. Si ya te matriculaste, aparecerá aquí solo.")
    }

    static let refreshFailed = "No pudimos actualizar el horario. Mostramos el que ya habíamos leído."

    /// What VoiceOver says of a day of the month: "Lunes 21 de septiembre, hoy, 2 clases".
    static func monthDay(_ date: Date, classes: Int, isToday: Bool, _ calendar: ScheduleCalendar) -> String {
        let month = calendar.calendar.component(.month, from: date)
        let day = "\(weekdays[calendar.weekdayIndex(date)]) \(calendar.dayOfMonth(date)) de \(months[month - 1])"
        let count = classes == 0 ? "sin clases" : classes == 1 ? "1 clase" : "\(classes) clases"
        return [day, isToday ? "hoy" : nil, count].compactMap { $0 }.joined(separator: ", ")
    }

    static let weekdays = ["Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo"]
    static let weekdayShort = ["Lun", "Mar", "Mié", "Jue", "Vie", "Sáb", "Dom"]
    private static let months = [
        "enero", "febrero", "marzo", "abril", "mayo", "junio",
        "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre",
    ]

    /// "Septiembre 2026".
    static func monthTitle(_ month: Date, _ calendar: ScheduleCalendar) -> String {
        let parts = calendar.calendar.dateComponents([.year, .month], from: month)
        let name = months[(parts.month ?? 1) - 1]
        return "\(name.prefix(1).uppercased())\(name.dropFirst()) \(parts.year ?? 0)"
    }

    /// "21 sep – 27 sep".
    static func range(_ start: Date, _ end: Date, _ calendar: ScheduleCalendar) -> String {
        func short(_ date: Date) -> String {
            let month = calendar.calendar.component(.month, from: date)
            return "\(calendar.dayOfMonth(date)) \(months[month - 1].prefix(3))"
        }
        return "\(short(start)) – \(short(end))"
    }
}
