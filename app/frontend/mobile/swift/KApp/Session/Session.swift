import Foundation

/// A signed-in session, as `SessionManager` keeps it and the Keychain stores it.
///
/// Expiries are absolute dates rather than the `expiresIn` seconds the API sends: a session read
/// back from the Keychain a week later has to know whether its tokens are still good without
/// knowing when they were issued. Mirrors `data/session/Session.kt`.
struct Session: Codable, Equatable {
    let accessToken: String
    let accessExpiresAt: Date
    /// Nil for a visitor's pass, which does not renew.
    let refreshToken: String?
    let refreshExpiresAt: Date?
    let userId: String
    /// The roles in the last token: what the API authorises by.
    let tokenRoles: [String]
    /// The roles `GET /api/users/me` answered. Empty until it has answered.
    ///
    /// Kept apart from `tokenRoles` because this is what the tabs follow, and against the mocks
    /// the two differ on purpose: the token is always a student's, while `Prefer: example=professor`
    /// on the profile is how a debug build shows a professor's tabs.
    var profileRoles: [String] = []

    /// `token` as a session issued at `now`. `profileRoles` carries over from a session renewed.
    init(_ token: TokenResponse, issuedAt now: Date, profileRoles: [String] = []) {
        accessToken = token.accessToken
        accessExpiresAt = now.addingTimeInterval(TimeInterval(token.expiresIn))
        refreshToken = token.refreshToken
        refreshExpiresAt = token.refreshExpiresIn.map { now.addingTimeInterval(TimeInterval($0)) }
        userId = token.userId
        tokenRoles = token.roles
        self.profileRoles = profileRoles
    }

    /// The profile role the tabs follow: the profile's if it has answered, the token's if not.
    var profileRole: ProfileRole? {
        ProfileRole.of(profileRoles) ?? ProfileRole.of(tokenRoles)
    }

    /// A visitor's pass: no profile to ask for.
    var isVisitor: Bool { ProfileRole.of(tokenRoles) == .guest }

    /// Whether anything can still be done with this session at `now`. One with a live refresh
    /// token is usable even with its access token expired: the next call renews it.
    func isUsable(at now: Date) -> Bool {
        guard let refreshExpiresAt else { return now < accessExpiresAt }
        return refreshToken != nil && now < refreshExpiresAt
    }
}
