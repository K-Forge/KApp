import SwiftUI

/// The campus behind Inicio's band (#496 d): the map, the band's purple fading down over it so what is written on it
/// reads in both appearances, and the screen's own ground coming up from below, where the headline starts.
struct CampusBackdrop: View {
    let geometry: CampusMapGeometry
    let focus: CampusMapFocus
    /// The height of the status bar and the row of the K, which the map keeps clear of.
    let header: CGFloat
    let height: CGFloat
    let onOpen: () -> Void

    /// What the map adds under the band. Smaller with large text, and none at accessibility sizes: the words first.
    static func extraHeight(_ typeSize: DynamicTypeSize) -> CGFloat? {
        if typeSize.isAccessibilitySize { return nil }
        return typeSize >= .xxLarge ? 130 : 190
    }

    var body: some View {
        CampusMapView(geometry: geometry, focus: focus, covered: header)
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: KColor.brand, location: 0),
                        .init(color: KColor.brand, location: header / height),
                        .init(color: KColor.brand.opacity(0), location: min((header + 36) / height, 1)),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [KColor.background.opacity(0), KColor.background], startPoint: .top, endPoint: .bottom)
                    .frame(height: 44)
                    .allowsHitTesting(false)
            }
            // The licence of the city's data asks to be named wherever it is shown.
            .overlay(alignment: .bottomTrailing) {
                Text(geometry.credit)
                    .font(.system(size: 8))
                    .foregroundStyle(KColor.textSoft)
                    // Whole: a credit cut short names nobody.
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 320, alignment: .trailing)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 2)
                    .accessibilityHidden(true)
            }
            // A tap, never a drag: the page scrolls over the map as over anything else.
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Abre el mapa")
    }
}
