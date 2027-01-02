import SwiftUI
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

    func testThePointersNeverCoverEachOtherNorAControlAndOnlyPointAtWhatIsOutOfSight() throws {
        let buildings = try MapFixtures.buildings()
        let campus = try XCTUnwrap(CampusMapGeometry(
            ground: CampusGround(campus: "Sede Principal", source: "prueba", blocks: []), buildings: buildings
        ))
        XCTAssertGreaterThanOrEqual(campus.buildings.count, 8)
        // The screen as it is, and with the keyboard up.
        for size in [CGSize(width: 402, height: 590), CGSize(width: 402, height: 260)] {
            let viewport = CampusViewport(campus, size: size)
            let control = CGRect(x: size.width - 62, y: size.height - 140, width: 62, height: 140)
            let toward = campus.buildings.map(\.code)
            for code in toward {
                for factor in [1, 1.5, 2.25, 4, 100] as [CGFloat] {
                    let frame = viewport.zoomed(viewport.home, by: factor, toward: code)
                    let gone = CampusPointers.outOfSight(campus, frame: frame, in: size)
                    let wanted = gone.map {
                        CampusPointers.Wanted(code: $0.code, at: frame.place(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY), in: size), size: CGSize(width: 130, height: 44))
                    }
                    let out = Set(gone.map(\.code))
                    let roofs = campus.buildings.filter { !out.contains($0.code) }
                        .flatMap { building in building.rings.map { ring in ring.map { frame.place($0, in: size) } } }
                    let spots = CampusPointers.place(wanted, in: size, blocked: [control], roofs: roofs)
                    // Seen as it opens, every building out of sight is pointed at.
                    if factor == 1, size.height > 400 { XCTAssertEqual(Set(spots.keys), out, "\(code) \(factor)") }
                    let chips = spots.values.map { CampusPointers.chip($0, CGSize(width: 130, height: 44)) }
                    for (index, chip) in chips.enumerated() {
                        XCTAssertFalse(chip.intersects(control), "\(code) \(factor)")
                        XCTAssertFalse(roofs.contains { CampusPointers.covers($0, chip) }, "over a building: \(code) \(factor)")
                        XCTAssertTrue(CGRect(origin: .zero, size: size).contains(chip), "\(code) \(factor)")
                        for other in chips[(index + 1)...] { XCTAssertFalse(chip.intersects(other), "\(code) \(factor)") }
                    }
                }
            }
        }
    }

    func testARoofIsCoveredByWhatCrossesItsEdgeOrLiesInsideAndNotByWhatSitsInItsNotch() {
        // An L: the notch is inside the box around it and outside the roof.
        let ell = [(0, 0), (100, 0), (100, 30), (30, 30), (30, 100), (0, 100)].map { CGPoint(x: $0.0, y: $0.1) }
        XCTAssertTrue(CampusPointers.covers(ell, CGRect(x: 90, y: 20, width: 20, height: 20)))
        XCTAssertTrue(CampusPointers.covers(ell, CGRect(x: 5, y: 5, width: 10, height: 10)))
        XCTAssertFalse(CampusPointers.covers(ell, CGRect(x: 50, y: 50, width: 40, height: 40)))
    }

    func testTheCreditStaysSmallAtTheLargestTextSoTheMapCanStillBeTouched() {
        let credit = "Mapa de Referencia para Bogotá D.C., Infraestructura de Datos Espaciales para el Distrito Capital (IDECA) - UAECD, IDU y otras entidades. CC BY 4.0."
        func height(_ size: DynamicTypeSize) -> CGFloat {
            let host = UIHostingController(rootView: CampusCredit(text: credit).dynamicTypeSize(size))
            return host.sizeThatFits(in: CGSize(width: 370, height: 2000)).height
        }
        XCTAssertEqual(height(.accessibility5), height(.xLarge), accuracy: 0.5)
        XCTAssertLessThan(height(.accessibility5), 90)
    }

    func testAPointerKeepsOffANameWhileThereIsRoomAndCoversItBeforeItIsLeftOut() {
        let size = CGSize(width: 300, height: 300)
        let wanted = [CampusPointers.Wanted(code: "A", at: CGPoint(x: 150, y: -100), size: CGSize(width: 100, height: 44))]
        let name = CGRect(x: 110, y: 0, width: 80, height: 30)
        let apart = CampusPointers.place(wanted, in: size, blocked: [], roofs: [], preferablyOff: [name])
        XCTAssertFalse(CampusPointers.chip(apart["A"] ?? .zero, wanted[0].size).intersects(name))
        let crowded = CampusPointers.place(wanted, in: size, blocked: [], roofs: [], preferablyOff: [CGRect(origin: .zero, size: size)])
        XCTAssertNotNil(crowded["A"])
    }
}
