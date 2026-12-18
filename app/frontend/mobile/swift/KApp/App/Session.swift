import Foundation

/// A signed-in session.
///
/// Kept in memory for now: the Keychain and the renewal with the refresh token arrive with the
/// Microsoft sign-in (#135).
struct Session: Equatable {
    let accessToken: String
    let refreshToken: String?
    let userId: String
    /// The roles in the token: what the API authorises by.
    let tokenRoles: [String]
    /// The roles `GET /api/users/me` answered. Empty until it has answered.
    ///
    /// Kept apart from `tokenRoles` because this is what the tabs follow, and against the mocks
    /// the two differ on purpose: the token is always a student's, while `Prefer: example=professor`
    /// on the profile is how a debug build shows a professor's tabs.
    var profileRoles: [String] = []

    init(_ token: TokenResponse) {
        accessToken = token.accessToken
        refreshToken = token.refreshToken
        userId = token.userId
        tokenRoles = token.roles
    }

    /// The profile role the tabs follow: the profile's if it has answered, the token's if not.
    var profileRole: ProfileRole? {
        ProfileRole.of(profileRoles) ?? ProfileRole.of(tokenRoles)
    }

    /// A visitor's pass: no profile to ask for.
    var isVisitor: Bool { ProfileRole.of(tokenRoles) == .guest }
}
