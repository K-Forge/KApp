import XCTest
@testable import KApp

/// Fitting a floor to the screen and moving it with the fingers: the same cases as Kotlin's
/// `FloorViewportTest`, in points.
final class FloorViewportTests: XCTestCase {

    // 400 x 240 units, as the contract's example floor, in a 1080 x 1920 view with 40 points of padding.
    private let fit = FloorViewport.fit(bounds: MapBounds(x: 0, y: 0, width: 400, height: 240), viewWidth: 1080, viewHeight: 1920, padding: 40)
    private let delta = 0.001

    func testAWideFloorFillsTheWidthAndIsCentred() {
        XCTAssertEqual(fit.scale, 2.5, accuracy: delta)
        XCTAssertEqual(fit.screenX(0), 40, accuracy: delta)
        XCTAssertEqual(fit.screenX(400), 1040, accuracy: delta)
        XCTAssertEqual(fit.screenY(120), 960, accuracy: delta)
    }

    func testATallFloorFillsTheHeight() {
        let tall = FloorViewport.fit(bounds: MapBounds(x: 0, y: 0, width: 300, height: 1110), viewWidth: 1080, viewHeight: 1920, padding: 40)
        XCTAssertEqual(tall.scale, 1840.0 / 1110, accuracy: delta)
        XCTAssertEqual(tall.screenY(0), 40, accuracy: delta)
    }

    func testTheUnitsDoNotMatterOnlyTheShape() {
        let small = FloorViewport.fit(bounds: MapBounds(x: 0, y: 0, width: 40, height: 24), viewWidth: 1080, viewHeight: 1920, padding: 40)
        XCTAssertEqual(small.screenX(40), fit.screenX(400), accuracy: delta)
        XCTAssertEqual(small.screenY(24), fit.screenY(240), accuracy: delta)
    }

    func testADrawingInACornerOfItsUnitsIsFittedByWhatIsDrawn() {
        let corner = FloorViewport.fit(bounds: MapBounds(x: 1000, y: 2000, width: 400, height: 240), viewWidth: 1080, viewHeight: 1920, padding: 40)
        XCTAssertEqual(corner.scale, 2.5, accuracy: delta)
        XCTAssertEqual(corner.screenX(1000), 40, accuracy: delta)
        XCTAssertEqual(corner.screenX(1400), 1040, accuracy: delta)
        XCTAssertEqual(corner.screenY(2120), 960, accuracy: delta)
    }

    func testADoubleTapZoomsInTwiceAroundTheTapAndOnceAllTheWayInGoesBackToTheFit() {
        let once = fit.doubleTapped(x: 300, y: 900, fit: fit)
        XCTAssertEqual(once.zoom, 2, accuracy: delta)
        XCTAssertEqual(once.screenX((300 - fit.offsetX) / fit.scale), 300, accuracy: delta)
        let allIn = once.doubleTapped(x: 300, y: 900, fit: fit).doubleTapped(x: 300, y: 900, fit: fit)
        XCTAssertEqual(allIn.zoom, FloorViewport.maxZoom, accuracy: delta)
        XCTAssertEqual(allIn.doubleTapped(x: 300, y: 900, fit: fit), fit)
    }

    func testZoomingKeepsThePointUnderTheFingersWhereItIs() {
        let zoomed = fit.zoomed(2, pivotX: 300, pivotY: 900)
        XCTAssertEqual(zoomed.screenX((300 - fit.offsetX) / fit.scale), 300, accuracy: delta)
        XCTAssertEqual(zoomed.screenY((900 - fit.offsetY) / fit.scale), 900, accuracy: delta)
        XCTAssertEqual(zoomed.zoom, 2, accuracy: delta)
    }

    func testZoomStopsAtTheFitAndAtEightTimesIt() {
        XCTAssertEqual(fit.zoomed(0.2, pivotX: 0, pivotY: 0).zoom, 1, accuracy: delta)
        XCTAssertEqual(fit.zoomed(100, pivotX: 0, pivotY: 0).zoom, FloorViewport.maxZoom, accuracy: delta)
    }

