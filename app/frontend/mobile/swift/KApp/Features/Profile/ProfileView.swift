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
                Text(Self.whereFrom(hasAcademic: profile.academic != nil))
                    .font(KType.meta)
                    .foregroundStyle(KColor.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .padding(.top, 12)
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

            // With three screens or fewer there is nothing to take out, but the order can still change.
            if workspace.destinations.count > 1 {
                SecondaryButton(title: "Personalizar la barra", systemImage: "slider.horizontal.3") {
                    workspace.editingBar = true
                }
                .padding(.top, 16)
            }

            SecondaryButton(title: "Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right") {
                confirmingSignOut = true
            }
            .padding(.top, 16)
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

/// How the app looks on this phone.
private struct AppearanceCard: View {
    @AppStorage(Appearance.key) private var appearance = Appearance.system

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Apariencia")
                .font(KType.rowTitle)
                .foregroundStyle(KColor.text)
                .accessibilityAddTraits(.isHeader)
            Picker("Apariencia", selection: $appearance) {
                ForEach(Appearance.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        .padding(KMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(elevated: true)
        .sensoryFeedback(.selection, trigger: appearance)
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
                ProfileAvatar(photo: photo.image, initials: Greeting(profile).initials, size: 72)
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
        VStack(alignment: .leading, spacing: 4) {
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
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // The face beside the name; above it when the letter is large.
        let header = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        VStack(alignment: .leading, spacing: 6) {
            header {
                avatar
                identity
            }
            if let academic = profile.academic {
                VStack(alignment: .leading, spacing: 2) {
                    Text(academic.programName)
                        .font(KType.rowTitle)
                        .foregroundStyle(KColor.text)
                    Text("Pensum \(academic.pensumCode) · Semestre \(academic.currentLevel)")
                        .font(KType.meta)
                        .foregroundStyle(KColor.textSoft)
                }
                .padding(.top, 10)
            }
            if role == .unassigned {
                Text(NoRoleCard.message)
                    .font(KType.meta)
                    .foregroundStyle(KColor.textSoft)
                    .padding(.top, 10)
            }
        }
        .padding(KMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard(elevated: true)
    }
}
