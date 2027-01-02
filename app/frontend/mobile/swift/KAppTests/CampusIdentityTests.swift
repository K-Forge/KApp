import UIKit
import XCTest
@testable import KApp

final class CampusIdentityTests: XCTestCase {
    private let identity = CampusIdentity.bundled

    func testTheCopyIsTheSharedFileByteForByte() throws {
        let shared = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/design/campus-buildings.json")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: shared.path), "docs/design/campus-buildings.json is not here")
        XCTAssertEqual(try Data(contentsOf: shared), try Data(contentsOf: CampusIdentity.bundledURL))
    }

    func testEveryDemoBuildingHasItsOwnSignAndEverySymbolAndColourExists() throws {
        for building in try MapFixtures.buildings() {
            XCTAssertNotNil(identity.buildings[building.code], building.code)
        }
        for entry in Array(identity.buildings.values) + [identity.fallback] {
            XCTAssertNotNil(rgb(of: entry.light), entry.light)
            XCTAssertNotNil(rgb(of: entry.dark), entry.dark)
            for symbol in [entry.symbol] + entry.services.map(\.symbol) {
                XCTAssertNotNil(UIImage(systemName: symbol), symbol)
            }
        }
    }

    func testAnUnknownBuildingKeepsTheMapsName() {
        XCTAssertEqual(identity.name("NEW", else: "Edificio nuevo"), "Edificio nuevo")
        XCTAssertEqual(identity.name("EC", else: "Edificio Central"), "Central")
    }
}

final class CampusStreetsTests: XCTestCase {
    private let size = CGSize(width: 400, height: 400)
    private let frame = CampusFrame(x: 0, y: 0, side: 400)

    func testAStreetIsWrittenAsASignSaysIt() {
        XCTAssertEqual(CampusStreets.short("Calle 63"), "Cl. 63")
        XCTAssertEqual(CampusStreets.short("Carrera 9 Bis"), "Cra. 9 Bis")
        XCTAssertEqual(CampusStreets.short("Avenida Calle 63"), "Av. Cl. 63")
        XCTAssertEqual(CampusStreets.short("Alameda"), "Alameda")
    }

    func testAStreetNameIsNeverUpsideDown() {
        XCTAssertEqual(CampusStreets.angle(from: CGPoint(x: 10, y: 0), to: .zero), 0, accuracy: 0.001)
        XCTAssertEqual(CampusStreets.angle(from: .zero, to: CGPoint(x: 0, y: -10)), .pi / 2, accuracy: 0.001)
    }

    func testAStreetIsOfferedOnItsLongestStretchInSightFirst() {
        let street = CampusMapGeometry.Street(name: "Calle 62", path: [CGPoint(x: -150, y: 0), CGPoint(x: -90, y: 0), CGPoint(x: 100, y: 0)])
        let written = CampusStreets.written([street], frame: frame, in: size, near: nil)
        XCTAssertEqual(Set(written.map(\.text)), ["Cl. 62"])
        XCTAssertEqual(written.first?.centre, CGPoint(x: 205, y: 200))
    }

    func testAShortStretchOrOneFarFromTheUniversityIsNotWritten() {
        let short = CampusMapGeometry.Street(name: "Calle 1", path: [.zero, CGPoint(x: 10, y: 0)])
        let far = CampusMapGeometry.Street(name: "Calle 2", path: [CGPoint(x: -150, y: 150), CGPoint(x: 0, y: 150)])
        XCTAssertTrue(CampusStreets.written([short], frame: frame, in: size, near: nil).isEmpty)
        XCTAssertTrue(CampusStreets.written([far], frame: frame, in: size, near: CGRect(x: -50, y: -50, width: 100, height: 100)).isEmpty)
    }
}

final class ElevatorRideTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    func testALongerWayTakesLongerAndNeverAWholeSecond() {
        XCTAssertLessThan(ElevatorRide(from: 0, to: 1, start: start).duration, ElevatorRide(from: 0, to: 4, start: start).duration)
        XCTAssertLessThan(ElevatorRide(from: 0, to: 30, start: start).duration, 1)
    }

    func testTheCarGoesThroughEveryFloorFromOneToTheOther() {
        let ride = ElevatorRide(from: 7, to: 1, start: start)
        XCTAssertFalse(ride.goingUp)
        XCTAssertEqual(ride.position(at: start), 7)
        XCTAssertEqual(ride.position(at: start.addingTimeInterval(ride.duration / 2)), 4, accuracy: 0.001)
        XCTAssertEqual(ride.position(at: start.addingTimeInterval(5)), 1)
    }
}
