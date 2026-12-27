import SwiftUI

/// The one switch for the K that moves. The university has not approved the animation yet (#496): while this is
/// false the K is the still crest with its ring, and nothing else in the app depends on the flag. To drop the
/// animation for good, delete this flag and the `if KFlags.animatedK` in `LivingK`.
enum KFlags {
    static let animatedK = false
}

/// The crest on Inicio's band with a ring around it that says how far the class or event under way has gone, and a
/// slow breath when it is time to leave. It is a button: it opens what is happening now.
struct LivingK: View {
    let progress: Double?
    /// "Sal ya" / "Sal en…": the one state that asks for attention.
    let urgent: Bool
    let label: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.28), lineWidth: 3)
                if let progress {
                    Circle()
                        .trim(from: 0, to: max(0.02, min(progress, 1)))
                        .stroke(Color.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(KColor.crestTile)
                    .frame(width: 34, height: 34)
                    .overlay(Image("KonradLogo").resizable().scaledToFit().frame(width: 26, height: 26))
                    .scaleEffect(KFlags.animatedK && urgent && !reduceMotion && breathing ? 1.06 : 1)
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint("Abre lo que pasa ahora")
        .onAppear {
            guard KFlags.animatedK, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { breathing = true }
        }
    }
}
