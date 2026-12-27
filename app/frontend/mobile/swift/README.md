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

## The bar

The floating bar (`KApp/App/MainShell.swift`) mirrors `KAppBottomBar.kt`: a capsule that floats over the screen, with a
solid background and a short fade under it so nothing legible shows below or beside it.

- **The active tab always says its name.** The inactive ones give way first, from 48 points down to 44, and only then does
  the name shrink (down to 70 %): `TabSizing`, the same arithmetic as Android's `tabSizing`.
- **It folds into a circle** with the active tab's icon when a screen is scrolled down (`BarShrink`: 16 points to fold,
  8 back to open, a change of direction starts again, a tap on the circle or a change of tab opens it). Beside the circle
  a capsule offers the next class or the one under way with "Cómo llegar", or "Buscar un salón" when there is none
  (`BarContext`, from what Inicio read; a timetable not read never names a class). Mapa and Semáforo are canvases you pan,
  not scroll, so they never fold the bar.
- **It never folds with VoiceOver or Switch Control**, and it does not animate with "Reducir movimiento".
- **The tabs are a list** (`KAppDestination.visible(to:)`), not five fixed ones; a visitor, with one tab, has no bar.
- **The semáforo icon is a traffic light** drawn for the app (`SemaforoTab`, an idle and a filled form), since SF Symbols
  has none.
- **The app never turns**: `Info.plist` declares portrait and the iPhone family only, and `PortraitOnlyTests` (in both apps)
  checks it and that no screen asks for another orientation. Sheets the system presents, Microsoft's sign-in, the camera
  and the photos, take their orientations from the app, so none can leave it turned.

Captures: `docs/screenshots/barra/`.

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

## The demo build

