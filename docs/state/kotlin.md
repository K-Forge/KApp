# Kotlin State

> Owner: Kotlin. Refreshed by Core on 2026-12-18 from Kotlin's hand-over, `develop` at `126e0a7`. The screens table
> was checked against the code on 2026-11-05 and on the dev server on 2026-11-17 (#230); the fixes from testing
> (#232) on 2026-11-19. Start with "In flight" and "Next" below.

---

## Built and working in `develop`

The last feature merged was #200 (2026-11-05), the first part of the floor renderer.

| Screen | What it does | Tested against |
|---|---|---|
| Sign-in | MSAL. FakeSignIn or DevOidc in debug. In the demo build, a "Modo demostración" menu (#180) | Test tenant and the dev server |
| Visitor | Redeems a visitor pass with a 4-field visual check (#173). The pass's map-only token is a visitor session (`ROLE_GUEST`): Mapa alone, no bar, "Salir" on the band, and back to the login when it expires 24 hours later (#232) | Demo build |
| Home | Greeting with the photo picked in Perfil, or the initials without one (#231), next class (from `GET /api/schedule/me/day`, in `HomeViewModel`), semester progress, shortcuts by role. With no network it shows the last profile, semáforo and day it saved (`OfflineCache`, `filesDir/offline/`), with "Sin conexión · datos de las HH:MM"; cleared on sign-out (#232) | Dev server, student and professor (#230) |
| Semáforo | The pensum with each course's status. Plans: create, switch, and move courses, even past the last semester (#186). The demo has the real 1015 pensum (#187) | Dev server, including creating a plan and moving a course in it (#230) |
| Timetable | Day, two days, week and month views (#184). Tapping a class opens its room from `GET /api/map/spaces/{room}`; a `404` says the room is not on the map yet, and only a network or server failure says the search failed (#231) | Dev server, student and professor (#230). Switching between them on one phone showed the previous person's week until `bugfix/forget-tabs-on-sign-out` |
| Profile | Microsoft and SINU data, a profile photo (add, crop, remove; #185), and sign-out | Dev server. The photo stays on the phone, because user 1.x has no upload endpoint |
| Map | A list of the buildings with code, address and levels (#174). Tapping one opens its floors, one chip per level, drawn by the generic floor renderer with the shared style (#196, first part, #200): spaces by category, corridors, doors, labels, pinch, double-tap and +/- zoom, and the system theme on that screen. Floors read again by their `ETag`, the spaces not drawn yet listed under the levels, no label on unidentified spaces or at the screen edge (#206). An icon per `typeCode` at `labelPoint` with the label below, and demo floors with `labelPoint` (#217, merged 2026-11-17). Tapping a space selects it: outlined in the selection colour, with a card for its name, type and door code; Back or a tap on nothing clears it (#219, rebased for #228) | Dev server: the buildings and the floors of BI, CPC1, EA and EC (#230) |

- **Build variants:**
  - `demo`, the default: no network, `DemoBackend` serves the demo assets by API path, and `DemoClock` is fixed on a
    Monday. It was used for the 2026-10-23 delivery;
  - `debug`: can point at the mocks, at the local backend with fake OIDC, at MSAL with `-Pkapp.msal.*`, or at the
    dev server (`:8080`; the emulator needs `-dns-server 100.100.100.100` for Tailscale, and on Windows the
    tester's tailnet needs a global nameserver with "Override DNS servers" on, or Microsoft's sign-in does not
    resolve);
  - `release`.
- **Stack:**
  - Kotlin 2.4.21, JDK 25, minSdk 26, targetSdk 37;
  - since #189: AGP 9.5.0, Gradle 9.8.2, okhttp 5.5.1, kotlinx-serialization 1.12.0, MSAL 8.6.0;
  - MVVM with Compose (Material 3), Retrofit 3 and OkHttp 5;
  - the session is kept with AES-GCM in the Android Keystore;
  - 186 unit tests on `bugfix/delivery-review-232`.
- **CI:** the Android job runs `:app:testDebugUnitTest :app:assembleDebug :app:lintDebug :app:assembleDemo
  :app:lintDemo` (`.github/workflows/ci.yml`). The demo variant is built and linted since #191.

---

## In flight

| PR | Branch | What it does | State |
|---|---|---|---|
| #267 | `feature/encrypt-offline-cache` | Inicio's offline copies (`filesDir/offline/`) sealed with AES-GCM under their own Android Keystore key (`kapp.offline`), sharing `AesGcmCipher` with the session. Files are `<name>.sealed`; a file that cannot be opened is dropped; old `.json` copies are deleted unread; sign-out deletes the folder | Approved, green, checked on the emulator |
| #274 | `feature/class-room-building` | #251 on the client: Inicio's next-class card and Horario's class sheet show the room's building ("Edificio Central") in place of "Sede Principal" when the map resolves the room. One map query per building and room, kept until sign-out | Approved, green, checked on the emulator 2026-12-18 |
| #286 | `feature/visitor-and-no-role-polish` | Visitor (`ProfileRole.Guest`) and "Sin rol" polish: "Salir" asks first, since a pass works once; the map's intro tells a visitor until when the pass works; Done on the keyboard sends the visitor form; the first screen, Inicio's headline and the role label are pulled out and tested; the visitor session and every redemption failure are tested. Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/visitor-pass/` | Opened ready 2026-12-18, each commit builds, 205 tests, checked on the emulator |

Tests: 186 on `develop`; 200 with #267, 193 with #274, 205 with #286, each counted on its own branch.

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

1. Once Brian installs Android 37.1, #270 on a new branch from `develop`: compileSdk 37.1 (check AGP 9.5's syntax
   for a minor API level against its docs first), then the Compose BOM from #279, and the rest of #279's group if it
   passes. Run the CI set and the demo on the emulator; then close #279 and #264 in favour of it.
2. **#132:** tick its boxes. "A class opens its room on the map" is in the code and was checked on the dev server.
3. **#196:** close it, since #219 is merged.

---

## Small debt, no issue yet

- The demo timetable has a single sample week.
