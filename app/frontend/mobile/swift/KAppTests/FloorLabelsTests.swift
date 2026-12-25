import XCTest
@testable import KApp

/// The label rules of docs/design/MAP-STYLE.md: the same cases as Kotlin's `FloorLabelsTest`.
final class FloorLabelsTests: XCTestCase {

    private func space(
        name: String = "x", doorCode: String? = nil, bounds: MapBounds? = nil, shape: [MapPoint] = [],
        labelPoint: MapPoint? = nil, category: String? = nil
    ) -> FloorSpace {
        FloorSpace(
            code: "GENERATED-01", name: name, typeCode: "OFFICE", doorCode: doorCode, category: category,
            shape: shape, bounds: bounds, labelPoint: labelPoint
        )
    }

    private func candidate(
        _ item: String, _ box: LabelBox, spaceWidth: Double = 1000, rank: Int = 0, icon: LabelBox? = nil
    ) -> LabelCandidate<String> {
        LabelCandidate(item: item, box: box, spaceWidth: spaceWidth, rank: rank, icon: icon)
    }

    private func items(_ placed: [LabelCandidate<String>]) -> [String] { placed.map(\.item) }

    func testTheDoorCodeComesBeforeTheNameAndTheCodeIsNeverShown() {
        XCTAssertEqual(FloorLabels.text(space(name: "Aula", doorCode: "503-S")), "503-S")
        XCTAssertEqual(FloorLabels.text(space(name: "Laboratorio de Interactividad")), "Laboratorio de Interactividad")
        XCTAssertEqual(FloorLabels.text(space(name: "Aula", doorCode: " ")), "Aula")
        XCTAssertNil(FloorLabels.text(space(name: "")))
    }

    func testASpaceNobodyHasIdentifiedYetHasNoLabelUnlessItsDoorHasANumber() {
        XCTAssertNil(FloorLabels.text(space(name: "Sin identificar", category: "OTHER")))
        XCTAssertEqual(FloorLabels.text(space(name: "Sin identificar", doorCode: "214", category: "OTHER")), "214")
        XCTAssertEqual(FloorLabels.text(space(name: "Escalera por identificar", category: "CIRCULATION")), "Escalera por identificar")
    }

    func testALabelNotWhollyOnScreenIsHiddenRatherThanCutAtTheEdge() {
        let screen = LabelBox(left: 0, top: 0, right: 1080, bottom: 1920)
        let inside = candidate("inside", .centred(x: 540, y: 960, width: 200, height: 40))
        let cut = candidate("cut", .centred(x: 1050, y: 960, width: 200, height: 40))
        XCTAssertEqual(items(FloorLabels.place([inside, cut], view: screen)), ["inside"])
        XCTAssertEqual(FloorLabels.place([inside, cut]).count, 2)
    }

    func testTheAnchorIsTheLabelPointElseTheCentreOfTheBoundsElseOfTheShape() throws {
        let box = MapBounds(x: 80, y: 80, width: 160, height: 80)
        let centre = try XCTUnwrap(FloorLabels.anchor(space(bounds: box)))
        XCTAssertEqual([centre.x, centre.y], [160, 120])
        let point = try XCTUnwrap(FloorLabels.anchor(space(bounds: box, labelPoint: MapPoint(x: 100, y: 90))))
        XCTAssertEqual([point.x, point.y], [100, 90])
        let shape = [(0, 0), (10, 0), (10, 20), (0, 20)].map { MapPoint(x: $0.0, y: $0.1) }
        let fromShape = try XCTUnwrap(FloorLabels.anchor(space(shape: shape)))
        XCTAssertEqual([fromShape.x, fromShape.y], [5, 10])
        XCTAssertNil(FloorLabels.anchor(space()))
    }

