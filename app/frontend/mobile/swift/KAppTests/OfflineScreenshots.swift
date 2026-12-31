import SwiftUI
import XCTest
@testable import KApp

/// Horario, Perfil and Semáforo drawn from their kept copies, for the pull request. Does nothing unless
/// `KAPP_SCREENSHOT_DIR` is set.
@MainActor
final class OfflineScreenshots: XCTestCase {
    private final class NoProfile: ProfileService {
        func myProfile() async throws -> UserProfile { throw APIError.offline }
    }

    private final class Auth: AuthService {
        func signInWithMicrosoft(idToken: String) async throws -> TokenResponse { throw APIError.offline }
        func refresh(refreshToken: String) async throws -> TokenResponse { throw APIError.offline }
        func logout(refreshToken: String) async throws {}
    }

    private func example<Value: Decodable>(_ type: Value.Type, _ path: String) throws -> Value {
        let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("kotlin/app/src/demo/assets/demo/get/api/\(path)")
        return try JSONDecoder().decode(type, from: Data(contentsOf: assets))
    }

    func testTheScreensWithoutNetwork() async throws {
        guard let directory = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("no KAPP_SCREENSHOT_DIR") }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("shots-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let cache = OfflineCache(folder: folder, keys: MemoryOfflineKeys())
        let copies = cache.account("user-a")
        let calendar = ScheduleCalendar()
        let today = calendar.date("2026-09-21")!
        copies.save(try example(WeekAgenda.self, "schedule/me/week.json"), as: WeekAgenda.copyName("2026-09-21"))
        copies.save(try example(UserProfile.self, "users/me.student.json"), as: "profile")
        let semaphore = try example(StudentSemaphore.self, "semaphore/me.json")
        copies.save(
            SemaphoreCopy(semaphore: semaphore, pensum: try example(Pensum.self, "catalog/pensums/\(semaphore.pensumCode).json"), eligible: [], plans: []),
            as: SemaphoreCopy.name
        )

        let noNetwork = StubSchedule()
        noNetwork.whole = .failure(.offline)
        noNetwork.weeks["2026-09-21"] = .failure(.offline)
        let schedule = ScheduleModel(service: noNetwork, map: StubMap(), copies: copies, today: today, calendar: calendar,
                                     defaults: UserDefaults(suiteName: "shots-\(UUID().uuidString)")!)
        await schedule.load()
        let token = TokenResponse(accessToken: "a", tokenType: "Bearer", expiresIn: 900, refreshToken: "r", refreshExpiresIn: 86400, userId: "user-a", roles: ["ROLE_STUDENT"])
        let app = AppModel(
            environment: .mock,
            services: Services(auth: Auth(), profile: NoProfile(), schedule: StubSchedule(), map: StubMap(), semaphore: StubSemaphore()),
            microsoft: MockMicrosoftSignIn(),
            sessions: SessionManager(auth: Auth(), store: MemorySessionStore(session: Session(token, issuedAt: Date()))),
            defaults: UserDefaults(suiteName: "shots-\(UUID().uuidString)")!,
            offline: cache
        )
        let workspace = try XCTUnwrap(app.workspace)
        await workspace.reloadProfile()
        let offline = StubSemaphore()
        offline.semaphore = .failure(.offline)
        let semaphoreModel = SemaphoreModel(service: offline, copies: copies)
        await semaphoreModel.load()

        for (name, style) in [("light", UIUserInterfaceStyle.light), ("dark", .dark)] {
            try await shoot(ScheduleView(model: schedule), "horario-\(name)", style, directory)
            try await shoot(ProfileView(workspace: workspace, onSignOut: {}), "perfil-\(name)", style, directory)
            try await shoot(SemaphoreView(model: semaphoreModel), "semaforo-\(name)", style, directory)
        }
    }

    private func shoot(_ view: some View, _ name: String, _ style: UIUserInterfaceStyle, _ directory: String) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = style
        window.rootViewController = UIHostingController(rootView: view)
        window.windowLevel = .alert
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await Task.sleep(for: .seconds(2))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try image.pngData()?.write(to: URL(fileURLWithPath: "\(directory)/\(name).png"))
    }
}
