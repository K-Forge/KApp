import SwiftUI
import UIKit
import XCTest
@testable import KApp

@MainActor
final class InicioEndTests: XCTestCase {
    private let block = CGRect(x: 16, y: 500, width: 360, height: 54)

    private func room(_ content: CGFloat, blocks: [CGRect]? = nil) -> CGFloat {
        InicioEnd.room(blocks: blocks ?? [block], content: content, viewport: 800, solid: 148)
    }

    func testRoomIsAddedWheneverABlockWouldRestCutByTheBar() {
        // At rest it would end at 164, and it must end 8 points inside the solid ground.
        XCTAssertEqual(room(1190), 24)
        XCTAssertEqual(room(1200), 14)
        // Wholly below the solid ground, well inside it, a page that does not scroll and no block at all.
        XCTAssertEqual(room(1000), 0)
        XCTAssertEqual(room(1150), 0)
        XCTAssertEqual(room(1300), 0)
        XCTAssertEqual(room(700), 0)
        XCTAssertEqual(room(1190, blocks: []), 0)
    }

    func testTheVeilCoversTheWholeKInBothSizes() {
        let inset: CGFloat = 62
        XCTAssertGreaterThan(TopVeil.solid(inset), inset + FloatingTopBar.top + FloatingTopBar.smallK)
        XCTAssertGreaterThan(TopVeil.solid(inset, large: true), inset + FloatingTopBar.top + FloatingTopBar.largeK)
    }

    func testTheNextBlockIsNotLeftCutEither() {
        // Hiding the first one brings the second to the line, so the page goes up for both.
        let next = CGRect(x: 16, y: 560, width: 360, height: 40)
        let added = room(1190, blocks: [block, next])
        XCTAssertEqual(added, 70)
        XCTAssertLessThanOrEqual(next.maxY - (1190 - 800 + added), 148 - InicioEnd.margin)
    }

    /// The real page, read to its end, over many lengths of what follows two blocks like those of "Tu día".
    func testOnScreenNoBlockRestsCutByTheBar() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for below in stride(from: CGFloat(200), through: 900, by: 30) {
            let probes = [Probe(), Probe()]
            let page = InicioScreen(
                onRefresh: {},
                map: Optional<(CGFloat, CGFloat) -> EmptyView>.none,
                topBar: { _ in EmptyView() }
            ) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 400)
                    Marker(view: probes[0]).frame(height: 54).clearsInicioBar()
                    Color.clear.frame(height: 20)
                    Marker(view: probes[1]).frame(height: 40).clearsInicioBar()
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
            let scroll = try XCTUnwrap(sequence(first: probes[0].superview, next: { $0?.superview }).compactMap { $0 as? UIScrollView }.first)
            let end = scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom
            scroll.setContentOffset(CGPoint(x: 0, y: max(end, -scroll.adjustedContentInset.top)), animated: false)
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(100))
            let solid = TopVeil.solid(window.safeAreaInsets.top)
            for probe in probes {
                let frame = probe.convert(probe.bounds, to: window)
                XCTAssertTrue(frame.minY >= solid - 1 || frame.maxY <= solid - InicioEnd.margin + 1,
                              "\(below) after: a block is left cut at \(frame.minY)–\(frame.maxY), solid to \(solid)")
            }
        }
    }

    private final class Probe: UIView {}

    private struct Marker: UIViewRepresentable {
        let view: Probe
        func makeUIView(context: Context) -> Probe { view }
        func updateUIView(_ uiView: Probe, context: Context) {}
    }
}
