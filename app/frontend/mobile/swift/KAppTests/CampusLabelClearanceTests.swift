import UIKit
import XCTest
@testable import KApp

@MainActor
final class CampusLabelClearanceTests: XCTestCase {
    /// The university's buildings as the demo serves them, which are the map service's.
    private func campus() throws -> CampusMapGeometry {
        let demo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // KAppTests
            .deletingLastPathComponent()  // swift
            .deletingLastPathComponent()  // mobile
            .appendingPathComponent("kotlin/app/src/demo/assets/demo/get/api/map")
        let ground = try JSONDecoder().decode(CampusGround.self, from: Data(contentsOf: demo.appendingPathComponent("campuses/Sede Principal/ground.json")))
        let buildings = try JSONDecoder().decode([Building].self, from: Data(contentsOf: demo.appendingPathComponent("buildings.json")))
        return try XCTUnwrap(CampusMapGeometry(ground: ground, buildings: buildings))
    }

    /// Mapa's campus on several phones: every building keeps its name, and the names and lines stay out of each other's way.
    func testEveryBuildingOfTheCampusIsNamedAndNoLineCrossesAnything() throws {
        let geometry = try campus()
        let frame = geometry.frame(target: nil, origin: nil)
        for size in [CGSize(width: 375, height: 510), CGSize(width: 393, height: 560), CGSize(width: 402, height: 591), CGSize(width: 440, height: 660)] {
            let bounds = CGRect(x: 2, y: 2, width: size.width - 4, height: size.height - 140)
            let named = geometry.buildings.map { shape in
                let roof = CampusMapGeometry.box(shape.rings.flatMap { $0 }.map { frame.place($0, in: size) })
                let text = (shape.name as NSString).boundingRect(
                    with: CGSize(width: size.width * 0.385, height: 60), options: .usesLineFragmentOrigin,
                    attributes: [.font: KFont.uiFont(size: 11, weight: .semibold)], context: nil
                ).size
                return (name: shape.name, set: CampusMapLabels.Named(roof: roof, text: CGSize(width: ceil(text.width), height: ceil(text.height))))
            }.sorted { $0.set.roof.width * $0.set.roof.height > $1.set.roof.width * $1.set.roof.height }
            let places = CampusMapLabels.layout(named.map(\.set), in: bounds)

            for (index, place) in places.enumerated() {
                let name = named[index].name
                guard let place else {
                    XCTFail("\(name) has no name on \(size)")
                    continue
                }
                let chip = CampusMapLabels.chip(place.box)
                XCTAssertTrue(bounds.contains(chip), "\(name) leaves the view on \(size)")
                XCTAssertFalse(named.contains { $0.set.roof.intersects(chip) }, "\(name) covers a roof on \(size)")
                for (other, theirs) in places.enumerated() where other != index {
                    guard let theirs else { continue }
                    XCTAssertFalse(CampusMapLabels.chip(theirs.box).intersects(chip), "\(name) and \(named[other].name) overlap on \(size)")
                    guard let line = place.line else { continue }
                    XCTAssertFalse(CampusMapLabels.crosses(line, [CampusMapLabels.chip(theirs.box)]),
                                   "the line of \(name) runs over \(named[other].name) on \(size)")
                    if let second = theirs.line {
                        XCTAssertFalse(CampusMapLabels.meet(line, second), "the lines of \(name) and \(named[other].name) meet on \(size)")
                    }
                }
            }
        }
    }

    func testCrossingLinesAreSeenAsSuch() {
        let across = CampusMapLabels.Leader(start: CGPoint(x: 0, y: 10), end: CGPoint(x: 20, y: 10))
        let down = CampusMapLabels.Leader(start: CGPoint(x: 10, y: 0), end: CGPoint(x: 10, y: 20))
        let apart = CampusMapLabels.Leader(start: CGPoint(x: 0, y: 40), end: CGPoint(x: 20, y: 40))
        XCTAssertTrue(CampusMapLabels.meet(across, down))
        XCTAssertFalse(CampusMapLabels.meet(across, apart))
    }

    func testAViewWithNoRoomGoesWithoutNamesInsteadOfOverlappingThem() {
        let roof = CGRect(x: 10, y: 10, width: 20, height: 12)
        let places = CampusMapLabels.layout([.init(roof: roof, text: CGSize(width: 90, height: 16))], in: CGRect(x: 0, y: 0, width: 40, height: 30))
        XCTAssertEqual(places, [nil])
    }
}