    func testTheTextGrowsWithZoomBetweenTheStylesSizes() {
        let style = MapStyle.bundled.labels
        XCTAssertEqual(FloorLabels.size(zoom: 1, style: style), style.minSizeSp, accuracy: 0.001)
        XCTAssertEqual(FloorLabels.size(zoom: 2.5, style: style), (style.minSizeSp + style.maxSizeSp) / 2, accuracy: 0.001)
        XCTAssertEqual(FloorLabels.size(zoom: 8, style: style), style.maxSizeSp, accuracy: 0.001)
    }

    func testALabelWiderThanItsSpaceIsHidden() {
        let wide = candidate("wide", .centred(x: 50, y: 50, width: 120, height: 20), spaceWidth: 100)
        let narrow = candidate("narrow", .centred(x: 300, y: 50, width: 80, height: 20), spaceWidth: 100)
        XCTAssertEqual(items(FloorLabels.place([wide, narrow])), ["narrow"])
        XCTAssertEqual(FloorLabels.place([wide, narrow], hideWhenWiderThanSpace: false).count, 2)
    }

    func testOnACollisionTheLabelEarlierInThePriorityWinsWhateverTheOrderItCameIn() {
        let office = candidate("office", .centred(x: 50, y: 50, width: 60, height: 20), rank: 4)
        let elevator = candidate("elevator", .centred(x: 60, y: 55, width: 60, height: 20), rank: 0)
        let apart = candidate("apart", .centred(x: 400, y: 400, width: 60, height: 20), rank: 7)
        XCTAssertEqual(items(FloorLabels.place([office, elevator, apart])), ["elevator", "apart"])
    }

    func testAnIconStaysWhenItsLabelIsWiderThanItsSpaceAndIsNotHeldToThatWidth() throws {
        let icon = LabelBox.centred(x: 50, y: 50, width: 40, height: 40)
        let lift = candidate("lift", FloorLabels.below(icon, width: 200, height: 20, gap: 4), spaceWidth: 30, icon: icon)
        let placed = try XCTUnwrap(FloorLabels.place([lift]).first)
        XCTAssertEqual(placed.icon, icon)
        XCTAssertNil(placed.box)
    }

    func testAnIconAndItsLabelKeepOtherMarksOffBoth() {
        let icon = LabelBox.centred(x: 100, y: 100, width: 40, height: 40)
        let lift = candidate("lift", FloorLabels.below(icon, width: 80, height: 20, gap: 4), rank: 0, icon: icon)
        let onIcon = candidate("on icon", .centred(x: 100, y: 100, width: 30, height: 10), rank: 1)
        let onLabel = candidate("on label", .centred(x: 100, y: 135, width: 30, height: 10), rank: 1)
        let apart = candidate("apart", .centred(x: 400, y: 400, width: 30, height: 10), rank: 1)
        XCTAssertEqual(items(FloorLabels.place([onIcon, onLabel, apart, lift])), ["lift", "apart"])
    }

    func testAnIconCutByTheScreenEdgeIsHiddenWithItsLabel() {
        let screen = LabelBox(left: 0, top: 0, right: 1080, bottom: 1920)
        let icon = LabelBox.centred(x: 1075, y: 960, width: 40, height: 40)
        let lift = candidate("lift", FloorLabels.below(icon, width: 20, height: 20, gap: 4), icon: icon)
        XCTAssertTrue(FloorLabels.place([lift], view: screen).isEmpty)
    }

    func testTheLabelGoesCentredUnderItsIcon() {
        XCTAssertEqual(
            FloorLabels.below(LabelBox(left: 80, top: 80, right: 120, bottom: 120), width: 80, height: 20, gap: 4),
            LabelBox(left: 60, top: 124, right: 140, bottom: 144)
        )
    }

    func testBoxesThatOnlyTouchDoNotOverlap() {
        XCTAssertFalse(LabelBox(left: 0, top: 0, right: 10, bottom: 10).overlaps(LabelBox(left: 10, top: 0, right: 20, bottom: 10)))
        XCTAssertTrue(LabelBox(left: 0, top: 0, right: 10, bottom: 10).overlaps(LabelBox(left: 9, top: 9, right: 20, bottom: 20)))
    }
}
