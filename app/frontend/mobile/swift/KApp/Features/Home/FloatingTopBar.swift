import SwiftUI

/// The top of Inicio (`.top` of `Inicio-en-vivo.html`): the bell on the left, the K in the middle and the avatar on
/// the right, floating over the map or the screen's own ground. Reading down the page makes the K smaller and opens it
/// into a pill that says in a few words what is happening.
struct FloatingTopBar: View {
    /// The person reads further down: the small K with its words.
    let down: Bool
    let progress: Double?
    let mood: KMood
    let moving: Bool
    let short: String
    let headline: String
    let initials: String
    let photo: CGImage?
    var role: ProfileRole?
    var program: String?
    var finished = false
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
            LivingK(progress: progress, mood: mood, moving: moving, short: short, open: down, label: "Qué pasa ahora: \(headline)", action: onK)
        }
        .padding(.horizontal, Self.side)
        .padding(.top, Self.top)
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.25), value: down)
        // The bar keeps its size with very large text: what it says is said in full by VoiceOver and by its sheet.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var account: some View {
        Button(action: onAccount) {
            ProfileAvatar(photo: photo, initials: initials, size: 48, role: role, program: program, finished: finished)
                .background(KColor.surface, in: Circle())
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("Tu cuenta")
        .accessibilityValue(photo != nil ? "con tu foto" : "")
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