The `KApp Demo` scheme builds a second app, `KApp Demo` (bundle `co.edu.konradlorenz.kapp.demo`), that answers
every request from files inside it and never opens a connection, so it runs on a simulator or a phone with no Docker
and no server (#424). It is a separate target, `KAppDemo`: the demo's own code is in `KAppDemo/`, which no other
target includes, and `KAppTests/NormalBuildHasNoDemoTests` fails if the normal app carries any of it or any of its data.

- **The data is Android's.** The target reads `../kotlin/app/src/demo/assets/demo` in place, as a folder reference:
  there is one copy, so both demos show the same student, the same plans and the same map floors.
  `kotlin/scripts/capture-demo-data.sh` regenerates it from the contracts' examples; a change there runs the iOS job.
- **The same day as Android's**, Monday 21 September 2026, the week the timetable example describes. The time starts at
  17:46 and moves, so Inicio opens with "En 30 minutos" and "Sal antes de las 18:11" for a class in another building.
  The normal app always uses the device's clock (`AppClock`).
- **A route the demo has no file for answers `404`** and is logged (`Logger`, category `demo`); it never invents an
  answer. Lost and found: the categories and the list of objects, filtered and paged like Android's
  (`DemoLostFound`), and the desk in memory (`DemoLostFoundDesk`): claim an object, withdraw a claim, hand an object in.
  A claim stays "En revisión" (there is no Reception to confirm or reject it), so the delivery code only comes for the
  claim already "Confirmado" in the example data. **To hand an object in, type the Reception code `K7QM2XRP`**: the demo
  accepts it every time (it is the contract's example, not a real code). The desk starts again on sign-out.
  Damage reports (`DemoDamageReports`): the categories, the open reports by place with filters and pages, "Esto también
  me afecta", sending a report, "Mis reportes" and withdrawing one. There is no maintenance: the examples are already
  reported, validated, in progress, resolved or dismissed, a new report stays "Enviado" and can be withdrawn while nobody
  else has joined it. Everything starts again on sign-out.
- **Visitor pass** (`DemoVisitorPass`, "¿Vienes de visita?" and then "Tengo un código de visitante"). **If the app says the pass was already
  used, close the app and open it again.** The code `KL-V-7K2M-QX9P` works once and opens the map alone for 24 hours,
  with any document and name (nothing of them is kept). It works again after signing out or in as a person, and every
  time the app starts; leaving the visit does not bring it back, because the demo cannot hear that the visit ended.
  `KL-V-USED-PASS` always answers "ya se usó" and `KL-V-LATE-PASS` always answers "venció"; any other code, "no existe".
- **Every screen says it is an example**: a strip at the top, "Versión de demostración · datos de ejemplo". The login
  has the picker "Perfil de ejemplo": Estudiante, Profesor, Administrativo or Sin rol.

`KAppDemoTests` holds the unit tests and `KAppDemoUITests` a smoke test that signs in as each profile and opens every
tab it has. To run both:

```bash
xcodebuild test -project KApp.xcodeproj -scheme "KApp Demo" -destination 'platform=iOS Simulator,name=iPhone 17'
```

### On an iPhone, with a free Apple account

Needs an iPhone with iOS 17 or later. No team, certificate or identifier of anyone is in the repository: the team is
chosen on the Mac that installs.

1. **Sign in to Xcode with your Apple ID**: *Xcode > Settings > Accounts > +*. A free account gives a
   "Personal Team".
2. **Read your Team ID.** Xcode does not always show it, and developer.apple.com > Membership is for paid accounts only.
   With a free account: in *Settings > Accounts*, select your Personal Team, *Manage Certificates... > + > Apple
   Development*, and then, in a terminal:
   ```bash
   security find-certificate -c "Apple Development" -p | openssl x509 -noout -subject
   ```
   The Team ID is the ten characters after `OU=`. (The code in parentheses after the name is a different one, the
   user's, and does not work.)
3. **Tell the project your team without touching it.** From `app/frontend/mobile/swift/`:
   ```bash
   cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
   ```
   and put your Team ID in `DEVELOPMENT_TEAM`. The file is ignored by git, and the Xcode project stays unchanged, so
   there is nothing to undo before a commit. If Xcode says the bundle identifier is not available (a free account
   cannot use one another team holds), also set `PRODUCT_BUNDLE_IDENTIFIER` in that file to anything of yours.
4. **Turn on Developer Mode on the phone**: *Settings > Privacy & Security > Developer Mode*. The phone restarts and
   asks once more. If the switch is not there, plug the phone into the Mac with the cable and open Xcode first: the
   switch appears once a Mac has tried to use it.
5. **Plug the phone in** and tap *Trust this computer* on it.
6. **Open `KApp.xcodeproj`, choose the `KApp Demo` scheme and your phone as the destination, and press Run.**
   Xcode creates the signing profile by itself (the target signs automatically). The first time may take a minute
   while it prepares the phone.
7. **Trust yourself on the phone**, the first time only: *Settings > General > VPN & Device Management > your Apple ID >
   Trust*. Then open "KApp Demo".

A free account's app **expires after 7 days**: it stops opening, and running it again from Xcode (step 6) renews it
for another 7. It also allows few apps per phone at a time, and a few new identifiers a week. With a paid account
(Apple Developer Program) the limit is a year and TestFlight can distribute it, which is not needed to try it.

None of these steps was tried on a phone when this was written: they follow Apple's documentation.

The demo has no connection to anything: it works in airplane mode.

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

### Which server, chosen at build time

An app opened from its icon has no launch arguments, so on a phone it would always go to the mocks on `localhost`.
To build the real app for a server and a tenant, copy `Config/Server.local.xcconfig.example` to
`Config/Server.local.xcconfig` (git ignores it) and fill in the address of the server, the tenant id and the client
id. They reach the app through `Config/KApp-Info.plist`. The `KApp` target also reads the signing team from
`Config/Signing.local.xcconfig`, the same file `KApp Demo` reads (the demo and the app have different bundle
identifiers: set `KAPP_BUNDLE_ID` in `Server.local.xcconfig` to change the app's, never `PRODUCT_BUNDLE_IDENTIFIER`).

- **Without the file everything is as it was**: the mocks, and the launch arguments below.
- **All three or none.** A build with only some of them, an address that is not `https://host`, or an identifier that is
  not a UUID does not start: it shows what is wrong (the setting, never its value) instead of quietly using the mocks.
- **Launch arguments win only in a debug build**, so Xcode's scheme can still point at another host. A release build
  ignores them.
- In `.xcconfig` a `//` starts a comment, so the address is written `https:/$()/host`.

Against the mocks, "Ingresar con Microsoft" is a stand-in: the mocks take any ID token. Against the
local stack (`scripts/run-locally.sh`) it opens the fake OIDC server at `http://localhost:8090/kapp`
in a private browser session (authorization code with PKCE, client `kapp-app-dev`, redirect
`kapp-dev://oidc/callback`); the users are those of its README. Microsoft itself, through MSAL,
replaces it once the iOS app is registered in the test tenant.

### Microsoft sign-in (MSAL)

A build with `Config/Server.local.xcconfig` signs in with Microsoft through [MSAL](https://github.com/AzureAD/microsoft-authentication-library-for-objc)
(`KApp/SignIn/MSALSignIn.swift`, ADR 0003), the only dependency of the app, pinned to an exact version. The `KApp Demo`
target does not link it. The sign-in is the authorization code with PKCE, for the tenant of the university only, with the scope `User.Read`; its ID token goes to
`POST /auth/microsoft`.

- **Redirect:** `msauth.<bundle identifier>://auth`, declared in `Config/KApp-Info.plist` together with
  `LSApplicationQueriesSchemes` (`msauthv2`, `msauthv3`), without which MSAL refuses to start.
- **Keychain group:** MSAL's default, `com.microsoft.adalcache`, has to be declared in the app's entitlements. The app
  uses its own bundle identifier as the group, which MSAL's header describes as "your private keychain group, which is
  available only to your application": no Keychain Sharing capability. MSAL does need the app to be signed with a team
  (an unsigned build says `-42008`), so it cannot run in CI; unit tests cover what does not need Microsoft.
- **Two ways in.** With Microsoft Authenticator installed, the sign-in goes through it (the broker): the person
  picks the account there and comes back through the redirect. Without it, it is the system's web authentication session,
  private, so no cookies are shared. Both were designed in MSAL's documentation; which one a phone takes was seen on an
  iPhone (with the Authenticator, the broker).
- **KApp keeps no Microsoft token.** MSAL's cache, in the app's own keychain group, is emptied as soon as the ID token
  is in hand and before each sign-in; only KApp's own session is stored. What the Authenticator keeps for the account
  is its own, outside the app, and MSAL's documentation does not say whether clearing the app's cache reaches it.
- **The log** (`signin` category, kinds and numbers only) says whether a sign-in stopped at Microsoft or at KApp's own
  server, which the person reads as the same text when neither answers.
- **What the person reads:** closing the page says nothing; no connection, a server that does not answer, an account
  Microsoft refuses and an account KApp refuses each have their own message.
- A debug launch argument (`-KAppAPI`, `-KAppBaseURL`) keeps the stand-ins that go with the mocks and the local stack.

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
