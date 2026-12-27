import SwiftUI
import UIKit

/// A signed-in screen with the floating bar over it. Mirrors `KAppBottomBar.kt`.
///
/// The bar is drawn after the content and in the same stack, so it sits on top of whatever scrolls under it; below it
/// the background is painted to the edge, with a short fade above, so nothing legible shows under or beside it.
/// Scrolling down folds it into a circle with the active tab's icon, and a capsule beside it offers `context`;
/// scrolling up, or tapping the circle, opens it. With VoiceOver or Switch Control on it never folds. `destinations`
/// are the tabs the profile role sees, a list and not five fixed ones (#499). With a single tab, a visitor's map,
/// there is no bar at all.
struct MainShell<Screen: View>: View {
    let destinations: [KAppDestination]
    @Binding var selection: KAppDestination
    var context: BarContext?
    var onContext: (BarContext) -> Void = { _ in }
    @ViewBuilder let screen: (KAppDestination) -> Screen

    @State private var shrink = BarShrink()
    @State private var assistive = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
    @State private var lastOffset: CGFloat?

    var body: some View {
        ZStack(alignment: .bottom) {
            KColor.background.ignoresSafeArea()

            screen(selection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .environment(\.barScroll) { scroll in follow(scroll) }

            if destinations.count > 1 {
                KTabBar(
                    destinations: destinations,
                    selection: selection,
                    collapsed: shrink.collapsed && !assistive,
                    context: context,
                    onSelect: { selection = $0 },
                    onContext: onContext,
                    onOpen: { shrink.open() }
                )
            }
        }
        .onChange(of: selection) { shrink.open(); lastOffset = nil }
        .onChange(of: assistive) { shrink.enabled = !assistive; if assistive { shrink.open() } }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)) { _ in refreshAssistive() }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.switchControlStatusDidChangeNotification)) { _ in refreshAssistive() }
        .onAppear { shrink.enabled = !assistive }
    }

    private func refreshAssistive() {
        assistive = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
    }

    /// The scroll view's real position: moving down the content folds the bar, moving back up opens it, and the top of
    /// the content, or a screen with nothing to scroll, always opens it.
    private func follow(_ scroll: BarScroll) {
        guard selection.foldsBar else { return }
        // The bounce past either end is not the finger: it would open the bar the moment the bottom is reached.
        let offset = min(max(scroll.offset, 0), max(scroll.content - scroll.viewport, 0))
        defer { lastOffset = offset }
        guard scroll.scrollable, let last = lastOffset else {
            if !scroll.scrollable || scroll.atTop { shrink.open() }
            return
        }
        // The offset also moves when a screen finishes loading or the safe area settles; only a finger counts.
        guard scroll.interacting else {
            if scroll.atTop { shrink.open() }
            return
        }
        shrink.scrolled(offset - last, atTop: scroll.atTop)
    }
}

extension KAppDestination {
    /// Whether scrolling the screen folds the bar. Mapa and Semáforo are canvases you pan, and a pan is not a scroll.
    var foldsBar: Bool {
        switch self {
        case .map, .semaphore: false
        case .profile, .home, .schedule: true
        }
    }
}

