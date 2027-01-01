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

/// What is left of the plan, under the day, as `Inicio-en-vivo.html` draws it: the credits, the bar and the way to
/// plan the next semester. Both open the Semáforo.
struct SemesterCard: View {
    let figures: SemesterFigures
    let onOpen: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(figures.headline)
                    .font(KFont.text(.title3, weight: .semibold)).foregroundStyle(KColor.text)
                    .accessibilityAddTraits(.isHeader)
                bar.growsIn()
                Text("\(figures.passedText) · \(figures.inProgressText)")
                    .font(KType.meta).foregroundStyle(KColor.textSoft)
                    .accessibilityLabel(figures.accessibilityLabel)
            }
            InicioRow(asset: KAppDestination.semaphore.imageName, title: "Planear el próximo semestre",
                      subtitle: "Semestre \(figures.level), \(figures.percent) % del plan", action: onOpen)
                .accessibilityHint("Abre el semáforo")
                .padding(.top, 6)
        }
        .padding(.top, 28)
    }

    private func color(_ status: DrawnStatus) -> Color {
        SemaphoreStyle.filled(status, dark: scheme == .dark).map { Color(rgb: $0.fill) } ?? KColor.border
    }

    private var bar: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                Rectangle().fill(color(.passed)).frame(width: proxy.size.width * figures.passedFraction)
                Rectangle().fill(color(.inProgress)).frame(width: proxy.size.width * figures.inProgressFraction)
                Rectangle().fill(KColor.border)
            }
            .clipShape(Capsule())
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}
