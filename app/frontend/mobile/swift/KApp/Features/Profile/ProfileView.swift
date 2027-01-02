import SwiftUI

/// Perfil: who is signed in, with which profile role, and the way out.
///
/// From `GET /api/users/me`, user 1.2.0: no identity document, phone or student code. A student
/// also sees the programme, pensum and level SINU has for them.
struct ProfileView: View {
    let workspace: Workspace
    let onSignOut: () -> Void

    @State private var confirmingSignOut = false
    /// The header shrinks once the screen is read further down.
    @State private var headerCollapsed = false
    @Environment(\.barScroll) private var barScroll
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editingPhoto = false

    /// Where what the card says comes from, and where a mistake is fixed: the same as Android's.
    static func whereFrom(hasAcademic: Bool) -> String {
        hasAcademic
            ? "Tu nombre y tu correo vienen de tu cuenta de Microsoft, y tus datos académicos de SINU. Si algo no está bien, se corrige allá."
            : "Tu nombre y tu correo vienen de tu cuenta de Microsoft. Si algo no está bien, se corrige allá."
    }

    private var loadedProfile: UserProfile? {
        if case .loaded(let profile) = workspace.profile { profile } else { nil }
    }

    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top
            // With very large letter the whole person would leave no room under it: then it scrolls with the rest.
            let pinned = !typeSize.isAccessibilitySize
            VStack(spacing: 0) {
                if pinned { header(top, collapsed: $headerCollapsed) }
                ScrollView {
                    VStack(spacing: 0) {
                        if !pinned { header(top, collapsed: .constant(false)) }
                        VStack(alignment: .leading, spacing: 0) {
                            content
                        }
                        .padding(.horizontal, KMetrics.screenPadding)
                        .padding(.top, 16)
                        .padding(.bottom, KMetrics.barContentPadding)
                    }
                    .background { ScrollWatcher { scrolled($0) } }
                }
                .refreshable { await workspace.reloadProfile() }
            }
            .frame(width: proxy.size.width, height: proxy.size.height + top, alignment: .top)
            .ignoresSafeArea(edges: .top)
        }
        .background(KColor.background)
        // The semáforo's summary says whether the mortarboard was earned; a student alone has one.
        .task { if workspace.destinations.contains(.semaphore) { await workspace.semester.load() } }
        .sheet(isPresented: $editingPhoto, onDismiss: { workspace.photo?.closed() }) {
            if let photo = workspace.photo, case .loaded(let profile) = workspace.profile {
                ProfilePhotoSheet(
                    model: photo, initials: Greeting(profile).initials, role: workspace.session.profileRole,
                    program: profile.academic?.programName, finished: hasFinished
                ) { editingPhoto = false }
            }
        }
    }

    private func header(_ topInset: CGFloat, collapsed: Binding<Bool>) -> some View {
        ProfileHeader(
            topInset: topInset, profile: loadedProfile, role: workspace.session.profileRole,
            photo: workspace.photo, finished: hasFinished, collapsed: collapsed
        ) { editingPhoto = true }
    }

    /// Every course of the plan passed, as the semáforo's summary says; false while it was not read.
    private var hasFinished: Bool { workspace.semester.figures?.finished == true }

    /// The header shrinks as soon as the person reads further down, and opens again when they pull from the top.
    private func scrolled(_ scroll: BarScroll) {
        barScroll(scroll)
        guard scroll.interacting else { return }
        if scroll.offset > 24 {
            headerCollapsed = true
        } else if scroll.offset < -24 {
            headerCollapsed = false
        }
    }

    @ViewBuilder private var content: some View {
        switch workspace.profile {
        case .loaded(let profile):
            if let readAt = workspace.profileSavedAt {
                StaleBanner(readAt: readAt, today: AppClock.now(), calendar: workspace.home.calendar)
                    .padding(.bottom, 12)
            }
            if profile.academic != nil || workspace.session.profileRole == .unassigned {
                ProfileCard(profile: profile, role: workspace.session.profileRole)
                    .risesIn()
            }
            WhereFrom(text: Self.whereFrom(hasAcademic: profile.academic != nil), hasAcademic: profile.academic != nil)
                .padding(.top, 4)
        case .failed(let error):
            FailureCard(error: error) {
                Task { await workspace.reloadProfile() }
            }
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
                .task { await workspace.reloadProfile() }
        case .none:
            EmptyView()
        }

        AppearanceCard()
            .padding(.top, 16)
            .risesIn(1)

        VStack(spacing: 0) {
            // With three screens or fewer there is nothing to take out, but the order can still change.
            if workspace.destinations.count > 1 {
                ActionRow(title: "Personalizar la barra", systemImage: "slider.horizontal.3", leads: true) {
                    workspace.editingBar = true
                }
                Divider().padding(.leading, 60)
            }
            ActionRow(title: "Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right", tint: KColor.error) {
                confirmingSignOut = true
            }
            .signOutConfirmation(isPresented: $confirmingSignOut, onSignOut: onSignOut)
        }
        .kCard(elevated: true)
        .padding(.top, 16)
        .risesIn(2)
    }
}

