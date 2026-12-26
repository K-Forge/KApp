import Foundation

/// Where the demo's answers are: the folder `kotlin/app/src/demo/assets/demo`, shared with Android so
/// the two demos show the same thing and no second copy can drift. In the app it is a folder
/// reference inside the bundle; in the tests, the folder itself.
protocol DemoFiles: Sendable {
    /// The bytes of the file at `path` under `demo/`, or nil when there is none.
    func read(_ path: String) -> Data?

    /// The names inside the folder `path`, files and folders alike.
    func list(_ path: String) -> [String]
}

/// The files as the app carries them: the `demo` folder copied into the bundle as it is.
struct BundleDemoFiles: DemoFiles {
    private let root: URL

    init(bundle: Bundle = .main) {
        root = bundle.resourceURL!.appendingPathComponent("demo", isDirectory: true)
    }

    /// Files under a folder on disk, which is how the tests (and any tool) read them.
    init(directory: URL) {
        root = directory
    }

    func read(_ path: String) -> Data? {
        try? Data(contentsOf: root.appendingPathComponent(path))
    }

    func list(_ path: String) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(path).path)) ?? []
    }
}
