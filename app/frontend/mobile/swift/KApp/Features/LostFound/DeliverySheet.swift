import SwiftUI
import UIKit

/// The words of the delivery screen. No text here names the code or says more than the contract does.
enum DeliveryText {
    static func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }

    /// Spoken once per minute, never every second: a countdown read aloud each tick would make the screen unusable with VoiceOver.
    static func leftDescription(_ seconds: Int) -> String {
        let minutes = (seconds + 59) / 60
        return minutes <= 1 ? "Vence en un minuto o menos" : "Vence en \(minutes) minutos o menos"
    }

    /// Eight characters in two groups of four, so it reads and is typed at the desk without losing the place.
    static func grouped(_ code: String) -> String {
        guard code.count == 8 else { return code }
        return "\(code.prefix(4)) \(code.suffix(4))"
    }

    /// Read character by character, with pauses: "6, B, T, H…", not a word.
    static func spoken(_ code: String) -> String { code.map(String.init).joined(separator: ", ") }

    static func refusal(_ problem: LostFoundProblem) -> String {
        switch problem {
        case .offline: "Sin conexión. No pudimos pedir tu código. Puedes intentarlo otra vez."
        case .unavailable: "Objetos perdidos no está disponible por ahora. No pudimos pedir tu código."
        case .busy(let seconds): "El servicio está ocupado. Vuelve a intentarlo en \(LostFoundProblem.wait(seconds))."
        case .forbidden: "Tu cuenta no puede pedir este código. Si crees que es un error, escribe a TI."
        case .signedOut: "Tu sesión terminó. Vuelve a entrar para pedir tu código."
        case .notFound: "Este reclamo ya no está en tu lista."
        default: "No pudimos pedir tu código. Puedes intentarlo otra vez."
        }
    }
}

/// The delivery code of one confirmed claim. It exists on screen only after a `201`, counts down with the
/// time the server says is left, is hidden while the app is not in the foreground or the screen is being
/// recorded or mirrored, and is erased on leaving and on going to the background.
///
/// What iOS cannot prevent: a screenshot. There is no flag that blocks it (Android has `FLAG_SECURE`), so a
/// person who photographs the code, or captures it before the cover appears, has a copy. The code is worth
/// little for that: it works once, expires in ten minutes and Reception checks the carné or cédula.
struct DeliverySheet: View {
    let claim: MyClaim
    let model: DeliveryModel
    /// Closes the sheet; `seeMine` is true when the person asked to see their claims.
    let onClose: (_ seeMine: Bool) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var captured: Bool
    /// Fixed only by tests, where a hosted view is never in an active scene; the app leaves it nil and reads the scene.
    private let foreground: Bool?

    init(claim: MyClaim, model: DeliveryModel, captured: Bool = DeliverySheet.screenIsCaptured(), foreground: Bool? = nil, onClose: @escaping (_ seeMine: Bool) -> Void) {
        self.claim = claim
        self.model = model
        self.onClose = onClose
        self.foreground = foreground
        _captured = State(initialValue: captured)
    }

    /// Whether the screen is being recorded, mirrored or shared right now.
    static func screenIsCaptured() -> Bool {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.contains { $0.screen.isCaptured }
    }

