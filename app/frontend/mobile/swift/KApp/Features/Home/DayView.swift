import SwiftUI

/// The body of Inicio: what is happening now and "Tu día". `now` comes from a timeline that ticks
/// every minute, so "En 40 minutos" counts down while the screen is open.
struct DayView: View {
    let model: HomeModel
    let now: Date
    /// A class was tapped: its detail opens.
    var onOpenClass: (ClassOccurrence) -> Void = { _ in }
    /// "Cómo llegar" was tapped; nil for a role with no map, which is then not offered.
    var onDirections: ((ClassOccurrence) -> Void)?
    /// The person comes from another building, so what is offered is the route from it.
    var hasRoute = false
    /// The minute of the day the finger asks about on "Tu día"; nil shows the present.
    var scrubbed: Int?
    var onScrub: (Int?) -> Void = { _ in }
    /// Today's events, shown against the classes.
    var events: [NowEvent] = []
    /// The block of the page the strip is, to come to it from the Pulse.
    static let stripID = "tu-dia"

    @Environment(\.dynamicTypeSize) private var typeSize
    /// The height of the card of the present, held while the finger asks about another time so the strip stays under it.
    @State private var restingHeight: CGFloat?
    private var calendar: ScheduleCalendar { model.calendar }
    private var today: Date { calendar.calendar.startOfDay(for: now) }

    var body: some View {
        Group {
            switch model.weeks {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 168)
                    .kCard(elevated: true)
            case .none:
                NoticeCard(
                    systemImage: "calendar",
                    title: "Todavía no tienes horario",
                    message: "SINU no tiene un horario tuyo para este periodo. Si ya te matriculaste, aparecerá aquí solo."
                )
                .clearsInicioBar()
            case .failed(let error):
                FailureCard(error: error) { Task { await model.load(now: now) } }
                    .clearsInicioBar()
            case .loaded(let weeks):
                loaded(weeks)
            }
        }
        // One reading per day, not one per minute: the id changes only when the date does.
        .task(id: calendar.text(today)) { await model.load(now: now) }
    }

    @ViewBuilder
    private func loaded(_ weeks: HomeWeeks) -> some View {
        // The week of today was not read (the app stayed open past midnight into a new week, or the
        // reading is old and the refresh failed): what today holds is not known, so it is not said.
        if let todays = weeks.classes(on: today, calendar: calendar) {
            content(DayPlan(classes: todays, minute: minuteOfDay), todays, readAt: weeks.readAt)
                .task(id: walkKey(todays)) { await model.walks?.ensure(day: todays) }
                .task(id: RoomNames.askKey(todays)) { await model.rooms?.ensure(day: todays) }
        } else if model.isStale {
            FailureCard(error: .offline) { Task { await model.load(now: now) } }
                .clearsInicioBar()
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 168)
                .kCard(elevated: true)
        }
    }

    private func content(_ plan: DayPlan, _ todays: [ClassOccurrence], readAt: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.isStale {
                InlineMessage(kind: .info, text: StaleNote.text(readAt: readAt, today: today, calendar: calendar))
                    .padding(.bottom, 12)
            }
            NowBlock(text: model.nowText(at: now), hasRoute: hasRoute, onOpenClass: onOpenClass, onDirections: onDirections)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height in
                    if scrubbed == nil { restingHeight = height }
                }
                .frame(height: scrubbed == nil ? nil : restingHeight, alignment: .top)
                // A taller card is cut at that height; at rest nothing is, not even the shadow.
                .mask { Rectangle().padding([.horizontal, .top], -24).padding(.bottom, scrubbed == nil ? -24 : 0) }
            if !plan.items.isEmpty || !plan.untimed.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text("Tu día")
                        .font(KFont.text(.title3, weight: .semibold))
                        .foregroundStyle(KColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    // Only where the strip is drawn. Says what is being looked at, so it is never taken for the present.
                    if typeSize < .xxLarge, !plan.items.isEmpty {
                        Text(scrubbed.map { "Así se ve a las \(DayView.time($0))" } ?? "Mantén y desliza")
                            .font(KFont.text(.caption, weight: .semibold))
                            .foregroundStyle(scrubbed == nil ? KColor.textSoft : KColor.action)
                            .accessibilityHidden(true)
                    }
                }
                .clearsInicioBar()
                .padding(.top, 28)
                .padding(.bottom, 8)
                // From this size on a block cannot hold a name: the day is a list again.
                if typeSize >= .xxLarge {
                    VStack(spacing: 0) {
                        ForEach(Array(plan.items.enumerated()), id: \.offset) { _, item in
                            DayRow(item: item, place: place, onOpen: onOpenClass)
                                .clearsInicioBar()
                        }
                    }
                } else if !plan.items.isEmpty {
                    TodayStrip(classes: todays.filter(DayPlan.isTimed), minute: minuteOfDay, place: place, onOpen: onOpenClass, onScrub: onScrub, events: events)
                        .clearsInicioBar()
                        .id(Self.stripID)
                }
                ForEach(Array(plan.untimed.enumerated()), id: \.offset) { _, occurrence in
                    UntimedRow(occurrence: occurrence, place: place(occurrence), onOpen: onOpenClass)
                        .clearsInicioBar()
                }
            }
        }
    }

    /// A minute of the day as the clock of the app says it, in 24 hours.
    static func time(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }

    /// The pairs of today that need a walk, as one string: the walks are asked again only when it changes.
    private func walkKey(_ todays: [ClassOccurrence]) -> String {
        todays.compactMap { target in
            Leave.previousInOtherBuilding(todays, target).flatMap { Leave.key($0, target) }
        }.joined(separator: ",")
    }

    private var minuteOfDay: Int {
        let parts = calendar.calendar.dateComponents([.hour, .minute], from: now)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    private func place(_ occurrence: ClassOccurrence) -> String {
        RoomText.text(room: occurrence.room, name: model.rooms?.name(for: occurrence), place: nil)
    }
}

