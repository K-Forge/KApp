import SwiftUI

@main
struct KAppApp: App {
    /// The app, or why this build cannot start: a server configured halfway is said, not guessed.
    private let launch: Result<AppModel, BuildConfiguration.Problem>
    @State private var app: AppModel?

    init() {
        do {
            let model = AppModel.live(environment: try .resolve())
            launch = .success(model)
            _app = State(initialValue: model)
        } catch let problem as BuildConfiguration.Problem {
            launch = .failure(problem)
        } catch {
            launch = .failure(.notAnAddress)
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let app {
                    RootView(app: app)
                } else if case .failure(let problem) = launch {
                    ConfigurationProblemView(message: problem.message)
                }
            }
            .tint(KColor.action)
        }
    }
}
