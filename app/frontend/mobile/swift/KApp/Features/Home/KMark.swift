import SwiftUI

/// The switch for the K that moves (#496). Core turned it on for the tests on Brian's phone: the university's
/// permission is needed before publishing, not now. With it false the K is the still crest with its ring.
enum KFlags {
    static let animatedK = true
}

/// What the K is doing (`K(v)` of `Inicio-en-vivo.html`, but for leaving, where footsteps took the arrow's place). It never acts out something that was not read.
enum KMood: Equatable, CaseIterable {
    /// Nothing is known about today: the K does not move.
    case still
    /// A class is about to start: the K gives way to footsteps that walk.
    case leaving
    /// A class is under way: the K opens, and breathes while it lasts.
    case inClass
    /// An event is on: it turns.
    case event
    /// Nothing to do right now: it breathes.
    case free

    init(_ state: NowState) {
        switch state {
        case .unknown: self = .still
        case .startingSoon: self = .leaving
        case .inClass: self = .inClass
        case .inEvent: self = .event
        case .free, .doneForToday, .noClassesToday: self = .free
        }
    }
}

/// Where the K as a whole is in its loop, in the hundred by hundred square of the drawing.
struct KMotion: Equatable {
    var scale: Double = 1
    var degrees: Double = 0

    /// `time` seconds after the loop started. Every loop starts from rest.
    static func at(_ time: TimeInterval, _ mood: KMood) -> KMotion {
        /// From 0 to 1 and back once every `period` seconds, easing at both ends.
        func wave(_ period: Double) -> Double { (1 - cos(2 * .pi * time / period)) / 2 }
        switch mood {
        case .free: return KMotion(scale: 1 - 0.07 * wave(4))
        case .inClass: return KMotion(scale: 1 - 0.05 * wave(3))
        case .event: return KMotion(degrees: time.truncatingRemainder(dividingBy: 5) / 5 * 360)
        // The footsteps move by themselves.
        case .still, .leaving: return KMotion()
        }
    }
}

/// How one piece of the K is placed: scaled, then moved, then turned, all about the middle of the drawing.
struct KPose: Equatable {
    var x: Double = 0
    var y: Double = 0
    var scaleX: Double = 1
    var scaleY: Double = 1
    var degrees: Double = 0

    /// The pose of the piece `index` (0 the upright, 1 the upper arm, 2 the lower arm).
    static func of(_ mood: KMood, piece index: Int) -> KPose {
        switch (mood, index) {
        case (.inClass, 1): KPose(x: -7, y: 9, scaleX: 0.9, scaleY: 0.9, degrees: -42)
        case (.inClass, 2): KPose(x: 5, y: -9, scaleX: 0.9, scaleY: 0.9, degrees: 42)
        case (.event, 0): KPose(x: 8, scaleY: 0.85)
        default: KPose()
        }
    }
}

/// The walk of "time to leave": three footprints going up, left and right in turn, each lit as it is stepped and
/// fading behind. In the hundred by hundred square of the drawing.
enum KSteps {
    /// Where each print falls, the first one lowest, and how much its toes turn out.
    static let prints: [(x: Double, y: Double, degrees: Double)] = [(40, 69, -10), (61, 50, 10), (40, 31, -10)]
    /// A whole walk of the three.
    static let period = 1.5
    static let faintest = 0.18

    /// How strongly the print `index` shows, `time` seconds after the walk started: full when stepped on, then fading
    /// until its next turn. `nil` time is the walk standing still, every print in sight.
    static func opacity(_ index: Int, at time: TimeInterval?) -> Double {
        guard let time else { return 1 }
        let turns = time / period * Double(prints.count) - Double(index)
        let since = turns - (turns / Double(prints.count)).rounded(.down) * Double(prints.count)
        return max(1 - since / Double(prints.count), faintest)
    }
}

/// One shoe print, toes up: the sole and the heel.
private struct KFootprint: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addEllipse(in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.62))
        path.addEllipse(in: CGRect(x: rect.minX + rect.width * 0.14, y: rect.minY + rect.height * 0.68, width: rect.width * 0.72, height: rect.height * 0.32))
        return path
    }
}

private struct KPiece: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: rect.minX + $0.x * rect.width / 100, y: rect.minY + $0.y * rect.height / 100) })
        path.closeSubpath()
        return path
    }

    /// The upright, the upper arm and the lower arm, with the mock-up's coordinates and colours.
    static let all: [(piece: KPiece, color: Color)] = [
        (KPiece(points: [.init(x: 30, y: 26), .init(x: 45, y: 26), .init(x: 45, y: 74), .init(x: 30, y: 74)]), Color(apiHex: "#D51A65")),
        (KPiece(points: [.init(x: 34, y: 56), .init(x: 56, y: 26), .init(x: 73, y: 26), .init(x: 46, y: 64)]), Color(apiHex: "#C9D329")),
        (KPiece(points: [.init(x: 34, y: 46), .init(x: 51, y: 46), .init(x: 75, y: 74), .init(x: 57, y: 74)]), Color(apiHex: "#2AA19F")),
    ]
}

/// The K in three pieces that mix where they cross. It goes from one mood to the next with a spring, and loops only
/// while `moving`; otherwise it takes the mood's shape and stays there.
struct KMark: View {
    let mood: KMood
    let moving: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = Date()

    private var loops: Bool { moving && !reduceMotion && mood != .still }

    /// The slow breaths are drawn half as often: they run for hours and look the same.
    private var frame: Double { mood == .free || mood == .inClass ? 1.0 / 15 : 1.0 / 30 }

    var body: some View {
        GeometryReader { proxy in
            let unit = min(proxy.size.width, proxy.size.height) / 100
            TimelineView(.animation(minimumInterval: frame, paused: !loops)) { context in
                let time = context.date.timeIntervalSince(started)
                let motion = loops ? KMotion.at(time, mood) : KMotion()
                ZStack {
                    pieces(unit)
                        .scaleEffect(motion.scale)
                        .rotationEffect(.degrees(motion.degrees))
                        .opacity(mood == .leaving ? 0 : 1)
                    steps(unit, at: loops ? time : nil)
                        .opacity(mood == .leaving ? 1 : 0)
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: mood)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .onChange(of: mood) { started = Date() }
        .onChange(of: loops) { if loops { started = Date() } }
    }

    private func steps(_ unit: Double, at time: TimeInterval?) -> some View {
        ZStack {
            ForEach(KSteps.prints.indices, id: \.self) { index in
                let print = KSteps.prints[index]
                KFootprint()
                    .fill(KColor.actionFill)
                    .frame(width: 17 * unit, height: 25 * unit)
                    .rotationEffect(.degrees(print.degrees))
                    .offset(x: (print.x - 50) * unit, y: (print.y - 50) * unit)
                    .opacity(KSteps.opacity(index, at: time))
            }
        }
        .frame(width: 100 * unit, height: 100 * unit)
    }

    private func pieces(_ unit: Double) -> some View {
        ZStack {
            ForEach(KPiece.all.indices, id: \.self) { index in
                let pose = KPose.of(mood, piece: index)
                KPiece.all[index].piece
                    .fill(KPiece.all[index].color)
                    .scaleEffect(x: pose.scaleX, y: pose.scaleY)
                    .offset(x: pose.x * unit, y: pose.y * unit)
                    .rotationEffect(.degrees(pose.degrees))
                    .blendMode(.multiply)
            }
        }
        .compositingGroup()
        .animation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.35), value: mood)
    }
}
