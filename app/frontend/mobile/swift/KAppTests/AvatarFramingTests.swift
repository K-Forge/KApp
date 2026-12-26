import CoreGraphics
import XCTest
@testable import KApp

final class AvatarFramingTests: XCTestCase {
    private func start() -> AvatarFraming {
        AvatarFraming(AvatarCrop(imageWidth: 1200, imageHeight: 800, frame: 300))
    }

    private func same(_ a: AvatarCrop, _ b: AvatarCrop, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.zoom, b.zoom, accuracy: 0.0001, file: file, line: line)
        XCTAssertEqual(a.offsetX, b.offsetX, accuracy: 0.0001, file: file, line: line)
        XCTAssertEqual(a.offsetY, b.offsetY, accuracy: 0.0001, file: file, line: line)
    }

    func testTheDragEndingFirstIsNotCutWithTheOldZoom() {
        var framing = start()
        let drag = CGSize(width: -200, height: 0), zoom: CGFloat = 3
        let before = framing.live(drag: drag, zoom: zoom)
        // The drag ends while the pinch goes on: nothing jumps.
        framing.dragEnded(drag, pinchRunning: true)
        same(framing.live(zoom: zoom), before)
        // Cut with the old zoom (1) the drag would have been held to far less than at zoom 3.
        XCTAssertLessThan(abs(AvatarCrop(imageWidth: 1200, imageHeight: 800, frame: 300).moved(dx: -200).offsetX), abs(before.offsetX))
        framing.pinchEnded(zoom, dragRunning: false)
        same(framing.crop, before)
    }

    func testThePinchEndingFirstGivesTheSameFraming() {
        var framing = start()
        let drag = CGSize(width: -200, height: 40), zoom: CGFloat = 3
        let before = framing.live(drag: drag, zoom: zoom)
        framing.pinchEnded(zoom, dragRunning: true)
        same(framing.live(drag: drag), before)
        framing.dragEnded(drag, pinchRunning: false)
        same(framing.crop, before)
    }

    func testAGestureAloneIsSettledAtOnce() {
        var framing = start()
        framing.dragEnded(CGSize(width: -30, height: 0), pinchRunning: false)
        XCTAssertEqual(framing.crop.offsetX, -30, accuracy: 0.0001)
        framing.pinchEnded(2, dragRunning: false)
        XCTAssertEqual(framing.crop.zoom, 2, accuracy: 0.0001)
    }

    func testReplacingForgetsWhatWasHeld() {
        var framing = start()
        framing.dragEnded(CGSize(width: 50, height: 0), pinchRunning: true)
        framing.replace(with: framing.crop.zoomed(to: 2))
        same(framing.live(), framing.crop)
        XCTAssertEqual(framing.crop.zoom, 2, accuracy: 0.0001)
    }
}
