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

/// What the map is asked to show, and when there is none.
@MainActor
final class CampusMapFocusTests: XCTestCase {
    private let before = ScheduleFixtures.occurrence(building: "JAAB", start: "08:00", end: "10:00", course: "A")
    private let next = ScheduleFixtures.occurrence(building: "EC", start: "10:30", end: "12:00", course: "B")

    func testInClassItIsItsBuildingAndBeforeLeavingAlsoTheOneTheyComeFrom() {
        let inClass = CampusMapFocus.make(.inClass(next, minutesLeft: 10, progress: 0.5, event: nil, next: nil), today: [before, next])
        XCTAssertEqual(inClass, CampusMapFocus(target: "EC", color: next.color))
        let leaving = CampusMapFocus.make(
            .startingSoon(next, startsIn: 20, leaveIn: 16, walkMinutes: 4, progress: 0.3, event: nil), today: [before, next]
        )
        XCTAssertEqual(leaving, CampusMapFocus(target: "EC", origin: "JAAB", color: next.color))
    }

    func testWithNothingToPointAtItIsTheWholeCampus() {
        for state in [NowState.unknown, .free(next: next, freeMinutes: 200), .doneForToday(next: nil), .noClassesToday(next: nil)] {
            XCTAssertEqual(CampusMapFocus.make(state, today: [before, next]), CampusMapFocus())
        }
    }

    private var file: URL!
    private var store: CampusMapStore { CampusMapStore(file: file) }

    override func setUp() {
        file = FileManager.default.temporaryDirectory.appendingPathComponent("campus-\(UUID().uuidString).json")
    }

    func testAMapThatDoesNotAnswerIsNoMapAndIsAskedAgain() async {
        let service = CampusService()
        service.buildingsAnswer = .failure(APIError.offline)
        let model = CampusMapModel(service: service, store: store)
        await model.load()
        XCTAssertNil(model.geometry)
        await model.load()
        XCTAssertEqual(service.asked, 2)
    }

    /// The public entry answers `404` to the ground until Backend opens it: no map, and no error anywhere.
    func testA404ForTheGroundIsNoMapAndIsNotKept() async {
        let service = CampusService()
        service.groundAnswer = .failure(APIError.notFound)
        let model = CampusMapModel(service: service, store: store)
        await model.load()
        XCTAssertNil(model.geometry)
        XCTAssertNil(store.read())
    }

    func testTheKeptGroundIsDrawnWhenTheServerCannotBeReachedForIt() async {
        let service = CampusService()
        await CampusMapModel(service: service, store: store).load()

        service.groundAnswer = .failure(APIError.offline)
        let later = CampusMapModel(service: service, store: store)
        await later.load()

        XCTAssertNotNil(later.geometry)
        XCTAssertNotNil(store.read())
    }

    func testAnUnchangedGroundIsAskedAboutWithItsETagAndNotReplaced() async {
        let service = CampusService()
        await CampusMapModel(service: service, store: store).load()
        let kept = store.read()

        service.groundAnswer = .success(.notModified)
        let later = CampusMapModel(service: service, store: store)
        await later.load()
        await later.load()

        XCTAssertNotNil(later.geometry)
        XCTAssertEqual(store.read(), kept)
        XCTAssertEqual(service.etags, [nil, "v1"], "asked once a session, with the tag of the copy")
    }

    func testAChangedGroundReplacesTheKeptOne() async {
        let service = CampusService()
        await CampusMapModel(service: service, store: store).load()

        service.groundAnswer = .success(.fresh(CampusGround(campus: "Sede", source: "otra", blocks: []), etag: "v2"))
        let later = CampusMapModel(service: service, store: store)
        await later.load()

        XCTAssertEqual(later.geometry?.credit, "otra")
        XCTAssertEqual(store.read()?.etag, "v2")
    }

    func testADamagedCopyIsDeletedAndAskedForAgain() async throws {
        try Data("{".utf8).write(to: file)
        XCTAssertNil(store.read())
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))

        try Data("{".utf8).write(to: file)
        let service = CampusService()
        await CampusMapModel(service: service, store: store).load()
        XCTAssertEqual(service.etags, [nil])
        XCTAssertEqual(store.read()?.etag, "v1")
    }

    func testAtAccessibilitySizesThereIsNoMapAndWithLargeTextASmallerOne() {
        XCTAssertNil(CampusBackdrop.height(.accessibility1, page: 800))
        XCTAssertEqual(CampusBackdrop.height(.xxLarge, page: 1000), 340)
        XCTAssertEqual(CampusBackdrop.height(.large, page: 1000), 460)
        XCTAssertEqual(CampusBackdrop.height(.large, page: 400), 270)
    }
}

final class CampusMapLabelsTests: XCTestCase {
    private let bounds = CGRect(x: 0, y: 0, width: 390, height: 200)
    private let text = CGSize(width: 90, height: 14)
    private let roof = CGRect(x: 170, y: 80, width: 50, height: 40)

    func testTheSideIsTheOneTheOtherPointMostlyLiesOn() {
        let from = CGPoint(x: 100, y: 100)
        XCTAssertEqual(CampusMapLabels.side(of: CGPoint(x: 110, y: 160), from: from), .below)
        XCTAssertEqual(CampusMapLabels.side(of: CGPoint(x: 90, y: 40), from: from), .above)
        XCTAssertEqual(CampusMapLabels.side(of: CGPoint(x: 180, y: 120), from: from), .right)
        XCTAssertEqual(CampusMapLabels.side(of: CGPoint(x: 20, y: 80), from: from), .left)
    }

