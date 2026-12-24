# KApp · Mobile (Swift / iOS)

Native iOS client, Swift and SwiftUI, iOS 17 and later. The Android client in
[`../kotlin/`](../kotlin/) is the reference for behaviour: where this one has not caught up yet, the
Android client is what it should do.

## State

Built: the Xcode project, the design system, the API client, the sign-in against the fake OIDC
server with a renewing session, the tabs each profile
role sees, Inicio's greeting and Perfil, and Horario, the read-only timetable (#133). Semáforo and
Mapa are placeholders that name their contract. The screens arrive one contract at a time, in this order:

| Issue | Contract | What it brings |
|---|---|---|
| #137 | user 1.2.0 | Profile roles and the tabs each one sees, Inicio and Perfil from `GET /api/users/me` |
| #135 | auth 1.2.0 | Microsoft sign-in, and renewing the session with rotating refresh tokens |
| #131 | semaphore 2.0.2 | The read-only semáforo from SINU, and plans |
| #133 | schedule 2.0.2 | The read-only timetable from SINU: Día, 2 días, Semana and Mes, and a class's room from the map |
| #197 | map 3.8.0 | Any floor from the map API, with `docs/design/map-style.json` |

## Profile roles

The tabs follow the profile role in `GET /api/users/me`, as on Android:

| Profile role | Tabs |
|---|---|
| `ROLE_STUDENT` | Perfil, Semáforo, Inicio, Mapa, Horario |
| `ROLE_PROFESSOR` | Perfil, Inicio, Mapa, Horario |
| `ROLE_STAFF` | Perfil, Inicio, Mapa |
| `ROLE_UNASSIGNED` ("Sin rol") | Perfil, Inicio, Mapa, and Inicio says "Tu cuenta aún no tiene un rol asignado. Comunícate con TI." |
| `ROLE_GUEST` (a visitor's pass) | Mapa alone, with no bar and no profile call |
| none it knows | Perfil, Inicio, Mapa |

Permissions such as `ROLE_ADMIN` change nothing in the app.

## Horario

Read-only, from `GET /api/schedule/me/week` (one week at a time, kept while paging) and
`GET /api/schedule/me` (the whole timetable, for the dots of Mes). Tapping a class opens its room
through `GET /api/map/spaces/{room}?buildingCode=`: a `404` means "not on the map yet", and once the
room resolves the map's building name replaces the sede ("Sede Principal") on that building's
classes. A class with no room, or whose sede is not mapped, never asks the map and says so.

## Layout

| Folder | Holds |
|---|---|
| `KApp/App/` | The app's state, profile roles and the destinations behind the bar |
| `KApp/Session/` | The session, its renewal and the Keychain that keeps it between launches |
| `KApp/SignIn/` | The sign-in: the stand-in for the mocks and the fake OIDC server of the local stack |
| `KApp/DesignSystem/` | `KColor`, `KType`, `KMetrics`, the band, buttons and cards. The same values as the Android `ui/theme/`, so the two can be read side by side |
| `KApp/Networking/` | `APIClient`, `APIError` and `APIEnvironment` |
| `KApp/Features/` | One folder per screen |
| `KAppTests/` | Unit tests |

The targets use file-system synchronized groups: adding a file never touches `project.pbxproj`.

## Running it

Start the Prism mocks of every contract from the repository root (Docker is the only requirement):

```bash
pnpm microservices:mock
```

then open the project and run the `KApp` scheme on an iOS simulator:

```bash
open app/frontend/mobile/swift/KApp.xcodeproj
```

The app talks to the mocks on `http://localhost:4000` unless told otherwise. Launch arguments
(*Product > Scheme > Edit Scheme > Arguments*) point it somewhere else, with no rebuild:

| Argument | Effect |
|---|---|
| `-KAppAPI local` | The gateway of the local stack, `http://localhost:8080` |
| `-KAppBaseURL http://192.168.1.20:4000` | Another host for either one: a physical phone does not share the Mac's `localhost` |
| `-KAppOIDCIssuer http://192.168.1.20:8090/kapp` | Another fake OIDC server for the sign-in |
| `-KAppResetSession YES` | Forgets the saved session, so the app opens on the login |

Against the mocks, "Ingresar con Microsoft" is a stand-in: the mocks take any ID token. Against the
local stack (`scripts/run-locally.sh`) it opens the fake OIDC server at `http://localhost:8090/kapp`
in a private browser session (authorization code with PKCE, client `kapp-app-dev`, redirect
`kapp-dev://oidc/callback`); the users are those of its README. Microsoft itself, through MSAL,
replaces it once the iOS app is registered in the test tenant.

The session is kept in the Keychain, readable after the first unlock and never in a backup. The
access token is renewed two minutes before it expires, one renewal at a time because the refresh
token rotates and reusing one revokes its family; a `401` is renewed once and retried. A refused
refresh token returns to the login with "Tu sesión expiró. Vuelve a ingresar." A visitor's pass
never renews. "Cerrar sesión" revokes the refresh token with `POST /auth/logout`.

"Perfil de prueba en los mocks" picks the example of
`GET /api/users/me` (`Prefer: example=student`, `professor` or `staffAdmin`), and with it the tabs.
The mocks have no example for "Sin rol" or a visitor; the unit tests cover both.

From the command line, the tests run with:

```bash
xcodebuild test -project app/frontend/mobile/swift/KApp.xcodeproj -scheme KApp \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

Requires Xcode 16 or newer, for the synchronized groups. Since Xcode 26 the iOS platform is a
separate download (*Settings > Components*): without it the scheme has no simulator to run on.
