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
    /// The editor draws its own bar in this one's place.
    var hidesBar = false
    /// A finger held on the bar.
    var onLongPress: () -> Void = {}
    @ViewBuilder let screen: (KAppDestination) -> Screen

    @State private var shrink = BarShrink()
    @State private var assistive = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning

    var body: some View {
        GeometryReader { proxy in
            let safeBottom = proxy.safeAreaInsets.bottom
            let gap = KTabBar.bottomGap(safeArea: safeBottom)

            ZStack(alignment: .bottom) {
                KColor.background.ignoresSafeArea()

                screen(selection)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .environment(\.barScroll) { scroll in follow(scroll) }
                    .environment(\.barClearance, KTabBar.clearance(safeArea: safeBottom))

                if destinations.count > 1, !hidesBar {
                    KTabBar(
                        destinations: destinations,
                        selection: selection,
                        collapsed: shrink.collapsed && !assistive,
                        context: context,
                        gapBelow: gap,
                        onSelect: { selection = $0 },
                        onContext: onContext,
                        onOpen: { shrink.open() },
                        onLongPress: onLongPress
                    )
                    // The gap is measured from the edge of the screen, not from the home indicator's safe area.
                    // Only the container's: the keyboard still pushes the bar up. Not on Mapa, whose search sits at the
                    // foot and would be left with no room for the map.
                    .ignoresSafeArea(selection == .map ? [.container, .keyboard] : .container, edges: .bottom)
                }
            }
        }
        .onChange(of: selection) { shrink.reset() }
        .onChange(of: assistive) { shrink.enabled = !assistive; if assistive { shrink.open() } }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)) { _ in refreshAssistive() }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.switchControlStatusDidChangeNotification)) { _ in refreshAssistive() }
        .onAppear { shrink.enabled = !assistive }
    }

    private func refreshAssistive() {
        assistive = UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning
    }

    private func follow(_ scroll: BarScroll) {
        guard selection.foldsBar else { return }
        shrink.follow(scroll)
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
    var gapBelow = KMetrics.tabBarBottom
    let onSelect: (KAppDestination) -> Void
    var onContext: (BarContext) -> Void = { _ in }
    var onOpen: () -> Void = {}
    var onLongPress: () -> Void = {}

    private let height = KMetrics.tabBarHeight
    private let scrimFade: CGFloat = 36
    /// The mock-up's `.fade`: 110 points from the edge, solid from 78 % down.
    private let scrimHeight: CGFloat = 110
    /// The mock-up's movement: `cubic-bezier(.3,.9,.3,1)` in 0.34 s.
    private static var motion: Animation { .timingCurve(0.3, 0.9, 0.3, 1, duration: 0.34) }
    /// The height of the active tab's pill, which leaves the bar's padding of 6 above and below it.
    static var pillHeight: CGFloat { KMetrics.tabBarHeight - 12 }

    /// From the bar to the edge of the screen. With a home indicator it sits just above it, not above the whole safe
    /// area; without one it keeps the mock-up's 14 points.
    static func bottomGap(safeArea: CGFloat) -> CGFloat {
        safeArea > 0 ? KMetrics.tabBarBottomOverIndicator : KMetrics.tabBarBottom
    }

    /// How much of a screen, above its safe area, the bar covers.
    static func clearance(safeArea: CGFloat) -> CGFloat {
        max(KMetrics.tabBarHeight + bottomGap(safeArea: safeArea) - safeArea, 0)
    }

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
        .padding(.bottom, gapBelow)
        .padding(.top, scrimFade)
        // Content fades out above the bar and is gone from its top edge down, so that no letter shows in the gaps beside
        // it, least of all between the circle and the capsule of the folded bar. A canvas that is panned keeps the
        // mock-up's longer fade: there the drawing is meant to carry on under the glass.
        .background(alignment: .bottom) {
            let covers = selection.foldsBar
            let reach = covers ? scrimFade + height + gapBelow : scrimHeight
            LinearGradient(
                stops: [
                    .init(color: KColor.background.opacity(0), location: 0),
                    .init(color: KColor.background, location: covers ? scrimFade / reach : 0.78),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: reach)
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
                selection.icon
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
        .barGlass()
    }

    /// The name's size: 15 points, growing with the person's text size up to the point where it stays one line in a bar
    /// that is 62 high.
    @ScaledMetric(relativeTo: .footnote) private var scaledLabelSize: CGFloat = 15
    private var labelSize: CGFloat { min(scaledLabelSize, 20) }

    private func sizing(for width: CGFloat) -> TabSizing {
        let title = selection.title as NSString
        return TabSizing.fit(width: width, tabs: destinations.count) { factor in
            title.size(withAttributes: [.font: KFont.uiFont(size: labelSize * factor, weight: .semibold)]).width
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
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in onLongPress() })
            .animation(reduceMotion ? nil : Self.motion, value: selection)
        }
    }

    private func tabButton(_ tab: KAppDestination, sizing: TabSizing) -> some View {
        let active = tab == selection
        return Button { onSelect(tab) } label: {
            HStack(spacing: TabSizing.gap) {
                tab.icon
                    .frame(width: TabSizing.icon, height: TabSizing.icon)
                if active {
                    Text(tab.title)
                        .font(KFont.fixed(labelSize * sizing.factor, weight: .semibold))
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
            .font(KFont.fixed(14, weight: .medium))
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
                        // A long name takes a second line, and then shrinks, before it is cut.
                        Text(CourseName.shown(occurrence.courseName))
                            .font(KFont.fixed(16, weight: .semibold))
                            .foregroundStyle(KColor.text)
                            .lineLimit(2)
                            .minimumScaleFactor(0.75)
                            .multilineTextAlignment(.leading)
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
                            .font(KFont.fixed(16, weight: .semibold))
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
            .barGlass()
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

    func body(content: Content) -> some View {
        // Round ends, as in the mock-up; folded, the same shape is a circle.
        let shape = Capsule()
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
    func barGlass() -> some View { modifier(BarGlass()) }
}
