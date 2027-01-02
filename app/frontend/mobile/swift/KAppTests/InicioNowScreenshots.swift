import SwiftUI
import XCTest
@testable import KApp

/// Draws Inicio's band with the K and the K's sheet in each of the seven states, for the pull request. Does nothing
/// unless `KAPP_SCREENSHOT_DIR` is set.
@MainActor
final class InicioNowScreenshots: XCTestCase {
    private let calendar = ScheduleCalendar(timeZone: TimeZone(identifier: "America/Bogota")!)
    private var now: Date { calendar.calendar.date(from: DateComponents(year: 2026, month: 9, day: 21, hour: 10, minute: 0))! }
    private let databases = ScheduleFixtures.occurrence(room: "405", start: "08:00", end: "10:00", course: "BASES DE DATOS")
    private let networks = ScheduleFixtures.occurrence(room: "601", start: "14:00", end: "16:00", course: "REDES II")
    private let fair = NowEvent(name: "Feria de clubes", startMinute: 780, endMinute: 930, place: "Edificio Central")

    private var states: [(String, NowState)] {
        let tomorrow = UpcomingDay(date: calendar.adding(days: 1, to: calendar.calendar.startOfDay(for: now)), classes: [databases])
        return [
            ("1-en-clase", .inClass(databases, minutesLeft: 40, progress: 0.7, event: nil, next: networks)),
            ("2-sal-en", .startingSoon(networks, startsIn: 20, leaveIn: 16, walkMinutes: 4, progress: 0.35, event: nil)),
            ("3-evento", .inEvent(fair, minutesLeft: 100, progress: 0.2, next: networks)),
            ("4-libre", .free(next: networks, freeMinutes: 240)),
            ("5-listo-por-hoy", .doneForToday(next: tomorrow)),
            ("6-sin-clases", .noClassesToday(next: tomorrow)),
            ("7-sin-datos", .unknown),
        ]
    }

    private func draw(_ name: String, _ state: NowState, width: CGFloat, dark: Bool, typeSize: DynamicTypeSize?) throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("no KAPP_SCREENSHOT_DIR") }
        let text = NowText.make(state, now: now, calendar: calendar) { "Salón \($0.room ?? "?") · Edificio Central" }
        let height: CGFloat = typeSize == nil ? 640 : 900
        let view = VStack(spacing: 0) {
            FloatingTopBar(
                down: false, progress: text.progress, mood: KMood(state), moving: false, short: text.short, headline: text.headline,
                onBell: {}, onK: {}
            )
            .padding(.top, 47)
            NowSheet(text: text)
                .background(KColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.top, 12)
            Spacer(minLength: 0)
        }
        .frame(width: width, height: height)
        .background(KColor.background)
        .transformEnvironment(\.dynamicTypeSize) { if let typeSize { $0 = typeSize } }
        try write(view, name, width: width, height: height, dark: dark)
    }

    /// The top of Inicio's body: the band with the K, and "Ahora" under it, from the same words at the same instant.
    private func drawBody(_ name: String, _ state: NowState, dark: Bool, typeSize: DynamicTypeSize?) throws {
        let text = NowText.make(state, now: now, calendar: calendar) { "Salón \($0.room ?? "?") · Edificio Central" }
        let height: CGFloat = typeSize == nil ? 640 : 1100
        let view = VStack(spacing: 0) {
            FloatingTopBar(
                down: false, progress: text.progress, mood: KMood(state), moving: false, short: text.short, headline: text.headline,
                onBell: {}, onK: {}
            )
            .padding(.top, 47)
            NowBlock(text: text, hasRoute: true, onDirections: { _ in })
                .padding(.horizontal, 20)
                .padding(.top, 12)
            Spacer(minLength: 0)
        }
        .frame(width: 390, height: height)
        .background(KColor.background)
        .transformEnvironment(\.dynamicTypeSize) { if let typeSize { $0 = typeSize } }
        try write(view, name, width: 390, height: height, dark: dark)
    }

    func testTheBodyInTheSevenStates() throws {
        guard ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] != nil else { throw XCTSkip("no KAPP_SCREENSHOT_DIR") }
        for (name, state) in states {
            try drawBody("ahora-\(name)-claro", state, dark: false, typeSize: nil)
            try drawBody("ahora-\(name)-oscuro", state, dark: true, typeSize: nil)
            try drawBody("ahora-\(name)-letra-muy-grande", state, dark: false, typeSize: .accessibility3)
        }
    }

    private func write(_ view: some View, _ name: String, width: CGFloat, height: CGFloat, dark: Bool) throws {
        guard let dir = ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] else { throw XCTSkip("no KAPP_SCREENSHOT_DIR") }
        let host = UIHostingController(rootView: view)
        host.safeAreaRegions = []
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: height)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// The three cases of the Pulse, large and small.
    func testTheThreePulses() throws {
        guard ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] != nil else { throw XCTSkip("no KAPP_SCREENSHOT_DIR") }
        for open in [false, true] {
            let view = VStack(spacing: 24) {
                LivingK(progress: 0.35, mood: .leaving, moving: false, short: "Sal en 25 min", open: open, label: "Salir", action: {})
                LivePulse(open: open, moving: false, label: "Evento", action: {})
                SplitPulse(open: open, moving: false, short: "Sal en 25 min", walkLabel: "Salir", liveLabel: "Evento", onWalk: {}, onLive: {})
            }
            .frame(width: 390, height: 320)
            .background(KColor.background)
            try write(view, "pulse-\(open ? "pildora" : "circulo")", width: 390, height: 320, dark: false)
        }
    }

    func testTheSevenStates() throws {
        guard ProcessInfo.processInfo.environment["KAPP_SCREENSHOT_DIR"] != nil else { throw XCTSkip("no KAPP_SCREENSHOT_DIR") }
        for (name, state) in states {
            try draw("inicio-k-\(name)-375-claro", state, width: 375, dark: false, typeSize: nil)
            try draw("inicio-k-\(name)-375-oscuro", state, width: 375, dark: true, typeSize: nil)
            try draw("inicio-k-\(name)-390-claro", state, width: 390, dark: false, typeSize: nil)
            try draw("inicio-k-\(name)-390-oscuro", state, width: 390, dark: true, typeSize: nil)
            try draw("inicio-k-\(name)-390-letra-grande", state, width: 390, dark: false, typeSize: .accessibility2)
        }
    }
}
