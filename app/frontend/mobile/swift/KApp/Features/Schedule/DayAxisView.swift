import SwiftUI

extension ScheduleModel {
    /// The axis of the week on screen: from its first class to its last, the same for every day, so
    /// that swiping from one day to the next does not move the hours.
    var axis: TimeAxis? { TimeAxis(classes: (0..<7).flatMap { classes(onWeekday: $0) }) }
}

/// The days the Día and 2 días views show, on a time axis, swipeable to the day before and after.
///
/// With large text the axis gives way to the list of classes: a row has to grow with its text, and a
/// row that is as tall as its class cannot. It does so from xxxLarge, like Android, which switches at
/// a font scale of 1.3: xxxLarge is 1.35 and xxLarge 1.23.
struct DayArea: View {
    let model: ScheduleModel
    /// Weekday indices, 0 being Monday: one for Día, two for 2 días.
    let days: [Int]
    /// Where the hours stand as they are moved.
    var onScroll: (BarScroll) -> Void = { _ in }
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize >= .xxxLarge {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(days, id: \.self) { day in
                        if days.count > 1 {
                            Text("\(ScheduleText.weekdays[day]) \(dayNumber(day))")
                                .font(KType.rowTitle)
                                .foregroundStyle(KColor.text)
                                .padding(.top, 12)
                        }
                        DayColumn(classes: model.classes(onWeekday: day), compact: false, model: model, weekday: day)
                    }
                }
            } else if let axis = model.axis {
                VStack(alignment: .leading, spacing: 8) {
                    WalkWarnings(model: model, days: days)
                    TimelineView(.everyMinute) { context in
                        AxisDays(model: model, axis: axis, days: days, now: AppClock.at(context.date), onScroll: onScroll)
                    }
                }
            } else {
                Text("Sin clases esta semana.")
                    .font(KType.body)
                    .foregroundStyle(KColor.textSoft)
                    .padding(.top, 18)
            }
        }
        .settlesIn(on: model.selectedDay)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        // A swipe to either side moves a day. It only counts when it is mostly sideways, so scrolling is left alone.
        .simultaneousGesture(
            DragGesture(minimumDistance: 24).onEnded { drag in
                guard abs(drag.translation.width) > 70, abs(drag.translation.width) > abs(drag.translation.height) * 1.5
                else { return }
                Task { await model.swipe(by: drag.translation.width < 0 ? 1 : -1) }
            }
        )
        .accessibilityAction(named: "Día siguiente") { Task { await model.swipe(by: 1) } }
        .accessibilityAction(named: "Día anterior") { Task { await model.swipe(by: -1) } }
    }

    private func dayNumber(_ day: Int) -> Int {
        model.calendar.dayOfMonth(model.calendar.adding(days: day, to: model.weekStart))
    }
}

/// "Es probable que llegues tarde", above the axis and fixed: the axis opens at the current hour, so a
/// header inside it would scroll out of sight. One box per class of the days shown whose gap is shorter
/// than the walk between buildings.
private struct WalkWarnings: View {
    let model: ScheduleModel
    let days: [Int]

    var body: some View {
        let shown = days.flatMap { day in
            Leave.warnings(model.classes(onWeekday: day), walks: model.walks.minutes, nowMinute: model.nowMinute(onWeekday: day))
        }
        VStack(alignment: .leading, spacing: 8) {
            ForEach(shown, id: \.target.id) { InlineMessage(kind: .info, text: $0.text) }
        }
        .padding(.top, shown.isEmpty ? 0 : 12)
        .task(id: days.flatMap { model.classes(onWeekday: $0).map(\.id) }) {
            for day in days { await model.walks.ensure(day: model.classes(onWeekday: day)) }
        }
        .task(id: RoomNames.askKey(days.flatMap { model.classes(onWeekday: $0) })) {
            await model.rooms.ensure(day: days.flatMap { model.classes(onWeekday: $0) })
        }
    }
}

