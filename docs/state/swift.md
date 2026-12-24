# Swift State

> Owner: Swift. As of 2026-12-24. The iOS stack is in `develop`; what is built and what is next are below.

---

## Status

The iOS client lives in `app/frontend/mobile/swift/` (SwiftUI, iOS 17, Xcode 27.3, bundle
`co.edu.konradlorenz.kapp`). It was built in four pull requests, now all in `develop`:

| PR | What it brought |
|---|---|
| #269 | The Xcode project (file-system synchronized groups), the design system, `APIClient` (mocks on `:4000`, `-KAppAPI local` for `:8080`, `-KAppBaseURL`) and the tab shell |
| #283 | Profile roles as on Kotlin: a student sees five tabs, a professor has no Semáforo, staff and "Sin rol" see Perfil, Inicio and Mapa, a visitor sees Mapa alone. Perfil from `GET /api/users/me` |
| #287 | Sign-in through the fake OIDC server of the local stack (PKCE S256, client `kapp-app-dev`), session in the Keychain, renewal two minutes early, "Tu sesión expiró" on a refused refresh token, sign-out through `POST /auth/logout` |
| #290 | Horario, read-only, from `GET /api/schedule/me` and `/week`: day, two days, week and month, and a class's room from `GET /api/map/spaces/{room}` (`404` is "not on the map yet") |

80 unit tests pass on the simulator (iPhone 17 Pro, Xcode 27.3). The old `feature/mobile-swift` branch is a read-only
archive: never merge it, never rewrite it.

**Not yet tried on a running app:** #283 as professor and staff against the mocks, and #287 end to end against
`scripts/run-locally.sh` with the fake OIDC users `estudiante`, `profesor`, `administrativo` and one with no role.
Both need Docker, which Brian starts. Agents never open Docker Desktop.

---

## Waiting on Brian

1. **Register the iOS app in the test tenant**, for MSAL (README rule 10): bundle id `co.edu.konradlorenz.kapp`,
   redirect `msauth.co.edu.konradlorenz.kapp://auth`. Until then the fake OIDC server stands in. Once registered, one
   PR swaps `OIDCSignIn` for MSAL behind the same `MicrosoftSignIn` protocol (`KApp/SignIn/`). The tenant and client
   ids go in launch arguments or an untracked config, never in the repo.
2. **Start Docker** when the end-to-end runs above can happen.

---

## Pending decisions

- **iOS demo mode.** Kotlin has a `demo` variant (`DemoBackend` serving assets). iOS has none, and nothing in the queue
  asks for one. Decide before any delivery that has to show iOS without a server.
- **The sede in the week rows** changes to the map's building name once a class is opened: one decision with Kotlin,
  #293, that #313 can settle.

---

## Next

One purpose at a time, in this order:

1. **#294, CI for iOS:** an `ios-client` job on a macOS runner, behind the path filter, with the Xcode version
   pinned. Until it merges, every iOS check runs on Brian's Mac.
2. **#315, Inicio and Horario comfortable on iOS** (part of #310), once Android settles the behaviour in #312 and
   #313 and the sketches at the end of `docs/design/mobile/Semaforo-lienzo.html`: the next class, Tu día and Mañana;
   a time axis, swipe between days and Hoy; pink only for actions; no endpoint or technical name on any screen.
3. **#131, the semáforo as a canvas.** The redesign is no longer lost: it is the prototype
   `docs/design/mobile/Semaforo-lienzo.html` and Kotlin's issue #311. Pan and zoom, chains drawn, colour by semester,
   plan by painting. The semester and chain functions of #319 are Kotlin's reference.
4. **#197:** draw any floor from the map API with `docs/design/map-style.json`, following Kotlin's renderer (#196,
   #200, #206, #217, #219).
5. Keep this file current after each merge.
