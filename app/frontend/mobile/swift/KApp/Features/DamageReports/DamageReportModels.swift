import Foundation

// docs/api/damage-reports.openapi.yaml (1.0.0), as far as a member reads it. A report's text is `null`
// for everybody but its author until maintenance validates it, so `description` is optional and the screen
// says "en revisión", never a blank. Codes stay the text the API sent: a category or a state this build
// does not know must not stop a list from drawing.

struct DamageCategory: Decodable, Equatable, Identifiable {
    let code: String
    let name: String
    var id: String { code }
}

struct DamageCategoryList: Decodable { let items: [DamageCategory] }

/// Where a report stands. A state this build does not know is `unknown`, and the screen says "Estado sin leer".
enum ReportState: Equatable {
    case reported, validated, inProgress, resolved, dismissed, withdrawn, unknown

    init(_ text: String) {
        switch text {
        case "REPORTED": self = .reported
        case "VALIDATED": self = .validated
        case "IN_PROGRESS": self = .inProgress
        case "RESOLVED": self = .resolved
        case "DISMISSED": self = .dismissed
        case "WITHDRAWN": self = .withdrawn
        default: self = .unknown
        }
    }

    /// Open reports are the ones that count against the ten at once and that a person may join.
    var isOpen: Bool { self == .reported || self == .validated || self == .inProgress }
}

/// A report as a member sees it. The place is the map's own (`LostPlace` has the same shape: codes and names).
struct DamageReport: Decodable, Equatable, Identifiable {
    let id: String
    let status: String
    let categoryCode: String
    let categoryName: String
    let place: LostPlace
    /// `YYYY-MM-DD`, in the campus's time zone.
    let reportedOn: String
    let affectedCount: Int
    /// The caller is its author.
    let mine: Bool
    /// The caller is on the report, as its author or by joining.
    let affectedByMe: Bool
    /// `nil` while it is `REPORTED` and not the caller's: maintenance has not read it yet.
    let description: String?
    /// Only on the caller's own dismissed report.
    let dismissalReason: String?
    var state: ReportState { ReportState(status) }
}

struct DamageReportPage: Decodable, Equatable {
    let items: [DamageReport]
    let nextCursor: String?
}

/// The answer of joining or leaving: the new count and mark, which the screen adopts as they come and never computes.
struct Affected: Decodable, Equatable {
    let reportId: String
    let affectedCount: Int
    let affectedByMe: Bool
}

/// What the list of open reports is filtered by: the place, which returns the reports at or below it.
struct ReportFilter: Equatable {
    var buildingCode: String?
    var floorCode: String?
    var spaceCode: String?
}

struct CreateReportRequest: Encodable, Equatable {
    let categoryCode: String
    let description: String
    let place: PlaceRequest
}