/// The axis itself: hours down the left, one column per day, a line at the time now.
private struct AxisDays: View {
    let model: ScheduleModel
    let axis: TimeAxis
    let days: [Int]
    let now: Date
    let onScroll: (BarScroll) -> Void

    /// Points per minute: an hour is 64 pt, so a 45-minute class still holds a name and a room.
    private let scale: CGFloat = 64.0 / 60.0
    private let gutter: CGFloat = 44

    private var nowMinute: Int {
        let parts = model.calendar.calendar.dateComponents([.hour, .minute], from: now)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// Against the clock that draws the line, not `model.today`, which only moves when the app returns
    /// to the foreground: past midnight with the app open the line would otherwise jump to yesterday.
    private func isToday(_ day: Int) -> Bool {
        model.calendar.isSameDay(model.calendar.adding(days: day, to: model.weekStart), now)
    }

    /// Where the days open, decided by `TimeAxis.openingOffset`.
    private var focusMinute: Int {
        axis.openingOffset(
            classesPerDay: days.map { model.classes(onWeekday: $0) },
            nowMinute: days.contains(where: isToday) ? nowMinute : nil
        )
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 6) {
                if days.count > 1 {
                    HStack(spacing: 0) {
                        Color.clear.frame(width: gutter)
                        ForEach(days, id: \.self) { day in
                            Text("\(ScheduleText.weekdayShort[day]) \(model.calendar.dayOfMonth(model.calendar.adding(days: day, to: model.weekStart)))")
                                .font(KType.rowTitle)
                                .foregroundStyle(KColor.text)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                // The hours scroll by themselves, so that opening at the current one leaves the header where it is.
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        grid
                        columns
                        nowLine
                    }
                    .frame(height: CGFloat(axis.length) * scale, alignment: .top)
                    .padding(.vertical, 8)
                    // Invisible marks; the one at the day's focus is scrolled to. Measured from the very top of
                    // what scrolls, so that opening on the first class leaves its hour and its edge whole.
                    .overlay(alignment: .topLeading) {
                        VStack(spacing: 0) {
                            Color.clear.frame(width: 1, height: max(CGFloat(focusMinute) * scale - 12, 0))
                            Color.clear.frame(width: 1, height: 1).id("focus")
                        }
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                    .background { ScrollWatcher(report: onScroll) }
                }
                // These hours take the drag, so pull to refresh has to be theirs too.
                .refreshable { await model.reload() }
                // Down to just above the floating bar: the page is what the header leaves.
                .containerRelativeFrame(.vertical) { page, _ in
                    min(CGFloat(axis.length) * scale + 16, max(page - KMetrics.barContentPadding - 12, 320))
                }
            }
            .padding(.top, 12)
            .onAppear { openAtFocus(proxy) }
            .onChange(of: model.selectedDay) { _, _ in openAtFocus(proxy) }
        }
    }

    private func openAtFocus(_ proxy: ScrollViewProxy) {
        proxy.scrollTo("focus", anchor: .top)
    }

    private var grid: some View {
        ZStack(alignment: .topLeading) {
            ForEach(axis.hours, id: \.self) { hour in
                let y = CGFloat(hour * 60 - axis.startMinute) * scale
                Text(String(format: "%02d:00", hour))
                    .font(KType.label)
                    .foregroundStyle(KColor.textSoft)
                    // One line always: "08:00" broke into "08:0" and "0" from xLarge on.
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: gutter - 6, alignment: .trailing)
                    .offset(y: y - 7)
                Rectangle()
                    .fill(KColor.borderSoft)
                    .frame(height: 1)
                    .padding(.leading, gutter)
                    .offset(y: y)
            }
        }
        .accessibilityHidden(true)
    }

