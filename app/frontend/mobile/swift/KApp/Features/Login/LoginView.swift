import AuthenticationServices
import SwiftUI

/// The sign-in: one button, because the address and the password are typed into Microsoft's page.
///
/// Laid out after `docs/design/mobile/Main.dc.html`: the purple band with the crest, and the white
/// sheet over it with the tricolour edge.
struct LoginView: View {
    @Bindable var app: AppModel
    let model: LoginViewModel
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var visitorForm: VisitorPassModel?

    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top
            let sheetTop = top + 290

            ScrollView {
                ZStack(alignment: .top) {
                    KColor.brand.frame(height: sheetTop + 32)

                    brandMark
                        .padding(.top, top + 34)

                    sheet
                        .frame(minHeight: proxy.size.height + top - sheetTop, alignment: .top)
                        .padding(.top, sheetTop)
                }
            }
            .ignoresSafeArea(edges: .top)
            .background(KColor.surface)
        }
        .sheet(item: $visitorForm) { form in
            VisitorPassView(model: form) { visitorForm = nil }
        }
    }

    private var brandMark: some View {
        VStack(spacing: 16) {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(KColor.crestTile)
                .frame(width: 84, height: 84)
                .overlay(
                    Image("KonradLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 60, height: 60)
                )
                .shadow(color: .black.opacity(0.18), radius: 12, x: 0, y: 8)
                .accessibilityLabel("Escudo de la Fundación Universitaria Konrad Lorenz")

            VStack(spacing: 4) {
                Text("KApp")
                    .font(KFont.fixed(34, weight: .bold))
                    .foregroundStyle(.white)
                Text("Fundación Universitaria Konrad Lorenz")
                    .font(KType.body)
                    .foregroundStyle(KColor.onBrandSoft)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var sheet: some View {
        VStack(spacing: 0) {
            KTricolorEdge()

            VStack(alignment: .leading, spacing: 20) {
                if let notice = app.signedOutNotice {
                    InlineMessage(kind: .info, text: notice, onDismiss: app.clearSignedOutNotice)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Ingresa con tu cuenta institucional")
                        .font(KType.section)
                        .foregroundStyle(KColor.text)
                    Text("La misma cuenta de Microsoft de tu correo @konradlorenz.edu.co. La contraseña se escribe en la página de Microsoft, nunca en KApp.")
                        .font(KType.body)
                        .foregroundStyle(KColor.textSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let error = model.error {
                    InlineMessage(kind: .error, text: error.message)
                }

                PrimaryButton(
                    title: model.signingIn ? "Ingresando…" : "Ingresar con Microsoft",
                    isLoading: model.signingIn,
                    height: KMetrics.fieldHeight
                ) {
                    Task { await model.signIn(authenticate: authenticate) }
                }
                .disabled(model.signingIn)

                if app.offersVisitorPass {
                    // Two steps, as on Android: the question, then the way in.
                    VStack(spacing: 0) {
                        Text(LoginText.visitorQuestion)
                            .font(KType.body)
                            .foregroundStyle(KColor.textSoft)
                        Button { visitorForm = app.visitorPassModel() } label: {
                            Text(LoginText.visitorAction).font(KFont.text(.subheadline, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .tint(KColor.action)
                        .disabled(model.signingIn)
                    }
                    .multilineTextAlignment(.center)
                }

                if model.offersMockProfiles {
                    mockProfilePicker
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 32)

            Spacer(minLength: 32)

            Text("© 2026 Fundación Universitaria Konrad Lorenz")
                .font(KFont.fixed(11))
                .foregroundStyle(KColor.placeholder)
                .padding(.bottom, 24)
        }
        .background(KColor.surface)
    }

    /// Microsoft's page in a private browser session, so no other account's cookies are offered.
    private func authenticate(_ url: URL, _ callbackScheme: String) async throws -> URL {
        do {
            return try await webAuthenticationSession.authenticate(
                using: url,
                callbackURLScheme: callbackScheme,
                preferredBrowserSession: .ephemeral
            )
        } catch ASWebAuthenticationSessionError.canceledLogin {
            throw MicrosoftSignInError.cancelled
        }
    }

    private var pickerTitle: String {
        app.environment.isDemo ? "Perfil de ejemplo" : "Perfil de prueba en los mocks"
    }

    /// Which example the mocks answer `GET /api/users/me` with, and so which tabs open.
    private var mockProfilePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(pickerTitle)
                .font(KType.fieldLabel)
                .foregroundStyle(KColor.textSoft)
            Picker(pickerTitle, selection: $app.mockProfile) {
                ForEach(MockProfile.allCases) { profile in
                    Text(profile.label).tag(profile)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}

/// The visitor's way in on the login, the same words as Android.
enum LoginText {
    static let visitorQuestion = "¿Vienes de visita?"
    static let visitorAction = "Tengo un código de visitante"
}
