import Foundation

/// What the screens ask the API for, behind protocols so tests can answer without a server.
struct Services {
    let auth: AuthService
    let profile: ProfileService
    let schedule: ScheduleService
    let map: MapService
    let semaphore: SemaphoreService
    /// Lost and found (#380). Nil where a build has no such service (the demo until it is wired).
    var lostFound: LostFoundService?
    /// Damage reports (#417). Nil where a build has no such service.
    var damageReports: DamageReportService?
    /// The visitor's day pass (#456), asked before there is a session. Nil where a build has none (the demo until it is wired).
    var visitorPasses: VisitorPassService?
    /// The profile photo kept on this phone (#459). `AppModel.live` gives the app and the demo the same store (`LocalAvatar.standard()`); a test gives it a temporary folder, and without one there is no photo option.
    var avatar: LocalAvatar?
    /// The university's events. Nil in the normal app, which has nowhere to read them from yet; the demo gives examples.
    var events: CampusEventsSource?
    /// The university's notices. Nil in the normal app, as the events are.
    var notices: NoticesSource?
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
    /// `GET /api/map/buildings`: every building with its floors, ordered by code.
    func buildings() async throws -> [Building]
    /// `GET /api/map/campuses/{campus}/ground`: the city around a campus, with `If-None-Match` when `etag` is the one
    /// of the copy held. `404` is a campus with no ground.
    func ground(campus: String, etag: String?) async throws -> Conditional<CampusGround>
    /// `GET /api/map/buildings/{code}/floors/{floorCode}`, with `If-None-Match` when `etag` is the
    /// one of the copy held. `404` is a floor that does not exist, never a network failure.
    func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan>
    /// `GET /api/map/spaces/search`: spaces matching `query` (at least 2 characters) and/or of one
    /// `type`, page `page` from 0. An empty page is a normal answer. Open to every role.
    func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage
    /// `GET /api/map/space-types`: the catalogue, which the portal adds to.
    func spaceTypes() async throws -> [SpaceType]
    /// `GET /api/map/directions` from the destination building's entrance. `404` is a space or building the map does not have.
    func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions
    /// The same route from another building (`fromBuilding`): only its `walk` is read, building to building.
    /// Nil when the map gives none (a building without a footprint).
    func walk(from building: String, to room: String, building target: String) async throws -> Walk?
}

extension MapService {
    func walk(from building: String, to room: String, building target: String) async throws -> Walk? { nil }
    func ground(campus: String, etag: String?) async throws -> Conditional<CampusGround> { throw APIError.notFound }
}

protocol SemaphoreService {
    /// `GET /api/semaphore/me`: every item of the student's pensum with its status. `403` for
    /// anybody who is not a student, `404` when SINU has no record of them.
    func mySemaphore() async throws -> StudentSemaphore
    /// `GET /api/semaphore/me/summary`.
    func mySummary() async throws -> ProgressSummary
    /// `GET /api/semaphore/me/eligible`: the pending items whose prerequisites are all passed.
    /// The rest of the pending ones are blocked.
    func myEligible() async throws -> [PensumCourse]
    /// `GET /api/catalog/pensums/{pensumCode}`.
    func pensum(code: String) async throws -> Pensum
    /// `GET /api/catalog/pensums/{pensumCode}/electives`. A nil period is the current one.
    func electives(pensumCode: String, period: String?) async throws -> [ElectiveOffering]
    /// `GET /api/semaphore/me/plans`.
    func myPlans() async throws -> [AcademicPlan]
    /// `POST /api/semaphore/me/plans`.
    func createPlan(name: String, pensumCode: String) async throws -> AcademicPlan
    /// `DELETE /api/semaphore/me/plans/{planId}`.
    func deletePlan(id: String) async throws
    /// `PUT /api/semaphore/me/plans/{planId}/placements/{pensumItemCode}`: one write per move.
    func place(planId: String, itemCode: String, level: Int, electiveSinuCode: String?) async throws -> AcademicPlan
    /// `DELETE .../placements/{pensumItemCode}`: back to the level the pensum gives it. `404` when
    /// it was never moved.
    func resetPlacement(planId: String, itemCode: String) async throws -> AcademicPlan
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

extension RemoteMapService {
    func searchSpaces(query: String?, type: String?, page: Int, size: Int) async throws -> SpacePage {
        let asked = [("q", query), ("type", type)].compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
        return try await client.request(
            .get, "api/map/spaces/search",
            query: asked + [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "size", value: String(size))]
        )
    }

