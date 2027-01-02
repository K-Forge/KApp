import EventKit
import EventKitUI
import SwiftUI

/// What follows the day on Inicio: what is on right now, and what comes next.
struct InicioEvents: View {
    let model: EventsModel
    let now: Date
    var onOpen: (CampusEvent) -> Void
    var onAdd: (CampusEvent) -> Void
    /// Nil for a role with no map.
    var onDirections: ((CampusEvent) -> Void)?
    @State private var all = false

    /// How many of the events to come are shown before asking for the rest.
    static let first = 2

    static let emptyMessage = "Aquí verás los eventos de la universidad cuando los haya."

    private var text: EventText { EventText(calendar: model.calendar) }

    var body: some View {
        let live = model.live(at: now)
        let coming = model.upcoming(after: now, limit: Int.max)
        let upcoming = all ? coming : Array(coming.prefix(Self.first))
        VStack(alignment: .leading, spacing: 10) {
            ForEach(live) { event in
                LiveEventCard(event: event, text: text, onOpen: { onOpen(event) }, onDirections: directions(to: event))
                    .clearsInicioBar()
            }
            HStack {
                Text("Próximos eventos").font(KFont.text(.title3, weight: .semibold)).foregroundStyle(KColor.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if coming.count > Self.first {
                    Button(all ? "Ver menos" : "Ver todos") { all.toggle() }
                        .font(KType.link).tint(KColor.action).frame(minHeight: 44)
                }
            }
            .padding(.top, live.isEmpty ? 0 : 14)
            .clearsInicioBar()
            if upcoming.isEmpty {
                Text(Self.emptyMessage).font(KType.body).foregroundStyle(KColor.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kCard(elevated: true)
                    .clearsInicioBar()
            } else {
                VStack(spacing: 0) {
                    ForEach(upcoming) { event in
                        EventRow(event: event, text: text, added: model.added.contains(event.id), onOpen: { onOpen(event) }, onAdd: { onAdd(event) })
                        if event.id != upcoming.last?.id { Divider().overlay(KColor.borderSoft) }
                    }
                }
                .kCard(elevated: true)
                .clearsInicioBar()
            }
        }
        .padding(.top, 28)
    }

    private func directions(to event: CampusEvent) -> (() -> Void)? {
        guard let onDirections, event.target != nil || event.buildingCode != nil else { return nil }
        return { onDirections(event) }
    }
}

/// An event that is on. No bar of how far it went: it does not end on the dot.
struct LiveEventCard: View {
    let event: CampusEvent
    let text: EventText
    var onOpen: () -> Void
    var onDirections: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("PASANDO AHORA")
                        .font(KType.eyebrow).tracking(0.8)
                        .foregroundStyle(KColor.onAction)
                        .padding(.horizontal, 11).padding(.vertical, 5)
                        .background(KColor.actionFill, in: Capsule())
                    Text(event.title).font(KFont.text(.title, weight: .bold)).foregroundStyle(KColor.text)
                    Label(event.place, systemImage: "mappin.and.ellipse")
                    Label("Hoy desde las \(text.time(event.starts))", systemImage: "clock")
                }
                .font(KType.body)
                .foregroundStyle(KColor.textSoft)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Abre el detalle del evento")
            if let onDirections {
                PrimaryButton(title: "Cómo llegar", systemImage: "location.fill", height: 48, radius: 24, action: onDirections)
                    .padding(.top, 8)
            }
        }
        .padding(16)
        .background(KColor.action.opacity(0.12), in: RoundedRectangle(cornerRadius: KMetrics.cardRadius, style: .continuous))
        .background(KColor.surface, in: RoundedRectangle(cornerRadius: KMetrics.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: KMetrics.cardRadius, style: .continuous).strokeBorder(KColor.action, lineWidth: 2))
    }
}

/// An event to come. The button saves it to the calendar; it does not say the person is going.
private struct EventRow: View {
    let event: CampusEvent
    let text: EventText
    let added: Bool
    var onOpen: () -> Void
    var onAdd: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    DateLeaf(text: text, date: event.starts, side: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title).font(KType.rowTitle).foregroundStyle(KColor.text)
                        Text(text.line(event)).font(KType.meta).foregroundStyle(KColor.textSoft)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            Button(action: onAdd) {
                Label(added ? "Agregado" : "Calendario", systemImage: added ? "checkmark" : "plus")
                    .font(KType.fieldLabel)
                    .foregroundStyle(added ? KColor.passed : KColor.action)
                    .padding(.horizontal, 10)
                    .frame(minHeight: KMetrics.buttonHeight)
                    .overlay(Capsule().stroke(added ? KColor.passed : KColor.action, lineWidth: 1.5).padding(.vertical, 6))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(added ? "Ya está en tu calendario: \(event.title)" : "Agregar al calendario: \(event.title)")
        }
        .padding(12)
    }
}

