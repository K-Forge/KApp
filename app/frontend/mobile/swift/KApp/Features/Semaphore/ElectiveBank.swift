import Foundation

/// This semester's elective bank, as the screen holds it. **Not read is not empty**: `failed` says
/// the bank could not be read, and `ready([])` says SINU published none.
enum ElectiveBank: Equatable {
    case notAsked
    case loading
    case ready([ElectiveOffering])
    case failed

    var offerings: [ElectiveOffering]? {
        if case .ready(let offerings) = self { offerings } else { nil }
    }
}

extension SemaphoreData {
    /// A slot SINU has not filled: the only one a plan can choose an elective for.
    func takesAnElective(_ item: SemaphoreItem) -> Bool {
        item.course.isElectiveSlot && item.entry?.resolvedSinuCode == nil && item.status.plannable
    }

    /// What the bank offers for one slot: an offering fills any slot unless it names the ones it
    /// fills. Nil when the bank was not read.
    func offerings(for slot: String) -> [ElectiveOffering]? {
        bank.map { $0.filter { $0.slots.isEmpty || $0.slots.contains(slot) } }
    }

    /// Why the picker has nothing to choose, or nil when it has something or the bank was not read:
    /// SINU published none at all, or it published some and none goes in this slot.
    func noOfferingsText(for item: SemaphoreItem) -> String? {
        guard let bank, offerings(for: item.course.pensumItemCode)?.isEmpty == true else { return nil }
        return bank.isEmpty
            ? "SINU todavía no ha publicado electivas para este semestre."
            : "Ninguna electiva de este semestre va en «\(item.displayName)»."
    }

    func electiveName(_ sinuCode: String) -> String? { bank?.first { $0.sinuCode == sinuCode }.map { CourseName.shown($0.name) } }

    /// The chosen elective is not in this semester's bank: the plan's own word, or the bank when read.
    func isNotOffered(_ item: SemaphoreItem) -> Bool {
        guard let chosen = item.chosenElective else { return false }
        if let bank { return !bank.contains { $0.sinuCode == chosen.sinuCode } }
        return chosen.offered == false
    }

    /// "Computación en la Nube · 59211", or the code alone while the bank has not been read.
    func electiveText(_ item: SemaphoreItem) -> String? {
        guard let chosen = item.chosenElective else { return nil }
        return electiveName(chosen.sinuCode).map { "\($0) · \(chosen.sinuCode)" } ?? chosen.sinuCode
    }

    /// What VoiceOver adds for a slot with an elective: which one, and that it is no longer offered.
    func electiveSpeech(_ item: SemaphoreItem) -> String {
        guard let text = electiveText(item) else { return "" }
        return ", electiva elegida: \(text)" + (isNotOffered(item) ? ". Atención: \(SemaphoreStyle.notOffered)" : "")
    }
}

extension SemaphoreStyle {
    static let notOffered = "Ya no se ofrece este semestre. Se conserva hasta que elijas otra."
}
