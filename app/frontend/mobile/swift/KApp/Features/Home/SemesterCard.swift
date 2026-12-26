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

/// "Tu semestre": level, how far the plan is and the credits, under the day. Opens the Semáforo.
struct SemesterCard: View {
    let figures: SemesterFigures
    let onOpen: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeading(title: "Tu semestre", link: "Ver semáforo", onLink: onOpen)
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Semestre \(figures.level)").font(KType.rowTitle).foregroundStyle(KColor.text)
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("\(figures.percent) %")
                                .font(.title.weight(.bold))
                                .foregroundStyle(KColor.brandText)
                            Text("del plan").font(KType.label).foregroundStyle(KColor.textSoft)
                        }
                    }
                    bar
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Créditos").font(KType.label.weight(.semibold)).foregroundStyle(KColor.textSoft)
                        legend(figures.passedText, color(.passed))
                        legend(figures.inProgressText, color(.inProgress))
                        legend(figures.remainingText, KColor.border)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .kCard(elevated: false)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(figures.accessibilityLabel)
            .accessibilityHint("Abre el semáforo")
            .accessibilityAddTraits(.isButton)
        }
        .padding(.top, 22)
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
        .frame(height: 8)
        .accessibilityHidden(true)
    }

    private func legend(_ text: String, _ swatch: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(swatch).frame(width: 10, height: 10).accessibilityHidden(true)
            Text(text).font(KType.meta).foregroundStyle(KColor.textSoft)
        }
    }
}
