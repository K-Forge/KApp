import XCTest
@testable import KApp

@MainActor
final class CampusLabelClearanceTests: XCTestCase {
    private let bounds = CGRect(x: 0, y: 0, width: 400, height: 500)
    private let text = CGSize(width: 90, height: 16)

    func testANameNeverCoversARoof() throws {
        let roof = CGRect(x: 190, y: 240, width: 20, height: 12)
        // A small neighbour right under it, where the name would go first.
        let below = CGRect(x: 185, y: 262, width: 30, height: 10)
        let place = try XCTUnwrap(CampusMapLabels.clear(text, of: roof, in: bounds, avoiding: [below]))
        let chip = CampusMapLabels.chip(place.box)
        XCTAssertFalse(chip.intersects(roof))
        XCTAssertFalse(chip.intersects(below))
        XCTAssertTrue(bounds.contains(chip))
    }

    func testABoxedInRoofGetsALineOrNoNameAtAll() throws {
        let roof = CGRect(x: 190, y: 240, width: 20, height: 12)
        let around = roof.insetBy(dx: -18, dy: -18)
        let ring = [
            CGRect(x: around.minX, y: around.minY, width: around.width, height: 6),
            CGRect(x: around.minX, y: around.maxY - 6, width: around.width, height: 6),
            CGRect(x: around.minX, y: around.minY, width: 6, height: around.height),
            CGRect(x: around.maxX - 6, y: around.minY, width: 6, height: around.height),
        ]
        XCTAssertEqual(try XCTUnwrap(CampusMapLabels.clear(text, of: roof, in: bounds, avoiding: ring)).led, true)
        XCTAssertNil(CampusMapLabels.clear(text, of: roof, in: bounds, avoiding: [bounds]))
    }

    func testALineNeverRunsBehindAnotherName() throws {
        let roof = CGRect(x: 190, y: 240, width: 20, height: 12)
        // Another building's name right under the roof: a name further down would need a line through it.
        let name = CGRect(x: 150, y: 256, width: 100, height: 22)
        let place = try XCTUnwrap(CampusMapLabels.clear(text, of: roof, in: bounds, avoiding: [], names: [name]))
        XCTAssertFalse(CampusMapLabels.chip(place.box).intersects(name))
        if place.led { XCTAssertFalse(CampusMapLabels.crosses(CampusMapLabels.leader(from: roof, to: place.box), [name])) }
    }
}
