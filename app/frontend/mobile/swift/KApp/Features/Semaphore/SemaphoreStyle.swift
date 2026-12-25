import SwiftUI

/// How a status is told apart, and never by colour alone: a course taken is filled, one in
/// progress is filled with a ring, one ahead is an outline, one to repeat is red with a cross. The
/// words are the card's and VoiceOver's.
enum SemaphoreStyle {

    static func label(_ status: DrawnStatus) -> String {
        switch status {
        case .passed: "Aprobada"
        case .inProgress: "En curso"
        case .eligible: "Puedes tomarla"
        case .blocked: "Bloqueada"
        case .failed: "Debe repetirse"
        case .postponed: "Aplazada"
        case .unknown: "Otro estado"
        }
    }

    /// The glyph in the corner of a taken or failed course, so the shape says it too.
    static func glyph(_ status: DrawnStatus) -> String? {
        switch status {
        case .passed: "checkmark"
        case .failed: "xmark"
        default: nil
        }
    }

    /// The fill and the text on it, as `0xRRGGBB`, for a status that is filled: passed, in
    /// progress and failed. Light and dark are chosen apart; each pair has 4.5:1 or more, and
    /// `SemaphoreStyleTests` checks it. Every other status is an outline on the surface.
    static func filled(_ status: DrawnStatus, dark: Bool) -> (fill: UInt32, text: UInt32)? {
        switch status {
        case .passed: dark ? (0x6BBE6B, 0x0F1F0F) : (0x3E823E, 0xFFFFFF)
        case .inProgress: (0xC9D329, 0x1C1420)
        case .failed: dark ? (0xFF7B7D, 0x1C0A0A) : (0xB62325, 0xFFFFFF)
        default: nil
        }
    }

    /// The edge of a status that is not filled. Passed and failed are filled; the rest go from the
    /// brightest, a course that can be taken now, to the quietest.
    static func edge(_ status: DrawnStatus) -> Color {
        switch status {
        case .eligible: KColor.subject
        case .postponed: KColor.textSoft
        default: KColor.border
        }
    }

    /// What VoiceOver reads for a box.
    static func accessibilityLabel(_ item: SemaphoreItem, semester: Int?) -> String {
        var parts = [item.displayName, label(item.status), "\(item.course.credits) créditos"]
        if let semester { parts.append("semestre \(romanSemester(semester))") }
        return parts.joined(separator: ", ")
    }
}

extension Color {
    init(rgb: UInt32) { self.init(hex: rgb) }
}
