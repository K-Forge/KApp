import XCTest
@testable import KApp

/// The cases of the Kotlin client's `CanvasViewportTest`.
final class CanvasViewportTests: XCTestCase {
    // A phone: 1080 x 2000 px at 3x, over a canvas of 9 columns, 3.6 columns' worth of rows.
    private let frame = CanvasViewport.Frame(
        viewWidth: 1080, viewHeight: 2000, contentWidth: 1764, contentHeight: 1000,
        density: 3, topInset: 300, bottomInset: 300
    )
    private let boxes = [
        CanvasBox(code: "a", left: 20, top: 20, width: 148, height: 58),
        CanvasBox(code: "b", left: 20, top: 100, width: 148, height: 58),
        CanvasBox(code: "c", left: 216, top: 20, width: 148, height: 58),
    ]

    func testTodoShowsTheWholeCanvasCentredUnderTheHeadings() {
        let v = CanvasViewport.fitAll(frame)
        let right = v.screenX(frame, frame.contentWidth)
        XCTAssertTrue(v.screenX(frame, 0) >= 0 && right <= frame.viewWidth)
        XCTAssertEqual(v.offsetY, frame.topInset, accuracy: 0.5)
        XCTAssertEqual(v.screenX(frame, 0), frame.viewWidth - right, accuracy: 1)
    }

    func testItOpensOnAColumnAtAReadableSizeCentredOnIt() {
        let v = CanvasViewport.opening(frame, columnLeft: 5 * 196 + 20, columnWidth: 148)
        XCTAssertEqual(v.zoom, CanvasViewport.readableZoom, accuracy: 0.001)
        XCTAssertEqual(v.screenX(frame, 5 * 196 + 20 + 74), frame.viewWidth / 2, accuracy: 1)
    }

    func testAPinchKeepsThePointUnderTheFingersWhereItIs() {
        let v = CanvasViewport(zoom: 0.9, offsetX: -400, offsetY: 300)
        let under = (v.contentX(frame, 540), v.contentY(frame, 900))
        let z = v.zoomed(frame, factor: 1.5, px: 540, py: 900)
        XCTAssertEqual(under.0, z.contentX(frame, 540), accuracy: 0.05)
        XCTAssertEqual(under.1, z.contentY(frame, 900), accuracy: 0.05)
    }

    func testZoomNeverGoesPastTheBounds() {
        let v = CanvasViewport.fitAll(frame)
        XCTAssertEqual(v.zoomed(frame, factor: 100, px: 500, py: 800).zoom, frame.maxZoom, accuracy: 0.0001)
        XCTAssertEqual(v.zoomed(frame, factor: 0.001, px: 500, py: 800).zoom, frame.minZoom, accuracy: 0.0001)
    }

    func testTheCanvasCanNotBeDraggedOutOfSight() {
        let v = CanvasViewport(zoom: 0.9, offsetX: 0, offsetY: 300).panned(frame, dx: 100000, dy: 100000)
        XCTAssertEqual(v.offsetX, frame.viewWidth * CanvasViewport.edgeSlack, accuracy: 0.01)
        let far = CanvasViewport(zoom: 0.9, offsetX: 0, offsetY: 300).panned(frame, dx: -100000, dy: -100000)
        XCTAssertEqual(far.offsetX, frame.viewWidth * 0.75 - frame.contentWidth * 3 * 0.9, accuracy: 0.01)
        XCTAssertTrue(far.screenY(frame, frame.contentHeight) >= frame.viewHeight * 0.75 - 0.01)
    }

    func testADoubleTapGoesInAndBackToTodoOnceItIsAsCloseAsItGoes() {
        let v = CanvasViewport.fitAll(frame)
        XCTAssertGreaterThan(v.doubleTapped(frame, x: 500, y: 900).zoom, v.zoom)
        let closest = CanvasViewport(zoom: frame.maxZoom, offsetX: -500, offsetY: 300)
        XCTAssertEqual(closest.doubleTapped(frame, x: 500, y: 900), CanvasViewport.fitAll(frame))
    }

