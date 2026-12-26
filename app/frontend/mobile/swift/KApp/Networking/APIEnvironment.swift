import Foundation

/// Where the app sends its requests: one base URL with the gateway's routes.
///
/// Two targets during development, both on the Mac:
///
/// - **mock**, `http://localhost:4000`: the Prism mocks of every contract behind one gateway
///   (`app/backend/microservices/mock/README.md`). No JVM, no database, no account, and every
///   contract answers with its own examples. The default.
/// - **local**, `http://localhost:8080`: the real gateway of the local stack.
///
/// The iOS Simulator shares the Mac's network, so `localhost` is the Mac. A physical phone is not,
/// and needs the Mac's LAN address passed as `-KAppBaseURL`.
struct APIEnvironment: Equatable {
    let name: String
    let baseURL: URL

    static let mock = APIEnvironment(name: "mock", baseURL: URL(string: "http://localhost:4000")!)
    static let local = APIEnvironment(name: "local", baseURL: URL(string: "http://localhost:8080")!)

    /// The server a build was configured for (`BuildConfiguration`): the real one, not the mocks.
    static func server(_ baseURL: URL) -> APIEnvironment { APIEnvironment(name: "server", baseURL: baseURL) }

    /// Whether this is the server a build was configured for, which is the one Microsoft's sign-in belongs to.
    var isConfiguredServer: Bool { name == "server" }

    /// Whether the answers are the contracts' examples. Only the mocks let a client pick one with
    /// a `Prefer` header, which is how a debug build shows another profile's screens.
    var isMock: Bool { name == Self.mock.name || isDemo }

    /// The demo build (#424): the mocks' examples, served from inside the app.
    var isDemo: Bool { name == "demo" }

    /// The environment of this launch: the one the build was configured for, or, when the build has none, the one
    /// the launch arguments choose.
    ///
    /// In a debug build the launch arguments (`-KAppAPI`, `-KAppBaseURL`) still win over the configured server, so
    /// Xcode's scheme can point it elsewhere. A release build ignores them: nobody can redirect it without a
    /// rebuild. Throws `BuildConfiguration.Problem` for a configuration that is half there or malformed.
    static func resolve(
        info: [String: Any]? = Bundle.main.infoDictionary,
        defaults: UserDefaults = .standard,
        debug: Bool = isDebugBuild
    ) throws -> APIEnvironment {
        guard let configuration = try BuildConfiguration.read(from: info, allowsCleartext: debug) else {
            return fromLaunchConfiguration(defaults: defaults)
        }
        if debug && (defaults.string(forKey: "KAppAPI") != nil || defaults.string(forKey: "KAppBaseURL") != nil) {
            return fromLaunchConfiguration(defaults: defaults)
        }
        return .server(configuration.apiBaseURL)
    }

    #if DEBUG
    static let isDebugBuild = true
    #else
    static let isDebugBuild = false
    #endif

    /// Chosen at launch, so switching needs no rebuild.
    ///
    /// Xcode scheme arguments land in `UserDefaults`: `-KAppAPI local` for the local stack, and
    /// `-KAppBaseURL http://192.168.1.20:4000` to point either one somewhere else. Anything else,
    /// or nothing, is the mocks.
    static func fromLaunchConfiguration(defaults: UserDefaults = .standard) -> APIEnvironment {
        let chosen: APIEnvironment = defaults.string(forKey: "KAppAPI")?.lowercased() == local.name ? .local : .mock
        guard let override = defaults.string(forKey: "KAppBaseURL").flatMap(URL.init(string:)) else {
            return chosen
        }
        return APIEnvironment(name: chosen.name, baseURL: override)
    }
}
