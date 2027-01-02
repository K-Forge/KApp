import SwiftUI

/// The notices, behind the whole app: the screen slides to the right and shows them, from its left edge or from the
/// notices button. They are there on every tab.
struct NoticesDrawer<Content: View>: View {
    let model: NoticesModel
    @Binding var isOpen: Bool
    @ViewBuilder let content: () -> Content

    @GestureState private var drag: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How far from the left edge a finger can start to pull the panel out, so that no screen loses its own drags.
    private static var edge: CGFloat { 24 }

    var body: some View {
        GeometryReader { proxy in
            let width = min(340, proxy.size.width * 0.86)
            let shown = min(width, max(0, (isOpen ? width : 0) + drag))
            ZStack(alignment: .leading) {
                if shown > 0 {
                    NoticesPanel(model: model, onClose: { isOpen = false })
                        .frame(width: width)
                }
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
            }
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
        }
        .background(KColor.surface.ignoresSafeArea())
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
    @FocusState private var typing: Bool

    static let emptyMessage = "Aquí verás los avisos de la universidad cuando los haya."
    static let noMatch = "Nada con ese nombre."

    var body: some View {
        let now = AppClock.now()
        let sections = model.sections(at: now, query: query)
        VStack(alignment: .leading, spacing: 12) {
            header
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
                    .background(KColor.actionFill, in: Circle())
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

    private var unread: Bool { !model.read.contains(notice.id) && (model.daysLeft(notice, at: now) ?? 0) >= 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if unread {
                            Circle().fill(KColor.actionFill).frame(width: 9, height: 9).accessibilityLabel("Sin leer")
                        }
                        Text(notice.category).font(KType.eyebrow).foregroundStyle(tint)
                        Spacer(minLength: 0)
                        if let days = model.daysLeft(notice, at: now), days >= 0, days <= NoticesModel.soonDays {
                            Text(NoticeText.left(days))
                                .font(KType.eyebrow).foregroundStyle(KColor.onAction)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(KColor.actionFill, in: Capsule())
                        }
                    }
                    Text(notice.title).font(KFont.text(.subheadline, weight: unread ? .bold : .medium)).foregroundStyle(KColor.text)
                    Text(notice.text).font(KType.meta).foregroundStyle(KColor.textSoft).lineLimit(2)
                    Text(NoticeText.when(notice, model: model, now: now)).font(KType.meta).foregroundStyle(KColor.textSoft)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            if unread {
                Button("Marcar como leído") { model.setRead(notice.id, true) }
                    .font(KType.fieldLabel)
                    .foregroundStyle(KColor.action)
                    .frame(minHeight: KMetrics.buttonHeight)
                    .buttonStyle(.plain)
                    .accessibilityHint(notice.title)
            }
        }
        .padding(12)
        .kCard()
        .opacity((model.daysLeft(notice, at: now) ?? 0) < 0 ? 0.7 : 1)
    }
}

/// A notice's detail, as tall as what it says: its title, its date, what to do and who published it.
struct NoticeSheet: View {
    let notice: Notice
    let model: NoticesModel
    @State private var height: CGFloat = 360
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
                PrimaryButton(title: isRead ? "Leído · deshacer" : "Marcar como leído", systemImage: isRead ? "checkmark" : nil, height: 50, radius: 25) {
                    model.setRead(notice.id, !isRead)
                }
                if let link = notice.link {
                    SecondaryButton(title: "Abrir enlace", systemImage: "arrow.up.right") { openURL(link) }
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

/// The tab on the left edge that opens the notices from a screen without the button: Horario, Mapa.
struct NoticesEdge: View {
    let unread: Int
    /// How far past the tab a finger still finds it: short where the screen has buttons of its own by the edge.
    var reach: CGFloat = 20
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: "megaphone.fill").font(.system(size: 13))
                if unread > 0 { Text("\(unread)").font(KFont.fixed(12, weight: .bold)) }
            }
            .foregroundStyle(KColor.onAction)
            .frame(width: 24)
            .padding(.vertical, 12)
            .background(KColor.actionFill, in: UnevenRoundedRectangle(bottomTrailingRadius: 12, topTrailingRadius: 12, style: .continuous))
            // A finger needs more than the tab shows.
            .padding(.trailing, reach)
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
