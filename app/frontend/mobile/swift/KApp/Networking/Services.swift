import Foundation

/// What the screens ask the API for, behind protocols so tests can answer without a server.
struct Services {
    let auth: AuthService
    let profile: ProfileService
    let schedule: ScheduleService
    let map: MapService
}

protocol AuthService {
    /// `POST /auth/microsoft`.
    func signInWithMicrosoft(idToken: String) async throws -> TokenResponse
    /// `POST /auth/refresh`: new access and refresh tokens; the one sent stops working.
    func refresh(refreshToken: String) async throws -> TokenResponse
    /// `POST /auth/logout`: revokes the refresh token and its family. Always `204`.
    func logout(refreshToken: String) async throws
}

protocol ProfileService {
    /// `GET /api/users/me`.
    func myProfile() async throws -> UserProfile
}

protocol ScheduleService {
    /// `GET /api/schedule/me`: the whole timetable of the current period. `404` when SINU has none.
    func mySchedule() async throws -> Schedule
    /// `GET /api/schedule/me/week`: the week `date` falls in, Monday to Sunday, resolved by the server.
    func week(containing date: String) async throws -> WeekAgenda
}

protocol MapService {
    /// `GET /api/map/spaces/{room}?buildingCode=`. Always with the building: room numbers repeat
    /// across buildings, and without it the answer can be a `409`. `404` is a room not drawn yet.
    func space(room: String, buildingCode: String) async throws -> SpaceDetail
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

    func refresh(refreshToken: String) async throws -> TokenResponse {
        try await client.request(
            .post, "auth/refresh",
            body: RefreshRequest(refreshToken: refreshToken),
            authenticated: false
        )
    }

    func logout(refreshToken: String) async throws {
        try await client.requestWithoutContent(
            .post, "auth/logout",
            body: RefreshRequest(refreshToken: refreshToken),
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

struct RemoteScheduleService: ScheduleService {
    let client: APIClient

    func mySchedule() async throws -> Schedule {
        try await client.request(.get, "api/schedule/me")
    }

    func week(containing date: String) async throws -> WeekAgenda {
        try await client.request(.get, "api/schedule/me/week", query: [URLQueryItem(name: "date", value: date)])
    }
}

struct RemoteMapService: MapService {
    let client: APIClient

    func space(room: String, buildingCode: String) async throws -> SpaceDetail {
        // SINU's room codes are numbers. A "/" would start another path segment, so it is refused
        // here; everything else is escaped by the client when it builds the URL.
        guard !room.contains("/") else { throw APIError.badRequest(nil) }
        return try await client.request(
            .get, "api/map/spaces/\(room)",
            query: [URLQueryItem(name: "buildingCode", value: buildingCode)]
        )
    }
}
