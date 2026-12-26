import Foundation

/// The visitor pass form's fields and their rules: `POST /auth/visitor-passes/{code}/redeem` in
/// `docs/api/auth.openapi.yaml` (ADR 0007), as `ui/invitation/VisitorPassForm.kt` applies them.
///
/// The document number and the name are personal data (Ley 1581 de 2012): this value lives in memory
/// only, is never written to disk or to a log, and `VisitorPassModel.wipe()` empties it.
struct VisitorPassForm: Equatable {
    var code = ""
    var documentType: DocumentType?
    var documentNumber = ""
    var visitorName = ""

    enum Field: CaseIterable { case code, documentType, documentNumber, visitorName }

    /// The kinds of identity document the contract lists, in the order the picker shows them.
    enum DocumentType: String, CaseIterable, Identifiable {
        case cc = "CC", ce = "CE", ti = "TI", passport = "PASAPORTE", ppt = "PPT"
        var id: String { rawValue }
        var title: String {
            switch self {
            case .cc: "Cédula de ciudadanía"
            case .ce: "Cédula de extranjería"
            case .ti: "Tarjeta de identidad"
            case .passport: "Pasaporte"
            case .ppt: "Permiso por protección temporal"
            }
        }
    }

    /// Why a field is not valid yet. `whileTyping` errors show at once, because nothing typed later can
    /// fix them (a dot in a number stays wrong); the others wait until the person leaves the field.
    enum Problem: Equatable {
        case codeEmpty, codeConfusable, codeFormat
        case documentTypeMissing
        case numberEmpty, numberCharacters, numberTooShort, numberTooLong
        case nameEmpty, nameTooLong

        var whileTyping: Bool { self == .codeConfusable || self == .numberCharacters || self == .numberTooLong || self == .nameTooLong }
    }

    // MARK: The code

    /// The part every code shares, shown fixed before the field.
    static let codePrefix = "KL-V-"
    static let groupLength = 4
    private static let bodyLength = 8
    /// The alphabet auth-service draws codes from: no `0`, `O`, `1` or `I`, which are misread aloud.
    private static let alphabet = Set("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
    private static let confusable = Set("0O1I")

    /// The code from what is typed after the prefix: two groups of four, the hyphen put in by the app. Typed case is
    /// kept; a whole code pasted in, prefix and hyphens included, comes out the same.
    static func codeFromInput(_ input: String) -> String {
        var typed = input.filter { !$0.isWhitespace }
        if typed.uppercased().hasPrefix(codePrefix) { typed = String(typed.dropFirst(codePrefix.count)) }
        let body = String(typed.filter { $0 != "-" }.prefix(bodyLength))
        if body.isEmpty { return "" }
        let second = String(body.dropFirst(groupLength))
        return codePrefix + String(body.prefix(groupLength)) + (second.isEmpty ? "" : "-\(second)")
    }

    /// What the field holds for `code`: its groups, without the prefix or the hyphen.
    static func inputOf(_ code: String) -> String {
        (code.hasPrefix(codePrefix) ? String(code.dropFirst(codePrefix.count)) : code).filter { $0 != "-" }
    }

    /// What is sent: upper case and without spaces, the way reception reads it out.
    var normalisedCode: String { code.uppercased().filter { !$0.isWhitespace } }

    // MARK: Rules

    func problem(_ field: Field) -> Problem? {
        switch field {
        case .code:
            let code = normalisedCode
            if code.isEmpty { return .codeEmpty }
            if code.contains(where: { Self.confusable.contains($0) }) { return .codeConfusable }
            return Self.isWellFormed(code) ? nil : .codeFormat
        case .documentType:
            return documentType == nil ? .documentTypeMissing : nil
        case .documentNumber:
            let number = documentNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            if number.isEmpty { return .numberEmpty }
            if !number.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) { return .numberCharacters }
            if number.utf16.count < 4 { return .numberTooShort }
            if number.utf16.count > 20 { return .numberTooLong }
            return nil
        case .visitorName:
            let name = visitorName.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty { return .nameEmpty }
            // In UTF-16 units, as the service counts them (a Java `String`), like the damage reports' text.
            return name.utf16.count > 120 ? .nameTooLong : nil
        }
    }

    /// `KL-V-` and two groups of four from the alphabet.
    private static func isWellFormed(_ code: String) -> Bool {
        guard code.hasPrefix(codePrefix) else { return false }
        let body = code.dropFirst(codePrefix.count)
        let groups = body.split(separator: "-", omittingEmptySubsequences: false)
        return groups.count == 2 && groups.allSatisfy { $0.count == groupLength && $0.allSatisfy(alphabet.contains) }
    }

    var isValid: Bool { Field.allCases.allSatisfy { problem($0) == nil } }

    /// The error shown under `field`: all of them once it was left, before that only the ones `whileTyping`.
    func shownProblem(_ field: Field, left: Bool) -> Problem? { problem(field).flatMap { left || $0.whileTyping ? $0 : nil } }

    /// The body to send, or nil while the form is not valid.
    var request: VisitorPassRedemptionRequest? {
        guard isValid, let documentType else { return nil }
        return VisitorPassRedemptionRequest(
            documentType: documentType.rawValue,
            documentNumber: documentNumber.trimmingCharacters(in: .whitespacesAndNewlines),
            visitorName: visitorName.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}