    private var buttonHeight: CGFloat { typeSize.isAccessibilitySize ? 76 : KMetrics.buttonHeight }
    private var shown: Bool { if case .shown = model.state { true } else { false } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                VStack(alignment: .leading, spacing: 2) {
                    Text(claim.item.categoryName).font(KType.section).foregroundStyle(KColor.text)
                    Text(claim.item.place.text).font(KType.body).foregroundStyle(KColor.textSoft)
                }
                .accessibilityElement(children: .combine)
                content
            }
            .padding(KMetrics.screenPadding)
        }
        .background(KColor.background)
        .onChange(of: scenePhase) { _, phase in
            // Inactive (the app switcher, a call, Control Center): covered. Background: erased.
            if phase == .background { model.clear() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
            captured = Self.screenIsCaptured()
        }
        .onDisappear { model.clear() }
        // One tick a second while a code is shown; it ends by itself when the code is gone.
        .task(id: shown) {
            guard shown else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                model.tick()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            Text("Tu código").font(KType.subject).foregroundStyle(KColor.text).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button { onClose(false) } label: {
                Image(systemName: "xmark").font(KType.rowTitle).foregroundStyle(KColor.text)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Cerrar")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .idle:
            VStack(alignment: .leading, spacing: 14) {
                Text("Por seguridad, el código se borra cuando sales de esta pantalla.").font(KType.body).foregroundStyle(KColor.textSoft)
                PrimaryButton(title: "Pedir mi código", height: buttonHeight) { Task { await model.request(claimId: claim.id) } }
            }
        case .requesting:
            HStack(spacing: 10) { ProgressView(); Text("Pidiendo tu código…").font(KType.body).foregroundStyle(KColor.textSoft) }
                .frame(maxWidth: .infinity, minHeight: 120)
                .accessibilityElement(children: .combine)
        case .shown(let issued):
            if covered { cover } else { codeCard(issued) }
        case .expired:
            VStack(spacing: 12) {
                NoticeCard(systemImage: "clock.badge.xmark", tint: KColor.error, title: "El código venció", message: "Pide otro cuando estés en el mostrador.")
                PrimaryButton(title: "Pedir otro código", height: buttonHeight) { Task { await model.request(claimId: claim.id) } }
            }
        case .notConfirmed:
            VStack(spacing: 12) {
                NoticeCard(systemImage: "info.circle", title: "Este reclamo ya no está confirmado", message: "Por eso no hay código. Mira el estado de tu reclamo.")
                PrimaryButton(title: "Ver mis reclamos", height: buttonHeight) { onClose(true) }
            }
        case .refused(let problem):
            VStack(alignment: .leading, spacing: 12) {
                InlineMessage(kind: .error, text: DeliveryText.refusal(problem))
                if problem != .forbidden {
                    PrimaryButton(title: "Pedir mi código", height: buttonHeight) { Task { await model.request(claimId: claim.id) } }
                }
            }
        }
    }

    private var covered: Bool { !(foreground ?? (scenePhase == .active)) || captured }

    /// What stands where the code is while it cannot be shown. The code is still counting down underneath.
    private var cover: some View {
        NoticeCard(
            systemImage: "eye.slash",
            title: "Código oculto",
            message: captured
                ? "Tu pantalla se está grabando o compartiendo, así que no mostramos el código. Vence igual."
                : "No mostramos el código mientras KApp no está en primer plano. Vence igual."
        )
    }

    /// Eight characters. At accessibility sizes, two lines of four and larger: whoever uses that text size is who needs it most.
    @ViewBuilder
    private func codeText(_ code: String) -> some View {
        if typeSize.isAccessibilitySize, code.count == 8 {
            VStack(spacing: 4) {
                Text(String(code.prefix(4)))
                Text(String(code.suffix(4)))
            }
            .font(.system(size: 76, weight: .bold, design: .monospaced))
            .minimumScaleFactor(0.5)
            .lineLimit(1)
        } else {
            Text(DeliveryText.grouped(code))
                .font(.system(size: 40, weight: .bold, design: .monospaced))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
        }
    }

    private func codeCard(_ issued: IssuedCode) -> some View {
        VStack(spacing: 12) {
            VStack(spacing: 10) {
                codeText(issued.code)
                    .foregroundStyle(KColor.text)
                    .privacySensitive()
                    // Never selectable, copyable or draggable, and no Handoff activity or pasteboard anywhere
                    // in the app: said here so a container's `.textSelection(.enabled)` cannot turn it on.
                    .textSelection(.disabled)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Código de entrega: \(DeliveryText.spoken(issued.code))")
                Text("Vence en \(DeliveryText.clock(model.seconds))")
                    .font(KType.rowTitle)
                    .foregroundStyle(model.seconds <= 60 ? KColor.error : KColor.textSoft)
                    .monospacedDigit()
                    // The minute, not the second, is what VoiceOver reads.
                    .accessibilityLabel(DeliveryText.leftDescription(model.seconds))
            }
            .padding(20)
            .frame(maxWidth: .infinity)
            .kCard(elevated: true)
            Text("Muéstraselo a Recepción junto con tu carné o cédula.").font(KType.body).foregroundStyle(KColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Sirve una sola vez. Si pides otro, este deja de servir.").font(KType.meta).foregroundStyle(KColor.textSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
