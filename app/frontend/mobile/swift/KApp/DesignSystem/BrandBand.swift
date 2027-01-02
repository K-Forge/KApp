import SwiftUI
import UIKit

/// The purple band at the top of every screen behind the bottom bar.
///
/// Every screen but Inicio puts its name in it, beside the crest. It
/// runs to the very top of the display and the system draws the status bar over it, which is why
/// `topInset` is passed in: the purple has to reach the edge while the row stays below the status
/// bar. Mirrors `ui/common/BrandBand.kt`.
struct BrandBand<Trailing: View>: View {
    let title: String
    let topInset: CGFloat
    @ViewBuilder var trailing: () -> Trailing

    init(title: String, topInset: CGFloat, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.topInset = topInset
        self.trailing = trailing
    }

    /// The band below the status bar. The first card climbs `KMetrics.cardOverlap` back into it.
    static var contentHeight: CGFloat { 80 }
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(KColor.crestTile)
                .frame(width: 40, height: 40)
                .overlay(
                    Image("KonradLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 30, height: 30)
                )
                .accessibilityLabel("Escudo de la Fundación Universitaria Konrad Lorenz")

            Text(title)
                .font(KType.bandTitle)
                .tracking(-0.4)
                .foregroundStyle(.white)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)

            trailing()
        }
        .frame(minHeight: 44)
        .padding(.horizontal, KMetrics.screenPadding)
        .padding(.top, topInset)
        .frame(maxWidth: .infinity, minHeight: topInset + Self.contentHeight, alignment: .top)
        .background(KColor.brand)
    }
}

extension BrandBand where Trailing == EmptyView {
    init(title: String, topInset: CGFloat) {
        self.init(title: title, topInset: topInset, trailing: { EmptyView() })
    }
}

/// A screen behind the bar: the band, the content climbing into it, pull to refresh, and room at
/// the bottom so the floating bar never covers the last row.
///
/// The scroll view ignores the top safe area so the band can run under the status bar. A band
/// placed inside a scroll view that respects the safe area cannot do that - the scroll view clips
/// its content to its own frame, which starts below the status bar - and that was the pale strip
/// the first build of Inicio showed.
struct BandScreen<Trailing: View, Content: View>: View {
    let title: String
    let onRefresh: () async -> Void
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content
    /// A screen's own band in place of the one with its name; it is given the height of the status bar.
    var ownBand: ((CGFloat) -> AnyView)?
    @Environment(\.barScroll) private var barScroll

    init(
        title: String, onRefresh: @escaping () async -> Void,
        @ViewBuilder trailing: @escaping () -> Trailing, @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.onRefresh = onRefresh
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if let ownBand {
                        ownBand(proxy.safeAreaInsets.top)
                    } else {
                        BrandBand(title: title, topInset: proxy.safeAreaInsets.top, trailing: trailing)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        content()
                    }
                    .padding(.horizontal, KMetrics.screenPadding)
                    .padding(.top, -KMetrics.cardOverlap)
                    .padding(.bottom, KMetrics.barContentPadding)
                }
                .background { ScrollWatcher { barScroll($0) } }
            }
            .ignoresSafeArea(edges: .top)
            .refreshable { await onRefresh() }
            .background(KColor.background)
        }
    }
}

extension BandScreen {
    /// The same screen under a band of its own.
    func band<Band: View>(@ViewBuilder _ band: @escaping (_ topInset: CGFloat) -> Band) -> Self {
        var copy = self
        copy.ownBand = { AnyView(band($0)) }
        return copy
    }
}

extension BandScreen where Trailing == EmptyView {
    init(
        title: String,
        onRefresh: @escaping () async -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(title: title, onRefresh: onRefresh, trailing: { EmptyView() }, content: content)
    }
}


/// Where a scroll view stands, reported up to the bottom bar: how far the content has moved (0 at the top, negative
/// while it is pulled past it), its height and the height of what shows it. This is the real position, on every iOS
/// version, so reaching the top by momentum opens the bar and a screen that does not scroll never folds it.
struct BarScroll: Equatable {
    static let space = "kapp.bar.scroll"
    var offset: CGFloat = 0
    var content: CGFloat = 0
    var viewport: CGFloat = 0
    /// A finger is on it, or it is coasting from one. The content settling as it loads, or the safe area changing, moves
    /// the offset too, and that is not a person reading further down.
    var interacting = false

    var scrollable: Bool { content > viewport + 1 }
    var atTop: Bool { offset <= 1 }
}

/// Finds the `UIScrollView` behind a SwiftUI `ScrollView` and reports where it stands every time it moves. SwiftUI has
/// no scroll position before iOS 18, and a gesture only guesses it; this reads the real one, on iOS 17 too.
struct ScrollWatcher: UIViewRepresentable {
    let report: (BarScroll) -> Void

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) { view.report = report }

    final class Probe: UIView {
        var report: (BarScroll) -> Void = { _ in }
        private var observations: [NSKeyValueObservation] = []
        /// The latest reading, waiting for the next turn of the main loop.
        private var pending: BarScroll?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            observations = []
            pending = nil
            guard window != nil, let scroll = sequence(first: superview, next: { $0?.superview }).compactMap({ $0 as? UIScrollView }).first else { return }
            let send: (UIScrollView) -> Void = { [weak self] scroll in
                let inset = scroll.adjustedContentInset
                self?.deliver(BarScroll(
                    offset: scroll.contentOffset.y + inset.top,
                    content: scroll.contentSize.height,
                    viewport: scroll.bounds.height - inset.top - inset.bottom,
                    interacting: scroll.isTracking || scroll.isDecelerating
                ))
            }
            observations = [
                scroll.observe(\.contentOffset, options: [.initial, .new]) { scroll, _ in send(scroll) },
                scroll.observe(\.contentSize, options: [.new]) { scroll, _ in send(scroll) },
            ]
        }

        /// No reading goes up at once, not even a finger's: the offset also moves while SwiftUI lays the view out (the bar
        /// folding under a swipe does it), and changing state then is undefined behaviour. Readings wait for the next turn and
        /// only the latest is kept, still counting as a finger's if any of them was. It is dropped if the view has left the
        /// window by then (a reading of the tab that was).
        private func deliver(_ value: BarScroll) {
            let schedule = pending == nil
            var latest = value
            latest.interacting = value.interacting || pending?.interacting == true
            pending = latest
            guard schedule else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, let value = self.pending else { return }
                self.pending = nil
                guard self.window != nil else { return }
                self.report(value)
            }
        }
    }
}

private struct BarScrollAction: EnvironmentKey {
    static let defaultValue: (BarScroll) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Set by the shell; a screen with a scroll view reports where it is.
    var barScroll: (BarScroll) -> Void {
        get { self[BarScrollAction.self] }
        set { self[BarScrollAction.self] = newValue }
    }
}

private struct BarClearanceKey: EnvironmentKey {
    static let defaultValue = KMetrics.tabBarHeight + KMetrics.tabBarBottom
}

extension EnvironmentValues {
    /// Set by the shell: how much of a screen, above its safe area, the floating bar covers.
    var barClearance: CGFloat {
        get { self[BarClearanceKey.self] }
        set { self[BarClearanceKey.self] = newValue }
    }
}
