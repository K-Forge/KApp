import SwiftUI

/// The demo build's entry point (#424): the whole app, answered by files inside it. `KAppApp` is
/// not part of this target, so there is no switch to forget in the normal build.
@main
struct KAppDemoApp: App {
    @State private var app = AppModel.live(
        environment: .demo,
        urlSession: DemoURLProtocol.session(backend: DemoBackend(files: BundleDemoFiles()))
    )

    var body: some Scene {
        WindowGroup {
            RootView(app: app)
                .tint(KColor.action)
        }
    }
}

extension APIEnvironment {
    /// The mocks' environment in every way but where it is: the examples pick the profile with
    /// `Prefer`, and the sign-in is the stand-in. Nothing is ever sent to the address; the
    /// `.invalid` top-level domain cannot resolve.
    static let demo = APIEnvironment(name: mock.name, baseURL: URL(string: "https://demo.invalid")!)
}
