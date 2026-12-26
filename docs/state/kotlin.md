# Kotlin State

> Owner: Kotlin. Refreshed on 2026-12-24 against `develop` at `449e0c4` (#326 merged) plus `feature/home-full-day` (#312). The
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
| Home | Greeting with the photo picked in Perfil, or the initials without one (#231). **Since #312 it shows the whole day** (`DayPlan`, `data/schedule/DayPlan.kt`): the card says "En 40 minutos" or "Ahora, hasta las 20:30" with a full-width "Cómo llegar"; "Tu día" lists today's classes with the finished ones muted and "Hueco de 2 horas" between them (overlapping classes leave no gap); "Mañana", or the next day with classes, says when the first starts and how many there are, read from this week and next week only when this one has no later day. The four shortcuts are gone (the tab bar has them). It never says "Hoy no tienes clases" for a timetable that was not read: Loading is a skeleton, a failed read is "Unavailable", only a successful empty read says no classes; if the next week cannot be read, no "Mañana" card at all. Course names are the pensum's when the SINU code matches, else exactly what SINU sent; the client never re-cases text. The time on screen updates every minute and on resume; when the date changes under a running app the day is read again (`HomeDay`, tested with the clock injected). The building is asked of the map each time the card moves to another class. Staff see "Tu cuenta no tiene horario de clases". Semester progress as before. With no network it shows the last profile, semáforo and day it saved (`OfflineCache`, `filesDir/offline/`), with "Sin conexión · datos de las HH:MM", sealed with a Keystore key (#232, #267). The card names the room's building once the map resolves it (#274). Wording and rules match iOS #328 | Demo build on the emulator (light, dark, 1.3x text); not yet on the dev server |
| Semáforo | The pensum with each course's status. Plans: create, switch, and move courses, even past the last semester (#186). The demo has the real 1015 pensum (#187) Since #311 it opens on a canvas (below), and this list is the **Lista** view, which opens by itself with a screen reader or text at 1.3x or more. | Dev server, including creating a plan and moving a course in it (#230) |
| Timetable | Day, two days, week and month views (#184). Tapping a class opens its room from `GET /api/map/spaces/{room}`; a `404` says the room is not on the map yet, and only a network or server failure says the search failed (#231). The class sheet shows the building in place of the sede when the room resolves (#274). **Día and 2 días are on a time axis** (#313, #336), swipe to the next or previous day, and the view chosen is remembered. **Semana stays a list** of the days with classes, not seven columns (see "In flight"); Mes is a grid. Rows show the building too (#293) | Dev server, student and professor (#230). Switching between them on one phone showed the previous person's week until `bugfix/forget-tabs-on-sign-out` |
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
| #311 PR 3 | `feature/semaphore-planear` | Planear: palette of semesters with their live credits, tap a course to paint it (one write per tap, queued), Deshacer, a refused write says so in Spanish (the server's English sentence is never shown), a passed / current / failed course says why it does not move. A course put before its prerequisite draws that line solid, red, thicker, with a warning mark, and the text says which goes first. The first use creates a plan. Also: compact band, one Lienzo / Lista control, "Color: semestre", the canvas keeps its centre when the phone turns | Merged (#326, 2026-12-24). Pinch, smoothness and TalkBack still to check on a real phone |
| #312 | `feature/home-full-day` | Inicio shows the whole day (part of #310): `dayPlan` and `upcomingDay` as pure functions with tests (before, during, between and after classes; overlaps; midnight), `HomeViewModel` re-draws each minute and reads the week for "Mañana", `nextClass` and `minutesUntil` removed. Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/inicio-dia/` | Open, 371 tests, checked on the emulator |
| #267 | `feature/encrypt-offline-cache` | Inicio's offline copies (`filesDir/offline/`) sealed with AES-GCM under their own Android Keystore key (`kapp.offline`), sharing `AesGcmCipher` with the session. Files are `<name>.sealed`; a file that cannot be opened is dropped; old `.json` copies are deleted unread; sign-out deletes the folder | Approved, green, checked on the emulator |
| #274 | `feature/class-room-building` | #251 on the client: Inicio's next-class card and Horario's class sheet show the room's building ("Edificio Central") in place of "Sede Principal" when the map resolves the room. One map query per building and room, kept until sign-out | Approved, green, checked on the emulator 2026-12-18 |
| #286 | `feature/visitor-and-no-role-polish` | Visitor (`ProfileRole.Guest`) and "Sin rol" polish: "Salir" asks first, since a pass works once; the map's intro tells a visitor until when the pass works; Done on the keyboard sends the visitor form; the first screen, Inicio's headline and the role label are pulled out and tested; the visitor session and every redemption failure are tested. Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/visitor-pass/` | Opened ready 2026-12-18, each commit builds, 205 tests, checked on the emulator |

| #313 PR 1 | `feature/kotlin-timetable-time-axis` | Horario's **Día and 2 días on a time axis** (part of #310). `TimeAxis.kt` (pure: the axis, placements, overlaps, the hour a day opens at) and `ScheduleDays.kt` (today after the clock moves, Hoy) are tested; `DayAxis.kt` draws it. See the decisions below. Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/horario/` | Merged as #336 |
| #313 PR 2 | `feature/kotlin-timetable-week-swipe` | The rest of #313: **Semana** lists only the days with classes and writes the others in one line ("Sin clases el martes, jueves."); a **horizontal swipe** moves a day in Día and 2 días (`DaySwipe.kt`, with "Día siguiente" and "Día anterior" as TalkBack actions); the **chosen view is remembered** (`ScheduleViewStore`, key `schedule.view`, never the day). Pure: `swipeTarget`, `emptyWeekdays`. Screenshots `semana.jpg` and `deslizar.jpg` | Opened ready, checked on the emulator at 360 dp |

| #301 PR 1 | `feature/kotlin-directions-phrases` | Part of #301 (directions): `DirectionsApi` reads `GET /api/map/directions`; `Directions.kt` turns it into steps, precision, step-free and walk, and `DirectionsText` writes each step in Spanish (tú) from the map's own names. An unknown `kind` is `Unknown`, an unknown precision is read as `Building`, an unknown step-free as `Unknown`. `DirectionsLoader` ends in Found, NotOnMap, Offline or Failed. No screen yet: PR 2 draws it, PR 3 adds when to leave | Merged as #344 |
| #301 PR 2 | `feature/kotlin-directions-screen` | Cómo llegar shows **Pasos** (default) and **Plano**: how exactly the map knows the room, the steps, and a "Sin escaleras" switch that asks the map again. `UNKNOWN` says "Aún no se sabe", never a step-free promise; no network, a 404 and a failure are each their own message. Only for a room that resolves; a class without room or building has no steps. The demo serves `/api/map/directions` per room (`EC-405`, `EC-508`, `MU-P2-SALA-COMPUTO-1`, each with a `.stepfree` file). Two usted strings of this screen now say tú. Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/como-llegar-pasos/` | Merged as #350 |
| #301 PR 3 | `feature/kotlin-when-to-leave` | **Cuándo salir** on Inicio's card: "Sal antes de las 18:11: son unos 4 min a pie hasta el edificio, sin contar el trayecto adentro." Said only for the class coming, when the class right before it that day is in another building (both `buildingCode` known), ends at most 90 minutes earlier (`MAX_GAP_MINUTES`; beyond that nobody knows where the person is), the target has a room, and the map gives `walk`; otherwise nothing. The contract's `walk` is building to building only (nearest footprint corners x 1.3 at 1.2 m/s): it does not count leaving the room, stairs or the door, so the time is a limit, never an arrival time, and no minutes are invented for the way inside. Pure in `Leave.kt` (`previousInOtherBuilding`, `leaveAdvice`, `leaveText`); `HomeDay` asks the map once per class on the card. A gap shorter than the walk is `LeaveAdvice.NotEnoughTime`, kept for Horario's warning (PR 4), not drawn on the card. The demo day has a second class in MU and one walk (MU to EC 405). Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/cuando-salir/` | Merged as #355 |
| #301 PR 4 | `feature/kotlin-schedule-walk-warning` | **Horario warns** when the gap before a class is shorter than the walk to its building: "Entre las dos clases hay 10 min y solo caminar hasta el otro edificio toma unos 15 min: es probable que llegues tarde." Softer than "you won't make it": `walk` is building to building only, so it is a likely-late hint, never a verdict. Same silences as Inicio (no room, same building, no `walk`, gap of 90+ min); a gap equal to or longer than the walk says nothing. Pure `walkWarnings` in `Leave.kt`; the ViewModel asks the map once per pair (`walkKey`) and the box sits above the axis, fixed (the axis opens at the current hour, so a header would scroll out of sight), and in the list and Semana before each day. Today, a class that already started gets none. The demo week now has the MU class on Monday like the demo day. Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/horario-aviso/` | Merged as #360 |
| #314 data | `bugfix/kotlin-semaphore-plans-read` | Part of #314: when only `GET /me/plans` fails, the semáforo stays (it is SINU's and does not need the plans); `SemaphoreData.plansRead` is `false`, which is not the same as having no plans. Planear and "+ Nuevo plan" say "No pudimos leer tus planes" and create nothing; `createPlan` refuses too. Loading again retries the plans. A 404 on plans no longer reads as "no program" | Merged as #364 |
| #314 reading | `bugfix/kotlin-reading-fixes` | Part of #314: the bottom bar's labels stop growing at 1.2x and the bar grows with the text, so "Semáforo" is whole and nothing is cut at the bottom; the end time and "Hueco de…" on Inicio use the soft text colour (5.2:1 or more in light and dark, was 2.7:1) and a finished class is no longer faded under 4.5:1; Semana says "…viernes y domingo"; the colour rail of a class row runs the card's full height; a room that SINU gives as a code (`P2-SALA-COMPUTO-1`) shows the name the map gives; the demo login offers "Sin rol" (`unassigned`). Inicio still shows the SINU code of the room: left for a later PR. Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/lectura-314/` (1x and 1.5x, light and dark) | Merged as #368 |
| #314 room name | `bugfix/kotlin-room-name-on-inicio` | Inicio says the map's name for a room SINU wrote as a code ("Sala de cómputo 1", not `P2-SALA-COMPUTO-1`) on the card and in "Tu día"; `HomeDay.askRoomNames` asks once per room and the code stays until the map answers. One function, `roomText` (ui/common), says the room for Inicio, Horario, the axis and the TalkBack descriptions; `mapRoomName` moved to `data/schedule`. With large text Horario's room line takes two rows so the building is not cut. Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/sala-nombre/` | Merged as #373 |
| #314 Planear safety | `bugfix/kotlin-planear-safety` | Part of #314: deleting a plan asks first, with the plan's name (`¿Eliminar «Mi plan»?`), from the plan menu and from the plan note; Cancelar deletes nothing. A 404 from the pensum or the eligible subjects is a failure to retry, not "no program"; only a 404 on the semáforo itself is `NoProgram` (as iOS #367). Android's Planear exists only on the canvas, so the Lista has no painting mode (a separate feature if wanted). Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/planear-eliminar/` | Merged as #377 |
| #314 Mapa | `bugfix/kotlin-map-314` | The last four points of #314, all on Mapa: the introduction is one line under the search (a visitor's line is when their pass ends); "N espacios de este piso todavía no están dibujados" is plain text in the neutral colour, with a chevron that says it opens the list; the floor selector scrolls to the chosen floor when it is cut or off screen (`floorChipToReveal`, tested). Cómo llegar already centres the room, with its neighbours, in the area under the card (`FloorViewport.focused`, #305), checked and left as it was. Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/mapa-314/`, with Inicio's finished class at 18:00 (legible in light and dark, 1x and 1.5x) | Merged as #384 |
| #379 PR 1 | `feature/kotlin-lost-and-found-data` | Lost objects, data layer (#379, part of #61), no screens yet: `LostFoundApi` (contract 1.0.3, member routes), models with no description, reason, e-mail or account of anybody else, `LostFoundRepository` and `LostFoundProblem`. Kept apart on purpose: 502/504 or a 503 without `Retry-After` is `Unavailable` (never an empty list), a 503 with it is `Busy`, the hand-in's 403 is one `CodeRejected` whatever the cause, 409 is one `Conflict`, 429 carries `Retry-After`. `handInArrival` and `claimArrival` decide a send whose answer was lost: "it arrived" only for an id that was not in the list read before the send, never for a look-alike; with no ids before, or a failed read now, nothing is affirmed. `DeliveryCode`, `HandInRequest` and `ClaimRequest` print no secret in `toString`. The demo serves the contract's examples (`get/post api/lost-and-found/...`, ids as `any`, a cursor answers the last page); `capture-demo-data.sh` makes them. The mock and the mockup are in `docs/design/mobile/ObjetosPerdidos.html` | Opened ready |
| #379 PR 2 | `feature/kotlin-lost-and-found-search` | Lost objects, entry and Buscar (#379, part of #61), stacked on PR 1: a "Más" row at the end of Inicio (only student, professor and staff, shown even when the timetable could not be read; a visitor or an account with no role never sees it), `LostFoundScreen` with category and building filters read from the API (never fixed names), cursor paging ("Ver más"), and the states loading, empty (4 wordings by filter), offline, unavailable, busy, forbidden and failed. An empty list only comes from a successful empty page. The demo now filters by `categoryCode` and `buildingCode` and pages in twos (`DemoLostFound`). Places read "Edificio · Piso · Espacio", never codes. One generic icon for now (per-category icons wait for the API icons); the Buscar / Mis reclamos / Entregados switch arrives with PR 3 so there are no dead tabs. Captures in `app/frontend/mobile/kotlin/docs/screenshots/objetos-perdidos-buscar/` | Opened ready |
| #379 PR 3a | `feature/kotlin-lost-and-found-claims` | Lost objects, the logic of claiming and Mis reclamos (#379), no screens yet, stacked on PR 2. `claimArrival` no longer asks for the claim to be open: a new id on that object proves it arrived, even if Reception rejected it meanwhile. `ClaimController` checks the contract's 10 to 500 characters before sending, ignores a second tap while one send runs, and after a lost answer reads the claims again: only a list that was read and lacks the new claim offers to send again, an unreadable one affirms and offers nothing. `MyClaimsController` lists (a failed read is never empty), pages, and retires a claim once at a time, reading the list again after any refusal so the screen shows where it really stands | Opened ready |
| #379 PR 3b | `feature/kotlin-lost-and-found-claim-screens` | Lost objects, the screens of claiming and Mis reclamos (#379), on PR 3a. A Buscar / Mis reclamos switch (Entregados waits for PR 5); tapping an object opens the claim form as a sheet (10 to 500 characters counted before sending, the button off while a send runs, one message for a `409`, the text kept). Every state of `ClaimFormState` has its own words: sent, checking, not sent (offers to send again), unsure (offers nothing but Mis reclamos) and already claimed. Mis reclamos says the state in words (En revisión, Confirmado, Rechazado, Retirado, Recogido), a rejected claim shows nothing else, retire asks first with a text for pending and another for confirmed, and a list that could not be refreshed says so (`staleProblem`) next to the retire note. The delivery code stays for PR 4. Captures in `app/frontend/mobile/kotlin/docs/screenshots/objetos-perdidos-reclamar/`; the unsure and stale ones were taken with a temporary patch that made the demo's lost and found calls fail, not kept | Opened ready |
| #379 PR 4a | `feature/kotlin-lost-and-found-delivery-code` | Lost objects, the logic of the delivery code (#379), no screen yet. `deliveryCode` reads the answer's `Date` header; `DeliveryWindow` takes the time left from the server's `expiresAt` minus that `Date` (so the phone's date is not an input: a phone an hour ahead does not expire a fresh code), with the contract's 10 minutes when either is missing, never negative nor above 10. `DeliveryController` shows a code only after a `201`, counts with the monotonic clock from the moment the answer arrived, drops the code on expiry or `clear()`, ignores a second tap, and a `409` is its own state with no code. `IssuedCode` and `DeliveryState.Shown` print no code. The demo now answers with `expiresAt` 10 minutes from the request and a `Date` header, instead of a fixed past date | Opened ready |
| #379 PR 4b | `feature/kotlin-lost-and-found-delivery-screen` | Lost objects, the delivery code screen (#379). A confirmed claim shows "Estoy en el mostrador"; the screen asks for the code only when tapped and shows it in one line ("6BTH 4WNC", smaller at 1.5x, in the text colour so it reads in the dark theme), with the time left (TalkBack reads only the minutes) and the code spelled character by character. While it is on screen the window is `FLAG_SECURE` (a capture is black, checked on the emulator); the flag is removed on leaving, and the code is dropped on leaving, on `onStop` and when the activity is recreated, so coming back from the background shows "Pedir mi código", never an old code. Expired and `409` have their own text. The view model builds the controller with `SystemClock.elapsedRealtimeNanos` **What is left of #379** (paused, nothing started): PR 5, "Encontré un objeto" (hand-in form with the code field last, all API categories, building/floor/space from the map, date not future and at most 30 days, one message for a 403, a 429 countdown announced once, 400 field errors, lost responses re-read through `handInArrival`), the third tab Entregados, and the "o entrega lo que encontraste" text in the entry row; TalkBack on a device for the whole of #379 | Opened ready |
| demo week | `feature/kotlin-demo-week-by-date` | The demo answers `GET /api/schedule/me/week` for the week asked for: the example's classes under the Monday-to-Sunday dates of the week `date` falls in (`DemoWeek`, as iOS did in #435). Without `date`, or with one that is not a date, it still answers the example as it was | Opened ready |
| #296 photo | `bugfix/kotlin-avatar-pick-296` | Picking a photo in Perfil: `decodePicture` no longer swallows the exception; it logs the type, the decoder's reason and the message without the picture's address (tag `KAppAvatar`). Two causes found on the API 37 emulator: a file cut short (`ImageDecoder$DecodeException`, error 2, "Input was incomplete") and a very thin picture (3000x1) whose decode size rounded to 0 (`Dimensions must be positive`). The second is fixed (`pictureTargetSize`); both now say what is wrong with the file (`PictureProblem`: damaged, too small, unreadable). A valid JPEG, PNG and WebP open Ajustar. Screenshots in `app/frontend/mobile/kotlin/docs/screenshots/foto-perfil-296/` | Opened ready, tests, lint and demo build green, checked on the emulator |

Tests: 371 on `feature/home-full-day` (2026-12-24); 355 on `develop` at `449e0c4`, 312 at `f660059`; before #308 it was 186; 200 with #267, 193 with #274, 205 with #286, each counted on its own branch.

## Waiting on Brian

- **Do not merge #279** (Dependabot, Gradle group). Like #264 before it, it brings Compose BOM 2026.12.00, whose
  Compose 1.13 needs compileSdk 37.1, so `checkDebugAarMetadata` fails. #264's other bumps passed on their own.
- **#270 (compileSdk 37.1 and the Compose BOM)** needs the Android 37.1 SDK platform. This Mac has only
  `android-36` and `android-37.0`, and no `cmdline-tools`, so an agent cannot install it. In Android Studio:
  Settings → Languages & Frameworks → Android SDK → SDK Platforms → "Show Package Details" → Android 37.1. Optionally,
  SDK Tools → "Android SDK Command-line Tools (latest)", so agents can install SDK packages later. The team's
  Android Studio must still open AGP 9.5 (#202).
- Merging #267, #274 and #286.

**Decisions in #313's first part** (iOS #334 follows the same rules and words):

- The axis runs from the first to the last class of the **week**, in whole hours, so swiping between days will not
  move the hours. 72 dp an hour: SINU's 45-minute block is 54 dp and still holds a name and a room.
- Things that coincide share a row, but SINU never lets two classes cross: only an event or a club meeting, once
  those exist, can coincide with a class. Nothing of that exists yet, and the samples have no crossing classes.
  In 2 días a shared row is narrow, so it shows the room number and no building.
- **#293, the sede in the rows:** rows no longer show the sede at all, because it was the same on every row and does
  not say where to walk. The building from the map shows next to the room once the room resolves ("Salón 405 ·
  Edificio Central"); until then, and when the map cannot place the room, the row says only the room. The class
  sheet keeps the sede as its fallback. One map query per building and room, as for the card (#274).
- The line of "ahora" and today are read again every minute while the screen is in front and when the app comes
  back; a person who was on today when midnight passes moves to the new today (`ScheduleViewModel.refresh`).
- Text at 1.3x or more takes the list in place of the axis; the list shows the building too.
- The strip of days takes the screen's width, not its margins, so seven 48 dp targets fit; today is a dot, not a colour.
- The card, the strip and the column headings stay fixed; only the axis scrolls, and it opens at the hour of now
  (an empty day opens at the top, with "Sin clases" next to the headings). With large text the whole page scrolls.
- A building the map could not answer (no network, a failure) is asked again the next time the day is drawn; one it
  answered that it does not know is not.
- **Second part, not started:** Semana skips the days with no classes and says so in one line, a horizontal swipe
  moves a day (across the week's edge), and the chosen view is kept.

## Pending decisions

- "Sin rol" cannot be seen in the demo: `user.openapi.yaml` has no `unassigned` example. Adding one is a Backend
  (contract) change. Until then, unit tests cover it.

## Next

- **#311, the semáforo as a canvas** (parent #310): pure functions (#319), canvas (#321, #322) and Planear (#326) are
  merged; what is left is checking pinch, smoothness and TalkBack on a real phone (#314 also holds the large-text
  bottom bar, which clips). The prototype is `docs/design/mobile/Semaforo-lienzo.html`.
- **#379, lost objects on Android** (parent #61), approved plan in five pull requests: 1 data layer (this one), 2 the
  entry (a row at the end of Inicio, only for student, professor and staff, shown even when the timetable could not be
  read) and Buscar, 3 claiming and Mis reclamos, 4 the delivery code with `FLAG_SECURE`, 5 handing in and
  Entregados. The mock-up with its light and dark captures is `docs/design/mobile/ObjetosPerdidos.html`. **Notices are
  not part of it:** Android has no inbox, no notification settings and no push, so the `LOST_AND_FOUND` topic and the
  `CLAIM` and `HANDED_IN_ITEM` targets wait for their own issue. The contract has no `GET` of one object or claim (a
  detail is the list's row) and no photos in 1.0.3.
- **#312, Inicio shows the whole day:** in flight on `feature/home-full-day`. After it: #313 to #315 of #310.
- **#313, Horario on a time axis:** the first part (Día and 2 días) merged as #336; the second (Semana, swipe, the
  remembered view) is in flight on `feature/kotlin-timetable-week-swipe`. **Semana is a list, not columns:** at
  360 dp seven columns are about 45 dp wide, where a subject's name does not fit even in two lines, and the room
  and the hours do not either; the list reads whole and is what iOS #334 does. Swiping in 2 días from Saturday or
  Sunday goes to Monday (forward) or Friday (back), as iOS. Only the view is stored, so the app always opens on today.

The Tercera entrega (#234) was on 2026-11-20. Open issues for this area:

- **#270:** compileSdk 37.1 and the Compose BOM. Done on `chore/compile-sdk-37-1`; replaces Dependabot's #291.
  Everyone who builds the app needs the Android 37.1 platform.
- **#251 and #293:** the building of a class's room. Inicio and the class sheet have it (#274), and the rows of Día
  and 2 días (#336) and of Semana's rows (#313's second part).

---

## Small debt, no issue yet

- The demo timetable has a single sample week with three classes, so the axis shows no overlap and no 45-minute
  class there; the screenshots of #313 added temporary classes to `week.json`, which are not committed.
- Changing the profile photo fails with "No pudimos cambiar la foto" on the `Pixel_6` emulator run without a window,
  with and without #270's dependencies (2026-12-23). Not tried with a window or on a phone.
- Compose BOM 2026.12.00 deprecates `VisualTransformation` (the visitor code field) and the `Slider` overload used
  to crop the photo: 8 compiler warnings per variant, no change in behaviour.
