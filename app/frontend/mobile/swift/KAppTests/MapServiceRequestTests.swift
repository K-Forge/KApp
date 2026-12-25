import XCTest
@testable import KApp

/// The requests the map service sends, and how it reads a 304 (map 3.6).
@MainActor
final class MapServiceRequestTests: XCTestCase {

    private func service(status: Int = 200, body: String = "{}", headers: [String: String]? = nil) -> RemoteMapService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingURLProtocol.self]
        RecordingURLProtocol.requests = []
        RecordingURLProtocol.status = status
        RecordingURLProtocol.body = Data(body.utf8)
        RecordingURLProtocol.headers = headers
        return RemoteMapService(
            client: APIClient(environment: .mock, urlSession: URLSession(configuration: configuration))
        )
    }

    private let floor = #"{"code":"P1","level":1,"name":"Piso 1","width":100,"height":100,"version":3,"spaces":[]}"#

    override func tearDown() { RecordingURLProtocol.headers = nil }

    func testAFloorIsAGetOfItsPathWithNoETagTheFirstTimeAndTheETagItGotAfter() async throws {
        let first = try await service(body: floor, headers: ["ETag": "\"v3\""]).floor(building: "EC", floor: "P1", etag: nil)
        guard case .fresh(let plan, let etag) = first else { return XCTFail("a 200 is a floor") }
        XCTAssertEqual(plan.code, "P1")
        XCTAssertEqual(etag, "\"v3\"")
        let request = try XCTUnwrap(RecordingURLProtocol.requests.first)
        XCTAssertEqual(request.url?.path, "/api/map/buildings/EC/floors/P1")
        XCTAssertNil(request.value(forHTTPHeaderField: "If-None-Match"))

        _ = try await service(body: floor).floor(building: "EC", floor: "P1", etag: "\"v3\"")
        XCTAssertEqual(RecordingURLProtocol.requests.first?.value(forHTTPHeaderField: "If-None-Match"), "\"v3\"")
    }

    func testAConditionalReadNeverTakesTheSystemsDiskCache() async throws {
        _ = try await service(body: floor).floor(building: "EC", floor: "P1", etag: nil)
        XCTAssertEqual(RecordingURLProtocol.requests.first?.cachePolicy, .reloadIgnoringLocalCacheData)
    }

    func testA304IsNotModifiedNotAnError() async throws {
        let answer = try await service(status: 304, body: "").floor(building: "EC", floor: "P1", etag: "\"v3\"")
        guard case .notModified = answer else { return XCTFail("a 304 keeps the copy held") }
    }

    func testA404IsNotFoundAndAnOtherServerErrorIsAServerError() async {
        for (status, expected) in [(404, APIError.notFound), (500, .server(status: 500))] {
            do {
                _ = try await service(status: status).floor(building: "EC", floor: "P9", etag: nil)
                XCTFail("\(status) is an error")
            } catch {
                XCTAssertEqual(error as? APIError, expected)
            }
        }
    }

    func testACodeWithASlashNeverReachesThePath() async {
        do {
            _ = try await service().floor(building: "EC", floor: "../users", etag: nil)
            XCTFail("a code with a slash must be refused")
        } catch {
            XCTAssertEqual(error as? APIError, .badRequest(nil))
        }
        XCTAssertTrue(RecordingURLProtocol.requests.isEmpty)
    }

    func testTheBuildingsAreOneGet() async throws {
        let list = try await service(body: #"[{"code":"EC","name":"Edificio Central","campus":"Sede Principal","floors":[]}]"#).buildings()
        XCTAssertEqual(list.map(\.code), ["EC"])
        XCTAssertEqual(RecordingURLProtocol.requests.first?.url?.path, "/api/map/buildings")
    }
}
