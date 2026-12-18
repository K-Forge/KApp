import Foundation

/// What the screens ask the API for, behind protocols so tests can answer without a server.
struct Services {
    let auth: AuthService
    let profile: ProfileService
}

protocol AuthService {
    /// `POST /auth/microsoft`.
    func signInWithMicrosoft(idToken: String) async throws -> TokenResponse
}

protocol ProfileService {
    /// `GET /api/users/me`.
    func myProfile() async throws -> UserProfile
}

struct RemoteAuthService: AuthService {
    let client: APIClient

    func signInWithMicrosoft(idToken: String) async throws -> TokenResponse {
        try await client.request(
            .post, "auth/microsoft",
            body: MicrosoftSignInRequest(idToken: idToken),
            authenticated: false
        )
    }
}

struct RemoteProfileService: ProfileService {
    let client: APIClient
    /// The example of `GET /api/users/me` to ask the mocks for, or nil for the real answer.
    let mockExample: @MainActor () -> String?

    func myProfile() async throws -> UserProfile {
        let example = await mockExample()
        return try await client.request(
            .get, "api/users/me",
            headers: example.map { ["Prefer": "example=\($0)"] } ?? [:]
        )
    }
}
