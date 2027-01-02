import SwiftUI

/// The K of Inicio's top (`.kk`): the crest in a white pill, with a ring around it that says how far the class or event
/// under way has gone. Open, it says in a few words what is happening. It is a button: it opens the whole of it.
struct LivingK: View {
    let progress: Double?
    /// The ring is purple during an event, and the action's colour otherwise.
    let mood: KMood
    /// The K loops only while it can be seen.
    let moving: Bool
    let short: String
    let open: Bool
    let label: String
    var hint = "Abre lo que pasa ahora"
    let action: () -> Void

    /// The pill is white in both appearances, as the mock-up draws it, and so is what is written on it.
    private static let ink = Color(apiHex: "#1C1420")
    private static let track = Color(apiHex: "#E9E1EE")

    var body: some View {
        let height = open ? FloatingTopBar.smallK : FloatingTopBar.largeK
        Button(action: action) {
            HStack(spacing: 0) {
                mark.frame(width: height - 10, height: height - 10)
                if open, !short.isEmpty {
                    Text(short)
                        .font(KFont.text(.callout, weight: .semibold))
                        .foregroundStyle(Self.ink)
                        .lineLimit(1)
                        .frame(maxWidth: 190)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.leading, 8)
                        .padding(.trailing, 14)
                        .transition(.opacity)
                }
            }
            .padding(5)
            .frame(height: height)
            .background(Color.white, in: Capsule())
            .shadow(color: .black.opacity(0.22), radius: 9, y: 4)
            .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
        .accessibilityHint(hint)
    }

    private var mark: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                Circle().stroke(Self.track, lineWidth: side * 0.05)
                if let progress {
                    Circle()
                        .trim(from: 0, to: max(0.02, min(progress, 1)))
                        .stroke(mood == .event ? KColor.brand : KColor.action, style: StrokeStyle(lineWidth: side * 0.05, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                if KFlags.animatedK {
                    KMark(mood: mood, moving: moving)
                } else {
                    Image("KonradLogo").resizable().scaledToFit().frame(width: side * 0.62, height: side * 0.62)
                }
            }
        }
    }
}
