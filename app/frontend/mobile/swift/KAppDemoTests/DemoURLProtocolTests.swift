import XCTest
@testable import KAppDemo

/// `APIClient` talks to the demo through a real `URLSession`, so these go the whole way a request goes.
final class DemoURLProtocolTests: XCTestCase {

    private func session() -> URLSession {
        DemoURLProtocol.session(backend: DemoBackend(files: DemoFixtures.files))
    }

    func testARequestIsAnsweredFromTheFiles() async throws {
        let (data, response) = try await session().data(from: URL(string: "https://demo.invalid/api/semaphore/me")!)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertFalse(data.isEmpty)
    }

    func testABodyThatIsAStreamIsReadToo() async throws {
        var request = URLRequest(url: URL(string: "https://demo.invalid/auth/microsoft")!)
        request.httpMethod = "POST"
        request.httpBody = Data(#"{"idToken":"x"}"#.utf8)
        let (_, response) = try await session().data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
    }

    func testARequestTheAppCancelsEndsCancelledAndNeverAnswers() async {
        let session = session()
        let task = Task { try await session.data(from: URL(string: "https://demo.invalid/api/semaphore/me")!) }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("a cancelled request must not be answered")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .cancelled)
        }
    }
}
