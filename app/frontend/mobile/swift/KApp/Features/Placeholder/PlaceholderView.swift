import SwiftUI

/// A screen that is not built yet. It says so in plain words: no endpoint, no technical name.
///
/// It borrows the band and the card of Inicio rather than inventing a look. Same as the Android
/// placeholder.
struct PlaceholderView: View {
    let destination: KAppDestination

    var body: some View {
        BandScreen(title: destination.title, onRefresh: {}) {
            PendingScreenCard(destination: destination)
        }
    }
}

struct PendingScreenCard: View {
    let destination: KAppDestination

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: destination.symbol)
                .font(.system(size: 22))
                .foregroundStyle(destination.colour)
                .frame(width: 48, height: 48)
                .background(destination.colour.opacity(0.14))
                .clipShape(Circle())
                .accessibilityHidden(true)
            Text("Muy pronto")
                .font(KType.section)
                .foregroundStyle(KColor.text)
            Text("Estamos preparándola. Cuando esté lista la verás aquí.")
                .font(KType.body)
                .foregroundStyle(KColor.textSoft)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
        .kCard(elevated: true)
    }
}
