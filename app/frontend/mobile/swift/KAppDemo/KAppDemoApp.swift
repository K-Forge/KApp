import SwiftUI

/// The demo build's entry point (#424): the whole app, answered by files inside it. `KAppApp` is
/// not part of this target, so there is no switch to forget in the normal build.
@main
struct KAppDemoApp: App {
    @State private var app: AppModel

    init() {
        // Before anything reads the time: the screens that load first already live in the demo's day.
        DemoClock.install()
        _app = State(initialValue: AppModel.live(
            environment: .demo,
            urlSession: DemoURLProtocol.session(backend: DemoBackend(files: BundleDemoFiles())),
            events: DemoEvents(),
            notices: DemoNotices()
        ))
    }

    var body: some Scene {
        WindowGroup {
            RootView(app: app)
                .tint(KColor.action)
                // A strip above the screen, not over it: no control is ever covered.
                .safeAreaInset(edge: .top, spacing: 0) { DemoBanner() }
                // A full-screen cover does not inherit the strip above: it asks for its own.
                .environment(\.fullScreenStrip, AnyView(DemoBanner()))
        }
    }
}

extension APIEnvironment {
    /// The mocks' environment (`isMock` holds) in every way but where it is: the examples pick the profile with
    /// `Prefer`, and the sign-in is the stand-in. Nothing is ever sent to the address; the
    /// `.invalid` top-level domain cannot resolve.
    static let demo = APIEnvironment(name: "demo", baseURL: URL(string: "https://demo.invalid")!)
}
