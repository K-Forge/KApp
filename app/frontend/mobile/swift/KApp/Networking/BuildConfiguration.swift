import Foundation

/// What this build was told at compile time about the server and the Microsoft sign-in: the address of the server,
/// the tenant and the client id. They come from `Config/Server.local.xcconfig`, which git ignores, through
/// `Config/KApp-Info.plist`. An app opened from its icon has no launch arguments, so this is the only way a phone
/// learns where to go.
///
/// All three or none. None is a build as it has always been (the mocks); a half, or a value that is not what it
/// should be, is a `Problem` the app shows, never a quiet fall back to the mocks.
struct BuildConfiguration: Equatable {
    let apiBaseURL: URL
    let tenantID: String
    let clientID: String

    static let apiBaseURLKey = "KAppAPIBaseURL"
    static let tenantIDKey = "KAppTenantID"
    static let clientIDKey = "KAppClientID"

    /// Why the values cannot be used. They name the key and what is wrong, never the value: this is shown on a
    /// screen that may be photographed.
    enum Problem: Error, Equatable {
        /// Some are set, some are not.
        case incomplete(missing: [String])
        case notAnAddress
        case notSecure
        case notAnIdentifier(key: String)

        var message: String {
            switch self {
            case .incomplete(let missing):
                "La configuración del servidor está a medias: falta \(missing.joined(separator: ", ")). "
                    + "Pon los tres valores en Config/Server.local.xcconfig, o quita el archivo para usar los mocks."
            case .notAnAddress:
                "KAPP_API_BASE_URL no es una dirección válida. Debe ser como https://servidor, sin espacios, "
                    + "ruta, parámetros ni fragmento."
            case .notSecure:
                "KAPP_API_BASE_URL debe empezar por https. Solo una compilación de depuración admite http."
            case .notAnIdentifier(let key):
                "\(Self.setting(for: key)) no es un identificador válido: debe ser un UUID, como lo muestra el portal de Entra ID."
            }
        }

        private static func setting(for key: String) -> String {
            key == BuildConfiguration.tenantIDKey ? "KAPP_TENANT_ID" : "KAPP_CLIENT_ID"
        }
    }

    /// The configuration in `info` (the app's `Info.plist`), nil when none of the three is set.
    /// - Parameter allowsCleartext: whether `http` is accepted, which only a debug build does.
    static func read(from info: [String: Any]?, allowsCleartext: Bool) throws -> BuildConfiguration? {
        func value(_ key: String) -> String {
            (info?[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        let address = value(apiBaseURLKey), tenant = value(tenantIDKey), client = value(clientIDKey)
        let names = [(apiBaseURLKey, "KAPP_API_BASE_URL", address), (tenantIDKey, "KAPP_TENANT_ID", tenant),
                     (clientIDKey, "KAPP_CLIENT_ID", client)]
        let missing = names.filter { $0.2.isEmpty }.map(\.1)
        if missing.count == names.count { return nil }
        if !missing.isEmpty { throw Problem.incomplete(missing: missing) }

        guard let url = URL(string: address), !address.contains(where: \.isWhitespace),
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty,
              components.query == nil, components.fragment == nil, components.user == nil,
              components.path.isEmpty || components.path == "/"
        else { throw Problem.notAnAddress }
        if scheme == "http" && !allowsCleartext { throw Problem.notSecure }

        guard UUID(uuidString: tenant) != nil else { throw Problem.notAnIdentifier(key: tenantIDKey) }
        guard UUID(uuidString: client) != nil else { throw Problem.notAnIdentifier(key: clientIDKey) }
        return BuildConfiguration(apiBaseURL: url, tenantID: tenant, clientID: client)
    }
}
