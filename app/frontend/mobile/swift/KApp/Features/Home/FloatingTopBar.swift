import SwiftUI

/// The top of Inicio (`.top` of `Inicio-en-vivo.html`): the bell on the left, the K in the middle and the avatar on
/// the right, floating over the map or the screen's own ground. Reading down the page makes the K smaller and opens it
/// into a pill that says in a few words what is happening.
struct FloatingTopBar: View {
    /// The person reads further down: the small K with its words.
    let down: Bool
    let progress: Double?
    /// The ring is purple during an event, and the action's colour otherwise.
    let isEvent: Bool
    let short: String
    let headline: String
    let initials: String
    let photo: CGImage?
    let onBell: () -> Void
    let onK: () -> Void
    let onAccount: () -> Void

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
                BellButton(action: onBell)
                Spacer(minLength: 0)
                account
            }
            LivingK(progress: progress, isEvent: isEvent, short: short, open: down, label: "Qué pasa ahora: \(headline)", action: onK)
        }
        .padding(.horizontal, Self.side)
        .padding(.top, Self.top)
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.25), value: down)
        // The bar keeps its size with very large text: what it says is said in full by VoiceOver and by its sheet.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var account: some View {
        Button(action: onAccount) {
            ProfileAvatar(photo: photo, initials: initials, size: 48)
                .background(KColor.surface, in: Circle())
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tu cuenta")
        .accessibilityValue(photo != nil ? "con tu foto" : "")
    }
}

/// The veil of the screen's own colour behind the bar, so that what scrolls under it does not fight with it.
struct TopVeil: View {
    /// The status bar, which the veil covers whole.
    let inset: CGFloat

    var body: some View {
        // Solid to past the middle of the small K, then fading: what scrolls under the bar does not show through it.
        let solid = inset + FloatingTopBar.top + FloatingTopBar.smallK * 0.75
        let height = inset + FloatingTopBar.top + FloatingTopBar.largeK + 14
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
