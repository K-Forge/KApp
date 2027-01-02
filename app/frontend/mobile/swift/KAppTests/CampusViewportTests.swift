import XCTest
@testable import KApp

/// Moving the campus under the finger, on squares made up for the test.
@MainActor
final class CampusViewportTests: XCTestCase {
    private let size = CGSize(width: 300, height: 400)

    private func square(_ lon: Double, _ lat: Double) -> FootprintPart {
        let side = 0.0003
        return FootprintPart(ring: [[lon, lat], [lon + side, lat], [lon + side, lat + side], [lon, lat + side], [lon, lat]])
    }

    private var geometry: CampusMapGeometry {
        CampusMapGeometry(
            ground: CampusGround(campus: "Sede", source: "prueba", blocks: []),
            buildings: [
                Building(code: "A", name: "Edificio A", campus: "Sede", footprint: [square(-74.0620, 4.6480)]),
                Building(code: "B", name: "Edificio B", campus: "Sede", footprint: [square(-74.0600, 4.6500)]),
            ]
        )!
    }

    func testItNeverGoesFartherThanTheWholeCampusNorNearerThanOneBuilding() {
        let viewport = CampusViewport(geometry)
        XCTAssertEqual(viewport.zoomed(viewport.home, by: 0.1).side, viewport.home.side)
        XCTAssertEqual(viewport.zoomed(viewport.home, by: 100).side, CampusMapGeometry.minimumSide)
    }

    func testTheGroundFollowsTheFinger() {
        let viewport = CampusViewport(geometry)
        let start = viewport.zoomed(viewport.home, by: 2)
        let moved = viewport.panned(start, by: CGSize(width: 30, height: 0), in: size)
        XCTAssertEqual(moved.place(.zero, in: size).x - start.place(.zero, in: size).x, 30, accuracy: 0.01)
    }

    func testTheCentreStaysOnTheCampus() {
        let viewport = CampusViewport(geometry)
        let lost = viewport.panned(viewport.home, by: CGSize(width: 100_000, height: -100_000), in: size)
        XCTAssertEqual(lost.x, viewport.limits.minX)
        XCTAssertEqual(lost.y, viewport.limits.maxY)
    }

    func testATouchOnARoofIsThatBuildingAndOnEmptyGroundNone() throws {
        let geometry = self.geometry
        let frame = CampusViewport(geometry).home
        let bounds = try XCTUnwrap(geometry.building("B")).bounds
        let roof = frame.place(CGPoint(x: bounds.midX, y: bounds.midY), in: size)
        XCTAssertEqual(CampusViewport.building(at: roof, in: size, frame: frame, of: geometry), "B")
        XCTAssertNil(CampusViewport.building(at: CGPoint(x: -500, y: -500), in: size, frame: frame, of: geometry))
    }

    func testABuildingFarFromTheRestIsLeftOutSoTheOthersAreBig() throws {
        let spots = [(-74.0620, 4.6480), (-74.0614, 4.6480), (-74.0620, 4.6486), (-74.0560, 4.6480)]
        let campus = try XCTUnwrap(CampusMapGeometry(
            ground: CampusGround(campus: "Sede", source: "prueba", blocks: []),
            buildings: spots.enumerated().map { Building(code: "B\($0.offset)", name: "Edificio", campus: "Sede", footprint: [square($0.element.0, $0.element.1)]) }
        ))
        let viewport = CampusViewport(campus)
        XCTAssertLessThan(viewport.home.side, viewport.full.side / 2)
        XCTAssertEqual(viewport.zoomed(viewport.home, by: 0.01).side, viewport.full.side)
    }
}