    func testPanningMovesTheDrawingByTheFingersDistance() {
        let panned = fit.panned(dx: -50, dy: 30)
        XCTAssertEqual(panned.screenX(10), fit.screenX(10) - 50, accuracy: delta)
        XCTAssertEqual(panned.screenY(10), fit.screenY(10) + 30, accuracy: delta)
    }

    func testAScreenPointMapsBackToTheDrawingPointUnderIt() {
        let view = FloorViewport(scale: 0.5, offsetX: 40, offsetY: -10)
        XCTAssertEqual(view.drawingX(view.screenX(300)), 300, accuracy: delta)
        XCTAssertEqual(view.drawingY(view.screenY(700)), 700, accuracy: delta)
    }

    func testAFocusedSpaceSitsInTheMiddleOfTheView() {
        let room = MapBounds(x: 300, y: 100, width: 40, height: 20)
        let focused = fit.focused(on: room, viewWidth: 1080, viewHeight: 1920)
        XCTAssertEqual(focused.screenX(room.centreX), 540, accuracy: delta)
        XCTAssertEqual(focused.screenY(room.centreY), 960, accuracy: delta)
        XCTAssertGreaterThan(focused.zoom, 1)
    }

    func testAFocusedSpaceNeverFillsTheViewSoItsNeighboursStayInSight() {
        let room = MapBounds(x: 300, y: 100, width: 40, height: 20)
        let focused = fit.focused(on: room, viewWidth: 1080, viewHeight: 1920)
        XCTAssertLessThanOrEqual(Double(room.width) * focused.scale, 1080 * 0.35 + delta)
    }

    func testASpaceAsLargeAsTheFloorLeavesTheFitAsItWas() {
        let focused = fit.focused(on: MapBounds(x: 0, y: 0, width: 400, height: 240), viewWidth: 1080, viewHeight: 1920)
        XCTAssertEqual(focused.scale, fit.scale, accuracy: delta)
    }

    func testATinySpaceIsNotZoomedPastTheLimit() {
        let focused = fit.focused(on: MapBounds(x: 10, y: 10, width: 1, height: 1), viewWidth: 1080, viewHeight: 1920)
        XCTAssertEqual(focused.zoom, FloorViewport.maxZoom, accuracy: delta)
    }

    // MARK: Never lost, never out of reach

    private let floor = MapBounds(x: 0, y: 0, width: 400, height: 240)
    private let view = (width: 1080.0, height: 1920.0)

    private func middleIsOverTheFloor(_ v: FloorViewport, file: StaticString = #filePath, line: UInt = #line) {
        let x = v.drawingX(view.width / 2), y = v.drawingY(view.height / 2)
        XCTAssertTrue((0...400).contains(x) && (0...240).contains(y), "middle at \(x), \(y)", file: file, line: line)
    }

    func testAtFourAndEightTimesEveryCornerOfTheFloorCanBeInTheMiddleOfTheView() {
        for zoom in [4.0, 8.0] {
            for corner in [(0.0, 0.0), (400, 0), (0, 240), (400, 240)] {
                let zoomed = fit.zoomed(zoom, pivotX: view.width / 2, pivotY: view.height / 2)
                // Dragged until the corner is where the middle of the view is.
                let dragged = zoomed.panned(dx: view.width / 2 - zoomed.screenX(corner.0), dy: view.height / 2 - zoomed.screenY(corner.1))
                let kept = dragged.kept(floor, viewWidth: view.width, viewHeight: view.height)
                XCTAssertEqual(kept.screenX(corner.0), view.width / 2, accuracy: delta, "zoom \(zoom) corner \(corner)")
                XCTAssertEqual(kept.screenY(corner.1), view.height / 2, accuracy: delta, "zoom \(zoom) corner \(corner)")
            }
        }
    }

    func testAnEnormousDragInAnyDirectionLeavesTheMiddleOfTheViewOverTheFloor() {
        for zoom in [1.0, 4.0, 8.0] {
            for (dx, dy) in [(90_000.0, 0.0), (-90_000, 0), (0, 90_000), (0, -90_000), (90_000, -90_000), (-90_000, 90_000)] {
                let dragged = fit.zoomed(zoom, pivotX: 300, pivotY: 900).panned(dx: dx, dy: dy)
                middleIsOverTheFloor(dragged.kept(floor, viewWidth: view.width, viewHeight: view.height))
            }
        }
    }