    private var columns: some View {
        GeometryReader { proxy in
            let width = (proxy.size.width - gutter) / CGFloat(days.count)
            // A day with no classes in a week that has some says so, on its own column.
            ForEach(Array(days.enumerated()), id: \.element) { index, day in
                if model.emptyDays(among: [day]) == [day] {
                    Text("Sin clases este día.")
                        .font(KType.body)
                        .foregroundStyle(KColor.textSoft)
                        .multilineTextAlignment(.center)
                        .frame(width: width - 8)
                        .offset(x: gutter + CGFloat(index) * width + 4, y: 12)
                }
            }
            ForEach(Array(days.enumerated()), id: \.element) { index, day in
                ForEach(axis.placements(of: model.classes(onWeekday: day)), id: \.occurrence.id) { placement in
                    let slot = (width - 4) / CGFloat(placement.columns)
                    let height = max(CGFloat(placement.height) * scale - 2, 44)
                    LessonBlock(model: model, occurrence: placement.occurrence, narrow: placement.columns > 1, height: height)
                        .frame(width: slot - 2, height: height, alignment: .topLeading)
                        .offset(
                            x: gutter + CGFloat(index) * width + 2 + CGFloat(placement.column) * slot,
                            y: CGFloat(placement.top) * scale + 1
                        )
                }
            }
        }
    }

    /// The time now, on today's column or columns.
    @ViewBuilder private var nowLine: some View {
        if let offset = axis.offset(ofMinute: nowMinute) {
            GeometryReader { proxy in
                let width = (proxy.size.width - gutter) / CGFloat(days.count)
                ForEach(Array(days.enumerated()), id: \.element) { index, day in
                    if isToday(day) {
                        HStack(spacing: 0) {
                            Circle().fill(KColor.brandText).frame(width: 8, height: 8)
                            Rectangle().fill(KColor.brandText).frame(height: 2)
                        }
                        .frame(width: width)
                        .offset(x: gutter + CGFloat(index) * width - 4, y: CGFloat(offset) * scale - 4)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// How many lines of a class's name a card of a given height can hold. The room is never given up:
/// what is left under it is the name's, and the name always keeps one line.
enum LessonLines {
    /// The card's own padding above and below, and the gap between name and room.
    static let verticalPadding: CGFloat = 8
    static let spacing: CGFloat = 1
    static let mostLines = 4

    static func nameLines(cardHeight: CGFloat, nameLine: CGFloat, roomLine: CGFloat) -> Int {
        guard nameLine > 0 else { return 1 }
        let room = cardHeight - verticalPadding - spacing - roomLine
        return min(max(Int((room / nameLine).rounded(.down)), 1), mostLines)
    }
}

/// One class on the axis: a block of its colour with its name and its room.
private struct LessonBlock: View {
    let model: ScheduleModel
    let occurrence: ClassOccurrence
    let narrow: Bool
    /// The card's height on the axis.
    let height: CGFloat
    // The height of a line of each font, which grows with the text size.
    @ScaledMetric(relativeTo: .subheadline) private var titleLine: CGFloat = 20
    @ScaledMetric(relativeTo: .caption) private var smallLine: CGFloat = 16

    var body: some View {
        Button { model.open(occurrence) } label: {
            // The whole block in its subject's colour, with the ink that reads on it.
            VStack(alignment: .leading, spacing: 1) {
                Text(CourseName.shown(occurrence.courseName))
                    .font(narrow ? KFont.text(.caption, weight: .semibold) : KType.rowTitle)
                    .lineLimit(LessonLines.nameLines(cardHeight: height, nameLine: narrow ? smallLine : titleLine, roomLine: smallLine))
                    // A word wider than the column shrinks a little before it is cut.
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 2) {
                    if occurrence.room != nil {
                        Image(systemName: "mappin")
                            .font(.system(size: 11, weight: .bold))
                    }
                    // The pin says it is a place: without "Salón". VoiceOver still hears the whole line, below.
                    Text(model.doorLine(of: occurrence))
                        .font(KType.label)
                        .italic(occurrence.room == nil)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(Color.ink(onApiHex: occurrence.color))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(apiHex: occurrence.color))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(CourseName.shown(occurrence.courseName)), \(occurrence.startTime) a \(occurrence.endTime), \(model.roomLine(of: occurrence, compact: true))")
        .accessibilityAddTraits(.isButton)
    }
}
