import Foundation

// Shapes from docs/api/user.openapi.yaml, 1.2.0.

/// `UserProfile`: the account's directory entry, plus the academic block of a student.
///
/// Since user 1.0.0 it carries no identity document, phone or student code, and `roles` is a list:
/// one profile role plus any permissions, such as `["ROLE_STAFF", "ROLE_ADMIN"]`.
struct UserProfile: Decodable, Equatable {
    let id: String
    let email: String
    let firstName: String
    let lastName: String
    let avatarUrl: String?
    let roles: [String]
    let active: Bool
    /// SINU's, read for each call. `null` for anybody who is not a student.
    let academic: AcademicInfo?

    var fullName: String { "\(firstName) \(lastName)" }
}

/// `AcademicInfo`: a student's programme, pensum and level, as SINU has them.
struct AcademicInfo: Decodable, Equatable {
    let programCode: String
    let programName: String
    let pensumCode: String
    let currentLevel: Int
}
