import Foundation

/// Hands every request of the demo's `URLSession` to the `DemoBackend`, so `APIClient` runs as it
/// always does and the network is never touched.
final class DemoURLProtocol: URLProtocol {

    nonisolated(unsafe) private static var backend: DemoBackend?

    /// A session whose every request is answered by `backend`.
    static func session(backend: DemoBackend) -> URLSession {
        self.backend = backend
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DemoURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    /// The answer being prepared, so a request the app cancels is not answered afterwards.
    private var pending: Task<Void, Never>?

    override func startLoading() {
        // A body set through `httpBodyStream` is read here: `URLSession` moves `httpBody` there.
        var request = self.request
        if request.httpBody == nil, let stream = request.httpBodyStream {
            request.httpBody = Self.read(stream)
        }
        let demo = DemoRequest(request)
        let url = request.url!
        pending = Task { [weak self] in
            guard let backend = Self.backend else { return }
            let answer = await backend.answer(demo)
            // `stopLoading` ran meanwhile: the client no longer wants this answer.
            guard let self, !Task.isCancelled else { return }
            let response = HTTPURLResponse(
                url: url, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: answer.headers
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: answer.body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {
        pending?.cancel()
        pending = nil
    }

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
