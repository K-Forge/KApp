import Foundation

/// Who Inicio greets: the first name for the band, two initials for the avatar.
///
/// Microsoft's given name can be two words, "Laura Marcela", and the greeting takes the first. The
/// initials are the first name's and the first surname's, which is what the person would write.
/// Same rule as `UserProfile.toStudent()` on Android.
struct Greeting: Equatable {
    let firstName: String
    let initials: String

    init(firstName: String, lastName: String) {
        self.firstName = firstName.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
        initials = [firstName, lastName]
            .compactMap { $0.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } }
            .joined()
    }

    init(_ profile: UserProfile) {
        self.init(firstName: profile.firstName, lastName: profile.lastName)
    }

    /// Before the profile has answered, or when it could not.
    static let unknown = Greeting(firstName: "", lastName: "")

    var title: String { firstName.isEmpty ? "Hola" : "Hola, \(firstName)" }
}
