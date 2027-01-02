import SwiftUI

/// Where each class of a day falls on a horizontal strip: pure arithmetic, so it is tested without a screen.
struct TodayStripLayout: Equatable {
    struct Block: Equatable, Identifiable {
        let id: Int
        let x: CGFloat
        let width: CGFloat
    }

    let blocks: [Block]
    let width: CGFloat
    /// Where the line of the present goes; nil before the first class and after the last.
    let nowX: CGFloat?
    /// The first and last minute of the day's classes, and how many points a minute takes.
    let first: Int
    let last: Int
    let scale: CGFloat

    /// A point per minute, at least: an hour's class is wide enough to hold two lines of its name.
    static let minPointsPerMinute: CGFloat = 1.2

    /// `spans` are the classes' start and end, in minutes after midnight, in order. The day fills `available` width, or
    /// runs past it, and scrolls, when that would squeeze a class below `minPointsPerMinute`.
    /// `also` is what else the strip has to reach, the events under it: it makes room and draws no block.
    init(spans: [(start: Int, end: Int)], also: [(start: Int, end: Int)] = [], minute: Int, available: CGFloat) {
        let all = spans + also
        guard !spans.isEmpty, let first = all.map(\.start).min(), let last = all.map(\.end).max(), last > first else {
            blocks = []
            width = available
            nowX = nil
            self.first = 0
            self.last = 0
            scale = 0
            return
        }
        let scale = max(available / CGFloat(last - first), Self.minPointsPerMinute)
        self.first = first
        self.last = last
        self.scale = scale
        blocks = spans.enumerated().map { index, span in
            Block(id: index, x: CGFloat(span.start - first) * scale, width: max(CGFloat(span.end - span.start) * scale, 0))
        }
        width = CGFloat(last - first) * scale
        nowX = (first...last).contains(minute) ? CGFloat(minute - first) * scale : nil
    }

    /// The time under a point of the strip, in steps of five minutes and inside the day's classes; nil without classes.
    func minute(atX x: CGFloat) -> Int? {
        guard scale > 0 else { return nil }
        let exact = CGFloat(first) + x / scale
        let stepped = Int((exact / 5).rounded()) * 5
        return min(max(stepped, first), last)
    }
}

/// How a finished class is muted: its colour fades and its name stays in the text ink, so it can still be read.
enum FinishedBlock {
    static let fill = 0.3
}

/// "Tu día" as a strip: each class a block of its own colour, as long as it lasts, with a line where the day is now.
struct TodayStrip: View {
    let classes: [ClassOccurrence]
    let minute: Int
    let place: (ClassOccurrence) -> String
    let onOpen: (ClassOccurrence) -> Void
    /// The finger held on the strip asks how the day looks at another time; nil when it lets go.
    var onScrub: (Int?) -> Void = { _ in }
    /// Today's events, drawn under the classes to see whether they meet one.
    var events: [NowEvent] = []

    /// An event that never ends today is drawn two hours long, not to midnight.
    private func span(_ event: NowEvent) -> (start: Int, end: Int) {
        (event.startMinute, min(event.endMinute, event.startMinute + 240))
    }

    /// Where the held finger is. It goes back to nil also when the system cancels the gesture.
    @State private var scrubX: CGFloat?
    /// True for a moment after scrubbing, so that lifting the finger over a class does not open it.
    @State private var scrubbed = false