/// The floating bar: Perfil, Semáforo, Inicio, Mapa, Horario, or the part of them a role sees.
///
/// The active tab always shows its name; the inactive ones, icons only, give way to it, so it fits at any width.
struct KTabBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let destinations: [KAppDestination]
    let selection: KAppDestination
    var collapsed = false
    var context: BarContext?
    let onSelect: (KAppDestination) -> Void
    var onContext: (BarContext) -> Void = { _ in }
    var onOpen: () -> Void = {}

    private let height = KMetrics.tabBarHeight
    private let scrimFade: CGFloat = 36
    /// The height of the active tab's pill, which leaves the bar's padding of 6 above and below it.
    /// The mock-up's movement: `cubic-bezier(.3,.9,.3,1)` in 0.34 s.
    private static var motion: Animation { .timingCurve(0.3, 0.9, 0.3, 1, duration: 0.34) }
    static var pillHeight: CGFloat { KMetrics.tabBarHeight - 12 }

    var body: some View {
        GeometryReader { proxy in
            let full = proxy.size.width
            ZStack(alignment: .leading) {
                // Not drawn at all while the bar is open, so nothing of it is read or tapped behind the tabs.
                if let context, collapsed {
                    ContextCapsule(context: context, enabled: true) { onContext(context) }
                        .padding(.leading, height + 10)
                        .transition(.opacity.combined(with: .offset(y: 14)))
                }
                surface(full: full)
            }
            .animation(reduceMotion ? nil : Self.motion, value: collapsed)
        }
        .frame(height: height)
        .padding(.horizontal, KMetrics.tabBarInset)
        .padding(.bottom, KMetrics.tabBarBottom)
        .padding(.top, scrimFade)
        // Content fades out behind the bar, as in `Inicio-en-vivo.html`: it shows faintly through the glass, and below the
        // bar there is only the screen's own background, so nothing legible is left between it and the edge.
        .background(alignment: .bottom) {
            VStack(spacing: 0) {
                LinearGradient(
                    stops: [.init(color: KColor.background.opacity(0), location: 0), .init(color: KColor.background, location: 0.9)],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(height: scrimFade + height)
                KColor.background
            }
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
        }
    }

    private func surface(full: CGFloat) -> some View {
        let width = collapsed ? height : full
        // The tabs are only there while the bar is open: hiding them in place left their hit areas stale for
        // assistive hit testing after opening again. They keep their full width inside and are clipped by the
        // shrinking capsule, so they do not reflow.
        return ZStack(alignment: .leading) {
            if !collapsed {
                tabs.frame(width: full).transition(.opacity)
            }
        }
            .frame(width: width, height: height, alignment: .leading)
            .overlay {
                selection.icon(active: false)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(KColor.action)
                    .frame(width: Self.pillHeight, height: Self.pillHeight)
                    .background(KColor.action.opacity(0.15), in: Circle())
                    .opacity(collapsed ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .overlay {
                if collapsed {
                    // Over the tabs, so a tap opens the bar instead of landing on the tab under it.
                    Button(action: onOpen) { Color.clear.contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Abrir la barra")
                }
            }
        .barGlass(cornerRadius: height / 2)
    }

    /// The name's size: 15 points, growing with the person's text size up to the point where it stays one line in a bar
    /// that is 62 high.
    @ScaledMetric(relativeTo: .footnote) private var scaledLabelSize: CGFloat = 15
    private var labelSize: CGFloat { min(scaledLabelSize, 20) }

    private func sizing(for width: CGFloat) -> TabSizing {
        let title = selection.title as NSString
        return TabSizing.fit(width: width, tabs: destinations.count) { factor in
            title.size(withAttributes: [.font: UIFont.systemFont(ofSize: labelSize * factor, weight: .semibold)]).width
        }
    }

    private var tabs: some View {
        GeometryReader { proxy in
            let sizing = sizing(for: proxy.size.width)
            HStack(spacing: 0) {
                ForEach(destinations) { tab in
                    tabButton(tab, sizing: sizing)
                }
            }
            .padding(.horizontal, TabSizing.padding)
            .frame(maxHeight: .infinity)
            .animation(reduceMotion ? nil : Self.motion, value: selection)
        }
    }

    private func tabButton(_ tab: KAppDestination, sizing: TabSizing) -> some View {
        let active = tab == selection
        return Button { onSelect(tab) } label: {
            HStack(spacing: TabSizing.gap) {
                tab.icon(active: false)
                    .font(.system(size: 22, weight: .medium))
                    .frame(width: TabSizing.icon, height: TabSizing.icon)
                if active {
                    Text(tab.title)
                        .font(.system(size: labelSize * sizing.factor, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .foregroundStyle(active ? KColor.action : KColor.textSoft)
            .frame(width: active ? sizing.active : sizing.slot, height: Self.pillHeight)
            .background(active ? KColor.action.opacity(0.15) : .clear, in: Capsule())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }
}

/// How the open bar shares its width: evenly, with the active tab 2.3 times as wide as each of the others. The active
/// tab's name is never hidden, so when its share is too small it takes what it needs while the others give way down to 44
/// points, and only then does the name shrink, by `factor` of its size, until it fits whole.
struct TabSizing: Equatable {
    /// The width of each inactive tab.
    var slot: CGFloat
    /// The width of the active tab, the one with the pill.
    var active: CGFloat
    var factor: CGFloat

    static let share = CGFloat(2.3)
    static let minSlot = CGFloat(44)
    static let minFactor = CGFloat(0.7)
    /// The bar's padding at each end.
    static let padding = CGFloat(6)
    /// The gap between the icon and the name.
    static let gap = CGFloat(7)
    static let icon = CGFloat(25)
    /// The icon (25), the gap before the name and the air at both ends of the pill (8 + 8).
    static let activeExtra = icon + gap + 16

    /// `nameWidth(factor)` is the width of the active tab's name at that fraction of its size.
    static func fit(width: CGFloat, tabs: Int, nameWidth: (CGFloat) -> CGFloat) -> TabSizing {
        let inner = max(width - padding * 2, 0)
        let others = CGFloat(max(tabs - 1, 0))
        let even = inner / (others + share)
        let most = inner - minSlot * others
        var factor: CGFloat = 1
        while factor > minFactor, nameWidth(factor) + activeExtra > most { factor -= 0.05 }
        let active = min(max(even * share, nameWidth(factor) + activeExtra), most)
        return TabSizing(slot: others > 0 ? (inner - active) / others : 0, active: active, factor: factor)
    }
}

/// What the folded bar offers next to its circle: the class next or under way with "Cómo llegar", or a room to look
/// for. One line of the class and one of when and where; VoiceOver reads all of it.
private struct ContextCapsule: View {
    let context: BarContext
    let enabled: Bool
    let onTap: () -> Void

    @ViewBuilder private func capsuleLine(_ text: String, fixed: Bool = true) -> some View {
        let label = Text(text)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(KColor.text)
            .lineLimit(1)
        if fixed {
            label.fixedSize(horizontal: true, vertical: false)
        } else {
            label.minimumScaleFactor(0.7)
        }
    }

    private func actionCircle(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: 46, height: 46)
            .background(KColor.actionFill, in: Circle())
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 11) {
                switch context {
                case .lesson(let occurrence, _, _):
                    VStack(alignment: .leading, spacing: 1) {
                        Text(occurrence.courseName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(KColor.text)
                            .lineLimit(1)
                        // The full line when it fits; if not, the time is the part that gives way, never the room.
                        if let line = context.line, let short = context.shortLine {
                            ViewThatFits(in: .horizontal) {
                                capsuleLine(line)
                                capsuleLine(short)
                                capsuleLine(short, fixed: false)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    actionCircle("location.fill")
                case .findRoom:
                    VStack(alignment: .leading, spacing: 1) {
                        Text(BarContext.findRoomLabel)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(KColor.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        capsuleLine(BarContext.findRoomDetail, fixed: false)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    actionCircle("magnifyingglass")
                }
            }
            .padding(.leading, 18)
            .padding(.trailing, 8)
            .frame(height: KMetrics.tabBarHeight)
            .barGlass(cornerRadius: KMetrics.tabBarHeight / 2)
            // Its text stops growing at a large size: one line of each, always the height of the circle.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(context.spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// The floating bar's glass: what is behind it blurred and nearly covered, a hairline inside the edge and a soft
/// shadow. With "Reducir transparencia" it is solid.
private struct BarGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content
            .background {
                if reduceTransparency {
                    KColor.surface
                } else {
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        KColor.glass
                    }
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(KColor.glassLine, lineWidth: 1))
            .shadow(color: KColor.barShadow.opacity(0.2), radius: 11, x: 0, y: 6)
    }
}

private extension View {
    func barGlass(cornerRadius: CGFloat) -> some View { modifier(BarGlass(cornerRadius: cornerRadius)) }
}
