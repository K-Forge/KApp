import SwiftUI

/// Horario's header, "semana viva": the day in large, what it holds, the seven days of the week with a
/// bar per class, and the four views. The week is the day picker, so there is no band and no strip
/// under it. Once the hours or the list are moved the bars fold away, to give the timetable the room.
struct ScheduleHeader: View {
    let model: ScheduleModel
    @Binding var collapsed: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var title: String { ScheduleText.headline(model) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            top
            // The month has its own grid of days.
            if model.view != .month {
                WeekBars(model: model, collapsed: collapsed)
            }
            ViewSwitch(model: model)
        }
        .padding(.horizontal, KMetrics.screenPadding)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KColor.background)
        .animation(reduceMotion ? nil : .snappy, value: collapsed)
        .animation(reduceMotion ? nil : .snappy, value: title)
        .animation(reduceMotion ? nil : .snappy, value: model.view)
        .sensoryFeedback(.selection, trigger: model.view)
        .sensoryFeedback(.selection, trigger: model.selectedDay)
    }

    /// The title beside the arrows; above them when the letter is too large for one row.
    @ViewBuilder private var top: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                words
                moves
            }
        } else {
            HStack(spacing: 8) {
                words
                moves
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(KFont.fixed(30, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(KColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .accessibilityAddTraits(.isHeader)
            if let summary = ScheduleText.summary(model) {
                Text(summary)
                    .font(KType.meta)
                    .foregroundStyle(KColor.textSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { collapsed = false }
    }

    private var moves: some View {
        HStack(spacing: 8) {
            // Hoy is an action, and it is only there when something else is open.
            if !model.isOnToday {
                Button { Task { await model.goToToday() } } label: {
                    Text("Hoy")
                        .font(KType.fieldLabel)
                        .foregroundStyle(KColor.action)
                        .padding(.horizontal, 12)
                        .frame(minWidth: KMetrics.buttonHeight, minHeight: KMetrics.buttonHeight)
                        .background(Capsule().fill(KColor.action.opacity(0.10)))
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityHint("Vuelve al día de hoy")
                .transition(.opacity)
            }
            arrow("chevron.left", label: model.view == .month ? "Mes anterior" : "Semana anterior") {
                await model.previous()
            }
            arrow("chevron.right", label: model.view == .month ? "Mes siguiente" : "Semana siguiente") {
                await model.next()
            }
        }
    }

    private func arrow(_ symbol: String, label: String, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(KColor.action)
                .frame(width: KMetrics.buttonHeight, height: KMetrics.buttonHeight)
                .background(Circle().fill(KColor.surface))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

/// The seven days, each with how loaded it is: a bar per class in its subject's colour, as tall as it
/// lasts. All seven fit; when large text leaves no room for them the row scrolls instead.
private struct WeekBars: View {
    let model: ScheduleModel
    let collapsed: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    /// The chosen day's fill slides from one day to the next.
    @Namespace private var fill

    private var barsHeight: CGFloat { typeSize.isAccessibilitySize || collapsed ? 0 : 52 }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // The row scrolls: the chosen day is brought into sight, Sunday included.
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
        .animation(reduceMotion ? nil : .snappy, value: model.selectedDay)
    }

    private var row: some View {
        HStack(spacing: 5) {
            ForEach(0..<7, id: \.self) { day in cell(day).id(day) }
        }
    }

    private func cell(_ day: Int) -> some View {
        // 2 días shows a pair, so both are marked; each fill slides on its own.
        let shown = LoadBars.shown(selected: model.selectedDay, view: model.view)
        let selected = shown.contains(day)
        let date = model.calendar.adding(days: day, to: model.weekStart)
        let isToday = model.calendar.isSameDay(date, model.today)
        let classes = model.classes(onWeekday: day)
        return Button { pick(day, date) } label: {
            VStack(spacing: 2) {
                if barsHeight > 0 {
                    bars(classes, selected: selected)
                        .frame(height: barsHeight, alignment: .bottom)
                        .padding(.bottom, 2)
                }
                Text(ScheduleText.weekdayShort[day])
                    .font(KType.label)
                    .foregroundStyle(selected ? Color.white.opacity(0.8) : KColor.textSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\(model.calendar.dayOfMonth(date))")
                    .font(KType.rowTitle)
                    .foregroundStyle(selected ? Color.white : KColor.text)
                // Today is marked with a dot, not a colour: it has to read without colour.
                Circle()
                    .fill(isToday ? (selected ? Color.white : KColor.brandText) : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .padding(.vertical, 6)
            .frame(minWidth: typeSize.isAccessibilitySize ? 76 : 40, maxWidth: .infinity, minHeight: KMetrics.buttonHeight)
            .background {
                let shape = RoundedRectangle(cornerRadius: KMetrics.tileRadius, style: .continuous)
                shape.fill(KColor.surface)
                if selected { shape.fill(KColor.selectedFill).matchedGeometryEffect(id: day - (shown.first ?? 0), in: fill) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(ScheduleText.barDay(day, date, classes: classes.count, isToday: isToday, model.calendar))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func bars(_ classes: [ClassOccurrence], selected: Bool) -> some View {
        let heights = LoadBars.heights(blocks: classes.map(\.blocks), limit: barsHeight)
        // The first class of the day on top, as the hours read.
        return VStack(spacing: LoadBars.gap) {
            ForEach(classes.indices, id: \.self) { index in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Color(hex: LoadBars.paint(classes[index].color, selected: selected, dark: scheme == .dark)))
                    .frame(width: 12, height: heights[index])
            }
        }
        .accessibilityHidden(true)
    }

    /// In Semana a day opens in Día; in the day views it is the day they start on.
    private func pick(_ day: Int, _ date: Date) {
        if model.view == .week {
            Task { await model.openDay(date) }
        } else {
            model.select(day: day)
        }
    }
}

/// Which days of the week are marked, and how tall and what colour the bar of each class is.
enum LoadBars {
    /// The chosen day; in 2 días, it and the next, or Saturday and Sunday from either of them.
    static func shown(selected: Int, view: ScheduleViewKind) -> [Int] {
        guard view == .twoDays else { return [selected] }
        let first = min(selected, 5)
        return [first, first + 1]
    }

    /// The subject's colour, unless it is lost on what is behind it: a purple on the chosen day's purple
    /// is painted white, and in dark a deep colour on the dark card is lightened halfway to white.
    static func paint(_ hex: String?, selected: Bool, dark: Bool) -> UInt32 {
        let own = Color.hexValue(hex) ?? 0x539392
        if selected {
            return contrast(own, dark ? 0x6B3A85 : 0x522567) < 1.6 ? 0xFFFFFF : own
        }
        guard dark, contrast(own, 0x1F1A26) < 2 else { return own }
        return [16, 8, 0].reduce(0) { mixed, shift in mixed | ((((own >> shift) & 0xFF) + 0xFF) / 2) << shift }
    }

    /// WCAG's contrast ratio between two colours.
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ value: UInt32) -> Double {
            func channel(_ shift: UInt32) -> Double {
                let c = Double((value >> shift) & 0xFF) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
        }
        let (one, other) = (luminance(a), luminance(b))
        return (max(one, other) + 0.05) / (min(one, other) + 0.05)
    }

    /// Points for one 45-minute block.
    static let block: CGFloat = 9
    static let gap: CGFloat = 2

    /// A bar per class, as tall as it lasts; when a day does not fit in `limit` they all shrink alike.
    static func heights(blocks: [Int], limit: CGFloat) -> [CGFloat] {
        let wanted = blocks.map { CGFloat(max($0, 1)) * block }
        let total = wanted.reduce(0, +)
        let room = limit - gap * CGFloat(max(blocks.count - 1, 0))
        guard total > room, total > 0 else { return wanted }
        return wanted.map { $0 * max(room, 0) / total }
    }
}

/// Día, 2 días, Semana and Mes in one control: one row, two rows of two when the letter is large, and
/// one under another when it is very large.
private struct ViewSwitch: View {
    let model: ScheduleModel
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The chosen view's fill slides from one to the other.
    @Namespace private var fill

    var body: some View {
        let kinds = Array(ScheduleViewKind.allCases)
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 2) { ForEach(kinds) { segment($0) } }
            } else if typeSize >= .xxLarge {
                VStack(spacing: 2) {
                    HStack(spacing: 2) { ForEach(kinds.prefix(2)) { segment($0) } }
                    HStack(spacing: 2) { ForEach(kinds.dropFirst(2)) { segment($0) } }
                }
            } else {
                HStack(spacing: 2) { ForEach(kinds) { segment($0) } }
            }
        }
        .padding(3)
        .background(KColor.borderSoft)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func segment(_ kind: ScheduleViewKind) -> some View {
        let selected = kind == model.view
        return Button { model.show(kind) } label: {
            Text(kind.title)
                .font(KType.link)
                .lineLimit(1)
                .foregroundStyle(selected ? KColor.text : KColor.textSoft)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background {
                    if selected {
                        Capsule()
                            .fill(KColor.surface)
                            .shadow(color: Color.black.opacity(0.12), radius: 3, y: 2)
                            .matchedGeometryEffect(id: "view", in: fill)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

extension ScheduleText {
    /// The header's large line: the day, the pair of days, the week or the month on screen.
    @MainActor
    static func headline(_ model: ScheduleModel) -> String {
        switch model.view {
        case .day:
            let date = model.selectedDate
            return "\(weekdays[model.calendar.weekdayIndex(date)]) \(model.calendar.dayOfMonth(date))"
        case .twoDays:
            let first = model.calendar.adding(days: min(model.selectedDay, 5), to: model.weekStart)
            return span(first, model.calendar.adding(days: 1, to: first), model.calendar)
        case .week:
            return span(model.weekStart, model.calendar.adding(days: 6, to: model.weekStart), model.calendar)
        case .month:
            return monthTitle(model.month, model.calendar)
        }
    }

    /// What the days on screen hold, once the week is read; the month says it with its dots.
    @MainActor
    static func summary(_ model: ScheduleModel) -> String? {
        guard case .loaded = model.week else { return nil }
        switch model.view {
        case .day:
            let classes = model.classes(onWeekday: model.selectedDay)
            return load(classes.count, leaving: classes.map(\.endTime).max())
        case .twoDays:
            let first = min(model.selectedDay, 5)
            return load(model.classes(onWeekday: first).count + model.classes(onWeekday: first + 1).count, leaving: nil)
        case .week:
            return load((0..<7).reduce(0) { $0 + model.classes(onWeekday: $1).count }, leaving: nil)
        case .month:
            return nil
        }
    }

    /// "2 clases · sales 20:00".
    static func load(_ classes: Int, leaving: String?) -> String {
        guard classes > 0 else { return "Sin clases" }
        let count = classes == 1 ? "1 clase" : "\(classes) clases"
        return [count, leaving.map { "sales \($0)" }].compactMap { $0 }.joined(separator: " · ")
    }

    /// "14 – 15 ene", or both months when they differ: "31 ago – 6 sep".
    static func span(_ start: Date, _ end: Date, _ calendar: ScheduleCalendar) -> String {
        let full = range(start, end, calendar)
        guard calendar.calendar.isDate(start, equalTo: end, toGranularity: .month) else { return full }
        return "\(calendar.dayOfMonth(start)) – \(full.components(separatedBy: " – ").last ?? full)"
    }

    /// What VoiceOver says of a day of the week: "Lunes 21, hoy, 2 clases".
    static func barDay(_ day: Int, _ date: Date, classes: Int, isToday: Bool, _ calendar: ScheduleCalendar) -> String {
        let count = classes == 0 ? "sin clases" : classes == 1 ? "1 clase" : "\(classes) clases"
        return ["\(weekdays[day]) \(calendar.dayOfMonth(date))", isToday ? "hoy" : nil, count].compactMap { $0 }.joined(separator: ", ")
    }
}
