import SwiftUI

/// The three things the top's middle button can be, besides the K at rest.
enum PulseKind: Equatable {
    /// The K, as always: it opens what is happening now.
    case rest
    /// A class is close: footsteps that walk, and a tap goes to the way there.
    case leave
    /// An event is on: it beats, and a tap opens the event.
    case live
    /// Both at once: it splits, and each half opens its own.
    case split

    /// A class under way matters more than an event beside it: the K stays.
    static func of(_ state: NowState, live: Bool) -> PulseKind {
        switch state {
        case .startingSoon: live ? .split : .leave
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

/// "En vivo": the event's half of the split Pulse, or all of it.
private struct LiveFace: View {
    let open: Bool

    var body: some View {
        Group {
            if open {
                HStack(spacing: 5) {
                    Circle().frame(width: 8, height: 8)
                    Text("En vivo").font(KFont.fixed(15, weight: .semibold)).fixedSize()
                }
                .padding(.horizontal, 12)
            } else {
                VStack(spacing: 2) {
                    Image(systemName: "calendar").font(.system(size: 17, weight: .bold))
                    Text("VIVO").font(KFont.fixed(9, weight: .bold))
                }
                .frame(maxWidth: .infinity)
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
        .accessibilityHint("Abre el evento")
    }
}

/// Time to leave and an event on: the footsteps on one side, the event on the other.
struct SplitPulse: View {
    let open: Bool
    let moving: Bool
    let short: String
    let walkLabel: String
    let liveLabel: String
    let onWalk: () -> Void
    let onLive: () -> Void

    /// The footsteps' square: wider than the half of the circle it stands in, which only clips air.
    private static let steps: CGFloat = 46

    var body: some View {
        let height = open ? FloatingTopBar.smallK : FloatingTopBar.largeK
        let half = (height - 12) / 2
        HStack(spacing: 2) {
            Button(action: onWalk) {
                HStack(spacing: 4) {
                    KMark(mood: .leaving, moving: moving)
                        .frame(width: open ? height - 10 : Self.steps, height: open ? height - 10 : Self.steps)
                        .frame(width: open ? nil : half)
                    if open {
                        Text(short)
                            .font(KFont.fixed(15, weight: .semibold))
                            .foregroundStyle(Color(apiHex: "#1C1420"))
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.trailing, 6)
                    }
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(walkLabel)
            .accessibilityHint("Abre la ruta a la clase")
            Button(action: onLive) {
                LiveFace(open: open)
                    .frame(width: open ? nil : half)
                    .background(KColor.actionFill, in: UnevenRoundedRectangle(
                        topLeadingRadius: open ? height : 4, bottomLeadingRadius: open ? height : 4,
                        bottomTrailingRadius: height, topTrailingRadius: height, style: .continuous
                    ))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(liveLabel)
            .accessibilityHint("Abre el evento")
        }
        .padding(5)
        .frame(height: height)
        .fixedSize(horizontal: true, vertical: false)
        .background(Color.white, in: Capsule())
        .shadow(color: .black.opacity(0.22), radius: 9, y: 4)
        .overlay(Heartbeat(moving: moving))
    }
}
