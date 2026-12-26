import SwiftUI

/// Says, on every screen, that what is shown is an example.
struct DemoBanner: View {
    var body: some View {
        Text("Versión de demostración · datos de ejemplo")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(KColor.textSoft)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)
            .background(KColor.surface)
            .accessibilityIdentifier("demo-banner")
    }
}