extension View {
    /// The one question asked before signing out, wherever "Cerrar sesión" is offered.
    func signOutConfirmation(isPresented: Binding<Bool>, onSignOut: @escaping () -> Void) -> some View {
        confirmationDialog("¿Cerrar sesión?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Cerrar sesión", role: .destructive, action: onSignOut)
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Tendrás que volver a ingresar con tu cuenta de Microsoft.")
        }
    }
}

/// Where the card's data comes from, short; the whole sentence opens under it for who wants it.
private struct WhereFrom: View {
    let text: String
    let hasAcademic: Bool
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy) { open.toggle() }
            } label: {
                Label(hasAcademic ? "Microsoft · SINU" : "Microsoft", systemImage: "info.circle")
                    .font(KType.meta)
                    .foregroundStyle(KColor.textSoft)
                    .frame(maxWidth: .infinity, minHeight: KMetrics.buttonHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("De dónde vienen tus datos")
            .accessibilityValue(open ? "Abierto" : "Cerrado")
            if open {
                Text(text)
                    .font(KType.meta)
                    .foregroundStyle(KColor.textSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 4)
                    .transition(.opacity)
            }
        }
    }
}

/// One thing Perfil does, as a row of a list: its icon on a tile, its name and, when it opens something, a chevron.
private struct ActionRow: View {
    let title: String
    let systemImage: String
    var tint: Color = KColor.brandText
    var leads = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 32, height: 32)
                    .background(tint.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
                Text(title)
                    .font(KType.rowTitle)
                    .foregroundStyle(KColor.text)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if leads {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(KColor.iconIdle)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, KMetrics.cardPadding)
            .padding(.vertical, 8)
            .frame(minHeight: KMetrics.rowHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}

/// How the app looks on this phone: three tiles, each drawn with what it means.
private struct AppearanceCard: View {
    @AppStorage(Appearance.key) private var appearance = Appearance.system
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var fill

    var body: some View {
        VStack(spacing: 0) {
            // One under another when the letter is very large.
            let tiles = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            tiles {
                ForEach(Appearance.allCases) { tile($0) }
            }
        }
        .padding(KMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(elevated: true)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Apariencia")
        .animation(reduceMotion ? nil : .snappy, value: appearance)
        .sensoryFeedback(.selection, trigger: appearance)
    }

    private func tile(_ option: Appearance) -> some View {
        let selected = option == appearance
        return Button { appearance = option } label: {
            VStack(spacing: 6) {
                Image(systemName: option.symbol)
                    .font(.system(size: 20, weight: .medium))
                    .frame(height: 24)
                Text(option.title).font(KType.label)
            }
            .foregroundStyle(selected ? Color.white : KColor.text)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background {
                let shape = RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous)
                shape.fill(KColor.background)
                if selected { shape.fill(KColor.selectedFill).matchedGeometryEffect(id: "appearance", in: fill) }
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// Perfil's own band: the person, large. Their avatar jumps and turns when touched; the pencil on it changes
/// the photo.
private struct ProfileHeader: View {
    let topInset: CGFloat
    /// Nil until it is read: the band then has only its name.
    let profile: UserProfile?
    let role: ProfileRole?
    /// Nil for a visitor and where the build has no store: no photo, and no way to add one.
    let photo: ProfilePhotoModel?
    let finished: Bool
    @Binding var collapsed: Bool
    let onEditPhoto: () -> Void

    @State private var tosses = 0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let face: CGFloat = 88

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                BandCrest()
                if collapsed, let profile {
                    face(profile, photo: photo?.image, size: 36)
                        .accessibilityHidden(true)
                }
                // Shrunk, the person's name takes the screen's.
                Text(collapsed ? profile?.fullName ?? "Perfil" : "Perfil")
                    .font(collapsed ? KType.subject : KType.bandTitle)
                    .tracking(-0.4)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityAction { collapsed = false }
            }
            .frame(maxWidth: .infinity, minHeight: KMetrics.buttonHeight, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { collapsed = false }
            if let profile, !collapsed {
                // The face beside the name; above it when the letter is large.
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
                layout {
                    avatar(profile)
                    identity(profile)
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, KMetrics.screenPadding)
        .padding(.top, topInset + 4)
        .padding(.bottom, collapsed ? 8 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(KColor.brand)
        .clipped()
        .animation(reduceMotion ? nil : .snappy, value: collapsed)
    }

    /// The same picture Inicio has: the photo or, without one, the figure of the role and programme.
    private func face(_ profile: UserProfile, photo: CGImage?, size: CGFloat) -> some View {
        ProfileAvatar(
            photo: photo, initials: Greeting(profile).initials, size: size, onBand: true,
            role: role, program: profile.academic?.programName, finished: finished
        )
    }

    @ViewBuilder private func avatar(_ profile: UserProfile) -> some View {
        if let photo {
            Button {
                if !reduceMotion { tosses += 1 }
            } label: {
                self.face(profile, photo: photo.image, size: Self.face)
                    .keyframeAnimator(initialValue: Toss(), trigger: tosses) { face, toss in
                        face.rotationEffect(.degrees(toss.turn)).offset(y: toss.height)
                    } keyframes: { _ in
                        KeyframeTrack(\.height) {
                            SpringKeyframe(-18, duration: 0.3)
                            SpringKeyframe(0, duration: 0.5, spring: .bouncy)
                        }
                        KeyframeTrack(\.turn) {
                            CubicKeyframe(360, duration: 0.6)
                            // A full turn looks like none: back to zero without being seen.
                            MoveKeyframe(0)
                        }
                    }
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact, trigger: tosses)
            .accessibilityLabel("Tu avatar")
            .accessibilityHint("Lo hace saltar")
            // Off the ring, so that it covers none of the drawing.
            .overlay(alignment: .bottomLeading) {
                Button(action: onEditPhoto) {
                    Image(systemName: "pencil")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(KColor.onAction)
                        .frame(width: 28, height: 28).background(Circle().fill(KColor.actionFill))
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .offset(x: -19, y: 19)
                .accessibilityLabel(photo.hasPhoto ? "Cambiar tu foto" : "Agregar tu foto")
                .accessibilityIdentifier("profile-photo-button")
            }
        }
    }

    private func identity(_ profile: UserProfile) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(profile.fullName)
                .font(KType.subject)
                .foregroundStyle(.white)
            if let academic = profile.academic {
                Text(academic.programName)
                    .font(KType.meta)
                    .foregroundStyle(KColor.onBrandSoft)
            }
            Text(profile.email)
                .font(KType.meta)
                .foregroundStyle(KColor.onBrandSoft)
            // A student's programme already says they are one.
            if let role, profile.academic == nil {
                Text(role.label)
                    .font(KType.fieldLabel)
                    .foregroundStyle(role == .unassigned ? KColor.brand : .white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(role == .unassigned ? Color.white : Color.white.opacity(0.18))
                    .clipShape(Capsule())
                    .padding(.top, 2)
                    .accessibilityIdentifier("profile-role")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Where the avatar is in its jump.
private struct Toss {
    var height: CGFloat = 0
    var turn = 0.0
}

/// What is under the band: for a student, the semester and the pensum.
private struct ProfileCard: View {
    let profile: UserProfile
    let role: ProfileRole?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 10) {
            if let academic = profile.academic {
                let facts = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 8))
                facts {
                    Fact(value: "\(academic.currentLevel)", label: "Semestre", systemImage: "graduationcap")
                    Fact(value: academic.pensumCode, label: "Pensum", systemImage: "book.closed")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if role == .unassigned {
                Text(NoRoleCard.message)
                    .font(KType.meta)
                    .foregroundStyle(KColor.textSoft)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
            }
        }
        .padding(KMetrics.cardPadding)
        .frame(maxWidth: .infinity)
        .kCard(elevated: true)
    }
}

/// One academic fact: the figure large, what it is small under it.
private struct Fact: View {
    let value: String
    let label: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(KType.subject)
                .foregroundStyle(KColor.brandText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Label(label, systemImage: systemImage)
                .font(KType.label)
                .foregroundStyle(KColor.textSoft)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KColor.background)
        .clipShape(RoundedRectangle(cornerRadius: KMetrics.fieldRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
