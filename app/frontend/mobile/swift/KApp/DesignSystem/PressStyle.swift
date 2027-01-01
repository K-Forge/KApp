import SwiftUI

/// What a tappable thing does under the finger: it gives a little and springs back. With "reduce motion" on it only dims.
struct PressStyle: ButtonStyle {
    static let pressedScale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        Pressed(configuration: configuration)
    }

    private struct Pressed: View {
        let configuration: ButtonStyle.Configuration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .scaleEffect(configuration.isPressed && !reduceMotion ? PressStyle.pressedScale : 1)
                .opacity(configuration.isPressed ? 0.8 : 1)
                .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
        }
    }
}
