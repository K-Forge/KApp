import SwiftUI
import XCTest
@testable import KApp

/// The course detail and the card that opens it, from the invented student of the Kotlin demo on the
/// real 1015 pensum. Written only with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`.
@MainActor
final class CourseDetailScreenshots: XCTestCase {

    private func demo(_ path: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("kotlin/app/src/demo/assets/demo/get/api")
        return try Data(contentsOf: root.appendingPathComponent(path))
    }

    private func render(_ view: some View, dark: Bool, typeSize: DynamicTypeSize) async throws -> UIImage {
        let host = UIHostingController(rootView: view.dynamicTypeSize(typeSize))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 393, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(900))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
    }

    func testCaptures() async throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("KAPP_SCREENSHOT_DIR is not set") }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        func write(_ image: UIImage, _ name: String) throws {
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        let decoder = JSONDecoder()
        let pensum = try decoder.decode(Pensum.self, from: demo("catalog/pensums/1015.json"))
        let student = try decoder.decode(StudentSemaphore.self, from: demo("semaphore/me.json"))
        let eligible = try decoder.decode([PensumCourse].self, from: demo("semaphore/me/eligible.json"))
        let data = SemaphoreData(semaphore: student, pensum: pensum, eligible: Set(eligible.map(\.pensumItemCode)))
        let passed = try XCTUnwrap(data.items.first { $0.status == .passed && $0.entry?.period != nil })
        let ahead = try XCTUnwrap(data.items.first { $0.status == .eligible })

        for (name, dark, size) in [("claro", false, DynamicTypeSize.large), ("oscuro", true, .large), ("texto-grande-claro", false, .accessibility3)] {
            try write(try await render(CourseDetailView(data: data, item: passed).background(KColor.surface), dark: dark, typeSize: size), "detalle-materia-tomada-\(name)")
        }
        try write(try await render(CourseDetailView(data: data, item: ahead).background(KColor.surface), dark: false, typeSize: .large), "detalle-materia-por-tomar-claro")
        try write(try await render(
            VStack { Spacer(); ChainCardView(data: data, item: ahead, onClose: {}).padding(16) }.background(KColor.background),
            dark: false, typeSize: .large
        ), "tarjeta-ver-detalle-claro")
    }
}
