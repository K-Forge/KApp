import SwiftUI
import UIKit

/// Inicio's page: the map to the very top of the display, under the status bar, the content below it, and the bar
/// floating over both. Without a map the same bar floats over the screen's own ground.
struct InicioScreen<Map: View, TopBar: View, Content: View>: View {
    let onRefresh: () async -> Void
    /// The map, given the height the bar and the status bar take over it and the height of the page; nil without one.
    var map: ((_ covered: CGFloat, _ page: CGFloat) -> Map)?
    /// A block of the page to bring into sight; set back to nil once done.
    var target: Binding<String?> = .constant(nil)
    /// The bar, told whether the person reads further down.
    @ViewBuilder let topBar: (_ down: Bool) -> TopBar
    @ViewBuilder let content: () -> Content

    @Environment(\.barScroll) private var barScroll
    /// Kept in a box: it changes on every frame of a scroll and only `down` draws anything.
    @State private var tracker = Tracker()
    @State private var down = false
    /// The page's content has reached the bar, whether the bar is small or large: the veil is then drawn behind it.
    @State private var veiled = false
    /// The system's indicator for pulling to refresh ends up under the status bar, out of sight: the page draws its
    /// own below the K.
    @State private var refreshing = false
    /// Where each block stands in the page and how tall the page is on its own, for where it comes to rest.
    @State private var blocks: [UUID: CGRect] = [:]
    @State private var pageHeight: CGFloat = 0

    private final class Tracker {
        var shrink = BarShrink()
        /// Where the content starts in the page, below the map.
        var contentTop = CGFloat.greatestFiniteMagnitude
    }

    var body: some View {
        GeometryReader { proxy in
            let inset = proxy.safeAreaInsets.top
            let covered = inset + FloatingTopBar.height
            ZStack(alignment: .top) {
                ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        VStack(spacing: 0) {
                            if let map {
                                map(covered, proxy.size.height + inset)
                            } else {
                                Color.clear.frame(height: covered)
                            }
                            VStack(alignment: .leading, spacing: 0) { content() }
                                .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .named(InicioEnd.space)).minY }, action: { tracker.contentTop = $0 })
                                .padding(.horizontal, KMetrics.screenPadding)
                                // As under the band before: the headline starts where the map's own ground ends.
                                .padding(.top, map == nil ? 12 : -KMetrics.cardOverlap)
                                .padding(.bottom, KMetrics.barContentPadding)
                        }
                        .coordinateSpace(.named(InicioEnd.space))
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { pageHeight = $0 })
                        Color.clear.frame(height: InicioEnd.room(
                            blocks: Array(blocks.values), content: pageHeight, viewport: proxy.size.height + inset,
                            solid: TopVeil.solid(inset)
                        ))
                    }
                    .environment(\.inicioBlock) { blocks[$0] = $1 }
                    .background { ScrollWatcher { follow($0, veil: TopVeil.height(inset: inset, large: true)) } }
                }
                .ignoresSafeArea(edges: .top)
                .refreshable {
                    // In a task of its own: showing the indicator redraws the page, which cancels the gesture's task
                    // and with it every request of the refresh.
                    await Task {
                        refreshing = true
                        await onRefresh()
                        refreshing = false
                    }.value
                }
                .onChange(of: target.wrappedValue) { _, id in
                    guard let id else { return }
                    withAnimation { reader.scrollTo(id, anchor: .center) }
                    target.wrappedValue = nil
                }
                }

                TopVeil(inset: inset, large: !down)
                    .opacity(down || veiled ? 1 : 0)
                    .ignoresSafeArea(edges: .top)
                topBar(down)
                if refreshing {
                    ProgressView()
                        .padding(10)
                        .background(KColor.surface, in: Circle())
                        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                        .padding(.top, FloatingTopBar.height + 8)
                        .accessibilityLabel("Actualizando")
                }
            }
            .background(KColor.background)
            .animation(.easeOut(duration: 0.2), value: down)
            .animation(.easeOut(duration: 0.2), value: veiled)
        }
    }

    private func follow(_ scroll: BarScroll, veil: CGFloat) {
        // The bottom bar folds by the same readings.
        barScroll(scroll)
        tracker.shrink.enabled = !(UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning)
        tracker.shrink.follow(scroll)
        if down != tracker.shrink.collapsed { down = tracker.shrink.collapsed }
        let reached = scroll.offset + veil > tracker.contentTop
        if veiled != reached { veiled = reached }
    }
}
