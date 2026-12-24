# Kotlin State

> Owner: Kotlin. Refreshed on 2026-12-23 against `develop` at `1d2c99e` plus `chore/compile-sdk-37-1` (#270). The
> screens table was checked against the dev server on 2026-11-17 (#230); what merged since (#267, #274, #286) is
> marked with its number. On 2026-12-23 the demo build was walked on the emulator with #270's dependencies: visitor
> pass, map and floor, Inicio, Semáforo, Horario and Perfil.

---

## Built and working in `develop`

The last features merged were #267, #274 and #286.

| Screen | What it does | Tested against |
|---|---|---|
| Sign-in | MSAL. FakeSignIn or DevOidc in debug. In the demo build, a "Modo demostración" menu (#180) | Test tenant and the dev server |
| Visitor | Redeems a visitor pass with a 4-field visual check (#173). The pass's map-only token is a visitor session (`ROLE_GUEST`): Mapa alone, no bar, "Salir" on the band, and back to the login when it expires 24 hours later (#232). The map says until when the pass is good, "Salir" asks first because the code works once, and "Done" on the keyboard sends the form (#286) | Demo build |
| Home | Greeting with the photo picked in Perfil, or the initials without one (#231), next class (from `GET /api/schedule/me/day`, in `HomeViewModel`), semester progress, shortcuts by role. With no network it shows the last profile, semáforo and day it saved (`OfflineCache`, `filesDir/offline/`), with "Sin conexión · datos de las HH:MM"; cleared on sign-out (#232). The offline copies are sealed with a Keystore key (#267). The next class's card names the room's building once the map resolves it (#274) | Dev server, student and professor (#230) |
| Semáforo | The pensum with each course's status. Plans: create, switch, and move courses, even past the last semester (#186). The demo has the real 1015 pensum (#187) Since #311 it opens on a canvas (below), and this list is the **Lista** view, which opens by itself with a screen reader or text at 1.3x or more. | Dev server, including creating a plan and moving a course in it (#230) |
| Timetable | Day, two days, week and month views (#184). Tapping a class opens its room from `GET /api/map/spaces/{room}`; a `404` says the room is not on the map yet, and only a network or server failure says the search failed (#231). The class sheet shows the building in place of the sede when the room resolves (#274); the week rows still show the sede (#293) | Dev server, student and professor (#230). Switching between them on one phone showed the previous person's week until `bugfix/forget-tabs-on-sign-out` |
| Profile | Microsoft and SINU data, a profile photo (add, crop, remove; #185), and sign-out | Dev server. The photo stays on the phone, because user 1.x has no upload endpoint |
| Map | A list of the buildings with code, address and levels (#174). Tapping one opens its floors, one chip per level, drawn by the generic floor renderer with the shared style (#196, first part, #200): spaces by category, corridors, doors, labels, pinch, double-tap and +/- zoom, and the system theme on that screen. Floors read again by their `ETag`, the spaces not drawn yet listed under the levels, no label on unidentified spaces or at the screen edge (#206). An icon per `typeCode` at `labelPoint` with the label below, and demo floors with `labelPoint` (#217, merged 2026-11-17). Tapping a space selects it: outlined in the selection colour, with a card for its name, type and door code; Back or a tap on nothing clears it (#219, rebased for #228). **Search (#302, merged as #308):** a field and shortcuts by space type under the band, over `GET /api/map/spaces/search` (2 or more characters, a 350 ms pause, the older request cancelled; `CampusSearch`, `CampusSearchController`). A result opens "Cómo llegar" by `SpaceRef` (building and code) and names the door code or name, building and floor, never the internal code. The shortcuts come from `GET /api/map/space-types`. It works for a visitor and in the demo (`DemoSpaces`) | Dev server: the buildings and the floors of BI, CPC1, EA and EC (#230). The search only in the demo and in unit tests |

- **Build variants:**
  - `demo`, the default: no network, `DemoBackend` serves the demo assets by API path, and `DemoClock` is fixed on a
    Monday. It was used for the 2026-10-23 delivery;
  - `debug`: can point at the mocks, at the local backend with fake OIDC, at MSAL with `-Pkapp.msal.*`, or at the
    dev server (`:8080`; the emulator needs `-dns-server 100.100.100.100` for Tailscale, and on Windows the
    tester's tailnet needs a global nameserver with "Override DNS servers" on, or Microsoft's sign-in does not
    resolve);
  - `release`.
- **Stack:**
  - Kotlin 2.5.0, JDK 25, minSdk 26, compileSdk 37.1, targetSdk 37;
  - AGP 9.5.3, Gradle 9.9.4, Compose BOM 2026.12.00, okhttp 5.5.1, kotlinx-serialization 1.13.0, MSAL 8.7.1 (#270);
  - MVVM with Compose (Material 3), Retrofit 3 and OkHttp 5;
  - the session is kept with AES-GCM in the Android Keystore;
  - 226 unit tests on `chore/compile-sdk-37-1`.
- **CI:** the Android job runs `:app:testDebugUnitTest :app:assembleDebug :app:lintDebug :app:assembleDemo
  :app:lintDemo` (`.github/workflows/ci.yml`). The demo variant is built and linted since #191.

---

## In flight

| PR | Branch | What it does | State |
|---|---|---|---|
| #311 PR 2 | `feature/semaphore-canvas` | The semáforo canvas (merged #321, fling fix #322): drag with a fling, pinch around the fingers, double tap, Todo, headings, colour by semester or status, lit chain, Lista | Merged. Not measured on a phone: the emulator without a window has no GPU |
| #311 PR 3 | `feature/semaphore-planear` | Planear: palette of semesters with their live credits, tap a course to paint it (one write per tap, queued), Deshacer, a refused write says why in plain words, a passed / current / failed course says why it does not move. A course put before its prerequisite draws that line solid, red, thicker, with a warning mark, and the text says which goes first (never dashed: a dotted line is reserved for an optional link, which is neither drawn nor inferred). The first use creates a plan. Also: compact band, one Lienzo / Lista control, "Color: semestre", the canvas keeps its centre when the phone turns | Open. Pinch, smoothness and TalkBack still to check on a real phone |
| #267 | `feature/encrypt-offline-cache` | Inicio's offline copies (`filesDir/offline/`) sealed with AES-GCM under their own Android Keystore key (`kapp.offline`), sharing `AesGcmCipher` with the session. Files are `<name>.sealed`; a file that cannot be opened is dropped; old `.json` copies are deleted unread; sign-out deletes the folder | Approved, green, checked on the emulator |
| #274 | `feature/class-room-building` | #251 on the client: Inicio's next-class card and Horario's class sheet show the room's building ("Edificio Central") in place of "Sede Principal" when the map resolves the room. One map query per building and room, kept until sign-out | Approved, green, checked on the emulator 2026-12-18 |
| #286 | `feature/visitor-and-no-role-polish` | Visitor (`ProfileRole.Guest`) and "Sin rol" polish: "Salir" asks first, since a pass works once; the map's intro tells a visitor until when the pass works; Done on the keyboard sends the visitor form; the first screen, Inicio's headline and the role label are pulled out and tested; the visitor session and every redemption failure are tested. Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/visitor-pass/` | Opened ready 2026-12-18, each commit builds, 205 tests, checked on the emulator |

Tests: 312 on `develop` at `f660059` (2026-12-24); before #308 it was 186; 200 with #267, 193 with #274, 205 with #286, each counted on its own branch.

## Waiting on Brian

- **Do not merge #279** (Dependabot, Gradle group). Like #264 before it, it brings Compose BOM 2026.12.00, whose
  Compose 1.13 needs compileSdk 37.1, so `checkDebugAarMetadata` fails. #264's other bumps passed on their own.
- **#270 (compileSdk 37.1 and the Compose BOM)** needs the Android 37.1 SDK platform. This Mac has only
  `android-36` and `android-37.0`, and no `cmdline-tools`, so an agent cannot install it. In Android Studio:
  Settings → Languages & Frameworks → Android SDK → SDK Platforms → "Show Package Details" → Android 37.1. Optionally,
  SDK Tools → "Android SDK Command-line Tools (latest)", so agents can install SDK packages later. The team's
  Android Studio must still open AGP 9.5 (#202).
- Merging #267, #274 and #286.

## Pending decisions

- "Sin rol" cannot be seen in the demo: `user.openapi.yaml` has no `unassigned` example. Adding one is a Backend
  (contract) change. Until then, unit tests cover it.
- Horario's week rows still show the sede, not the building. #251 asks only for Inicio's card and the class sheet,
  and a map query per row is many calls. Keep it, or open an issue.

## Next

- **#311, the semáforo as a canvas** (parent #310): pure functions (#319), canvas (#321, #322) and Planear (PR 3, in
  flight) are done; what is left is checking pinch, smoothness and TalkBack on a real phone. The prototype is
  `docs/design/mobile/Semaforo-lienzo.html`.

The Tercera entrega (#234) was on 2026-11-20. Open issues for this area:

- **#270:** compileSdk 37.1 and the Compose BOM. Done on `chore/compile-sdk-37-1`; replaces Dependabot's #291.
  Everyone who builds the app needs the Android 37.1 platform.
- **#251 and #293:** the building of a class's room. Inicio and the class sheet have it (#274); the week rows do not.

---

## Small debt, no issue yet

- The demo timetable has a single sample week, and it has no rooms (`week.json`): Horario reads "Sin salón
  asignado" for the class Inicio shows in Salón 405 (`day.json`).
- Changing the profile photo fails with "No pudimos cambiar la foto" on the `Pixel_6` emulator run without a window,
  with and without #270's dependencies (2026-12-23). Not tried with a window or on a phone.
- Compose BOM 2026.12.00 deprecates `VisualTransformation` (the visitor code field) and the `Slider` overload used
  to crop the photo: 8 compiler warnings per variant, no change in behaviour.
