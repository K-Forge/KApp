import SwiftUI

/// Perfil: who is signed in, with which profile role, and the way out.
///
/// From `GET /api/users/me`, user 1.2.0: no identity document, phone or student code. A student
/// also sees the programme, pensum and level SINU has for them.
struct ProfileView: View {
    let workspace: Workspace
    let onSignOut: () -> Void

    @State private var confirmingSignOut = false
    @State private var editingPhoto = false

    /// Where what the card says comes from, and where a mistake is fixed: the same as Android's.
    static func whereFrom(hasAcademic: Bool) -> String {
        hasAcademic
            ? "Tu nombre y tu correo vienen de tu cuenta de Microsoft, y tus datos académicos de SINU. Si algo no está bien, se corrige allá."
            : "Tu nombre y tu correo vienen de tu cuenta de Microsoft. Si algo no está bien, se corrige allá."
    }

    var body: some View {
        BandScreen(title: "Perfil", onRefresh: workspace.reloadProfile) {
            switch workspace.profile {
            case .loaded(let profile):
                if let readAt = workspace.profileSavedAt {
                    StaleBanner(readAt: readAt, today: AppClock.now(), calendar: workspace.home.calendar)
                        .padding(.bottom, 12)
                }
                ProfileCard(profile: profile, role: workspace.session.profileRole, photo: workspace.photo) { editingPhoto = true }
                    .risesIn()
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
            }
            .kCard(elevated: true)
            .padding(.top, 16)
            .risesIn(2)
        }
        .sheet(isPresented: $editingPhoto, onDismiss: { workspace.photo?.closed() }) {
            if let photo = workspace.photo, case .loaded(let profile) = workspace.profile {
                ProfilePhotoSheet(model: photo, initials: Greeting(profile).initials) { editingPhoto = false }
            }
        }
        .signOutConfirmation(isPresented: $confirmingSignOut, onSignOut: onSignOut)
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
                Label(hasAcademic ? "Datos de Microsoft y SINU" : "Datos de Microsoft", systemImage: "info.circle")
                    .font(KType.meta)
                    .foregroundStyle(KColor.textSoft)
                    .frame(maxWidth: .infinity, minHeight: KMetrics.buttonHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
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
        VStack(alignment: .leading, spacing: 10) {
            Text("Apariencia")
                .font(KType.rowTitle)
                .foregroundStyle(KColor.text)
                .accessibilityAddTraits(.isHeader)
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

private struct ProfileCard: View {
    let profile: UserProfile
    let role: ProfileRole?
    /// Nil for a visitor and where the build has no store: no photo, and no way to add one.
    let photo: ProfilePhotoModel?
    let onEditPhoto: () -> Void

    @ViewBuilder private var avatar: some View {
        if let photo {
            Button(action: onEditPhoto) {
                ProfileAvatar(photo: photo.image, initials: Greeting(profile).initials, size: 96)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pencil")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(KColor.onAction)
                            .frame(width: 26, height: 26).background(Circle().fill(KColor.actionFill))
                            .overlay(Circle().stroke(KColor.surface, lineWidth: 2))
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(photo.hasPhoto ? "Cambiar tu foto" : "Agregar tu foto")
            .accessibilityIdentifier("profile-photo-button")
        }
    }

    private var identity: some View {
        VStack(spacing: 4) {
            Text(profile.fullName)
                .font(KType.subject)
                .foregroundStyle(KColor.text)
            Text(profile.email)
                .font(KType.meta)
                .foregroundStyle(KColor.textSoft)
            if let role {
                Text(role.label)
                    .font(KType.fieldLabel)
                    .foregroundStyle(role == .unassigned ? KColor.error : KColor.brandText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((role == .unassigned ? KColor.error : KColor.brandText).opacity(0.10))
                    .clipShape(Capsule())
                    .padding(.top, 2)
            }
        }
        .multilineTextAlignment(.center)
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 10) {
            avatar
            identity
            if let academic = profile.academic {
                Text(academic.programName)
                    .font(KType.rowTitle)
                    .foregroundStyle(KColor.text)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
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
