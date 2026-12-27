import Foundation

/// How a course's name is shown. The SINU sends them in capitals, "DESARROLLO DE APLICACIONES MÓVILES", which reads as
/// shouting and gets cut sooner; it is shown as "Desarrollo de Aplicaciones Móviles". Only what is drawn or read aloud
/// changes: the data, and every comparison, keep the name as it came.
///
/// A name that already has a lowercase letter was written by someone, and is left as it is.
enum CourseName {
    /// Lowercase inside a name; capitalised when they open it, and left alone when they close it ("GRUPO A").
    private static let connectors: Set<String> = [
        "a", "al", "con", "de", "del", "e", "el", "en", "la", "las", "los", "o", "para", "por", "sin", "sobre", "u", "un", "una", "y",
    ]
    /// Acronyms with vowels in them. Those without any (SQL, TDD) are recognised by that.
    private static let acronyms: Set<String> = ["API", "BI", "CRM", "ERP", "IA", "IOT", "TI", "TIC", "TICS", "UI", "UML", "UX"]
    private static let locale = Locale(identifier: "es_CO")

    static func shown(_ name: String) -> String {
        guard !name.contains(where: \.isLowercase) else { return name }
        let words = name.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        return words.indices.map { index in
            // The first word, and the one after a colon or a full stop, open a phrase.
            let opens = index == 0 || words[index - 1].hasSuffix(":") || words[index - 1].hasSuffix(".")
            let lower = words[index].lowercased(with: locale)
            if !opens, connectors.contains(lower) { return index == words.count - 1 ? words[index] : lower }
            // "TEÓRICO-PRÁCTICO" and "(INGLÉS)" are words inside a word.
            return words[index].split(separator: "-", omittingEmptySubsequences: false).map { word(String($0)) }.joined(separator: "-")
        }.joined(separator: " ")
    }

    private static func word(_ word: String) -> String {
        let bare = word.filter { $0.isLetter || $0.isNumber }
        let roman = !bare.isEmpty && bare.allSatisfy { "IVX".contains($0) }
        let vowelless = bare.count > 1 && !bare.lowercased(with: locale).contains { "aeiouáéíóúü".contains($0) }
        if roman || vowelless || acronyms.contains(bare) || bare.contains(where: \.isNumber) { return word }
        guard let first = word.firstIndex(where: \.isLetter) else { return word }
        return String(word[..<first]) + word[first].uppercased() + word[word.index(after: first)...].lowercased(with: locale)
    }
}
