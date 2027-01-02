import SwiftUI
import UIKit
import XCTest
@testable import KApp

@MainActor
final class InicioEndTests: XCTestCase {
    private let button = CGRect(x: 16, y: 500, width: 360, height: 54)

    func testRoomIsAddedOnlyWhenTheButtonWouldRestHalfUnderTheBar() {
        // At rest it would end 10 points under the line.
        XCTAssertEqual(InicioEnd.room(button: button, content: 1190, viewport: 800, clear: 154), 10)
        // Wholly below the line, wholly above it, a page that does not scroll and no button at all.
        XCTAssertEqual(InicioEnd.room(button: button, content: 1000, viewport: 800, clear: 154), 0)
        XCTAssertEqual(InicioEnd.room(button: button, content: 1300, viewport: 800, clear: 154), 0)
        XCTAssertEqual(InicioEnd.room(button: button, content: 700, viewport: 800, clear: 154), 0)
        XCTAssertEqual(InicioEnd.room(button: .zero, content: 1190, viewport: 800, clear: 154), 0)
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
            let clear = TopVeil.height(inset: window.safeAreaInsets.top)
            XCTAssertFalse(frame.minY < clear - 1 && frame.maxY > clear + 1, "\(below) after the button leaves it at \(frame.minY)–\(frame.maxY), line at \(clear)")
        }
    }

    private final class Probe: UIView {}

    private struct Marker: UIViewRepresentable {
        let view: Probe
        func makeUIView(context: Context) -> Probe { view }
        func updateUIView(_ uiView: Probe, context: Context) {}
    }
}