    func spaceTypes() async throws -> [SpaceType] {
        try await client.request(.get, "api/map/space-types")
    }

    func directions(to room: String, building: String, stepFree: Bool) async throws -> Directions {
        try await client.request(
            .get, "api/map/directions",
            query: [
                URLQueryItem(name: "to", value: room), URLQueryItem(name: "toBuilding", value: building),
                URLQueryItem(name: "stepFree", value: stepFree ? "true" : "false"),
            ]
        )
    }

    func walk(from building: String, to room: String, building target: String) async throws -> Walk? {
        let route: Directions = try await client.request(
            .get, "api/map/directions",
            query: [
                URLQueryItem(name: "to", value: room), URLQueryItem(name: "toBuilding", value: target),
                URLQueryItem(name: "fromBuilding", value: building),
            ]
        )
        return route.walk
    }

    func buildings() async throws -> [Building] {
        try await client.request(.get, "api/map/buildings")
    }

    func ground(campus: String, etag: String?) async throws -> Conditional<CampusGround> {
        // One path segment, as the codes below: a "/" would start another.
        guard !campus.isEmpty, !campus.contains("/") else { throw APIError.badRequest(nil) }
        return try await client.conditionalRequest("api/map/campuses/\(campus)/ground", etag: etag)
    }

    func floor(building: String, floor: String, etag: String?) async throws -> Conditional<FloorPlan> {
        // A code is one path segment: a "/" would start another, so it is refused here.
        guard [building, floor].allSatisfy({ !$0.isEmpty && !$0.contains("/") }) else {
            throw APIError.badRequest(nil)
        }
        return try await client.conditionalRequest("api/map/buildings/\(building)/floors/\(floor)", etag: etag)
    }
}

struct RemoteSemaphoreService: SemaphoreService {
    let client: APIClient

    func mySemaphore() async throws -> StudentSemaphore {
        try await client.request(.get, "api/semaphore/me")
    }

    func mySummary() async throws -> ProgressSummary {
        try await client.request(.get, "api/semaphore/me/summary")
    }

    func myEligible() async throws -> [PensumCourse] {
        try await client.request(.get, "api/semaphore/me/eligible")
    }

    func pensum(code: String) async throws -> Pensum {
        try await client.request(.get, "api/catalog/pensums/\(try segment(code))")
    }

    func electives(pensumCode: String, period: String?) async throws -> [ElectiveOffering] {
        try await client.request(
            .get, "api/catalog/pensums/\(try segment(pensumCode))/electives",
            query: period.map { [URLQueryItem(name: "period", value: $0)] } ?? []
        )
    }

    func myPlans() async throws -> [AcademicPlan] {
        try await client.request(.get, "api/semaphore/me/plans")
    }

    func createPlan(name: String, pensumCode: String) async throws -> AcademicPlan {
        try await client.request(
            .post, "api/semaphore/me/plans", body: AcademicPlanRequest(name: name, pensumCode: pensumCode)
        )
    }

    func deletePlan(id: String) async throws {
        try await client.requestWithoutContent(.delete, "api/semaphore/me/plans/\(try segment(id))")
    }

    func place(planId: String, itemCode: String, level: Int, electiveSinuCode: String?) async throws -> AcademicPlan {
        try await client.request(
            .put, "api/semaphore/me/plans/\(try segment(planId))/placements/\(try segment(itemCode))",
            body: PlacementRequest(plannedLevel: level, electiveSinuCode: electiveSinuCode)
        )
    }

    func resetPlacement(planId: String, itemCode: String) async throws -> AcademicPlan {
        try await client.request(
            .delete, "api/semaphore/me/plans/\(try segment(planId))/placements/\(try segment(itemCode))"
        )
    }

    /// A code or an id goes into the path as one segment: a "/" would start another, so it is
    /// refused here, the way the map service refuses it.
    private func segment(_ value: String) throws -> String {
        guard !value.isEmpty, !value.contains("/") else { throw APIError.badRequest(nil) }
        return value
    }
}
