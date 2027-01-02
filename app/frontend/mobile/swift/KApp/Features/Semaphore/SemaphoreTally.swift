import Foundation

/// The three lights of the header: what a course counts as.
enum SemaphoreLight: CaseIterable, Identifiable {
    case pending, inProgress, passed

    var id: Self { self }

    var title: String {
        switch self {
        case .pending: "Faltan"
        case .inProgress: "En curso"
        case .passed: "Aprobados"
        }
    }

    init(_ status: DrawnStatus) {
        switch status {
        case .passed: self = .passed
        case .inProgress: self = .inProgress
        case .eligible, .blocked, .failed, .postponed, .unknown: self = .pending
        }
    }
}

/// The credits behind the header, out of the plan's total: how many are passed, how many are being taken and
/// how many are left.
struct SemaphoreTally: Equatable {
    let passed: Int
    let inProgress: Int
    let total: Int

    var pending: Int { max(total - passed - inProgress, 0) }

    /// Rounded, and never past the ends. Zero for a plan without credits.
    var percent: Int {
        guard total > 0 else { return 0 }
        return min(max(Int((Double(passed) * 100 / Double(total)).rounded()), 0), 100)
    }

    init(items: [SemaphoreItem], planCredits: Int) {
        func credits(_ light: SemaphoreLight) -> Int {
            items.filter { SemaphoreLight($0.status) == light }.reduce(0) { $0 + $1.course.credits }
        }
        passed = credits(.passed)
        inProgress = credits(.inProgress)
        // A pensum that says no total is counted course by course.
        total = planCredits > 0 ? planCredits : items.reduce(0) { $0 + $1.course.credits }
    }

    func credits(_ light: SemaphoreLight) -> Int {
        switch light {
        case .pending: pending
        case .inProgress: inProgress
        case .passed: passed
        }
    }
}
