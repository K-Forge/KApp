import Foundation
@testable import KAppDemo

/// The demo's files as they sit in the repository, shared with Android.
enum DemoFixtures {
    static let directory: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // KAppDemoTests
        .deletingLastPathComponent()  // swift
        .deletingLastPathComponent()  // mobile
        .appendingPathComponent("kotlin/app/src/demo/assets/demo", isDirectory: true)

    static var files: DemoFiles { BundleDemoFiles(directory: directory) }

    static func request(
        _ method: String, _ path: String, query: [String: String] = [:], headers: [String: String] = [:], body: Data = Data()
    ) -> DemoRequest {
        var components = URLComponents(string: "https://demo.invalid/\(path)")!
        if !query.isEmpty { components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var request = URLRequest(url: components.url!)
        request.httpMethod = method
        request.allHTTPHeaderFields = headers
        if !body.isEmpty { request.httpBody = body }
        return DemoRequest(request)
    }
}
