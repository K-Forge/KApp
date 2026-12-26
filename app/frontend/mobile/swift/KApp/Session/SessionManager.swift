import Foundation

/// Keeps the session: starts it from a sign-in, hands out an access token that is still good,
/// renews it, and signs out. The rules are those of `/auth/refresh` in
/// `docs/api/auth.openapi.yaml`, as `data/session/SessionManager.kt` applies them.
///
/// **One renewal at a time.** The refresh token rotates, and presenting one that was already used
/// revokes its whole family: every device signed in to the account is thrown out. So a renewal in
/// flight is shared by everyone who needs one, and a request refused with a token that has since
/// been replaced takes the new token instead of renewing again.
@MainActor
final class SessionManager: AccessTokenProvider {

    /// How early before expiry an access token is renewed: early enough that a request sent on a
    /// slow network does not arrive expired.
    static let renewMargin: TimeInterval = 2 * 60

    /// The session, or nil when nobody is signed in.
    private(set) var session: Session?

    /// A visitor's pass was found over when the app opened: the login says so, since nobody was there to see it end.
    private(set) var passEndedWhileClosed = false

    /// Called when the session ends. `expired` is true when it was not the person's choice: the
    /// server refused to renew it, or a visitor's pass ran out.
    var onEnded: ((_ expired: Bool) -> Void)?

    private let auth: AuthService
    private let store: SessionStore
    private let now: () -> Date
    private var renewal: Task<Renewal, Never>?

    private enum Renewal {
        case renewed(Session)
        case ended
        case unreachable
    }

    init(auth: AuthService, store: SessionStore, now: @escaping () -> Date = Date.init) {
        self.auth = auth
        self.store = store
        self.now = now
        // A saved session that can no longer be used is deleted on the way in.
        if let saved = store.load() {
            if saved.isUsable(at: now()) {
                session = saved
            } else {
                passEndedWhileClosed = saved.refreshToken == nil
                store.clear()
            }
        }
    }

    /// Keeps the tokens a sign-in or a visitor's pass answered.
    @discardableResult
    func start(_ token: TokenResponse) -> Session {
        save(Session(token, issuedAt: now()))
    }

    /// Looks at the clock for a pass that may have run out while the app waited: a visitor's token cannot be renewed, so
    /// its end ends the session (`onEnded(expired: true)`). Does nothing for a session that renews.
    func endPassIfOver() {
        guard let session, session.refreshToken == nil, now() >= session.accessExpiresAt else { return }
        end(expired: true)
    }

    /// Records what `GET /api/users/me` said the roles are. They decide the tabs.
    func setProfileRoles(_ roles: [String]) {
        guard var session else { return }
        session.profileRoles = roles
        save(session)
    }

    func accessToken() async -> String? {
        guard let session else { return nil }
        if now() < session.accessExpiresAt.addingTimeInterval(-Self.renewMargin) { return session.accessToken }
        // A visitor's token cannot be renewed early, so it is used to its last minute.
        if session.refreshToken == nil, now() < session.accessExpiresAt { return session.accessToken }
        switch await renew(session) {
        case .renewed(let renewed): return renewed.accessToken
        case .ended: return nil
        // It may still work; if it does not, the 401 comes back through renewAfterRejection.
        case .unreachable: return session.accessToken
        }
    }

    func renewAfterRejection(_ rejected: String) async -> String? {
        if let renewal, case .renewed(let renewed) = await renewal.value {
            return renewed.accessToken
        }
        guard let session else { return nil }
        // Another request renewed while this one was in flight: its token is the answer.
        if session.accessToken != rejected { return session.accessToken }
        if case .renewed(let renewed) = await renew(session) { return renewed.accessToken }
        return nil
    }

    /// Revokes the refresh token on the server, then forgets both tokens. Never fails: when the
    /// server cannot be reached the refresh token expires on its own, unused.
    func signOut() async {
        if let refreshToken = session?.refreshToken {
            try? await auth.logout(refreshToken: refreshToken)
        }
        end(expired: false)
    }

    /// A visitor's own way out: forgets the pass, and says nothing to the server. A pass has no refresh token, so there is nothing to
    /// revoke, and nothing here waits for the network, so a bad connection cannot keep anybody in. It is not the pass running out
    /// (`end(expired: true)`): the person chose to leave, and the login does not tell them otherwise.
    func leavePass() {
        guard session?.refreshToken == nil else { return }
        end(expired: false)
    }

    private func renew(_ session: Session) async -> Renewal {
        if let renewal { return await renewal.value }
        let task = Task { await self.performRenewal(of: session) }
        renewal = task
        let result = await task.value
        if renewal == task { renewal = nil }
        return result
    }

    private func performRenewal(of session: Session) async -> Renewal {
        guard let refreshToken = session.refreshToken else {
            // A visitor's pass does not renew. Once its token is over, so is the session.
            guard self.session?.accessToken == session.accessToken else { return .ended }
            end(expired: true)
            return .ended
        }
        do {
            let token = try await auth.refresh(refreshToken: refreshToken)
            // The person may have signed out, or another account signed in, while this was in
            // flight. What came back belongs to a session that is no longer the current one: it
            // is not saved, and it does not end whatever is current now.
            guard self.session?.refreshToken == refreshToken else { return .ended }
            // Both tokens are replaced: the refresh token just sent no longer works.
            return .renewed(save(Session(token, issuedAt: now(), profileRoles: session.profileRoles)))
        } catch APIError.unauthorized, APIError.forbidden {
            // Unknown, expired, revoked, reused or deactivated: sign in again. Never retry with the
            // same refresh token: if it was reused, its family is already gone.
            guard self.session?.refreshToken == refreshToken else { return .ended }
            end(expired: true)
            return .ended
        } catch {
            return .unreachable
        }
    }

    @discardableResult
    private func save(_ session: Session) -> Session {
        store.save(session)
        self.session = session
        return session
    }

    private func end(expired: Bool) {
        guard session != nil else { return }
        store.clear()
        session = nil
        onEnded?(expired)
    }
}
