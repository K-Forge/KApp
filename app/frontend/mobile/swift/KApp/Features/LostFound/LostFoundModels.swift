import Foundation

// docs/api/lost-and-found.openapi.yaml (1.0.3), as far as a member reads it. Only what a member sees:
// nothing here carries the description of somebody else's object, a reason, an e-mail or an account,
// because the API never sends one to a member. Codes are kept as the text the API sent: a category
// this build does not know must not stop a list from drawing.

struct LostCategory: Decodable, Equatable, Identifiable {
    let code: String
    let name: String
    let photoAllowed: Bool
    var id: String { code }
}

struct LostCategoryList: Decodable { let items: [LostCategory] }

/// A place as the map's own codes, with their names for the screen. Only the building is certain.
struct LostPlace: Decodable, Equatable {
    let buildingCode: String
    let buildingName: String
    let floorCode: String?
    let floorName: String?
    let spaceCode: String?
    let spaceName: String?

    /// "Edificio · Piso · Espacio", from what the map named, never from codes.
    var text: String { [buildingName, floorName, spaceName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }
}

/// An object as the list shows it: what it is, where and the day, and nothing else.
struct PublicItem: Decodable, Equatable, Identifiable {
    let id: String
    let categoryCode: String
    let categoryName: String
    let place: LostPlace
    /// `YYYY-MM-DD`, in the campus's time zone.
    let foundOn: String
}

/// One page of the list, newest first. `nextCursor` is opaque: it goes back exactly as it came.
struct PublicItemPage: Decodable, Equatable {
    let items: [PublicItem]
    let nextCursor: String?
}

/// What the list of objects is filtered by. A cursor belongs to one filter: a new one starts again.
struct ItemFilter: Equatable {
    var categoryCode: String?
    var buildingCode: String?
}

/// Where a claim stands. `completed` is the object collected. A status this build does not know is `unknown`.
enum ClaimState: Equatable {
    case pending, confirmed, rejected, cancelled, completed, unknown

    init(_ text: String) {
        switch text {
        case "PENDING": self = .pending
        case "CONFIRMED": self = .confirmed
        case "REJECTED": self = .rejected
        case "CANCELLED": self = .cancelled
        case "COMPLETED": self = .completed
        default: self = .unknown
        }
    }

    /// Whether the claim still counts: the contract allows three of these at once.
    var isOpen: Bool { self == .pending || self == .confirmed }
}

/// A claim as its owner sees it. A rejected one carries no reason: there is no field for it.
struct MyClaim: Decodable, Equatable, Identifiable {
    let id: String
    let status: String
    let item: PublicItem
    let createdAt: String
    let updatedAt: String
    var state: ClaimState { ClaimState(status) }
}

struct MyClaimPage: Decodable, Equatable {
    let items: [MyClaim]
    let nextCursor: String?
}

struct ClaimRequest: Encodable { let description: String }

/// Where an object the caller handed in stands. `reserved`: somebody's claim was confirmed on it.
enum ItemState: Equatable {
    case inStorage, reserved, delivered, unknown

    init(_ text: String) {
        switch text {
        case "IN_STORAGE": self = .inStorage
        case "RESERVED": self = .reserved
        case "DELIVERED": self = .delivered
        default: self = .unknown
        }
    }
}

/// An object the caller handed in, as the caller sees it: never the description anybody else wrote.
struct HandedInItem: Decodable, Equatable, Identifiable {
    let id: String
    let status: String
    let categoryCode: String
    let categoryName: String
    let place: LostPlace
    /// `YYYY-MM-DD`, in the campus's time zone.
    let foundOn: String
    let handedInAt: String
    var state: ItemState { ItemState(status) }
}

struct HandedInPage: Decodable, Equatable {
    let items: [HandedInItem]
    let nextCursor: String?
}

/// A place by the map's own codes. The space only with its floor, and only the building is required.
struct PlaceRequest: Encodable, Equatable {
    let buildingCode: String
    var floorCode: String?
    var spaceCode: String?
}

/// The hand-in form as the API takes it.
struct HandInRequest: Encodable, Equatable {
    let handInCode: String
    let categoryCode: String
    let description: String
    let place: PlaceRequest
    /// ISO 8601 with the campus's offset.
    let foundAt: String
}
