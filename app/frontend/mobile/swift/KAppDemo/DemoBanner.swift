import SwiftUI

/// Says, on every screen, that what is shown is an example.
struct DemoBanner: View {
    var body: some View {
        Text("Versión de demostración · datos de ejemplo")
            .font(.system(size: 11, weight: .semibold))
            // The band's own colour, so it reads as one piece with the header under it, in both modes.
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(KColor.brand)
            .accessibilityIdentifier("demo-banner")
    }
}