/// What is on, over Mapa. It can be put away to the right edge: not everybody who opens the map is going. It stands at
/// the top: the foot of the map has the zoom buttons and the credit its data's licence asks to keep in sight.
struct MapEventCard: View {
    let event: CampusEvent
    let hidden: Bool
    /// Inside a building, where the top has its own buttons: only the tab, which opens the event.
    var compact = false
    var onHide: () -> Void
    var onShow: () -> Void
    var onOpen: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack {
            if hidden || compact {
                Button(action: compact ? onOpen : onShow) {
                    HandLive(side: 10)
                        .foregroundStyle(Color.white)
                        .frame(width: 14, height: 56)
                        .background(KColor.actionFill, in: UnevenRoundedRectangle(topLeadingRadius: 8, bottomLeadingRadius: 8, style: .continuous))
                        // Mapa's own arrows start 28 points in.
                        .frame(width: 28, height: 64, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Mostrar el evento en vivo")
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, compact ? 64 : 8)
                .transition(.move(edge: .trailing))
            } else {
                card.padding(.top, 8).transition(.move(edge: .trailing))
            }
            Spacer()
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.3), value: hidden)
    }

    private var card: some View {
        HStack(spacing: 4) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("PASANDO AHORA").font(KType.eyebrow).tracking(0.8).foregroundStyle(KColor.action)
                    Text(event.title).font(KType.subject).foregroundStyle(KColor.text)
                    Text(event.place).font(KType.meta).foregroundStyle(KColor.textSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Muestra cómo llegar")
            Button(action: onHide) {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(KColor.textSoft)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ocultar el evento")
        }
        .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 8)
        .kCard(elevated: true)
        .padding(.horizontal, KMetrics.screenPadding)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// The page of a calendar: the month over the day.
struct DateLeaf: View {
    let text: EventText
    let date: Date
    let side: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Text(text.month(date)).font(KFont.fixed(side * 0.22, weight: .semibold))
            Text("\(text.day(date))").font(KFont.fixed(side * 0.44, weight: .bold))
        }
        .foregroundStyle(Color.white)
        .frame(width: side, height: side)
        .background(KColor.selectedFill, in: RoundedRectangle(cornerRadius: side * 0.28, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// An event's detail, as tall as what it says.
struct EventSheet: View {
    let event: CampusEvent
    let model: EventsModel
    /// Nil for a role with no map, or an event with no place on it.
    var onDirections: (() -> Void)?
    @State private var height: CGFloat = 420
    @State private var adding = false

    private var text: EventText { EventText(calendar: model.calendar) }
    private var added: Bool { model.added.contains(event.id) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(event.title).font(KFont.text(.title, weight: .bold)).foregroundStyle(KColor.text)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 14) {
                    DateLeaf(text: text, date: event.starts, side: 62)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(text.time(event.starts)).font(KFont.text(.largeTitle, weight: .bold)).foregroundStyle(KColor.text)
                        Text(text.weekday(event.starts)).font(KType.body).foregroundStyle(KColor.textSoft)
                    }
                }
                .accessibilityElement(children: .combine)
                place
                if let capacity = event.capacity {
                    Label("Cupo limitado: \(capacity) personas", systemImage: "person.2")
                        .font(KType.fieldLabel).foregroundStyle(KColor.brandText)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(KColor.brandText.opacity(0.1), in: Capsule())
                }
                if !event.detail.isEmpty {
                    Text(event.detail).font(KType.body).foregroundStyle(KColor.textSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                PrimaryButton(title: added ? "En tu calendario" : "Agregar al calendario", systemImage: added ? "checkmark" : "calendar.badge.plus", height: 50, radius: 25) { adding = true }
                if let onDirections {
                    SecondaryButton(title: "Cómo llegar", systemImage: "location.fill", action: onDirections)
                }
            }
            .padding(20)
            .padding(.top, 8)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { height = $0 })
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $adding) {
            CalendarEditor(event: event) { saved in
                if saved { model.markAdded(event.id) }
                adding = false
            }
            .ignoresSafeArea()
        }
    }

    private var place: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin.circle.fill").font(.system(.largeTitle)).foregroundStyle(KColor.action)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.place).font(KType.subject).foregroundStyle(KColor.text)
                if let building = event.buildingName {
                    Text(building).font(KType.meta).foregroundStyle(KColor.textSoft)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard()
        .accessibilityElement(children: .combine)
    }
}

/// The system's own form for a new calendar event, filled in. It runs outside the app, so it asks for no permission
/// and the app never reads the person's calendar.
struct CalendarEditor: UIViewControllerRepresentable {
    let event: CampusEvent
    /// Called once the form is done with: true when the event was saved.
    let onDone: (Bool) -> Void

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let entry = EKEvent(eventStore: store)
        entry.title = event.title
        entry.startDate = event.starts
        entry.endDate = event.ends
        entry.location = [event.place, event.buildingName].compactMap { $0 }.joined(separator: ", ")
        entry.notes = event.detail
        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = entry
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        private let onDone: (Bool) -> Void

        init(onDone: @escaping (Bool) -> Void) { self.onDone = onDone }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            onDone(action == .saved)
        }
    }
}
