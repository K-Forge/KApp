import SwiftUI

/// The campus at the top of Inicio (#496 d): the map up to the edge of the display, under the floating bar, and the
/// screen's own ground coming up from below, where the headline starts.
struct CampusBackdrop: View {
    let geometry: CampusMapGeometry
    let focus: CampusMapFocus
    /// The height of the status bar and the floating bar, which the map keeps clear of.
    let header: CGFloat
    let onOpen: () -> Void

    /// How tall the map is on a page of `page` points. Smaller with large text, and none at accessibility sizes: the
    /// words first.
    static func height(_ typeSize: DynamicTypeSize, page: CGFloat) -> CGFloat? {
        if typeSize.isAccessibilitySize { return nil }
        return typeSize >= .xxLarge ? max(230, page * 0.34) : max(270, page * 0.46)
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

    private static let bottomFade: CGFloat = 28

    private var map: some View {
        GeometryReader { proxy in
            CampusMapView(
                geometry: geometry, focus: focus, covered: header,
                fades: EdgeInsets(top: 0, leading: 0, bottom: Self.bottomFade, trailing: 0)
            )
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
