import Foundation

// Shapes from docs/api/auth.openapi.yaml.

/// `MicrosoftSignInRequest`: the ID token Microsoft issued, exchanged for KApp's tokens.
struct MicrosoftSignInRequest: Encodable, Equatable {
    let idToken: String
    /// Always `APP` here. `PORTAL` is the admin portal's, and needs a permission.
    var client = "APP"
}

/// `RefreshRequest`, for both a renewal and a sign-out.
struct RefreshRequest: Encodable, Equatable {
    let refreshToken: String
}

/// `TokenResponse`: what a sign-in, a renewal or a visitor pass answers.
struct TokenResponse: Decodable, Equatable {
    let accessToken: String
    let tokenType: String
    /// Seconds the access token lasts.
    let expiresIn: Int
    /// `null` for a visitor pass, which does not renew.
    let refreshToken: String?
    let refreshExpiresIn: Int?
    /// The account's id, or `visitor:<pass id>` for a pass.
    let userId: String
    /// The profile role and the permissions the token carries.
    let roles: [String]
}