    func testEachSideKeepsItsChipClearOfTheAnchor() {
        for side in CampusMapLabels.Side.allCases {
            let box = CampusMapLabels.box(text, beside: roof, sides: [side], in: bounds, avoiding: [])
            XCTAssertNotNil(box, "\(side)")
            XCTAssertFalse(CampusMapLabels.chip(box ?? roof).intersects(roof), "\(side)")
        }
    }

    func testTheNextSideIsTakenWhenOneCollidesOrDoesNotFit() {
        let top = CGRect(x: 170, y: 4, width: 50, height: 40)
        let box = CampusMapLabels.box(text, beside: top, sides: [.above, .below], in: bounds, avoiding: [])
        XCTAssertGreaterThan(box?.minY ?? 0, top.maxY)

        let taken = CGRect(x: 0, y: 122, width: 390, height: 40)
        let other = CampusMapLabels.box(text, beside: roof, sides: [.below, .above], in: bounds, avoiding: [taken])
        XCTAssertLessThan(other?.maxY ?? 999, roof.minY)
    }

    func testThereIsNoBoxWhenNothingFits() {
        XCTAssertNil(CampusMapLabels.box(text, beside: roof, sides: CampusMapLabels.Side.allCases, in: bounds, avoiding: [bounds]))
    }

    func testASideBoxSlidesToStayInTheView() {
        let edge = CGRect(x: 2, y: 80, width: 30, height: 30)
        let box = CampusMapLabels.box(text, beside: edge, sides: [.below], in: bounds, avoiding: [])
        XCTAssertEqual(box?.minX, CampusMapLabels.padding.width)
    }
}

final class CampusMapLabelsTests: XCTestCase {
    private let bounds = CGRect(x: 0, y: 0, width: 390, height: 200)
    private let text = CGSize(width: 90, height: 14)
    private let roof = CGRect(x: 170, y: 80, width: 50, height: 40)

    func testTheSideIsTheOneTheOtherPointMostlyLiesOn() {
        let from = CGPoint(x: 100, y: 100)
        XCTAssertEqual(CampusMapLabels.side(of: CGPoint(x: 110, y: 160), from: from), .below)
        XCTAssertEqual(CampusMapLabels.side(of: CGPoint(x: 90, y: 40), from: from), .above)
        XCTAssertEqual(CampusMapLabels.side(of: CGPoint(x: 180, y: 120), from: from), .right)
        XCTAssertEqual(CampusMapLabels.side(of: CGPoint(x: 20, y: 80), from: from), .left)
    }

    func testEachSideKeepsItsChipClearOfTheAnchor() {
        for side in CampusMapLabels.Side.allCases {
            let box = CampusMapLabels.box(text, beside: roof, sides: [side], in: bounds, avoiding: [])
            XCTAssertNotNil(box, "\(side)")
            XCTAssertFalse(CampusMapLabels.chip(box ?? roof).intersects(roof), "\(side)")
        }
    }

    func testTheNextSideIsTakenWhenOneCollidesOrDoesNotFit() {
        let top = CGRect(x: 170, y: 4, width: 50, height: 40)
        let box = CampusMapLabels.box(text, beside: top, sides: [.above, .below], in: bounds, avoiding: [])
        XCTAssertGreaterThan(box?.minY ?? 0, top.maxY)

        let taken = CGRect(x: 0, y: 122, width: 390, height: 40)
        let other = CampusMapLabels.box(text, beside: roof, sides: [.below, .above], in: bounds, avoiding: [taken])
        XCTAssertLessThan(other?.maxY ?? 999, roof.minY)
    }

    func testThereIsNoBoxWhenNothingFits() {
        XCTAssertNil(CampusMapLabels.box(text, beside: roof, sides: CampusMapLabels.Side.allCases, in: bounds, avoiding: [bounds]))
    }

    func testASideBoxSlidesToStayInTheView() {
        let edge = CGRect(x: 2, y: 80, width: 30, height: 30)
        let box = CampusMapLabels.box(text, beside: edge, sides: [.below], in: bounds, avoiding: [])
        XCTAssertEqual(box?.minX, CampusMapLabels.padding.width)
    }
}

/// A map service with one square building, whose answers each test sets.
private final class CampusService: MapService {
    static let one = [Building(code: "A", name: "A", campus: "Sede", footprint: [
        FootprintPart(ring: [[-74.0, 4.6], [-74.001, 4.6], [-74.001, 4.601], [-74.0, 4.6]]),
    ])]

    var buildingsAnswer: Result<[Building], APIError> = .success(one)
    var groundAnswer: Result<Conditional<CampusGround>, APIError> =
        .success(.fresh(CampusGround(campus: "Sede", source: "prueba", blocks: []), etag: "v1"))
    private(set) var asked = 0
    private(set) var etags: [String?] = []

    func buildings() async throws -> [Building] {
        asked += 1
        return try buildingsAnswer.get()
    }

    func ground(campus: String, etag: String?) async throws -> Conditional<CampusGround> {
        etags.append(etag)
        return try groundAnswer.get()
    }

    func space(room: String, buildingCode: String) async throws -> SpaceDetail { throw APIError.notFound }
    func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> { throw APIError.notFound }
    func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage { throw APIError.notFound }
    func spaceTypes() async throws -> [SpaceType] { [] }
    func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions { throw APIError.notFound }
}