    func testFarOutABoxIsOnlyItsColour() {
        XCTAssertTrue(CanvasViewport(zoom: 0.3, offsetX: 0, offsetY: 0).isFar)
        XCTAssertFalse(CanvasViewport(zoom: 0.9, offsetX: 0, offsetY: 0).isFar)
    }

    func testATapOnABoxSelectsIt() {
        let v = CanvasViewport(zoom: 1, offsetX: 0, offsetY: 0)
        XCTAssertEqual(v.boxAt(frame, boxes: boxes, x: 90 * 3, y: 49 * 3, minTouch: 144)?.code, "a")
    }

    func testFarOutATapNearATinyBoxStillSelectsTheNearestOne() {
        let v = CanvasViewport(zoom: 0.2, offsetX: 0, offsetY: 0)
        // Box "a" is 30 x 10 px on screen at 0.2; a tap a little below its centre is within reach.
        let x = v.screenX(frame, boxes[0].centreX)
        let y = v.screenY(frame, boxes[0].centreY)
        XCTAssertEqual(v.boxAt(frame, boxes: boxes, x: x, y: y + 10, minTouch: 144)?.code, "a")
        // Between a and b, the nearer centre wins.
        XCTAssertEqual(v.boxAt(frame, boxes: boxes, x: x, y: v.screenY(frame, 100 + 20), minTouch: 144)?.code, "b")
    }

    func testACourseUnderTheCardIsBroughtIntoTheFreeAreaAndOneInPlainSightIsLeft() {
        let low = CanvasBox(code: "low", left: 20, top: 600, width: 148, height: 58)
        let v = CanvasViewport(zoom: 0.9, offsetX: 0, offsetY: 300)
        XCTAssertGreaterThan(v.screenY(frame, low.centreY), frame.viewHeight - 700)
        let r = v.revealed(frame, box: low, bottomReserve: 700)
        XCTAssertEqual(r.screenY(frame, low.centreY), (frame.topInset + frame.viewHeight - 700) / 2, accuracy: 1)
        let seen = CanvasBox(code: "seen", left: 20, top: 50, width: 148, height: 58)
        XCTAssertEqual(v.revealed(frame, box: seen, bottomReserve: 700), v)
    }

    func testTurningThePhoneKeepsThePointAtTheCentreWhereItWas() {
        let v = CanvasViewport(zoom: 1.2, offsetX: -900, offsetY: 150)
        let kept = v.memory(frame)
        var turned = frame
        turned.viewWidth = 2000
        turned.viewHeight = 1080
        turned.topInset = 200
        turned.bottomInset = 200
        let back = CanvasViewport.restore(turned, memory: kept)
        XCTAssertEqual(back.zoom, kept.zoom, accuracy: 0.0001)
        XCTAssertEqual(back.contentX(turned, 1000), kept.centreX, accuracy: 0.5)
        XCTAssertEqual(back.contentY(turned, 540), kept.centreY, accuracy: 0.5)
    }

    func testATapOnEmptyCanvasSelectsNothing() {
        let v = CanvasViewport(zoom: 1, offsetX: 0, offsetY: 0)
        XCTAssertNil(v.boxAt(frame, boxes: boxes, x: 700 * 3, y: 600 * 3, minTouch: 144))
    }

    // Beyond Kotlin's cases: the view in points, as it is on an iPhone (density 1).

    func testOnAnIPhoneTheWholeCanvasFitsAtTodoAndNeverLeavesTheView() {
        let phone = CanvasViewport.Frame(
            viewWidth: 393, viewHeight: 852, contentWidth: 1764, contentHeight: 1000,
            density: 1, topInset: 120, bottomInset: 90
        )
        let v = CanvasViewport.fitAll(phone)
        XCTAssertLessThanOrEqual(v.screenX(phone, phone.contentWidth), phone.viewWidth)
        XCTAssertLessThanOrEqual(v.screenY(phone, phone.contentHeight), phone.viewHeight - phone.bottomInset + 1)
    }
}
