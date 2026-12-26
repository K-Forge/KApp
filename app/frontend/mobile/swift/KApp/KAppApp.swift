import MSAL
import SwiftUI

@main
struct KAppApp: App {
    /// The app, or why this build cannot start: a server configured halfway is said, not guessed.
    private let launch: Result<AppModel, BuildConfiguration.Problem>
    @State private var app: AppModel?

    init() {
        do {
            let info = Bundle.main.infoDictionary
            let environment = try APIEnvironment.resolve(info: info)
            // Microsoft's own sign-in goes with the server the build was configured for. A debug launch argument that
            // points elsewhere (the mocks, the local stack) keeps the stand-ins that go with them.
            var microsoft: MicrosoftSignIn?
            if environment.isConfiguredServer,
               let configuration = try BuildConfiguration.read(from: info, allowsCleartext: APIEnvironment.isDebugBuild) {
                microsoft = MSALMicrosoftSignIn(configuration: configuration)
            }
            let model = AppModel.live(environment: environment, microsoft: microsoft)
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
            // Microsoft Authenticator, if the person has it, hands the sign-in back through the redirect.
            .onOpenURL { url in
                _ = MSALPublicClientApplication.handleMSALResponse(url, sourceApplication: nil)
            }
        }
    }
}