    private var ordered: [ClassOccurrence] {
        classes.sorted { (Clock.minutes($0.startTime) ?? 0) < (Clock.minutes($1.startTime) ?? 0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 6) {
            // The rows' names stay put while the day scrolls beside them.
            if !events.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Clases").frame(height: Self.classRow)
                    Text("Eventos").frame(height: Self.laneHeight)
                }
                .font(KType.label)
                .foregroundStyle(KColor.textSoft)
                .padding(.top, 4 + Self.hoursHeight)
                .dynamicTypeSize(...DynamicTypeSize.large)
                .accessibilityHidden(true)
            }
            GeometryReader { proxy in
                let lessons = ordered
                let layout = TodayStripLayout(
                    spans: lessons.map { (Clock.minutes($0.startTime) ?? 0, Clock.minutes($0.endTime) ?? 0) },
                    also: events.map(span), minute: minute, available: proxy.size.width
                )
                ScrollViewReader { scroller in
                    ScrollView(.horizontal, showsIndicators: false) {
                        ZStack(alignment: .topLeading) {
                            if !events.isEmpty {
                                // The two rows' ground, and the hours over both.
                                VStack(spacing: Self.rowGap) {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous).frame(height: 46)
                                        .padding(.bottom, Self.classRow - 46 - Self.rowGap)
                                    RoundedRectangle(cornerRadius: 10, style: .continuous).frame(height: Self.laneHeight - 4)
                                }
                                .foregroundStyle(KColor.textSoft.opacity(0.08))
                                .offset(y: Self.hoursHeight)
                                .accessibilityHidden(true)
                                ForEach(hours(layout), id: \.self) { hour in
                                    Text("\(hour)").font(KType.label).foregroundStyle(KColor.textSoft)
                                        .fixedSize()
                                        .offset(x: CGFloat(hour * 60 - layout.first) * layout.scale)
                                        .accessibilityHidden(true)
                                }
                            }
                            HStack(spacing: 0) {
                                // Spacers, not offsets: `scrollTo` needs each block where it is laid out.
                                ForEach(layout.blocks) { block in
                                    let before = block.id == 0 ? 0 : layout.blocks[block.id - 1].x + layout.blocks[block.id - 1].width
                                    Color.clear.frame(width: max(block.x - before, 0), height: 1)
                                    column(lessons[block.id], width: block.width).id(block.id)
                                }
                            }
                            .padding(.top, events.isEmpty ? 0 : Self.hoursHeight)
                            ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                                lane(event, lessons: lessons, layout: layout)
                            }
                            // A class and an event at the same time: one band over both rows.
                            ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                                ForEach(EventOverlap.clashes(event, with: lessons), id: \.start) { clash in
                                    crossing(clash.start, clash.end, layout: layout)
                                }
                            }
                            if let x = layout.nowX {
                                RoundedRectangle(cornerRadius: 2).fill(KColor.text)
                                    .frame(width: 3, height: events.isEmpty ? 54 : Self.classRow + Self.laneHeight)
                                    .offset(x: max(x - 1.5, 0), y: events.isEmpty ? -4 : Self.hoursHeight - 4)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            }
                        }
                        .padding(.top, 4)
                        // An offset takes no room of its own: without a height the scroll view cuts the events off.
                        .frame(width: max(layout.width, proxy.size.width), height: events.isEmpty ? nil : Self.hoursHeight + Self.classRow + Self.laneHeight, alignment: .topLeading)
                        .contentShape(Rectangle())
                        // Held first, so that a swipe still scrolls the strip and the page. A SwiftUI gesture here
                        // takes the drags that start on the strip away from the page, so it is UIKit's own recognizer.
                        .background(HoldToScrub { scrubX = $0 })
                    }
                    .accessibilityIdentifier("today-strip")
                    .onChange(of: scrubX) { _, x in
                        onScrub(x.flatMap { layout.minute(atX: $0) })
                        if x != nil {
                            scrubbed = true
                        } else {
                            Task {
                                try? await Task.sleep(for: .milliseconds(300))
                                scrubbed = false
                            }
                        }
                    }
                    // A tick under the finger each time it crosses into another quarter of an hour.
                    .sensoryFeedback(.selection, trigger: scrubX.flatMap { layout.minute(atX: $0) }.map { $0 / 15 })
                    .onDisappear { onScrub(nil) }
                    .onAppear {
                        // The class under way or coming, when the day does not fit.
                        if let index = lessons.firstIndex(where: { (Clock.minutes($0.endTime) ?? 0) > minute }) {
                            scroller.scrollTo(index, anchor: .center)
                        }
                    }
                }
            }
            .frame(height: events.isEmpty ? 76 : 4 + Self.hoursHeight + Self.classRow + Self.laneHeight + 2)
            }
            if !events.isEmpty {
                Text(events.map { EventOverlap.text($0, with: ordered) }.joined(separator: " "))
                    .font(KType.meta).foregroundStyle(KColor.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private static let hoursHeight: CGFloat = 18
    /// A class block, its hour under it and the air before the events.
    private static let classRow: CGFloat = 72
    private static let laneHeight: CGFloat = 36
    private static let rowGap: CGFloat = 4

    /// The whole hours the day passes through.
    private func hours(_ layout: TodayStripLayout) -> [Int] {
        let first = (layout.first + 59) / 60
        let last = layout.last / 60
        return first <= last ? Array(first...last) : []
    }

    private func crossing(_ start: Int, _ end: Int, layout: TodayStripLayout) -> some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(KColor.action.opacity(0.12))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(KColor.action, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            .frame(width: CGFloat(end - start) * layout.scale, height: Self.classRow + Self.laneHeight - 2)
            .offset(x: CGFloat(start - layout.first) * layout.scale, y: Self.hoursHeight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// An event's bar under the classes, striped where it falls on one.
    @ViewBuilder private func lane(_ event: NowEvent, lessons: [ClassOccurrence], layout: TodayStripLayout) -> some View {
        let span = span(event)
        let x = CGFloat(span.start - layout.first) * layout.scale
        let width = max(CGFloat(span.end - span.start) * layout.scale, 2)
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(KColor.action.opacity(0.12))
            Text(event.name).font(KType.label).foregroundStyle(KColor.text).lineLimit(1).padding(.horizontal, 7)
                // Scrolled past the bar's start, the name comes along, as far as the bar's end.
                .visualEffect { content, proxy in
                    content.offset(x: min(max(0, -proxy.frame(in: .scrollView(axis: .horizontal)).minX), max(0, width - proxy.size.width)))
                }
        }
        .frame(width: width, height: 28)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(KColor.action, lineWidth: 1.5))
        .offset(x: x, y: Self.hoursHeight + Self.classRow)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.name) en tu día. \(EventOverlap.text(event, with: lessons))")
    }

    private func column(_ lesson: ClassOccurrence, width: CGFloat) -> some View {
        let finished = (Clock.minutes(lesson.endTime) ?? 0) <= minute
        return Button { if !scrubbed { onOpen(lesson) } } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(CourseName.shown(lesson.courseName))
                    .font(KFont.text(.caption, weight: .semibold))
                    .foregroundStyle(finished ? KColor.text : Color.ink(onApiHex: lesson.color))
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .padding(.horizontal, 7)
                    .frame(width: max(width - 2, 0), height: 46, alignment: .leading)
                    .background(Color(apiHex: lesson.color).opacity(finished ? FinishedBlock.fill : 1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(lesson.startTime).font(KType.label).foregroundStyle(KColor.textSoft).lineLimit(1).fixedSize()
            }
            .frame(width: width, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(CourseName.shown(lesson.courseName)), \(lesson.startTime) a \(lesson.endTime), \(place(lesson))\(finished ? ", ya terminó" : "")")
        .accessibilityHint("Abre el detalle de la clase")
    }
}

/// A finger held and then moved, said as where it is along the strip; nil once it lifts. The recognizer sits on the
/// strip's scroll view: a finger that moves before the hold fails it, and the strip or the page scrolls as always.
private struct HoldToScrub: UIViewRepresentable {
    let report: (CGFloat?) -> Void

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) { view.report = report }

    static func dismantleUIView(_ view: Probe, coordinator: ()) { view.release() }

    final class Probe: UIView, UIGestureRecognizerDelegate {
        var report: (CGFloat?) -> Void = { _ in }
        /// The scrolls stopped by the hold under way, to set them going again however it ends.
        private var stopped: [UIScrollView] = []
        private lazy var hold: UILongPressGestureRecognizer = {
            let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(held))
            recognizer.minimumPressDuration = 0.25
            recognizer.delegate = self
            return recognizer
        }()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        /// The strip's own scroll view first, then the page's.
        private var scrollViews: [UIScrollView] {
            sequence(first: superview, next: { $0?.superview }).compactMap { $0 as? UIScrollView }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil { release() } else { install() }
        }

        /// The strip can leave the screen with the finger still on it: nothing must stay stopped.
        func release() {
            hold.view?.removeGestureRecognizer(hold)
            guard !stopped.isEmpty else { return }
            resume()
            // Not while SwiftUI is updating the views.
            let report = report
            DispatchQueue.main.async { report(nil) }
        }

        private func resume() {
            stopped.forEach { $0.panGestureRecognizer.isEnabled = true }
            stopped = []
        }

        /// The views above may not all be there yet when this one reaches the window.
        override func layoutSubviews() {
            super.layoutSubviews()
            install()
        }

        private func install() {
            guard window != nil, let strip = scrollViews.first, hold.view !== strip else { return }
            strip.addGestureRecognizer(hold)
        }

        /// SwiftUI's own recognizers for the blocks must not keep the hold from being recognized.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }

        @objc private func held() {
            switch hold.state {
            case .began:
                // Once held, the finger asks about the time: neither the strip nor the page follows it.
                stopped = scrollViews
                stopped.forEach { $0.panGestureRecognizer.isEnabled = false }
                report(hold.location(in: self).x)
            case .changed:
                report(hold.location(in: self).x)
            default:
                resume()
                report(nil)
            }
        }
    }
}
