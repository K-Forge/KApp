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

    func testADragCannotTakeTheFloorOutOfSight() {
        let bounds = MapBounds(x: 0, y: 0, width: 400, height: 240)
        let gone = fit.panned(dx: 50_000, dy: -80_000)
        XCTAssertGreaterThan(gone.screenX(bounds.centreX), 1080, "without the limit the floor is lost")
        let kept = gone.kept(bounds, viewWidth: 1080, viewHeight: 1920)
        XCTAssertEqual(kept.screenX(bounds.centreX), 1080, accuracy: delta)
        XCTAssertEqual(kept.screenY(bounds.centreY), 0, accuracy: delta)
        XCTAssertEqual(kept.scale, gone.scale)
    }

    func testAFloorAlreadyInViewIsLeftWhereItIs() {
        XCTAssertEqual(fit.kept(MapBounds(x: 0, y: 0, width: 400, height: 240), viewWidth: 1080, viewHeight: 1920), fit)
    }
}
