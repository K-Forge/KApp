import Foundation
import Observation
import SwiftUI

/// What the "Tu semestre" card says (#468, row 4), from the semáforo's summary alone.
struct SemesterFigures: Equatable {
    let level: Int
    let percent: Int
    let passed: Int
    let inProgress: Int
    let remaining: Int
    /// The bar's parts, as fractions of the plan's credits.
    let passedFraction: Double
    let inProgressFraction: Double

    /// Nil for a summary that would say nothing: a plan without credits, or a level that is not one.
    init?(_ summary: ProgressSummary) {
        guard summary.totalCredits > 0, summary.currentLevel >= 1 else { return nil }
        level = summary.currentLevel
        // 78.9 is said as 79: a decimal of a percentage is noise at this size.
        percent = min(max(Int(summary.percentComplete.rounded()), 0), 100)
        passed = summary.creditsPassed
        inProgress = summary.creditsInProgress
        remaining = summary.creditsRemaining
        let total = Double(summary.totalCredits)
        passedFraction = min(max(Double(summary.creditsPassed) / total, 0), 1)
        inProgressFraction = min(max(Double(summary.creditsInProgress) / total, 0), 1 - passedFraction)
    }

    /// Nothing left to pass: not even a course under way.
    var finished: Bool { remaining == 0 && inProgress == 0 }

    /// The three counts, in Android's words: the unit ("Créditos") is said once over them.
    var passedText: String { passed == 1 ? "1 aprobado" : "\(passed) aprobados" }
    var inProgressText: String { "\(inProgress) en curso" }
    var remainingText: String { remaining == 1 ? "1 restante" : "\(remaining) restantes" }

    var headline: String {
        switch remaining {
        case 0: "No te faltan créditos"
        case 1: "Te falta 1 crédito"
        default: "Te faltan \(remaining) créditos"
        }
    }

    var accessibilityLabel: String {
        "Tu semestre: semestre \(level), \(percent) % del plan. Créditos: \(passedText), \(inProgressText), \(remainingText)."
    }
}

/// Inicio's reading of the semáforo's summary. Until it is read, or when it cannot be, there is no
/// figures: the card is not drawn, and never says zero.
@Observable
@MainActor
final class SemesterModel {
    private(set) var figures: SemesterFigures?
    private let service: SemaphoreService

    init(service: SemaphoreService) { self.service = service }

    /// Reads the summary. A failure keeps what is drawn, if anything: an old figure beats none.
    func load() async {
        do { figures = SemesterFigures(try await service.mySummary()) } catch {}
    }
}
