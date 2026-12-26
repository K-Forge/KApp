import Foundation

/// The speed a drag leaves the canvas with, for its fling (#311). It follows the centre of the
/// fingers, so a pinch must not feed it: lifting one finger before the other moves that centre from
/// the middle to the finger left, hundreds of points in a few milliseconds, which would read as a
/// hard throw. So it forgets what it saw whenever the number of fingers changes.
///
/// - A gesture that was always one finger throws with the speed of its last stretch, however short:
///   a flick can be over in 50 ms. Two samples are enough.
/// - A gesture that had more than one finger must then have a full `minSpanMs` of one finger
///   moving, or it was a pinch letting go.
/// - Whoever stops before letting go does not throw: a finger that rests sends no events, so the
///   lift is timed, and a last sample older than `staleMs` is a pause, not a speed.
struct FlingTracker {
    private struct Sample {
        let timeMs: Int
        let x: Double
        let y: Double
    }

    /// How much of the end of the drag the speed is read from.
    static let windowMs = 120
    /// After a pinch, less than this with one finger is a pinch letting go, not a throw.
    static let minSpanMs = 80
    /// A last sample older than this at the lift means the finger had stopped.
    static let staleMs = 40

    private var samples: [Sample] = []
    private var fingers = 0
    private var wasPinch = false

    /// The fingers down at `timeMs`, as (x, y) pairs.
    mutating func add(timeMs: Int, positions: [(x: Double, y: Double)]) {
        // The last finger lifting is not a sample: `finish` is told when it happened.
        if positions.isEmpty { return }
        if positions.count != fingers {
            samples.removeAll()
            fingers = positions.count
        }
        if positions.count > 1 { wasPinch = true }
        let count = Double(positions.count)
        samples.append(Sample(
            timeMs: timeMs,
            x: positions.reduce(0) { $0 + $1.x } / count,
            y: positions.reduce(0) { $0 + $1.y } / count
        ))
        while samples.count > 1, timeMs - samples[0].timeMs > Self.windowMs { samples.removeFirst() }
    }

    /// Points per second as (x, y) for a lift at `timeMs`, or nil when nothing should be thrown.
    func velocity(timeMs: Int) -> (x: Double, y: Double)? {
        guard fingers == 1, samples.count >= 2, let first = samples.first, let last = samples.last else { return nil }
        if timeMs - last.timeMs > Self.staleMs { return nil }
        let span = last.timeMs - first.timeMs
        if span <= 0 || (wasPinch && span < Self.minSpanMs) { return nil }
        return ((last.x - first.x) * 1000 / Double(span), (last.y - first.y) * 1000 / Double(span))
    }

    /// The gesture is over, the last finger lifting at `timeMs`: what `velocity` says, and a clean start.
    mutating func finish(timeMs: Int) -> (x: Double, y: Double)? {
        let result = velocity(timeMs: timeMs)
        samples.removeAll()
        fingers = 0
        wasPinch = false
        return result
    }
}

/// Whether a tap selects, once a tap can reach the canvas. A finger that lands on a canvas still moving only
/// stops it, as in any iOS list: that tap must not also select (or, with Planear on, paint) the course under
/// the finger. The next tap counts.
///
/// `fingerDown` is told at the start of each touch whether a fling was going; a touch that stopped one has its
/// tap consumed. A finger that rests and lifts (no tap) leaves nothing behind: the next touch decides again.
struct TapAfterFling {
    private var touching = false
    private var stoppedAFling = false

    /// A finger came down. Only the first event of a touch counts: the drag reports on every move.
    mutating func fingerDown(flingActive: Bool) {
        guard !touching else { return }
        touching = true
        stoppedAFling = flingActive
    }

    /// The finger lifted.
    mutating func fingerUp() { touching = false }

    /// The touch ended as a single tap: whether it selects.
    mutating func tapSelects() -> Bool {
        defer { stoppedAFling = false }
        return !stoppedAFling
    }
}
