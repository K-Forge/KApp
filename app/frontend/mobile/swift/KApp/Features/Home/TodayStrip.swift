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

    /// A point per minute, at least: an hour's class is wide enough to hold two lines of its name.
    static let minPointsPerMinute: CGFloat = 1.2

    /// `spans` are the classes' start and end, in minutes after midnight, in order. The day fills `available` width, or
    /// runs past it, and scrolls, when that would squeeze a class below `minPointsPerMinute`.
    init(spans: [(start: Int, end: Int)], minute: Int, available: CGFloat) {
        guard let first = spans.map(\.start).min(), let last = spans.map(\.end).max(), last > first else {
            blocks = []
            width = available
            nowX = nil
            return
        }
        let scale = max(available / CGFloat(last - first), Self.minPointsPerMinute)
        blocks = spans.enumerated().map { index, span in
            Block(id: index, x: CGFloat(span.start - first) * scale, width: max(CGFloat(span.end - span.start) * scale, 0))
        }
        width = CGFloat(last - first) * scale
        nowX = (first...last).contains(minute) ? CGFloat(minute - first) * scale : nil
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

    private var ordered: [ClassOccurrence] {
        classes.sorted { (Clock.minutes($0.startTime) ?? 0) < (Clock.minutes($1.startTime) ?? 0) }
    }

    var body: some View {
        GeometryReader { proxy in
            let lessons = ordered
            let layout = TodayStripLayout(
                spans: lessons.map { (Clock.minutes($0.startTime) ?? 0, Clock.minutes($0.endTime) ?? 0) },
                minute: minute, available: proxy.size.width
            )
            ScrollViewReader { scroller in
                ScrollView(.horizontal, showsIndicators: false) {
                    ZStack(alignment: .topLeading) {
                        HStack(spacing: 0) {
                            // Spacers, not offsets: `scrollTo` needs each block where it is laid out.
                            ForEach(layout.blocks) { block in
                                let before = block.id == 0 ? 0 : layout.blocks[block.id - 1].x + layout.blocks[block.id - 1].width
                                Color.clear.frame(width: max(block.x - before, 0), height: 1)
                                column(lessons[block.id], width: block.width).id(block.id)
                            }
                        }
                        if let x = layout.nowX {
                            RoundedRectangle(cornerRadius: 2).fill(KColor.text)
                                .frame(width: 3, height: 54)
                                .offset(x: max(x - 1.5, 0), y: -4)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.top, 4)
                    .frame(width: max(layout.width, proxy.size.width), alignment: .leading)
                }
                .onAppear {
                    // The class under way or coming, when the day does not fit.
                    if let index = lessons.firstIndex(where: { (Clock.minutes($0.endTime) ?? 0) > minute }) {
                        scroller.scrollTo(index, anchor: .center)
                    }
                }
            }
        }
        .frame(height: 76)
    }

    private func column(_ lesson: ClassOccurrence, width: CGFloat) -> some View {
        let finished = (Clock.minutes(lesson.endTime) ?? 0) <= minute
        return Button { onOpen(lesson) } label: {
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
        .buttonStyle(.plain)
        .accessibilityLabel("\(CourseName.shown(lesson.courseName)), \(lesson.startTime) a \(lesson.endTime), \(place(lesson))\(finished ? ", ya terminó" : "")")
        .accessibilityHint("Abre el detalle de la clase")
    }
}
