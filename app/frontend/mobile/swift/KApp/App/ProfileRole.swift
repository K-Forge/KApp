import Foundation

/// The one profile role an account holds, out of the `roles` list the API sends.
///
/// `roles` mixes the profile role with permissions (`["ROLE_STAFF", "ROLE_ADMIN"]`). Permissions
/// open parts of the admin portal and change nothing in the app, so only the profile role is kept:
/// it is what decides the tabs. Mirrors `data/session/ProfileRole.kt`.
enum ProfileRole: String, CaseIterable {
    case student = "ROLE_STUDENT"
    case professor = "ROLE_PROFESSOR"
    case staff = "ROLE_STAFF"
    /// A university account the directory did not classify (#249). The person gets the map and
    /// their profile, and is told to contact TI.
    case unassigned = "ROLE_UNASSIGNED"
    /// A visitor with a day pass. The token opens the map only and there is no profile behind it,
    /// so `GET /api/users/me` is never asked for.
    case guest = "ROLE_GUEST"

    /// The profile role in `roles`, or nil when there is none: permissions alone, or a role this
    /// build does not know yet. It is not quietly turned into a student.
    static func of(_ roles: [String]) -> ProfileRole? {
        roles.lazy.compactMap(ProfileRole.init(rawValue:)).first
    }

    /// As Perfil prints it.
    var label: String {
        switch self {
        case .student: "Estudiante"
        case .professor: "Profesor"
        case .staff: "Administrativo"
        case .unassigned: "Sin rol"
        case .guest: "Visitante"
        }
    }
}

extension UserProfile {
    var profileRole: ProfileRole? { ProfileRole.of(roles) }
}

extension KAppDestination {
    /// The tabs a profile role sees, in bar order. The table is issue #46's, as Android has it:
    ///
    /// | Profile role | Semáforo | Horario | Mapa |
    /// |---|---|---|---|
    /// | student | yes | yes | yes |
    /// | professor | no | yes (the sections they teach) | yes |
    /// | staff | no | no | yes |
    /// | unassigned (#249) | no | no | yes |
    ///
    /// Inicio and Perfil are everybody's with a university account. With no profile role at all,
    /// the safe answer is the tabs every role shares, rather than a student's screens full of calls
    /// that would be refused. A visitor gets the map and nothing else.
    static func visible(to role: ProfileRole?) -> [KAppDestination] {
        let hidden: Set<KAppDestination>
        switch role {
        case .guest: return [.map]
        case .student: hidden = []
        case .professor: hidden = [.semaphore]
        case .staff, .unassigned, nil: hidden = [.semaphore, .schedule]
        }
        return allCases.filter { !hidden.contains($0) }
    }
}
