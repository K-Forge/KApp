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
    @Environment(\.colorScheme) private var scheme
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
            .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: collapsed)
        }
        .frame(height: height)
        .padding(.horizontal, KMetrics.tabBarInset)
        .padding(.bottom, KMetrics.tabBarBottom)
        .padding(.top, scrimFade)
        // Nothing legible below the bar: clear above it, then the screen's own background to the edge.
        .background(alignment: .bottom) {
            VStack(spacing: 0) {
                LinearGradient(colors: [KColor.background.opacity(0), KColor.background], startPoint: .top, endPoint: .bottom)
                    .frame(height: scrimFade)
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
                selection.icon(active: true)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(KColor.action)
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
        .background(KColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: height / 2, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: height / 2, style: .continuous).stroke(KColor.borderSoft, lineWidth: 1))
        .shadow(color: KColor.brand.opacity(scheme == .dark ? 0 : 0.20), radius: 13, x: 0, y: 8)
    }

    /// The name's size: 13 points, growing with the person's text size up to the point where it stays one line in a bar
    /// that is 62 high.
    @ScaledMetric(relativeTo: .footnote) private var scaledLabelSize: CGFloat = 13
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
            .padding(.horizontal, 4)
            .frame(maxHeight: .infinity)
        }
    }

    private func tabButton(_ tab: KAppDestination, sizing: TabSizing) -> some View {
        let active = tab == selection
        return Button { onSelect(tab) } label: {
            HStack(spacing: 6) {
                tab.icon(active: active)
                    .font(.system(size: 21, weight: active ? .semibold : .regular))
                    .frame(width: 24, height: 24)
                if active {
                    Text(tab.title)
                        .font(.system(size: labelSize * sizing.factor, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .foregroundStyle(active ? KColor.action : KColor.iconIdle)
            .padding(.horizontal, active ? 12 : 0)
            .frame(height: 44)
            .background(active ? KColor.action.opacity(0.14) : .clear, in: Capsule())
            // The active tab takes what the inactive ones leave; they give way first (`TabSizing`).
            .frame(width: active ? nil : sizing.slot, height: KMetrics.buttonHeight)
            .frame(maxWidth: active ? .infinity : nil)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }
}

/// How the open bar shares its width: the active tab's name is never hidden, so the inactive tabs give way first, from
/// 48 points down to 44, and only then does the name shrink, by `factor` of its size, until it fits whole. Mirrors
/// `tabSizing` in `KAppBottomBar.kt`.
struct TabSizing: Equatable {
    var slot: CGFloat
    var factor: CGFloat

    static let slot = CGFloat(48)
    static let minSlot = CGFloat(44)
    static let minFactor = CGFloat(0.7)
    /// The icon (24), the gap before the name (6) and the pill's padding on both sides (12 + 12).
    static let activeExtra = CGFloat(24 + 6 + 24)

    /// `nameWidth(factor)` is the width of the active tab's name at that fraction of its size.
    static func fit(width: CGFloat, tabs: Int, nameWidth: (CGFloat) -> CGFloat) -> TabSizing {
        func room(_ slot: CGFloat) -> CGFloat { width - 8 - slot * CGFloat(tabs - 1) }
        var slot = Self.slot
        while slot >= minSlot {
            if nameWidth(1) + activeExtra <= room(slot) { return TabSizing(slot: slot, factor: 1) }
            slot -= 1
        }
        var factor: CGFloat = 1
        while factor > minFactor {
            factor -= 0.05
            if nameWidth(factor) + activeExtra <= room(minSlot) { return TabSizing(slot: minSlot, factor: factor) }
        }
        return TabSizing(slot: minSlot, factor: minFactor)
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
            .font(.system(size: 12))
            .foregroundStyle(KColor.textSoft)
            .lineLimit(1)
        if fixed {
            label.fixedSize(horizontal: true, vertical: false)
        } else {
            label.minimumScaleFactor(0.7)
        }
    }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                switch context {
                case .lesson(let occurrence, _, _):
                    VStack(alignment: .leading, spacing: 1) {
                        Text(occurrence.courseName)
                            .font(.system(size: 13, weight: .semibold))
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
                    Image(systemName: "location.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(Color.white)
                        .frame(width: 46, height: 46)
                        .background(KColor.actionFill, in: Circle())
                case .findRoom:
                    Text(BarContext.findRoomLabel)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KColor.action)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.leading, 18)
            .padding(.trailing, 8)
            .frame(height: KMetrics.tabBarHeight)
            .background(KColor.surface, in: Capsule())
            .overlay(Capsule().stroke(KColor.borderSoft, lineWidth: 1))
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
