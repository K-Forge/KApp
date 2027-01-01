import SwiftUI

/// The switch for the K that moves (#496). Core turned it on for the tests on Brian's phone: the university's
/// permission is needed before publishing, not now. With it false the K is the still crest with its ring.
enum KFlags {
    static let animatedK = true
}

/// What the K is doing (`K(v)` of `Inicio-en-vivo.html`). It never acts out something that was not read.
enum KMood: Equatable, CaseIterable {
    /// Nothing is known about today: the K does not move.
    case still
    /// A class is about to start: the pieces make an arrow that pushes.
    case leaving
    /// A class is under way: the K opens.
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
    var shift: Double = 0
    var degrees: Double = 0

    /// `time` seconds after the loop started. Every loop starts from rest.
    static func at(_ time: TimeInterval, _ mood: KMood) -> KMotion {
        /// From 0 to 1 and back once every `period` seconds, easing at both ends.
        func wave(_ period: Double) -> Double { (1 - cos(2 * .pi * time / period)) / 2 }
        switch mood {
        case .free: return KMotion(scale: 1 - 0.07 * wave(4))
        case .leaving: return KMotion(shift: 4 * wave(1.1))
        case .event: return KMotion(degrees: time.truncatingRemainder(dividingBy: 5) / 5 * 360)
        case .still, .inClass: return KMotion()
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
        case (.leaving, 0): KPose(x: -3)
        case (.leaving, _): KPose(x: 13, scaleX: -1)
        case (.inClass, 1): KPose(x: -7, y: 9, scaleX: 0.9, scaleY: 0.9, degrees: -42)
        case (.inClass, 2): KPose(x: 5, y: -9, scaleX: 0.9, scaleY: 0.9, degrees: 42)
        case (.event, 0): KPose(x: 8, scaleY: 0.85)
        default: KPose()
        }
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

    private var loops: Bool { moving && !reduceMotion && mood != .still && mood != .inClass }

    var body: some View {
        GeometryReader { proxy in
            let unit = min(proxy.size.width, proxy.size.height) / 100
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !loops)) { context in
                let motion = loops ? KMotion.at(context.date.timeIntervalSince(started), mood) : KMotion()
                pieces(unit)
                    .scaleEffect(motion.scale)
                    .rotationEffect(.degrees(motion.degrees))
                    .offset(x: motion.shift * unit)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .onChange(of: mood) { started = Date() }
        .onChange(of: loops) { if loops { started = Date() } }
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
