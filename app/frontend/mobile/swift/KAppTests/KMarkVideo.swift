import SwiftUI
import XCTest
@testable import KApp

/// Puts the K on the screen and takes it through every mood, to record it for the pull request
/// (`xcrun simctl io booted recordVideo`). Does nothing unless `KAPP_KVIDEO` is set.
@MainActor
final class KMarkVideo: XCTestCase {

    private struct Stage: View {
        let mood: KMood
        var body: some View {
            VStack(spacing: 32) {
                LivingK(progress: progress, mood: mood, moving: true, short: "", open: false, label: "K", action: {})
                    .scaleEffect(3)
                    .frame(height: 230)
                Text(title).font(.title2.weight(.semibold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KColor.background)
        }
        private var progress: Double? {
            switch mood {
            case .inClass: 0.6
            case .leaving: 0.35
            case .event: 0.2
            case .still, .free: nil
            }
        }
        private var title: String {
            switch mood {
            case .still: "Sin datos"
            case .leaving: "Salir"
            case .inClass: "En clase"
            case .event: "Evento"
            case .free: "Libre"
            }
        }
    }

    func testTheKThroughItsMoods() async throws {
        guard ProcessInfo.processInfo.environment["KAPP_KVIDEO"] != nil else { throw XCTSkip("no KAPP_KVIDEO") }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: Stage(mood: .still))
        window.rootViewController = host
        window.windowLevel = .alert
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        for mood in [KMood.still, .leaving, .inClass, .event, .free, .still] {
            host.rootView = Stage(mood: mood)
            try await Task.sleep(for: .seconds(mood == .still ? 2 : 5))
        }
    }
}
