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
            .accessibilityHidden(isOpen)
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
    @State private var searching = false
    @State private var query = ""
    @State private var open: Notice?
    @State private var onlyReminders = false
    @FocusState private var typing: Bool

    static let emptyMessage = "Aquí verás los avisos de la universidad cuando los haya."
    static let noMatch = "Nada con ese nombre."

    var body: some View {
        let now = AppClock.now()
        let reminding = model.notices.filter { model.reminderDays($0.id, at: now) != nil }.map(\.id)
        let sections = visible(model.sections(at: now, query: query), reminding: reminding)
        VStack(alignment: .leading, spacing: 12) {
            header
            if !reminding.isEmpty {
                Button { onlyReminders.toggle() } label: { ReminderChip(title: "Con recordatorio · \(reminding.count)", on: onlyReminders) }
                    .buttonStyle(PressStyle())
                    .padding(.horizontal, 16)
                    .accessibilityAddTraits(onlyReminders ? .isSelected : [])
            }
            if searching {
                TextField("Buscar, también los que ya pasaron", text: $query)
                    .font(KType.body)
                    .focused($typing)
                    .submitLabel(.search)
                    .padding(.horizontal, 16)
                    .frame(minHeight: KMetrics.buttonHeight)
                    .background(KColor.background, in: Capsule())
                    .padding(.horizontal, 16)
                    .accessibilityLabel("Buscar avisos")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if sections.isEmpty {
                        Text(model.notices.isEmpty ? Self.emptyMessage : Self.noMatch)
                            .font(KType.body).foregroundStyle(KColor.textSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    section("Vence pronto", sections.dueSoon, now: now, tint: KColor.action)
                    section("Recientes", sections.recent, now: now, tint: KColor.brandText)
                    section("Ya pasaron", sections.past, now: now, tint: KColor.textSoft)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(KColor.surface)
        .sheet(item: $open) { notice in NoticeSheet(notice: notice, model: model) }
    }

    /// With the filter on, only what has a reminder to ring; what passed has none.
    private func visible(_ all: NoticeSections, reminding: [String]) -> NoticeSections {
        guard onlyReminders, !reminding.isEmpty else { return all }
        return NoticeSections(
            dueSoon: all.dueSoon.filter { reminding.contains($0.id) },
            recent: all.recent.filter { reminding.contains($0.id) }
        )
    }

    private var header: some View {
        HStack {
            Text("Avisos").font(KFont.text(.largeTitle, weight: .bold)).foregroundStyle(KColor.text)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                searching.toggle()
                if searching { typing = true } else { query = "" }
            } label: {
                Image(systemName: searching ? "xmark" : "magnifyingglass")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(KColor.onAction)
                    .frame(width: 52, height: 52)
                    .background(KColor.selectedFill, in: Circle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(searching ? "Cerrar la búsqueda" : "Buscar avisos")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    @ViewBuilder private func section(_ title: String, _ notices: [Notice], now: Date, tint: Color) -> some View {
        if !notices.isEmpty {
            Text("\(title) · \(notices.count)").font(KFont.text(.subheadline, weight: .bold)).foregroundStyle(tint)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            ForEach(notices) { notice in
                NoticeRow(
                    notice: notice, model: model, now: now, tint: tint,
                    onOpen: { open = notice }
                )
            }
        }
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

private struct NoticeRow: View {
    let notice: Notice
    let model: NoticesModel
    let now: Date
    let tint: Color
    var onOpen: () -> Void

    private var days: Int? { model.daysLeft(notice, at: now) }
    private var isPast: Bool { (days ?? 0) < 0 }
    private var unread: Bool { !model.read.contains(notice.id) && !isPast }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 4) {
                Button(action: onOpen) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: notice.symbol)
                            .font(.system(size: isPast ? 13 : 16, weight: .semibold))
                            .foregroundStyle(tint)
                            .frame(width: isPast ? 28 : 36, height: isPast ? 28 : 36)
                            .background(tint.opacity(0.14), in: Circle())
                            .accessibilityHidden(true)
                        words
                        if let days, days >= 0, days <= NoticesModel.soonDays { countdown(days) }
                    }
                    .multilineTextAlignment(.leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                if unread { ReadMark(isRead: false, title: notice.title) { model.setRead(notice.id, true) } }
            }
        }
        .padding(isPast ? 8 : 12)
        .kCard()
        .opacity(isPast ? 0.75 : 1)
    }

    /// What already passed takes one title and its date.
    private var words: some View {
        VStack(alignment: .leading, spacing: isPast ? 0 : 4) {
            if !isPast {
                HStack(spacing: 6) {
                    if unread {
                        Circle().fill(KColor.actionFill).frame(width: 9, height: 9).accessibilityLabel("Sin leer")
                    }
                    Text(notice.category).font(KType.eyebrow).foregroundStyle(tint)
                }
            }
            Text(notice.title).font(KFont.text(.subheadline, weight: unread ? .bold : .medium)).foregroundStyle(KColor.text)
                .lineLimit(isPast ? 1 : 3)
            if !isPast {
                Text(notice.text).font(KType.meta).foregroundStyle(KColor.textSoft).lineLimit(2)
            }
            Text(NoticeText.when(notice, model: model, now: now)).font(KType.meta).foregroundStyle(KColor.textSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The days that are left, large.
    private func countdown(_ days: Int) -> some View {
        VStack(spacing: 0) {
            Text(days == 0 ? "Hoy" : "\(days)").font(KFont.text(.title, weight: .bold))
            if days > 0 { Text(days == 1 ? "día" : "días").font(KType.eyebrow) }
        }
        .foregroundStyle(KColor.action)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NoticeText.left(days))
    }
}

/// A notice's detail, as tall as what it says: its title, its date, what to do and who published it.
struct NoticeSheet: View {
    let notice: Notice
    let model: NoticesModel
    @State private var height: CGFloat = 360
    @State private var refused = false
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
                    ReadMark(isRead: isRead, title: notice.title) { model.setRead(notice.id, !isRead) }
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

    /// When to be told, from tomorrow to a week away. Touching the chosen one removes it.
    @ViewBuilder private func reminder(now: Date) -> some View {
        let options = model.remindOptions(notice, at: now)
        if !options.isEmpty {
            let chosen = model.reminderDays(notice.id, at: now)
            VStack(alignment: .leading, spacing: 8) {
                Text("Recordármelo").font(KType.rowTitle).foregroundStyle(KColor.text)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(options, id: \.self) { days in
                            Button {
                                if chosen == days {
                                    model.removeReminder(notice.id)
                                } else {
                                    Task { refused = !(await model.remind(notice, inDays: days, at: now)) }
                                }
                            } label: { ReminderChip(title: NoticeText.inDays(days), on: chosen == days) }
                            .buttonStyle(PressStyle())
                            .accessibilityAddTraits(chosen == days ? .isSelected : [])
                        }
                    }
                }
                if refused {
                    Text("Activa las notificaciones de KApp en Ajustes.").font(KType.meta).foregroundStyle(KColor.textSoft)
                } else if chosen != nil {
                    Text("Te aviso a las 9:00. Toca otra vez para quitarlo.").font(KType.meta).foregroundStyle(KColor.textSoft)
                }
            }
        }
    }
}

private struct ReminderChip: View {
    let title: String
    let on: Bool

    var body: some View {
        Text(title)
            .font(KType.fieldLabel)
            .foregroundStyle(on ? Color.white : KColor.brandText)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(on ? KColor.selectedFill : Color.clear, in: Capsule())
            .overlay(Capsule().stroke(KColor.brandText.opacity(on ? 0 : 0.6), lineWidth: 1.5))
            .frame(minHeight: KMetrics.buttonHeight)
            .contentShape(Rectangle())
    }
}

/// The check that marks a notice as read: the only thing that does.
private struct ReadMark: View {
    let isRead: Bool
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isRead ? "checkmark.circle.fill" : "checkmark.circle")
                .font(.system(size: 28))
                .foregroundStyle(isRead ? KColor.passed : KColor.action)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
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
