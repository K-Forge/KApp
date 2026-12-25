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

    /// "1 crédito", "3 créditos": the singular when it is one.
    static func credits(_ count: Int) -> String { count == 1 ? "1 crédito" : "\(count) créditos" }

    /// "Abre 3 materias", "Abre 1 materia", or that it opens nothing.
    static func opens(_ count: Int) -> String {
        switch count {
        case 0: "No abre otras materias"
        case 1: "Abre 1 materia"
        default: "Abre \(count) materias"
        }
    }

    /// What a course asks for before it, by name, or that it asks for nothing.
    static func requires(_ names: [String]) -> String {
        names.isEmpty ? "No exige otra materia antes" : "Exige antes: \(names.joined(separator: ", "))"
    }

    /// The line under a tapped course's name: status, credits and, when SINU lets it be known, semester.
    static func summary(_ item: SemaphoreItem, semester: Int?) -> String {
        var parts = [text(item), credits(item.course.credits)]
        if let semester { parts.append("semestre \(romanSemester(semester))") }
        return parts.joined(separator: " · ")
    }

    /// What a card, a row or VoiceOver says of an item's status. A status this build does not know
    /// is said as SINU wrote it, which is what the contract asks; "Otro estado" only when SINU
    /// gave no text either.
    static func text(_ item: SemaphoreItem) -> String {
        if item.status == .unknown, let sinu = item.entry?.sinuStatus, !sinu.isEmpty { return sinu }
        return label(item.status)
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

    /// The mark in a row of the Lista, drawn beside the status text: the shape says it as well.
    static func listSymbol(_ status: DrawnStatus) -> String {
        switch status {
        case .passed: "checkmark.circle.fill"
        case .inProgress: "clock.fill"
        case .eligible: "circle"
        case .blocked: "lock.fill"
        case .failed: "xmark.circle.fill"
        case .postponed: "pause.circle"
        case .unknown: "questionmark.circle"
        }
    }

    /// What VoiceOver reads for a box.
    static func accessibilityLabel(_ item: SemaphoreItem, semester: Int?) -> String {
        var parts = [item.displayName, text(item), SemaphoreStyle.credits(item.course.credits)]
        if let semester { parts.append("semestre \(romanSemester(semester))") }
        return parts.joined(separator: ", ")
    }
}

extension Color {
    init(rgb: UInt32) { self.init(hex: rgb) }
}

extension PlanNotice {
    /// Something did not go through, as opposed to something to know.
    var isFailure: Bool {
        switch self {
        case .notSaved, .plansUnread: true
        default: false
        }
    }

    /// What Planear says after a tap, in plain words. A server's own sentence is never shown.
    var text: String { text(canvas: true) }

    /// What the panel shows: the same, but an order warning in two short lines. The long sentence
    /// stays on the row of the Lista and in what VoiceOver is told.
    func panelText(canvas: Bool) -> String {
        let ending = canvas ? "La línea quedó en rojo." : "Esa fila quedó marcada."
        return switch self {
        case .order(.goesFirst(let first)): "«\(first.displayName)» la exige antes. \(ending)"
        case .order(.tooEarly(let dependent)): "«\(dependent.displayName)» exige esta antes. \(ending)"
        default: text(canvas: canvas)
        }
    }

    /// `canvas`: the lines exist only there. In the Lista the row itself is marked instead.
    func text(canvas: Bool) -> String {
        let ending = canvas ? "La línea quedó en rojo." : "Esa fila quedó marcada con un triángulo."
        return switch self {
        case .refused(let status):
            status == .failed
                ? "Una materia perdida se repite en el semestre siguiente. No se puede mover."
                : "Esa ya está aprobada o en curso. Solo se mueve lo que falta."
        case .order(.goesFirst(let first)):
            "Esta materia exige «\(first.displayName)» antes, pero esa quedó en el mismo semestre o en uno posterior. \(ending)"
        case .order(.tooEarly(let dependent)):
            "«\(dependent.displayName)» exige esta materia antes, y quedó en un semestre anterior o igual. \(ending)"
        case .planCreated(let name):
            "Creamos tu plan «\(name)». Elige un semestre y toca las materias."
        case .placed(let name, let semester): "«\(name)» quedó en el semestre \(semester)."
        case .same(let name): "«\(name)» ya está en ese semestre."
        case .undone(let name, let semester?): "Deshecho: «\(name)» volvió al semestre \(semester)."
        case .undone(let name, nil): "Deshecho: «\(name)» volvió a su lugar en el pensum."
        case .electiveChosen(let slot, let elective): "Elegiste «\(elective)» para «\(slot)». La materia sigue en su semestre."
        case .electiveCleared(let slot): "Quitaste la electiva de «\(slot)»."
        case .plansUnread: "No pudimos leer tus planes. Inténtalo otra vez."
        case .notSaved(.refused): "El servidor no aceptó el cambio. No cambió nada."
        case .notSaved(.offline): "Sin conexión: el cambio no se guardó."
        case .notSaved: "No pudimos guardar el cambio. Inténtalo otra vez."
        }
    }
}

extension SemaphoreStyle {
    /// What a course in the wrong order says on its row of the Lista, where there are no lines: which
    /// one has to go first, or which one now comes too early. Empty when nothing is out of order.
    static func orderWarnings(_ code: String, in data: SemaphoreData) -> [String] {
        data.warnings.compactMap { link in
            if link.to == code, let first = data.item(link.from) {
                return "Exige «\(first.displayName)» antes, y esa quedó en el mismo semestre o en uno posterior."
            }
            if link.from == code, let dependent = data.item(link.to) {
                return "«\(dependent.displayName)» exige esta antes, y quedó en un semestre anterior o igual."
            }
            return nil
        }
    }
}
