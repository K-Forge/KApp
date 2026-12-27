import SwiftUI
import XCTest
@testable import KApp

/// The geometry of Inicio's map, on squares made up for the test: no test draws a building of the university.
final class CampusMapTests: XCTestCase {
    private func square(_ lon: Double, _ lat: Double, side: Double = 0.0003) -> FootprintPart {
        FootprintPart(ring: [[lon, lat], [lon + side, lat], [lon + side, lat + side], [lon, lat + side], [lon, lat]])
    }

    private func building(_ code: String, campus: String = "Sede", _ parts: [FootprintPart]) -> Building {
        Building(code: code, name: "Edificio \(code)", campus: campus, footprint: parts)
    }

    private var ground: CampusGround {
        CampusGround(campus: "Sede", source: "prueba", blocks: [square(-74.063, 4.647, side: 0.003).ring])
    }

    private var geometry: CampusMapGeometry {
        CampusMapGeometry(ground: ground, buildings: [
            building("A", [square(-74.0620, 4.6480)]),
            // East and north of A.
            building("B", [square(-74.0600, 4.6500)]),
            building("SinPlano", []),
            building("Otra", campus: "Otra sede", [square(-74.1, 4.7)]),
        ])!
    }

    func testEastIsRightAndNorthIsUpInMetres() throws {
        let a = try XCTUnwrap(geometry.building("A")).bounds, b = try XCTUnwrap(geometry.building("B")).bounds
        XCTAssertGreaterThan(b.midX, a.midX)
        XCTAssertLessThan(b.midY, a.midY, "north is up, so a smaller y")
        XCTAssertEqual(a.width, 0.0003 * 111_320 * cos(4.649 * .pi / 180), accuracy: 0.1)
        XCTAssertEqual(a.height, 0.0003 * 110_540, accuracy: 0.1)
    }

    func testOnlyBuildingsOfTheCampusWithAFootprintAreDrawn() {
        XCTAssertEqual(geometry.buildings.map(\.code), ["A", "B"])
        XCTAssertNil(CampusMapGeometry(ground: ground, buildings: [building("SinPlano", [])]))
        XCTAssertNil(CampusMapGeometry(ground: ground, buildings: []))
    }

    func testTheFrameHoldsWhatItIsAskedForInAViewOfAnyShape() throws {
        for size in [CGSize(width: 390, height: 330), CGSize(width: 375, height: 180)] {
            for (target, origin) in [("A", nil), ("B", "A"), (nil, nil)] as [(String?, String?)] {
                let frame = geometry.frame(target: target, origin: origin)
                let asked = [target, origin].compactMap { $0 }
                for code in asked.isEmpty ? ["A", "B"] : asked {
                    for point in try XCTUnwrap(geometry.building(code)).rings.flatMap({ $0 }) {
                        let placed = frame.place(point, in: size)
                        XCTAssertTrue(CGRect(origin: .zero, size: size).contains(placed), "\(code) \(placed) in \(size)")
                    }
                }
            }
        }
    }

    func testOneSmallBuildingStillHasItsBlockAround() {
        let small = CampusMapGeometry(ground: ground, buildings: [building("A", [square(-74.062, 4.648, side: 0.00001)])])!
        XCTAssertEqual(small.frame(target: "A", origin: nil).side, CampusMapGeometry.minimumSide * 1.9, accuracy: 0.01)
    }

    func testAnUnknownBuildingShowsTheWholeCampus() {
        XCTAssertEqual(geometry.frame(target: "ZZ", origin: nil), geometry.frame(target: nil, origin: nil))
    }

    func testThePictureIsSpokenWithoutSpeakingOfARoute() {
        let both = CampusMapView.spoken(geometry, CampusMapFocus(target: "B", origin: "A"))
        XCTAssertEqual(both, "Mapa del campus: Edificio B. Vienes de Edificio A")
        XCTAssertEqual(CampusMapView.spoken(geometry, CampusMapFocus()), "Mapa del campus")
    }

    func testTheShapesAreReadAsTheServiceWritesThem() throws {
        let buildings = try JSONDecoder().decode([Building].self, from: Data("""
        [{"code":"A","name":"A","campus":"Sede","floors":[],"footprint":[{"floors":2,"basements":0,"ring":[[-74.0,4.6],[-74.1,4.6],[-74.1,4.7],[-74.0,4.6]]}]},
         {"code":"B","name":"B","campus":"Sede","floors":[],"footprint":"odd"}]
        """.utf8))
        XCTAssertEqual(buildings.map(\.footprint.count), [1, 0], "an odd footprint is none, never a building that fails")
        let ground = try JSONDecoder().decode(CampusGround.self, from: Data("""
        {"campus":"Sede","source":"IDECA","retrieved":"2026-09-27","blocks":[[[-74.0,4.6],[-74.1,4.6],[-74.1,4.7],[-74.0,4.6]]],"streets":[]}
        """.utf8))
        XCTAssertEqual(ground.blocks.count, 1)
    }
}
