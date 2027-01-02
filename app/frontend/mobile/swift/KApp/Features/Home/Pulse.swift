import SwiftUI

/// The three things the top's middle button can be, besides the K at rest.
enum PulseKind: Equatable {
    /// The K, as always: it opens what is happening now.
    case rest
    /// A class is close: footsteps that walk, and a tap goes to the way there.
    case leave
    /// An event is on: it beats, and a tap shows it against the day.
    case live
    /// Both at once: the class rules, and the event is a small signal of its own beside it.
    case both

    /// A class under way matters more than an event beside it: the K stays.
    static func of(_ state: NowState, live: Bool) -> PulseKind {
        switch state {
        case .startingSoon: live ? .both : .leave
        case .inClass: .rest
        default: live ? .live : .rest
        }
    }
}

/// The ring that beats around the Pulse while an event is on. Nothing is drawn with "Reducir movimiento".
private struct Heartbeat: View {
    let moving: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let period = 1.6

    var body: some View {
        let beats = moving && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !beats)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.period) / Self.period
            Capsule()
                .stroke(KColor.action, lineWidth: 2.5)
                .scaleEffect(x: 1 + 0.1 * phase, y: 1 + 0.3 * phase)
                .opacity(beats ? 0.8 * (1 - phase) : 0)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// What the Pulse says while only an event is on.
private struct LiveFace: View {
    let open: Bool

    var body: some View {
        Group {
            if open {
                HStack(spacing: 5) {
                    HandFlag(side: 20)
                    Text("Evento").font(KFont.fixed(15, weight: .semibold)).fixedSize()
                }
                .padding(.horizontal, 12)
            } else {
                HandFlag(side: 38).frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(Color.white)
        .frame(maxHeight: .infinity)
    }
}

/// Only an event on.
struct LivePulse: View {
    let open: Bool
    let moving: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        let height = open ? FloatingTopBar.smallK : FloatingTopBar.largeK
        Button(action: action) {
            LiveFace(open: open)
                .frame(width: open ? nil : height - 10)
                .background(KColor.actionFill, in: Capsule())
                .padding(5)
                .frame(height: height)
                .background(Color.white, in: Capsule())
                .shadow(color: .black.opacity(0.22), radius: 9, y: 4)
                .overlay(Heartbeat(moving: moving))
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
        .accessibilityHint("Muestra el evento en Tu día")
    }
}

/// The event's little flag under the Pulse while a class is close: touched on its own.
struct LiveSignal: View {
    let moving: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                HandFlag(side: 14)
                Text("Evento").font(KFont.fixed(11, weight: .bold)).fixedSize()
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(KColor.selectedFill, in: Capsule())
            .overlay(Capsule().stroke(Color.white, lineWidth: 2))
            .overlay(Heartbeat(moving: moving))
            .rotationEffect(.degrees(-3))
            // A finger needs more than the flag shows.
            .frame(minWidth: 64, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
        .accessibilityHint("Muestra el evento en Tu día")
    }
}
