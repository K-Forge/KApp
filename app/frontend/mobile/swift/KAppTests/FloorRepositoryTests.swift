import XCTest
@testable import KApp

/// Reading a floor again by its ETag (map 3.6): the same cases as Kotlin's `FloorRepositoryTest`,
/// plus a saved copy when there is no network, and a 304 with nothing to stand for it.
@MainActor
final class FloorRepositoryTests: XCTestCase {

    private let p1 = MapFixtures.p1

    private func fresh(_ plan: FloorPlan, _ etag: String? = "\"v3\"") -> Result<Conditional<FloorPlan>, APIError> {
        .success(.fresh(plan, etag: etag))
    }

    func testTheFirstReadSendsNoETagTheNextOneSendsTheOneItGot() async throws {
        let map = ScriptedMap(fresh(p1))
        let floors = FloorRepository(map: map)
        _ = try await floors.floor(building: "EC", floor: "P1")
        _ = try await floors.floor(building: "EC", floor: "P1")
        XCTAssertEqual(map.sent, [nil, "\"v3\""])
    }

    func testA304AnswersWithTheFloorAlreadyHeld() async throws {
        let map = ScriptedMap(fresh(p1), .success(.notModified))
        let floors = FloorRepository(map: map)
        let first = try await floors.floor(building: "EC", floor: "P1")
        let again = try await floors.floor(building: "EC", floor: "P1")
        XCTAssertEqual(again.plan, first.plan)
        XCTAssertNil(again.savedAt)
    }

    func testAChangedFloorReplacesTheOneHeldAndItsETagIsTheNextSent() async throws {
        let redrawn = FloorPlan(code: "P1", level: 1, name: "Piso 1", width: 120, height: 100, version: 4)
        let map = ScriptedMap(fresh(p1), fresh(redrawn, "\"v4\""), .success(.notModified))
        let floors = FloorRepository(map: map)
        _ = try await floors.floor(building: "EC", floor: "P1")
        let second = try await floors.floor(building: "EC", floor: "P1")
        XCTAssertEqual(second.plan, redrawn)
        _ = try await floors.floor(building: "EC", floor: "P1")
        XCTAssertEqual(map.sent.last, "\"v4\"")
    }

    func testFloorsAreHeldApartAndAnAnswerWithoutAnETagIsNeverAsked() async throws {
        let map = ScriptedMap(fresh(p1, nil))
        let floors = FloorRepository(map: map)
        _ = try await floors.floor(building: "EC", floor: "P1")
        _ = try await floors.floor(building: "EC", floor: "P1")
        _ = try await floors.floor(building: "EC", floor: "P2")
        XCTAssertEqual(map.sent, [nil, nil, nil])
    }

    /// There is no copy persisted between runs, so a 304 with nothing held can only be a server
    /// answering a request that carried no ETag: that is never turned into an empty floor.
    func testA304ToARequestWithNoETagIsNotAnAnswer() async {
        let floors = FloorRepository(map: ScriptedMap(.success(.notModified)))
        do {
            _ = try await floors.floor(building: "EC", floor: "P1")
            XCTFail("a 304 with nothing held must not become a floor")
        } catch {
            XCTAssertEqual(error as? APIError, .unreadableResponse)
        }
    }

    func testWithoutNetworkTheLastCopyReadIsShownMarkedAsSavedFromWhen() async throws {
        var clock = Date(timeIntervalSince1970: 1_000)
        let map = ScriptedMap(fresh(p1), .failure(.offline))
        let floors = FloorRepository(map: map, now: { clock })
        _ = try await floors.floor(building: "EC", floor: "P1")
        clock = Date(timeIntervalSince1970: 5_000)
        let offline = try await floors.floor(building: "EC", floor: "P1")
        XCTAssertEqual(offline.plan, p1)
        XCTAssertEqual(offline.savedAt, Date(timeIntervalSince1970: 1_000))
    }

    func testWithoutNetworkAndNothingReadIsOfflineNotAnEmptyFloor() async {
        let floors = FloorRepository(map: ScriptedMap(.failure(.offline)))
        do {
            _ = try await floors.floor(building: "EC", floor: "P1")
            XCTFail("nothing was read, so there is nothing to show")
        } catch {
            XCTAssertEqual(error as? APIError, .offline)
        }
    }

    func testA404IsNotFoundNotOfflineAndForgetsTheCopy() async throws {
        let map = ScriptedMap(fresh(p1), .failure(.notFound), .failure(.offline))
        let floors = FloorRepository(map: map)
        _ = try await floors.floor(building: "EC", floor: "P1")
        do {
            _ = try await floors.floor(building: "EC", floor: "P1")
            XCTFail("a floor that is gone is not saved")
        } catch {
            XCTAssertEqual(error as? APIError, .notFound)
        }
        do {
            _ = try await floors.floor(building: "EC", floor: "P1")
            XCTFail("the copy was forgotten")
        } catch {
            XCTAssertEqual(error as? APIError, .offline)
        }
    }

    func testAServerErrorIsNotPassedOffAsASavedCopy() async throws {
        let map = ScriptedMap(fresh(p1), .failure(.server(status: 500)))
        let floors = FloorRepository(map: map)
        _ = try await floors.floor(building: "EC", floor: "P1")
        do {
            _ = try await floors.floor(building: "EC", floor: "P1")
            XCTFail("a 500 says the server failed")
        } catch {
            XCTAssertEqual(error as? APIError, .server(status: 500))
        }
    }
}
