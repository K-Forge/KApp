import SwiftUI

/// The top of Inicio: the notices on the left, the Pulse in the middle and the bell on the right, floating over the map or the screen's own
/// ground. Never more than three buttons, so the middle one stays in the middle; the account is in the bar below.
/// Reading down the page makes the Pulse smaller and opens it into a pill that says in a few words what is happening.
struct FloatingTopBar: View {
    /// The person reads further down: the small K with its words.
    let down: Bool
    let progress: Double?
    let mood: KMood
    let moving: Bool
    let short: String
    let headline: String
    let onBell: () -> Void
    let onK: () -> Void
    var pulse = PulseKind.rest
    /// The event that is on, for `.live` and `.split`.
    var liveTitle = ""
    var onRoute: () -> Void = {}
    var onLive: () -> Void = {}
    var unread = 0
    var onNotices: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let largeK: CGFloat = 72
    static let smallK: CGFloat = 48
    static let top: CGFloat = 6
    static let side: CGFloat = 14
    /// What the bar takes below the status bar.
    static var height: CGFloat { top + largeK }

    var body: some View {
        ZStack(alignment: .top) {
            HStack(alignment: .top) {
                NoticesButton(unread: unread, action: onNotices)
                Spacer(minLength: 0)
                BellButton(action: onBell)
            }
            middle
        }
        .padding(.horizontal, Self.side)
        .padding(.top, Self.top)
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.25), value: down)
        // The bar keeps its size with very large text: what it says is said in full by VoiceOver and by its sheet.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    @ViewBuilder private var middle: some View {
        let label = "Qué pasa ahora: \(headline)"
        switch pulse {
        case .rest:
            LivingK(progress: progress, mood: mood, moving: moving, short: short, open: down, label: label, action: onK)
        case .leave:
            // The footsteps alone say it: no arc of how far the wait went.
            LivingK(progress: nil, mood: mood, moving: moving, short: short, open: down, label: label, hint: "Abre la ruta a la clase", action: onRoute)
        case .live:
            LivePulse(open: down, moving: moving, label: "Evento ahora: \(liveTitle)", action: onLive)
        case .both:
            LivingK(progress: nil, mood: mood, moving: moving, short: short, open: down, label: label, hint: "Abre la ruta a la clase", action: onRoute)
                .overlay(alignment: .topTrailing) {
                    LiveSignal(moving: moving, label: "Evento ahora: \(liveTitle)", action: onLive)
                        .offset(x: 20, y: -6)
                }
        }
    }
}

/// The veil of the screen's own colour behind the bar, so that what scrolls under it does not fight with it.
struct TopVeil: View {
    /// The status bar, which the veil covers whole.
    let inset: CGFloat
    /// The K is the large circle, not the pill.
    var large = false

    /// Solid down to under the K, whichever its size: half a button showing through behind it reads as a fault.
    static func solid(_ inset: CGFloat, large: Bool = false) -> CGFloat {
        inset + FloatingTopBar.top + (large ? FloatingTopBar.largeK : FloatingTopBar.smallK) + 10
    }

    /// Where the veil ends, from the top of the display. Barely a fade below the solid part: a longer one leaves a smear
    /// of whatever is coloured under it.
    static func height(inset: CGFloat, large: Bool = false) -> CGFloat { solid(inset, large: large) + 6 }

    var body: some View {
        let solid = Self.solid(inset, large: large)
        let height = Self.height(inset: inset, large: large)
        LinearGradient(
            stops: [
                .init(color: KColor.background, location: 0),
                .init(color: KColor.background, location: solid / height),
                .init(color: KColor.background.opacity(0), location: 1),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .frame(height: height)
        .allowsHitTesting(false)
    }
}
