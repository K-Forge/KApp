import SwiftUI

/// The notices, behind the whole app: the screen slides to the right and shows them, from its left edge or from the
/// notices button. They are there on every tab.
struct NoticesDrawer<Content: View>: View {
    let model: NoticesModel
    @Binding var isOpen: Bool
    @ViewBuilder let content: () -> Content

    @GestureState private var drag: CGFloat = 0
    @State private var room: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far from the left edge a finger can start to pull the panel out, so that no screen loses its own drags.
    private static var edge: CGFloat { 16 }

    private var width: CGFloat { min(340, room * 0.86) }

    // Only modifiers over the screen, no container around it: closed, it is laid out and touched as if alone. A
    // GeometryReader and a stack around it kept the folded bar from opening.
    var body: some View {
        let width = width
        let shown = min(width, max(0, (isOpen ? width : 0) + drag))
        content()
            .overlay {
                if shown > 0 {
                    Button { isOpen = false } label: { Color.black.opacity(0.35 * shown / width) }
                        .buttonStyle(.plain)
                        .ignoresSafeArea()
                        .accessibilityLabel("Cerrar avisos")
                }
            }
            .offset(x: shown)
            .background(alignment: .leading) {
                if shown > 0 {
                    ZStack(alignment: .leading) {
                        KColor.surface.ignoresSafeArea()
                        NoticesPanel(model: model, onClose: { isOpen = false })
                            .frame(width: width)
                            // VoiceOver stays in the panel while it is open. Hiding the screen behind instead kept the
                            // folded bar from opening.
                            .accessibilityAddTraits(.isModal)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { room = $0 }
            .simultaneousGesture(
                DragGesture(minimumDistance: 20, coordinateSpace: .local)
                    .updating($drag) { value, state, _ in
                        if isOpen || value.startLocation.x < Self.edge { state = value.translation.width }
                    }
                    .onEnded { value in
                        if !isOpen, value.startLocation.x < Self.edge, value.predictedEndTranslation.width > width / 3 {
                            isOpen = true
                        } else if isOpen, value.predictedEndTranslation.width < -width / 3 {
                            isOpen = false
                        }
                    }
            )
            .animation(reduceMotion ? nil : .spring(duration: 0.3), value: isOpen)
            .task { await model.load() }
    }
}

/// The list: what is about to close, what is new and what already passed.
struct NoticesPanel: View {
    let model: NoticesModel
    var onClose: () -> Void
    @State private var query = ""
    @State private var open: Notice?
    @State private var onlyReminders = false
    /// The notice whose mark was just changed, and what it was, to take it back.
    @State private var undo: Marked?

    private struct Marked: Equatable {
        let id: String
        let wasRead: Bool
    }

    static let emptyMessage = "Aquí verás los avisos de la universidad cuando los haya."
    static let noMatch = "Nada con ese nombre."

    var body: some View {
        let now = AppClock.now()
        let reminding = model.notices.filter { model.reminderDays($0.id, at: now) != nil }.map(\.id)
        let sections = visible(model.sections(at: now, query: query), reminding: reminding)
        VStack(alignment: .leading, spacing: 0) {
            Text("Avisos").font(KFont.text(.largeTitle, weight: .bold)).foregroundStyle(KColor.text)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            // A list, for the system's own swipe on a row.
            List {
                if sections.isEmpty {
                    Text(model.notices.isEmpty ? Self.emptyMessage : Self.noMatch)
                        .font(KType.body).foregroundStyle(KColor.textSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .noticeRow()
                }
                section("Vence pronto", sections.dueSoon, now: now)
                section("Recientes", sections.recent, now: now)
                section("Ya pasaron", sections.past, now: now)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .scrollDismissesKeyboard(.interactively)
            .overlay(alignment: .bottom) { toast }
            dock(reminding: reminding)
        }
        .background(KColor.surface)
        .sheet(item: $open) { notice in NoticeSheet(notice: notice, model: model) }
        .task(id: undo) {
            guard undo != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { undo = nil }
        }
    }

    private func mark(_ id: String) {
        let wasRead = model.read.contains(id)
        model.setRead(id, !wasRead)
        undo = Marked(id: id, wasRead: wasRead)
    }

    @ViewBuilder private var toast: some View {
        if let undo {
            HStack {
                Text(undo.wasRead ? "Marcado como no leído" : "Marcado como leído").font(KType.fieldLabel)
                Spacer()
                Button("Deshacer") {
                    model.setRead(undo.id, undo.wasRead)
                    self.undo = nil
                }
                .font(KFont.text(.subheadline, weight: .bold))
                .frame(minHeight: KMetrics.buttonHeight)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 16)
            .background(KColor.selectedFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(12)
        }
    }

    /// Search and the reminders' filter, at the foot, where the thumb is.
    private func dock(reminding: [String]) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(KColor.textSoft).accessibilityHidden(true)
                TextField("Buscar avisos", text: $query)
                    .font(KType.body)
                    .submitLabel(.search)
                    .accessibilityLabel("Buscar avisos")
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(KColor.background, in: Capsule())
            if !reminding.isEmpty {
                Button { onlyReminders.toggle() } label: {
                    Image(systemName: onlyReminders ? "alarm.fill" : "alarm")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(onlyReminders ? Color.white : KColor.brandText)
                        .frame(width: 52, height: 52)
                        .background(onlyReminders ? KColor.selectedFill : KColor.background, in: Circle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Con recordatorio · \(reminding.count)")
                .accessibilityAddTraits(onlyReminders ? .isSelected : [])
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    /// With the filter on, only what has a reminder to ring; what passed has none.
    private func visible(_ all: NoticeSections, reminding: [String]) -> NoticeSections {
        guard onlyReminders, !reminding.isEmpty else { return all }
        return NoticeSections(
            dueSoon: all.dueSoon.filter { reminding.contains($0.id) },
            recent: all.recent.filter { reminding.contains($0.id) }
        )
    }

    @ViewBuilder private func section(_ title: String, _ notices: [Notice], now: Date) -> some View {
        if !notices.isEmpty {
            Text(title).font(KFont.text(.subheadline, weight: .bold)).foregroundStyle(KColor.textSoft)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
                .noticeRow()
            ForEach(notices) { notice in
                let isRead = model.read.contains(notice.id)
                let isPast = (model.daysLeft(notice, at: now) ?? 0) < 0
                NoticeRow(notice: notice, model: model, now: now, onOpen: { open = notice }, onMark: { mark(notice.id) })
                    .noticeRow()
                    // From the left edge, as the system's mail: the other way closes the panel.
                    .swipeActions(edge: .leading) {
                        if !isPast {
                            Button { mark(notice.id) } label: {
                                Label(isRead ? "No leído" : "Leído", systemImage: isRead ? "eye.slash" : "eye")
                            }
                            .tint(KColor.selectedFill)
                        }
                    }
            }
        }
    }
}

private extension View {
    /// A row of the panel's list with nothing of the list's own look.
    func noticeRow() -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
    }
}

/// The words of a notice's date.
enum NoticeText {
    @MainActor static func when(_ notice: Notice, model: NoticesModel, now: Date) -> String {
        let text = EventText(calendar: model.calendar)
        if let deadline = notice.deadline {
            let date = "\(text.weekday(deadline).prefix(3).lowercased()) \(text.day(deadline)) \(text.month(deadline).lowercased())"
            return (model.daysLeft(notice, at: now) ?? 0) < 0 ? "Venció el \(date)" : "Hasta el \(date)"
        }
        return "Publicado el \(text.day(notice.published)) \(text.month(notice.published).lowercased())"
    }

    static func inDays(_ days: Int) -> String {
        switch days {
        case 1: "Mañana"
        case 7: "En una semana"
        default: "En \(days) días"
        }
    }

    static func left(_ days: Int) -> String {
        switch days {
        case 0: "Vence hoy"
        case 1: "Queda 1 día"
        default: "Quedan \(days) días"
        }
    }
}

/// A notice as the system shows a notification: who and when on top, then what it says. The only thing that looks like
/// a button is one.
private struct NoticeRow: View {
    let notice: Notice
    let model: NoticesModel
    let now: Date
    var onOpen: () -> Void
    var onMark: () -> Void

    private var days: Int? { model.daysLeft(notice, at: now) }
    private var isPast: Bool { (days ?? 0) < 0 }
    private var isRead: Bool { model.read.contains(notice.id) }
    private var unread: Bool { !isRead && !isPast }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if unread {
                            Circle().fill(KColor.actionFill).frame(width: 8, height: 8).accessibilityLabel("Sin leer")
                        }
                        Text(notice.publisher)
                        Spacer(minLength: 8)
                        if isPast || notice.deadline == nil { Text(NoticeText.when(notice, model: model, now: now)) }
                    }
                    .font(KType.meta).foregroundStyle(KColor.textSoft)
                    Text(notice.title).font(KFont.text(.subheadline, weight: unread ? .bold : .medium))
                        .foregroundStyle(isPast ? KColor.textSoft : KColor.text)
                        .lineLimit(isPast ? 1 : 3)
                    if !isPast {
                        Text(notice.text).font(KType.meta).foregroundStyle(KColor.textSoft).lineLimit(2)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            if !isPast {
                HStack(spacing: 8) {
                    if let days {
                        Text(days <= NoticesModel.soonDays ? NoticeText.left(days) : NoticeText.when(notice, model: model, now: now))
                            .font(KFont.text(.footnote, weight: .bold))
                            .foregroundStyle(days <= NoticesModel.soonDays ? KColor.action : KColor.textSoft)
                    }
                    Spacer(minLength: 0)
                    ReadButton(isRead: isRead, title: notice.title, action: onMark)
                }
            }
        }
        .padding(14)
        .kCard()
    }
}

/// A notice's detail, as tall as what it says: its title, its date, what to do and who published it.
struct NoticeSheet: View {
    let notice: Notice
    let model: NoticesModel
    @State private var height: CGFloat = 360
    @State private var refused = false
    /// The days on the wheel.
    @State private var wanted = 1
    @Environment(\.openURL) private var openURL

    private var isRead: Bool { model.read.contains(notice.id) }

    var body: some View {
        let now = AppClock.now()
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(notice.title).font(KFont.text(.title, weight: .bold)).foregroundStyle(KColor.text)
                    .accessibilityAddTraits(.isHeader)
                if let days = model.daysLeft(notice, at: now) {
                    VStack(alignment: .leading, spacing: 2) {
                        if days >= 0 {
                            Text(NoticeText.left(days)).font(KType.subject).foregroundStyle(KColor.action)
                        }
                        Text(NoticeText.when(notice, model: model, now: now)).font(KType.body).foregroundStyle(KColor.textSoft)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kCard()
                    .accessibilityElement(children: .combine)
                }
                Text(notice.text).font(KType.body).foregroundStyle(KColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                Label("Publica: \(notice.publisher)", systemImage: "person.crop.circle")
                    .font(KType.meta).foregroundStyle(KColor.textSoft)
                reminder(now: now)
                HStack(spacing: 10) {
                    if let link = notice.link {
                        SecondaryButton(title: "Abrir enlace", systemImage: "arrow.up.right") { openURL(link) }
                    } else {
                        Spacer(minLength: 0)
                    }
                    ReadButton(isRead: isRead, title: notice.title) { model.setRead(notice.id, !isRead) }
                }
            }
            .padding(20)
            .padding(.top, 8)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { height = $0 })
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }

    /// When to be told, from tomorrow to a week away, on the system's wheel.
    @ViewBuilder private func reminder(now: Date) -> some View {
        let options = model.remindOptions(notice, at: now)
        if !options.isEmpty {
            let chosen = model.reminderDays(notice.id, at: now)
            VStack(alignment: .leading, spacing: 8) {
                Text("Recordármelo").font(KType.rowTitle).foregroundStyle(KColor.text)
                Picker("Cuándo avisarte", selection: $wanted) {
                    ForEach(options, id: \.self) { days in Text(NoticeText.inDays(days)).tag(days) }
                }
                .pickerStyle(.wheel)
                .frame(height: 120)
                .clipped()
                let days = min(wanted, options.last ?? 1)
                PrimaryButton(
                    title: chosen == days ? "Quitar recordatorio" : "Recordarme \(NoticeText.inDays(days).lowercased())",
                    systemImage: chosen == days ? "alarm.fill" : "alarm", height: 50, radius: 25
                ) {
                    if chosen == days {
                        model.removeReminder(notice.id)
                    } else {
                        Task { refused = !(await model.remind(notice, inDays: days, at: now)) }
                    }
                }
                if refused {
                    Text("Activa las notificaciones de KApp en Ajustes.").font(KType.meta).foregroundStyle(KColor.textSoft)
                } else if let chosen {
                    Text("Te aviso \(NoticeText.inDays(chosen).lowercased()) a las 9:00.").font(KType.meta).foregroundStyle(KColor.textSoft)
                }
            }
            .onAppear { wanted = chosen ?? 1 }
        }
    }
}

/// The eye that marks a notice as read, or back: with the panel's swipe, the only things that do.
private struct ReadButton: View {
    let isRead: Bool
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(isRead ? "No leído" : "Marcar leído", systemImage: isRead ? "eye.slash" : "eye")
                .font(KType.fieldLabel)
                .foregroundStyle(KColor.brandText)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 38)
                .background(KColor.brandText.opacity(0.1), in: Capsule())
                .frame(minHeight: KMetrics.buttonHeight)
                .contentShape(Rectangle())
        }
        // Not the list's own style: there a tap on the row would press it.
        .buttonStyle(PressStyle())
        .accessibilityLabel(isRead ? "Marcar como no leído" : "Marcar como leído")
        .accessibilityHint(title)
    }
}

/// The notices button of Inicio's top, with how many were not marked as read.
struct NoticesButton: View {
    let unread: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "megaphone")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(KColor.text)
                .frame(width: 48, height: 48)
                .background(KColor.surface, in: Circle())
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                .overlay(alignment: .topTrailing) { NoticesCount(unread: unread) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Avisos")
        .accessibilityValue(unread == 0 ? "" : "\(unread) sin leer")
    }
}

/// The tab on the left edge that opens the notices from a screen without the button: Horario, Mapa. It shows less than
/// the screens leave free by their edge, so it covers nothing, and a finger finds it in 44 points.
struct NoticesEdge: View {
    let unread: Int
    let action: () -> Void

    static let width: CGFloat = 12

    var body: some View {
        Button(action: action) {
            Text(unread > 0 ? "\(unread)" : "")
                .font(KFont.fixed(9, weight: .bold))
                .foregroundStyle(KColor.onAction)
                .frame(width: Self.width, height: 56)
                .background(KColor.actionFill, in: UnevenRoundedRectangle(bottomTrailingRadius: 8, topTrailingRadius: 8, style: .continuous))
                .frame(width: 44, height: 64, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Avisos")
        .accessibilityValue(unread == 0 ? "" : "\(unread) sin leer")
    }
}

private struct NoticesCount: View {
    let unread: Int

    var body: some View {
        if unread > 0 {
            Text("\(unread)")
                .font(KFont.fixed(11, weight: .bold))
                .foregroundStyle(KColor.onAction)
                .padding(.horizontal, 5)
                .frame(minWidth: 18, minHeight: 18)
                .background(KColor.actionFill, in: Capsule())
                .accessibilityHidden(true)
        }
    }
}
