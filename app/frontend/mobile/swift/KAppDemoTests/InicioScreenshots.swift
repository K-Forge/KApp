import SwiftUI
import XCTest
@testable import KAppDemo

/// Draws the whole app on Inicio in each state of the day, with the demo's data and the clock moved, to compare it
/// with the approved mock-up. Does nothing unless `KAPP_SCREENSHOT_DIR` is set.
@MainActor
final class InicioScreenshots: XCTestCase {
    private struct NoSchedule: ScheduleService {
        func mySchedule() async throws -> Schedule { throw APIError.offline }
        func week(containing date: String) async throws -> WeekAgenda { throw APIError.offline }
    }

    private func signedIn(schedule: ScheduleService? = nil) async -> AppModel {
        let client = APIClient(environment: .demo, urlSession: DemoURLProtocol.session(backend: DemoBackend(files: DemoFixtures.files)))
        let services = Services(
            auth: RemoteAuthService(client: client),
            profile: RemoteProfileService(client: client, mockExample: { "student" }),
            schedule: schedule ?? RemoteScheduleService(client: client),
            map: RemoteMapService(client: client),
            semaphore: RemoteSemaphoreService(client: client),
            lostFound: RemoteLostFoundService(client: client),
            damageReports: RemoteDamageReportService(client: client),
            events: DemoEvents(),
            notices: DemoNotices()
        )
        let sessions = SessionManager(auth: services.auth, store: MemorySessionStore())
        client.tokens = sessions
        let app = AppModel(
            environment: .demo, services: services, microsoft: MockMicrosoftSignIn(), sessions: sessions,
            defaults: UserDefaults(suiteName: "inicio-shots-\(UUID().uuidString)")!
        )
        await app.start(TokenResponse(
            accessToken: "a", tokenType: "Bearer", expiresIn: 900, refreshToken: "r", refreshExpiresIn: 86400,
            userId: "shots", roles: ["ROLE_STUDENT"]
        ))
        return app
    }

    private func scroller(in view: UIView) -> UIScrollView? {
        var found: [UIScrollView] = []
        func walk(_ view: UIView) {
            if let scroll = view as? UIScrollView { found.append(scroll) }
            view.subviews.forEach(walk)
        }
        walk(view)
        return found.max { $0.contentSize.height < $1.contentSize.height }
    }

    private func shoot(_ view: some View, _ name: String, _ directory: String, pages: Bool) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for (mode, style) in [("claro", UIUserInterfaceStyle.light), ("oscuro", .dark)] {
            let window = UIWindow(windowScene: scene)
            window.overrideUserInterfaceStyle = style
            window.rootViewController = UIHostingController(rootView: view.tint(KColor.action))
            window.windowLevel = .alert
            window.makeKeyAndVisible()
            defer { window.isHidden = true }
            try await Task.sleep(for: .seconds(2.5))
            func save(_ suffix: String) throws {
                let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                    window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }
                try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                try image.pngData()?.write(to: URL(fileURLWithPath: "\(directory)/\(name)-\(mode)\(suffix).png"))
            }
            try save("")
            guard pages, let scroll = scroller(in: window) else { continue }
            let bottom = scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height
            var page = 1
            var y = CGFloat(0)
            while y < bottom - 1, page <= 3 {
                y = min(y + 560, bottom)
                scroll.setContentOffset(CGPoint(x: 0, y: y), animated: false)
                try await Task.sleep(for: .seconds(0.5))
                try save("-\(page)")
                page += 1
            }
        }
    }

    func testInicioThroughTheDay() async throws {
        guard let directory = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("no KAPP_SCREENSHOT_DIR") }
        let saved = AppClock.offset
        defer { AppClock.offset = saved }
        func clock(_ hour: Int, _ minute: Int) {
            AppClock.offset = DemoClock.start().addingTimeInterval(Double((hour * 60 + minute) - (17 * 60 + 46)) * 60).timeIntervalSince(Date())
        }
        for (name, hour, minute) in [("salir", 17, 46), ("enclase", 16, 30), ("libre", 10, 0), ("listo", 22, 0)] {
            clock(hour, minute)
            let app = await signedIn()
            try await shoot(RootView(app: app), name, directory, pages: true)
        }
        clock(17, 46)
        let unread = await signedIn(schedule: NoSchedule())
        try await shoot(RootView(app: unread), "sindatos", directory, pages: false)

        let app = await signedIn()
        let workspace = try XCTUnwrap(app.workspace)
        await workspace.home.load()
        let text = workspace.home.nowText(at: AppClock.now())
        try await shoot(NowSheet(text: text, readsEvents: true), "hoja-k", directory, pages: false)
        await workspace.events.load()
        let event = try XCTUnwrap(workspace.events.upcoming(after: AppClock.now()).first)
        try await shoot(EventSheet(event: event, model: workspace.events, onDirections: {}), "hoja-evento", directory, pages: false)
        await workspace.notices.load()
        try await shoot(NoticesPanel(model: workspace.notices, onClose: {}), "panel-avisos", directory, pages: false)
        let notice = try XCTUnwrap(workspace.notices.sections(at: AppClock.now()).dueSoon.first)
        try await shoot(NoticeSheet(notice: notice, model: workspace.notices), "hoja-aviso", directory, pages: false)
        try await shoot(AlertsSheet(), "hoja-avisos", directory, pages: false)
    }
}
