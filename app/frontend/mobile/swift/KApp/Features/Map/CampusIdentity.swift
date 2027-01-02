import SwiftUI

/// What each building is for and how it is told apart, from `docs/design/campus-buildings.json`. The app keeps a copy
/// next to this file; `CampusIdentityTests` fails when the two drift apart.
struct CampusIdentity: Decodable, Equatable {
    struct Service: Decodable, Equatable {
        let symbol: String
        let name: String
    }

    struct Building: Decodable, Equatable {
        /// The name short enough to be written over the drawing; empty for the fallback, which keeps the map's own.
        let short: String
        let use: String
        let symbol: String
        /// Written on its sign when two buildings share everything else.
        let mark: String?
        let light: String
        let dark: String
        let services: [Service]

        var color: Color { KColor.dynamic(light: rgb(of: light) ?? 0x6E3F85, dark: rgb(of: dark) ?? 0xA97BC0) }
    }

    let buildings: [String: Building]
    let fallback: Building

    func of(_ code: String?) -> Building { code.flatMap { buildings[$0] } ?? fallback }

    /// What is written over a building: its short name, or the map's when it has none.
    func name(_ code: String, else full: String) -> String {
        let short = of(code).short
        return short.isEmpty ? full : short
    }

    static let bundledURL = Bundle(for: BundleToken.self).url(forResource: "campus-buildings", withExtension: "json")!

    /// The file is part of the app and a test reads it: a failure here is a build mistake.
    static let bundled: CampusIdentity = try! JSONDecoder().decode(CampusIdentity.self, from: Data(contentsOf: bundledURL))

    private final class BundleToken {}
}
