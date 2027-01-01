import SwiftUI

/// A row of Inicio and of its account sheet, as `Inicio-en-vivo.html` draws them: flat, an icon, a title and a line,
/// with a hairline under it instead of a card around it.
struct InicioRow: View {
    /// An SF Symbol, or, with `asset`, ignored.
    var icon = ""
    /// A drawing of the app's own, used instead of the symbol: the semáforo's, the same as its tab.
    var asset: String?
    let title: String
    var subtitle: String?
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 28
    @ScaledMetric(relativeTo: .title3) private var assetHeight: CGFloat = 24

    @ViewBuilder private var drawing: some View {
        if let asset {
            Image(asset).resizable().scaledToFit().frame(height: assetHeight)
        } else {
            Image(systemName: icon).font(.system(.title3))
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                drawing
                    .foregroundStyle(KColor.subject)
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(KFont.text(.body, weight: .bold)).foregroundStyle(KColor.text)
                    if let subtitle { Text(subtitle).font(KType.body).foregroundStyle(KColor.textSoft) }
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { KColor.border.frame(height: 1) }
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
