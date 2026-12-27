import SwiftUI
import UIKit

/// Inicio's page: the map to the very top of the display, under the status bar, the content below it, and the bar
/// floating over both. Without a map the same bar floats over the screen's own ground.
struct InicioScreen<Map: View, TopBar: View, Content: View>: View {
    let onRefresh: () async -> Void
    /// The map, given the height the bar and the status bar take over it and the height of the page; nil without one.
    var map: ((_ covered: CGFloat, _ page: CGFloat) -> Map)?
    /// The bar, told whether the person reads further down.
    @ViewBuilder let topBar: (_ down: Bool) -> TopBar
    @ViewBuilder let content: () -> Content

    @Environment(\.barScroll) private var barScroll
    /// Kept in a box: it changes on every frame of a scroll and only `down` draws anything.
    @State private var tracker = Tracker()
    @State private var down = false

    private final class Tracker { var shrink = BarShrink() }

    var body: some View {
        GeometryReader { proxy in
            let inset = proxy.safeAreaInsets.top
            let covered = inset + FloatingTopBar.height
            ZStack(alignment: .top) {
                ScrollView {
                    VStack(spacing: 0) {
                        if let map {
                            map(covered, proxy.size.height + inset)
                        } else {
                            Color.clear.frame(height: covered)
                        }
                        VStack(alignment: .leading, spacing: 0) { content() }
                            .padding(.horizontal, KMetrics.screenPadding)
                            // As under the band before: the headline starts where the map's own ground ends.
                            .padding(.top, map == nil ? 12 : -KMetrics.cardOverlap)
                            .padding(.bottom, KMetrics.barContentPadding)
                    }
                    .background { ScrollWatcher { follow($0) } }
                }
                .ignoresSafeArea(edges: .top)
                .refreshable { await onRefresh() }

                TopVeil(inset: inset)
                    .opacity(down ? 1 : 0)
                    .ignoresSafeArea(edges: .top)
                topBar(down)
            }
            .background(KColor.background)
            .animation(.easeOut(duration: 0.2), value: down)
        }
    }

    private func follow(_ scroll: BarScroll) {
        // The bottom bar folds by the same readings.
        barScroll(scroll)
        tracker.shrink.enabled = !(UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning)
        tracker.shrink.follow(scroll)
        if down != tracker.shrink.collapsed { down = tracker.shrink.collapsed }
    }
}