    func testTheInitialFitMovesNothing() {
        XCTAssertEqual(fit.kept(floor, viewWidth: view.width, viewHeight: view.height), fit)
    }

    func testAFocusedSpaceOpensWhereTheRuleAlreadyHolds() {
        let room = MapBounds(x: 300, y: 100, width: 40, height: 20)
        let focused = fit.focused(on: room, viewWidth: view.width, viewHeight: view.height)
        XCTAssertEqual(focused.kept(floor, viewWidth: view.width, viewHeight: view.height), focused)
    }

    func testADoubleTapFarFromTheFloorIsBroughtBackOverIt() {
        let tapped = fit.doubleTapped(x: 5, y: 1900, fit: fit)
        middleIsOverTheFloor(tapped.kept(floor, viewWidth: view.width, viewHeight: view.height))
    }

    func testKeepingTheMiddleNeverChangesTheScale() {
        let dragged = fit.zoomed(4, pivotX: 0, pivotY: 0).panned(dx: 50_000, dy: -80_000)
        XCTAssertEqual(dragged.kept(floor, viewWidth: view.width, viewHeight: view.height).scale, dragged.scale)
    }

    // MARK: Pinch and drag ending in any order

    private var base: FloorViewport { FloorViewport(scale: 2, offsetX: 10, offsetY: -20, fitScale: 1) }
    private let pinch = FloorViewport.Pinch(magnification: 2, pivotX: 150, pivotY: 100)

    private func assertSame(_ a: FloorViewport, _ b: FloorViewport, _ note: String, line: UInt = #line) {
        XCTAssertEqual(a.scale, b.scale, accuracy: 1e-9, note, line: line)
        XCTAssertEqual(a.offsetX, b.offsetX, accuracy: 1e-9, note, line: line)
        XCTAssertEqual(a.offsetY, b.offsetY, accuracy: 1e-9, note, line: line)
    }

    func testTheDrawingStaysWhereItWasSeenWhenTheDragEndsFirst() {
        let seen = base.composed(panX: 50, panY: -30, pinch: pinch)
        let afterDrag = base.afterPan(dx: 50, dy: -30, whilePinching: pinch)
        assertSame(afterDrag.composed(panX: 0, panY: 0, pinch: pinch), seen, "right after the drag ends")
        assertSame(afterDrag.afterPinch(pinch), seen, "once the pinch ends too")
    }

    func testTheDrawingStaysWhereItWasSeenWhenThePinchEndsFirst() {
        let seen = base.composed(panX: 50, panY: -30, pinch: pinch)
        let afterPinch = base.afterPinch(pinch)
        assertSame(afterPinch.composed(panX: 50, panY: -30, pinch: nil), seen, "right after the pinch ends")
        assertSame(afterPinch.afterPan(dx: 50, dy: -30, whilePinching: nil), seen, "once the drag ends too")
    }

    func testTheDrawingStaysWhereItWasSeenWhenBothEndTogether() {
        let seen = base.composed(panX: 50, panY: -30, pinch: pinch)
        assertSame(base.afterPan(dx: 50, dy: -30, whilePinching: pinch).afterPinch(pinch), seen, "drag first")
        assertSame(base.afterPinch(pinch).afterPan(dx: 50, dy: -30, whilePinching: nil), seen, "pinch first")
    }

    func testAPanDoesNotGrowWithThePinchWhenTheZoomStopsAtTheLimit() {
        let atLimit = FloorViewport(scale: 7, offsetX: 0, offsetY: 0, fitScale: 1)
        let big = FloorViewport.Pinch(magnification: 3, pivotX: 0, pivotY: 0)
        let seen = atLimit.composed(panX: 40, panY: 0, pinch: big)
        assertSame(atLimit.afterPan(dx: 40, dy: 0, whilePinching: big).afterPinch(big), seen, "zoom clamped at 8x")
    }

    func testAPanWithNoPinchIsJustAPan() {
        assertSame(base.afterPan(dx: 5, dy: 6, whilePinching: nil), base.panned(dx: 5, dy: 6), "plain pan")
    }
}
