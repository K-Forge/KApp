import SwiftUI
import UIKit
import XCTest
@testable import KApp

@MainActor
final class InicioEndTests: XCTestCase {
    private let button = CGRect(x: 16, y: 500, width: 360, height: 54)

    private func room(_ content: CGFloat, button: CGRect? = nil) -> CGFloat {
        InicioEnd.room(button: button ?? self.button, content: content, viewport: 800, solid: 148, clear: 154)
    }

    func testRoomIsAddedWheneverAnyOfTheButtonWouldShowUnderTheBar() {
        // At rest it would end at 164, and it must end 18 points inside the solid ground.
        XCTAssertEqual(room(1190), 34)
        // Even ending right where the veil does, its edge would show.
        XCTAssertEqual(room(1200), 24)
        // Wholly below the veil, well inside the solid ground, a page that does not scroll and no button at all.
        XCTAssertEqual(room(1000), 0)
        XCTAssertEqual(room(1300), 0)
        XCTAssertEqual(room(700), 0)
        XCTAssertEqual(room(1190, button: .zero), 0)
    }

    /// The real page, read to its end, over many lengths of what follows the button.
    func testOnScreenTheButtonNeverRestsHalfUnderTheBar() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for below in stride(from: CGFloat(200), through: 900, by: 40) {
            let probe = Probe()
            let page = InicioScreen(
                onRefresh: {},
                map: Optional<(CGFloat, CGFloat) -> EmptyView>.none,
                topBar: { _ in EmptyView() }
            ) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 400)
                    Marker(view: probe).frame(height: 54).clearsInicioBar()
                    Color.clear.frame(height: below)
                }
            }
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
            window.rootViewController = UIHostingController(rootView: page)
            window.makeKeyAndVisible()
            defer { window.isHidden = true }
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(300))
            let scroll = try XCTUnwrap(sequence(first: probe.superview, next: { $0?.superview }).compactMap { $0 as? UIScrollView }.first)
            let end = scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
            scroll.setContentOffset(CGPoint(x: 0, y: max(end, -scroll.adjustedContentInset.top)), animated: false)
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(100))
            let frame = probe.convert(probe.bounds, to: window)
            let inset = window.safeAreaInsets.top
            let clear = TopVeil.height(inset: inset)
            // Wholly below the veil, or ended with room to spare where the ground is still solid.
            XCTAssertTrue(frame.minY >= clear - 1 || frame.maxY <= TopVeil.solid(inset) - 12,
                          "\(below) after the button leaves it at \(frame.minY)–\(frame.maxY), veil \(TopVeil.solid(inset))–\(clear)")
        }
    }

    private final class Probe: UIView {}

    private struct Marker: UIViewRepresentable {
        let view: Probe
        func makeUIView(context: Context) -> Probe { view }
        func updateUIView(_ uiView: Probe, context: Context) {}
    }
}
