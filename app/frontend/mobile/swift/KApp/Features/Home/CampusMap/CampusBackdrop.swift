import SwiftUI

/// The campus behind Inicio's band (#496 d): the map, the band's purple fading down over it so what is written on it
/// reads in both appearances, and the screen's own ground coming up from below, where the headline starts.
struct CampusBackdrop: View {
    let geometry: CampusMapGeometry
    let focus: CampusMapFocus
    /// The height of the status bar and the row of the K, which the map keeps clear of.
    let header: CGFloat
    let onOpen: () -> Void

    /// What the map adds under the band. Smaller with large text, and none at accessibility sizes: the words first.
    static func extraHeight(_ typeSize: DynamicTypeSize) -> CGFloat? {
        if typeSize.isAccessibilitySize { return nil }
        return typeSize >= .xxLarge ? 130 : 190
    }

    var body: some View {
        VStack(spacing: 0) {
            map
            // The licence of the city's data (CC BY 4.0) asks to be named wherever it is shown. Under the map,
            // on the screen's own ground: it reads in both appearances and covers no building.
            Text(geometry.credit)
                .font(.caption2)
                .foregroundStyle(KColor.textSoft)
                // Whole: a credit cut short names nobody.
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, KMetrics.screenPadding)
                .padding(.top, 2)
                .background(KColor.background)
                .accessibilityHidden(true)
        }
    }

    private static let topFade: CGFloat = 36
    private static let bottomFade: CGFloat = 28

    private var map: some View {
        GeometryReader { proxy in
            CampusMapView(
                geometry: geometry, focus: focus, covered: header,
                // Half of the top fade is still dark enough to swallow a name.
                fades: EdgeInsets(top: Self.topFade / 2, leading: 0, bottom: Self.bottomFade, trailing: 0)
            )
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: KColor.brand, location: 0),
                            .init(color: KColor.brand, location: header / proxy.size.height),
                            .init(color: KColor.brand.opacity(0), location: min((header + Self.topFade) / proxy.size.height, 1)),
                        ],
                        startPoint: .top, endPoint: .bottom
                    )
                    .allowsHitTesting(false)
                }
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [KColor.background.opacity(0), KColor.background], startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.bottomFade)
                        .allowsHitTesting(false)
                }
                // A tap, never a drag: the page scrolls over the map as over anything else.
                .contentShape(Rectangle())
                .onTapGesture(perform: onOpen)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Abre el mapa")
        }
    }
}
