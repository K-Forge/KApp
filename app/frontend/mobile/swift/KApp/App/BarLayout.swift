import Foundation

/// Which of the screens a role may open are in the bottom bar, and in which order (#499).
///
/// Three to five; Inicio always stays; a screen the role cannot open is never offered; a name this version does not
/// know is skipped. Kept on the phone, per account.
struct BarLayout: Equatable {
    static let minimum = 3

    /// Everything the role may open, in the default order.
    let offered: [KAppDestination]
    /// What is in the bar, in order.
    private(set) var tabs: [KAppDestination]

    init(offered: [KAppDestination], saved: [String]?) {
        self.offered = offered
        guard let saved else {
            tabs = offered
            return
        }
        var kept: [KAppDestination] = []
        for name in saved {
            if let tab = KAppDestination(rawValue: name), offered.contains(tab), !kept.contains(tab) { kept.append(tab) }
        }
        // Inicio first, then whatever else it takes to reach the minimum, in the default order.
        let wanted = min(Self.minimum, offered.count)
        for tab in (offered.contains(.home) ? [.home] : []) + offered where !kept.contains(tab) {
            if tab == .home || kept.count < wanted { kept.append(tab) }
        }
        tabs = kept
    }

    /// What was taken out, one tap away from Inicio and offered again by the editor.
    var removed: [KAppDestination] { offered.filter { !tabs.contains($0) } }

    var isDefault: Bool { tabs == offered }

    func canRemove(_ tab: KAppDestination) -> Bool {
        tab != .home && tabs.contains(tab) && tabs.count > Self.minimum
    }

    mutating func remove(_ tab: KAppDestination) {
        guard canRemove(tab) else { return }
        tabs.removeAll { $0 == tab }
    }

    mutating func add(_ tab: KAppDestination) {
        guard offered.contains(tab), !tabs.contains(tab) else { return }
        tabs.append(tab)
    }

    /// Moves `tab` so that it ends up at `index`, clamped to the bar.
    mutating func move(_ tab: KAppDestination, to index: Int) {
        guard let from = tabs.firstIndex(of: tab) else { return }
        let to = min(max(index, 0), tabs.count - 1)
        guard to != from else { return }
        tabs.remove(at: from)
        tabs.insert(tab, at: to)
    }

    mutating func reset() {
        tabs = offered
    }

    var saved: [String] { tabs.map(\.rawValue) }

    static func key(account: String) -> String { "KAppBar.\(account)" }
}
