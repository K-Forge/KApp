import SwiftUI
import XCTest
@testable import KApp

/// Draws the bar to PNG files for the pull request. It does nothing unless `KAPP_SCREENSHOT_DIR` is set:
///
///     TEST_RUNNER_KAPP_SCREENSHOT_DIR=/tmp/shots xcodebuild test ... -only-testing:KAppTests/BottomBarScreenshots
@MainActor
final class BottomBarScreenshots: XCTestCase {

    private func shot(_ name: String, width: CGFloat = 393, dark: Bool = false, typeSize: DynamicTypeSize? = nil,
                      selection: KAppDestination = .semaphore, collapsed: Bool = false, context: BarContext? = nil) throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("no KAPP_SCREENSHOT_DIR") }
        let view = ZStack(alignment: .bottom) {
            KColor.background
            // What is under the bar: a card that scrolls under it, which must not be legible below it.
            VStack(spacing: 10) {
                ForEach(0..<14) { row in
                    Text("Contenido que pasa por debajo de la barra \(row)")
                        .font(KType.body).padding().frame(maxWidth: .infinity, alignment: .leading).kCard()
                }
            }.padding(16).fixedSize(horizontal: false, vertical: true).frame(width: width, height: 852, alignment: .bottom).clipped()
            KTabBar(destinations: KAppDestination.visible(to: .student), selection: selection, collapsed: collapsed,
                    context: context) { _ in }
        }
        .frame(width: width, height: 852)
        .transformEnvironment(\.dynamicTypeSize) { if let typeSize { $0 = typeSize } }
        let host = UIHostingController(rootView: view)
        host.safeAreaRegions = []
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: 852)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    private let lesson = BarContext.lesson(ScheduleFixtures.occurrence(course: "DESARROLLO DE APLICACIONES MÓVILES"), startsIn: 25, place: "Salón 612")

    func testOpenSemaforoNarrow() throws { try shot("barra-semaforo-320", width: 320) }
    func testOpenSemaforo() throws { try shot("barra-semaforo-393") }
    func testOpenHorarioDark() throws { try shot("barra-horario-oscuro", dark: true, selection: .schedule) }
    func testOpenLargeText() throws { try shot("barra-texto-grande", typeSize: .accessibility2, selection: .schedule) }
    func testFoldedWithClass() throws { try shot("barra-plegada-clase", collapsed: true, context: lesson) }
    func testFoldedWithClassNarrow() throws { try shot("barra-plegada-clase-320", width: 320, collapsed: true, context: lesson) }
    func testFoldedFindRoom() throws { try shot("barra-plegada-salon", collapsed: true, context: .findRoom) }
    func testFoldedDark() throws { try shot("barra-plegada-oscuro", dark: true, collapsed: true, context: lesson) }
    func testFoldedLargeText() throws { try shot("barra-plegada-texto-grande", typeSize: .accessibility2, collapsed: true, context: lesson) }

    // The widths the mock-up is compared at: 375 (SE, mini) and 390 (16e), with Inicio selected as it draws it.
    func testMockWidths() throws {
        for width in [CGFloat(375), 390] {
            for dark in [false, true] {
                let suffix = "\(Int(width))-\(dark ? "oscuro" : "claro")"
                try shot("barra-abierta-\(suffix)", width: width, dark: dark, selection: .home)
                try shot("barra-plegada-\(suffix)", width: width, dark: dark, selection: .home, collapsed: true, context: lesson)
            }
        }
    }
}