/// A class of today whose hour cannot be read: said as such, without a place in the day.
private struct UntimedRow: View {
    let occurrence: ClassOccurrence
    let place: String
    let onOpen: (ClassOccurrence) -> Void

    var body: some View {
        Button { onOpen(occurrence) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(CourseName.shown(occurrence.courseName)).font(KType.rowTitle).foregroundStyle(KColor.text)
                Text("Hora sin confirmar · \(place)").font(KType.meta).foregroundStyle(KColor.textSoft)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Abre el detalle de la clase")
    }
}

/// One line of "Tu día": a class, finished ones muted, or the free time between two.
private struct DayRow: View {
    let item: DayPlan.Item
    let place: (ClassOccurrence) -> String
    let onOpen: (ClassOccurrence) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The column of the hours grows with the letter, so "16:00" never breaks in two.
    @ScaledMetric(relativeTo: .headline) private var timeWidth: CGFloat = 50

    var body: some View {
        switch item {
        case .gap(let minutes):
            Text("Hueco de \(Clock.duration(minutes))")
                .font(KType.body)
                .italic()
                .foregroundStyle(KColor.textSoft)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .padding(.leading, typeSize.isAccessibilitySize ? 0 : timeWidth + 12)
        case .lesson(let occurrence, let status):
            // With large text the time does not fit beside the name: it goes above it instead of breaking in two.
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
            layout {
                Text(occurrence.startTime)
                    .font(KType.rowTitle)
                    .foregroundStyle(status == .finished ? KColor.textSoft : KColor.text)
                    .lineLimit(1)
                    .frame(width: typeSize.isAccessibilitySize ? nil : timeWidth, alignment: .leading)
                    .fixedSize()
                VStack(alignment: .leading, spacing: 2) {
                    Text(CourseName.shown(occurrence.courseName))
                        .font(KType.rowTitle)
                        .foregroundStyle(status == .finished ? KColor.textSoft : KColor.text)
                    Text(detail(occurrence, status))
                        .font(KType.meta)
                        .foregroundStyle(KColor.textSoft)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 44, alignment: .top)
            .padding(.vertical, typeSize.isAccessibilitySize ? 10 : 4)
            .contentShape(Rectangle())
            .onTapGesture { onOpen(occurrence) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Abre el detalle de la clase")
        }
    }

    private func detail(_ occurrence: ClassOccurrence, _ status: DayPlan.Status) -> String {
        switch status {
        case .finished: "Terminó a las \(occurrence.endTime)"
        case .current: "Ahora, hasta las \(occurrence.endTime) · \(place(occurrence))"
        case .upcoming: "\(occurrence.startTime) a \(occurrence.endTime) · \(place(occurrence))"
        }
    }
}
