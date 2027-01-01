# Swift State

> Owner: Swift. As of 2026-12-30. Start with "Handover"; the sections below it are the history up to 2026-12-25 and
> parts of them are out of date (sign-in, CI, "Next").

---

## Handover (2026-12-30)

The KApp project coordinates the work from this date. iOS is paused until Brian is home with their iPhone connected.

**Open:** PR #560 (`feature/swift-living-k`), ready, not merged. It carries #558 (floating bell, K and avatar) and
brings Inicio in line with `docs/design/mobile/Inicio-en-vivo.html`, with the K acting out the state. Core approved
`c5dde7b`; the only commit after it is this note. #553, #556, #562 and #563 are in `develop`.

**Checked:** all 863 unit tests and 28 demo UI tests passed before the last change (after adjusting two map height
expectations and re-running them); after it, 78 affected unit tests (one skipped) and the Inicio captures. GitHub's
iOS job was still pending when this was written. Never tried on a real phone.

**Next:** Brian reviews the app page by page, only iOS, correcting with Swift directly; one PR per page, not one per
detail. After a page is polished, Android copies it.

**Differences from the prototype, on purpose:** no events, "today at the university" or bell count (no service gives
them); no "Mis objetos y reportes" or "Personalizar la barra" (#499); 24-hour times; no "Mañana" card; the map's
CC BY credit is at the foot of Inicio.

**Known problems**
- `KFlags.animatedK` is on for phone testing: the university's permission is needed before publishing.
- Reduce Motion and the K pausing off screen have no automatic test.
- The `ios` path filter of `ci.yml` does not include `docs/design/map-style.json`, which the iOS tests read.
- #477 (photo that once never arrived) was not reproduced. Open Swift issues: #135, #297, #310, #496, #499.
- Parked, local only: `chore/ios-skip-tested` (90f8171), a sketch to skip the iOS job for contents already tested.

**Local testing rules:** one simulator at a time (`lockf -k /tmp/kapp-simulator.lock xcodebuild test
-parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO`), only affected tests (the Mac overheats; full suites run on
GitHub), then shut the simulator down and delete your own derived data. `TEST_RUNNER_…` variables go before the
command, in the environment, or the screenshot tests skip.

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

236 unit tests pass on the simulator (iPhone 18 Pro, Xcode 27.3). The old `feature/mobile-swift` branch is a read-only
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

## The iOS demo (#424)

The `KApp Demo` target runs with no server on the data Android's demo carries; how it works and how to install it on an
iPhone with a free Apple account (iOS 17 or later) is in
[`app/frontend/mobile/swift/README.md`](../../app/frontend/mobile/swift/README.md), "The demo build". Merged or in
review: the target and routes (#428), search and rooms (#431), the strip, "Sin rol" and the smoke test (#434), the
fixed day and re-dated weeks (#435), the install guide (#437), lost and found reads (#438). Plans that change
while the app runs (#443: create, move with the contract's rules, delete; they start again on sign-out). The
lost-and-found desk in memory (#451: claim, withdraw, delivery code only for a confirmed claim with a `Date` from
`AppClock`, hand in with the fixed example Reception code `K7QM2XRP`). Damage reports in memory (#461: look by place,
join and leave, send, Mis reportes, withdraw; examples without names, in places of the map). The visitor's day
pass (#471, single use `KL-V-7K2M-QX9P`, `KL-V-USED-PASS` and `KL-V-LATE-PASS` for the two `409`; it starts over with `auth/logout`,
with `POST auth/microsoft` and when the app opens again, since leaving a visit is not heard). The demo is complete for #424: reads, plans,
lost and found, damage reports and the visitor's pass all answer from memory.

---

## Pending decisions

- **The sede in the week rows** changes to the map's building name once a class is opened: one decision with Kotlin,
  #293, that #313 can settle.

---

## Next

One purpose at a time, in this order:

1. **#131, the semáforo as a canvas**, in six PRs of 100–400 lines each, in this order (Core approved the plan):
   1. Models and `SemaphoreService` for semaphore 2.0.2, with contract-decoding and request-shape tests. Done in
      this PR (`SemaphoreModels.swift`, `RemoteSemaphoreService`, `SemaphoreContractTests`); `semaphore` joins the
      `ios` filter of `ci.yml`.
   2. Pure functions, no UI: prerequisite graph and chains, lanes (rows), semester taken. Port of Kotlin #319 with
      the **same test cases** as `SemaphoreChainsTest`, `SemaphoreLanesTest` and `SemesterTakenTest`, so both
      clients agree. Done in this PR, in `KApp/Features/Semaphore/`: `PrerequisiteGraph`, `layoutLanes`,
      `canvasLinks` and `CanvasGeometry`, `buildSemaphore` with `studentPeriod`, and `semesterTaken`. The status a
      card is drawn with is `DrawnStatus` (eligible and blocked split `PENDING`); `CourseStatus` stays what the API
      says. The real 1015 pensum test reads Kotlin's demo asset by path, so both clients lay out the same file.
   3. Viewport (pan, zoom, "Todo", fling) and semester colours, pure and tested. Done in this PR:
      `CanvasViewport` (with `CanvasMemory`, `CanvasBox` and `boxAt`) and `FlingTracker` in
      `Features/Semaphore/`, `SemesterColors` (ten pairs light and dark, the same as Kotlin's, neutral for an
      unknown semester) and `romanSemester` in `DesignSystem/`. Units are points: the SwiftUI canvas uses
      `density = 1`. Colours are `0xRRGGBB` numbers until the canvas draws them; the dark values of the semáforo
      states are still PR 4's.
   4. The SwiftUI canvas: fixed semester columns, lines, boxes by zoom level, and a Lista for VoiceOver and large
      text. Dark values for the semáforo states are chosen here. Split in two, as Core asked:
      - **4a, done in this PR:** `SemaphoreModel` (reads the semáforo, the pensum and `eligible`; no plans yet),
        `SemaphoreCanvasView` (one scaled layer, headings fixed at the top, one continuous line per prerequisite,
        drag with fling, pinch, double tap, a zoom bar), `CourseBoxView` and `SemaphoreStyle` (filled is passed, a
        ring is in progress, an outline is ahead, red with a cross is failed; light and dark pairs tested at 4.5:1),
        `SemaphoreView` and the Semáforo tab. A segmented control switches the colour between semester and status.
        The canvas text keeps one size by design: Dynamic Type and VoiceOver are the Lista's job. Until it lands,
        each box carries a VoiceOver label (name, status, credits, semester; never `pensumItemCode`).
      - **4b, done in the next PR:** `SemaphoreListView` (every semester a section, every course a row with name,
        status, credits, semester and "Exige antes", from the pensum's prerequisites; names never cut) and
        `SemaphoreMode`: the Lista opens by default with VoiceOver or an accessibility text size, and the student's
        own choice (`Vista`: Lienzo or Lista) wins. The notice and the pickers scroll with the list. An unknown
        status is said as SINU wrote it (`SemaphoreStyle.text`); "Otro estado" only when SINU gave no text.
        Canvas fixes: a fling stops on any touch, a zoom button, a double tap and on leaving, and no extra step
        after a cancel.
      - Captures: `SemaphoreScreenshots` draws the screen from Kotlin's invented demo student on the real 1015
        pensum, with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`; without it the tests skip.
   5. Tap a card, light its chain, "Abre N materias". Done in the next PR: a tap on the canvas selects the course
      under it (`boxAt`, 44 pt minimum touch; empty canvas lets go), a double tap still zooms (the single tap waits
      for it), everything outside the chain fades to 16% and only the lines inside it stay lit, and the canvas
      glides so the course is not left under the card. `ChainCardView` says name, status, credits and semester,
      "Exige antes", and "Abre N materias" (singular for 1, "No abre otras materias" for 0); on the Lista a row
      opens it as a sheet. `SemaphoreModel.selected` is kept until the student lets go or a refresh no longer
      has the course. Not ported: Kotlin's "Ver detalle" button, since iOS has no detail sheet yet. "1 crédito"
      is singular everywhere (`SemaphoreStyle.credits`).
   6. Planear: palette, painting, undo, warning on a prerequisite, one `PUT .../placements/{item}` per tap. In two PRs:
      - **6a, the model (this PR, no screen yet):** `PlanPainting` (`paintOutcome`, `orderWarnings`, `orderNotice`,
        `plannableLevels`, `allowedLevels`) and `PlanPainter`, the same cases as Android's tests. Taps go through one
        first-in-first-out queue, and Deshacer is in that queue too, so two quick taps never read the same old plan
        and two undos never take back the same step. One write per tap, in order. `SemaphoreModel` now reads the
        plans and applies a write only after the server accepted it, so a failed write (`WriteResult`: refused, no
        network, failed) leaves the screen on what was saved and says so in `notice`. A passed, current or failed
        course never moves (`refused`); an order warning warns and never blocks. The first use creates the plan.
        A plans read that fails (offline, 404, anything) leaves the original semáforo and sets `plansUnread`,
        which is not "no plans": Planear reads them again and, if that fails too, says so and creates nothing.
        Only the 404 of `mySemaphore` means there is no semáforo. Creating and deleting a plan say what happened.
        `SemaphoreData(plan:)` draws a plan; `showOriginal()` draws the pensum as published.
      - **6b, the screen (this PR):** `PlanBar` (the plan being looked at: "Pensum" is always in the menu, any
        plan, "Nuevo plan", "Eliminar este plan"; Planear / Listo; Deshacer), `PlanPalette` (the semesters from the
        student's next one to one past the furthest the plan uses, each with its live credits; at most xxxLarge so
        it never covers the controls, and VoiceOver reads its hint). Planear works on the canvas **and on the
        Lista**: with it on, a tap or a row paints the course with the chosen semester instead of opening its
        card. While it is on, the notice and the palette live in one opaque floating panel (`PlanPanel`, its real
        height measured, capped at xxxLarge); on the canvas Deshacer and Listo sit on the "Plan: …" row, in the Lista
        they are in the panel, so they are on screen wherever the list is scrolled. Before the first tap the panel
        says what to do. The Lista does not jump to the painted course (someone painting several in a row would lose
        their place); the notice, shown in the panel for good taps too ("«X» quedó en el semestre IX"), says where
        it went, and a row out of order is marked with a triangle and its own sentence (the lines exist only on the
        canvas, so only there does a notice say "la línea quedó en rojo"). The panel's order warning is two short
        lines; the long sentence is on the row. While painting, the test-data notice is one line.
        Deleting a plan asks first, with its name. Every tap is announced to VoiceOver, the good ones and Deshacer
        too ("Deshecho: «X» volvió al semestre IX"); the announcement holds what happened and the screen words it
        by the arrangement shown, and a repeated sentence is announced again. A line left in the wrong order is solid, red, 5 pt with a triangle mark, never dashed. What a tap came
        to is said in a notice and announced to VoiceOver (`PlanNotice.text`, always "tú", never a server sentence).
        A missing pensum or eligible list is a failure to retry, not "Todavía no tienes semáforo". Captures in
        `docs/screenshots/planear/` (canvas light and dark, Lista, large text). Not tried with real fingers or with
        VoiceOver on a device.

   7. **Electives (#369), done in this PR:** the elective of a slot SINU has not filled is chosen from this semester's
      bank (`GET /api/catalog/pensums/{code}/electives`, read once when a picker opens). `ElectiveBank` is
      `notAsked / loading / ready / failed`: **an unread bank is not an empty one**, the picker says it could not be
      read and offers "Intentar otra vez" (`SemaphoreModel.loadBank`). The choice is saved as `electiveSinuCode`
      of the placement; the slot keeps its `pensumItemCode` and never moves by being chosen
      (`PlanPainter.choose`, in the same queue as the taps, one step for Deshacer: an earlier choice comes back,
      one no longer offered too). Taking it away resets a slot that did not move and leaves a moved one where it is.
      Moving a slot keeps its choice, and `electiveOffered` is read from the bank when it was read, else kept from
      the plan's own word, so a move never forgets that the choice is no longer offered. A choice no longer offered
      is kept and said ("Ya no se ofrece este semestre. Se conserva hasta que elijas otra.") on the card, in the
      Lista row (triangle + text) and in VoiceOver. It is chosen from the card of the slot ("Elegir una electiva";
      with no plan shown the same button only reads the bank) and, while painting, from a button in the panel after
      a slot is painted with none: never forced. Outside Planear the result (and a failed save) shows in the picker, which stays open, on the card and in `PlanBar`, each with Deshacer; the step is kept even if Planear was never on. The picker is a sheet (over the Lista's card sheet when that is up).
      Logic in `ElectiveBank.swift` and `SemaphoreModel`; views in `ElectivePickerView.swift`; tests in
      `ElectiveTests`; captures in `docs/screenshots/electivas/`.
      **For the map session (#197):** nothing here touches the map. The semáforo is complete on iOS apart from what
      real devices will show: it was never tried with real fingers or VoiceOver on a phone. `SemaphoreModel`,
      `SemaphoreView` and the files in `Features/Semaphore/` are Swift's; a new tab or feature goes in its own folder
      under `Features/`, as Horario and Semáforo do, and is wired in `KAppDestination`. Tests run with
      `xcodebuild test -scheme KApp -destination 'platform=iOS Simulator,name=iPhone 18 Pro'` (about 290 pass);
      captures with `TEST_RUNNER_KAPP_SCREENSHOT_DIR=<dir>`; the GitHub iOS job stays pending (no `xcode-27` runner).

   Read before PR 2 (Kotlin, `data/semaphore/`):
   - `PrerequisiteGraph` reads only the pensum's own `prerequisites`. It drops codes that are not in the pensum and
     self-references, de-duplicates, and survives a cycle (breadth-first `reach` with a `seen` set, never recursion).
     `chain(code)` is upstream + downstream + itself; `opens(code)` is the size of downstream ("Abre N materias").
     Since #338 an **elective slot can be a prerequisite**, named by its `pensumItemCode`: it is a normal node.
   - Lines come only from the API's prerequisites, one kind, continuous. Nothing is drawn from a course name or code.
   - `layoutLanes`: a chain starts at each unseen course and follows the first direct dependent (in pensum order)
     that is unseen and at a higher `level`. Bands, in order: fixed chains, elective slots, then the pensum's last
     area on its own. Inside a band a chain takes the first lane whose spans do not overlap, else a new lane. Rows
     are floats: half a row of air between bands. Deterministic. Columns are the pensum's `level`, never a plan's.
   - `semesterTaken` counts the student's own semesters from the distinct `period`s SINU gives, sorted. Passed or
     in-progress: the position of its period. Ahead: current semester + (drawn level − current level); a failed
     course is drawn in the next period, so it gets that number. A course left behind and unplanned, or past with no
     period, gets **no entry** and is drawn neutral, without a number. `currentSemesterNumber` is nil when a course
     is in progress with no period: nothing ahead is counted by guessing.
   - Kotlin's `SemaphoreItem`, `buildSemaphore` and `StudentPeriod` (join of pensum, semáforo and plan, the plan
     moving `level`) live next to these; PR 2 needs their iOS equivalents.
   - `status` stays a `String` and is read with `CourseStatus(rawStatus:)`; an unknown one is `.unknown`, counts as
     not passed and shows `sinuStatus`. `weeklyHours` is `Double`. A shown code is `sinuCode`, or the name when it
     is null; `pensumItemCode` is never shown. `source == "TEST"` must say the data is not real.
   - Writes: only plans and placements exist. No route writes a status or a grade.
2. **#197, the map, in five PRs** (Core approved the plan on 2026-12-25; the Lista comes before the tab is wired, so
   nobody on VoiceOver or large text gets a canvas they cannot read). Port of Kotlin #196, #200, #206, #217, #219 with
   the same test cases:
   1. **Models, service and cache. Done (#383):** `MapModels.swift`, `MapService.buildings()` and `floor(...etag:)`,
      `APIClient.conditionalRequest` (a `304` is `.notModified`, not an error) and `FloorRepository`. A floor is held
      by its `ETag`; offline shows the last copy read, marked with when it was read (`FloorReading.savedAt`); a `404`
      is not found and forgets the copy; a `500` is not passed off as a saved copy; a `304` with nothing held is never
      an empty floor. Reading is forgiving: a space of a type, category or shape the client does not know is kept,
      listed if it cannot be drawn, and never fails the floor. The copy lives in memory only, as the contract says the
      map is read online: "saved" means "read earlier in this run". No copy on disk.
   2. **The style and the pure functions. Done in this PR**, in `Features/Map/`: `MapStyle` (with its copy of
      `docs/design/map-style.json` as a bundle resource; `MapStyleTests` fails when it differs from the original),
      `FloorIcons` (the `sfSymbol` of `typeIcons`; a type with no entry, or a symbol this iOS lacks, draws no icon),
      `FloorLabels` (text, anchor, size, placement without collisions), `FloorViewport` (fit, zoom, focus, double
      tap) and `Building.startFloor`. Same cases as `MapStyleTest`, `FloorIconsTest`, `FloorLabelsTest` and
      `FloorViewportTest`. Type names that SwiftUI also has (`StrokeStyle`) are `MapStroke` here. A read asked with
      `If-None-Match` ignores the system's disk cache, so a copy the system saved never passes for freshly read.
   3. **The floor canvas. Done in this PR**, in `Features/Map/`: `FloorPainter` (draws only from the API, in the order of
      the style's `layers`; a layer it does not know is skipped; icons and labels placed together), `FloorPalette`
      and `FloorCanvasView` (SwiftUI `Canvas`: drag, pinch, double tap, + and - of 44 points, a tap hands the space
      under it to `onSelect`, `focus` opens on a space). Labels follow Dynamic Type up to 1.6x; past that the Lista
      (PR 4) is the way to read. The canvas is one VoiceOver element ("Plano de ..."). **A drag can no longer lose the
      floor** (`FloorViewport.kept`: the middle of the view stays over what is drawn, so every corner can be reached). Android's `panned` has no limit:
      proposed to Core for both. Captures of EC P1 (traced outline), EC P3 (none) and MU P1, light and dark, fitted
      and zoomed, in `docs/screenshots/mapa/`; `MapScreenshots` also checks the pixels (category fills, no box on
      a background when there is no outline). Not connected to the Mapa tab: that waits for the Lista.
   4. **The Lista for VoiceOver and large text. Done in this PR**, in `Features/Map/`: `FloorListing` (pure: every
      space of the floor, drawn or not, grouped by the contract's categories in the order a person looks for them,
      named by door code else name, never `code`; numbers sort as numbers; the spaces nobody has identified are kept
      apart and counted; search by door code, name, type or alias, ignoring case and accents) and `FloorListView`
      (rows wrap and never cut, 44 points at least, one VoiceOver element per row: "name, type, en Piso 1, todavia
      no esta dibujado en el plano"; a space not on the plan says only that). `FloorSpace.aliases` is read now.
      The search field is fixed under the title (it never floats over a row); a type that repeats the title or name is not said twice. Captures in `docs/screenshots/mapa/` (`piso-lista-*`, light, dark, large text and a typed search). Not on the tab yet.
      Pinch and drag now compose in `FloorViewport` (pure, tested in the three orders of ending): see PR 5a.
   5. **The Mapa screen. Done in this PR, and connected to the tab:** `MapModel` (buildings, building, floor, the space
      whose card is open; states loading / failed / loaded for buildings and none / loading / loaded / notFound /
      failed for the floor, so an unread floor is never "empty" and a `404` is not a connection failure; opens on
      the first building with floors at its start floor; a slower answer for a floor already left is dropped),
      `MapView` (building and floor menus, Plano / Lista switch with the Lista by default under VoiceOver or accessibility
      text and when nothing is drawn, saved-copy note with its date, retry, space card that says when a space is not on
      the plan) and `MapMode`. Captures `pantalla-mapa-*` in `docs/screenshots/mapa/`.
      The map is read online; the only copy is the last floor read while the app runs (no disk copy).
   **Search the campus and "Como llegar" (#409), four PRs in order:** 1. Search from Mapa (this PR: `CampusSearch`,
   `CampusSearchModel` with a 350 ms pause, 2 characters, the older request cancelled, one state per ending;
   results by building and floor name, never `code`; shortcuts from `GET /api/map/space-types` by the types the
   style draws; a result opens its floor with the space selected and centred, or in the Lista when it is not drawn;
   `MapModel.open`). 2. "Como llegar" from Inicio and Horario (done in its PR: the class sheet's button opens the room the map answered, in Mapa, through `MapModel.open(SpaceTarget)`, the same call a search result uses; no room, a room the map does not have and a map that did not answer are three different sentences, the last with Reintentar). 3. The directions screen (done in its PR: `GET /api/map/directions` read forgivingly into `Directions`; `DirectionsText` has the same sentences as Android; `DirectionsModel` keeps one state per ending: loading, steps, `404` = the map has no steps, offline and failed with Reintentar; "Cómo llegar" and the "Sin escaleras" switch live on the space card of Mapa; an unknown stair answer is never a promise; the wing is written as "ala X" because the floor plan has no wing names yet; captures `indicaciones-*` in `docs/screenshots/mapa/`). 4. When to leave (done in its PR, same rules as Android's `Leave.kt`: Inicio's card says "Sal antes de las 9:26: son unos 4 min a pie hasta el edificio, sin contar el trayecto adentro." only for the class coming, when the class right before it that day is in another building (both known), ended at most 90 minutes earlier, the target has a room and the map gives `walk`; Horario warns "es probable que llegues tarde" when the gap is shorter than the walk, above the axis and in the list, never for a class already started today. `walk` is building to building, so the time is a limit, never an arrival. `Leave` is pure, `Walks` asks the map once per pair and room and is shared by Inicio and Horario; `MapService.walk` reads `GET /api/map/directions?fromBuilding=`. A failed answer says nothing and is asked again later. Captures `cuando-salir-inicio-*` and `horario-aviso-*` in `docs/screenshots/mapa/`).
   Search and "Como llegar" are for another session.
3b. **Damage reports (#417, contract 1.0.0), started:** PR 1 is only the mockup `docs/design/mobile/ReportesDanos.html` (light and dark, for both apps: entry from Inicio and the Mapa space sheet without a new tab, look first, join/leave, empty vs. could-not-read, the form and its 409/429/503 refusals, a lost answer, Mis reportes and withdrawing). **Data layer (PR 2, no screen yet):** `RemoteDamageReportService` (categories, open reports by place, my reports, create (a `201` only), join/leave, withdraw), `DamageReportProblem` (a `409` keeps the server's own sentence, since the contract sends one code for several causes and the app never compares text; waits are said in hours and minutes, never by the second above an hour), `DamageReport` (`description` is `nil` for another person's unvalidated report: the screen says "en revisión"). The place filter never skips a level. `ReportSendModel` checks the form first (10 to 500 UTF-16 units after trimming), reads my reports before sending and sends nothing if that fails, confirms a lost answer by a new id, never resends from `unsure` (`recheck()` only reads) and counts a `429` with the monotonic clock. `Arrival.ofNew` is now the one check shared by claims, hand-ins and reports. Joining and leaving are idempotent: a lost answer may be repeated and the screen adopts the `affectedCount` and `affectedByMe` that arrive. **Place and open reports (PR 3):** `DamageReportsView` (not yet reachable from Inicio: the row is connected in the PR that can send; the model is born with the workspace for student, professor and staff): building, floor and space from the map (the space optional: if the map cannot list them the screen goes on with the floor), then the open reports at or below that place. `DamageReportsModel` never reads with no building (it would be the whole university's list; tested), a new place starts again and an answer for an older place or a cancelled read never replaces the newer one, "Ver todo el piso" drops only the space and reads again. "Esto también me afecta" and "Quitarme" adopt the `affectedCount` and `affectedByMe` the server answers, and a list read before that answer does not undo it (answers are numbered; a list adopts those that arrived after it was asked). Another person's unvalidated text says "Su texto está en revisión por mantenimiento"; your own report and a closed one offer no join; a refused join shows the server's sentence under that report and reads the place again on a `404` or `409`; when the report has left the list the notice is drawn above it with its category (it never says why a report closed: the open list cannot tell); a join whose answer was lost says "No supimos si tu cambio quedó" (joining and leaving are idempotent), and "tu marca sigue como estaba" only goes with a `429` or a `503` with a wait; a new place hides the old place's reports at once, the map's floor plan never holds the list; a `429` blocks joins for the wait and says how long. Captures `reportar-*` in `docs/screenshots/reportes-danos/`. Not yet: sending, the "Reportar / Mis reportes" switch, and the entries from Inicio and the Mapa space sheet (sending and Mis reportes come first).
**Sending (PR 4):** the "Reportar un daño" row is back in Inicio's "Más" (student, professor, staff), and `DamageReportsView` ends in "Ninguno es el mío · Reportar uno nuevo" (or "Reportar un daño" when the place is empty); if the place's reports could not be read it offers "Reportar de todos modos" and the form opens with a warning strip. `ReportSheet` over `ReportSendModel`: category (from the API), place (starts where the person was looking; building, floor and space from the map) and text of 10 to 500, each error under its field with VoiceOver on the first; the text stays through every refusal and closing asks first. A `409` shows the server's sentence under "No pudimos enviar tu reporte", and "Enviar" waits for a change of category or place (typing does not lift it). After an unresolved send, a `409` first reads my reports: a new id is `sent`, none shows the `409`, unreadable is `unsure` (tested). A `429` is announced once with its wait in hours and minutes. Captures `enviar-*` in `docs/screenshots/reportes-danos/`. Not yet: Mis reportes, withdrawing, the "Reportar / Mis reportes" switch (it comes with Mis reportes, so no empty tab) and the Mapa entry. `PickerField` (HandInView) is now internal so both forms share it.
**Mis reportes and withdrawing (PR 5):** the screen is now "Reportes de daños" with a "Reportar / Mis reportes" switch (segments; a menu at accessibility sizes, like Objetos perdidos). `MyReportsModel` reads my reports in any state: a failed read says "No pudimos leer tus reportes" and is never "Aún no has reportado nada" (only a `200` with none says that); a dismissed report shows "Motivo: …"; a state the app does not know says "Estado sin leer". "Retirar reporte" is offered only when the contract allows it (mine, `REPORTED`, nobody else joined) and asks first ("¿Retirar este reporte?" / "Conservarlo"). A `409` shows the server's sentence and reads again; a `404` says it is no longer available; a lost answer is confirmed by reading: seen `WITHDRAWN` is done, still there says "No se retiró", unreadable says "No pudimos confirmar…" (never assumed). The sent state and the `409` hint offer "Ver mis reportes". Adjustments to #452: "Ninguno es el mío · Reportar uno nuevo" now comes after "Ver más", and the `409` hint no longer assumes the cause ("Si es por la categoría o el lugar, cámbialos y vuelve a enviarlo. También puedes revisar tus reportes abiertos."). Captures `mis-reportes-*`. 
**From the Mapa (PR 6, closes #417 on iOS):** the card of a space has "Reportar un daño aquí" (only when `workspace.damageReports` is not nil, so only for a role that can report). It is presented from the card's own sheet, so coming back leaves the same building, floor and space open on the Mapa. It opens `DamageReportsView` with building, floor and space already chosen: the space's open reports first, never the form (looking comes before sending). A withdrawal confirmed by reading after a lost answer now also counts in `withdrawals`, so the place's list is read again on returning to "Reportar". Captures `mapa-*` in `docs/screenshots/reportes-danos/`.
**Visitor day pass (#456), PR 1: data and model, no screen yet.** `RemoteVisitorPassService` posts `/auth/visitor-passes/{code}/redeem` with no token (`APIClient.rawRequest` gained `authenticated:`, default true). `VisitorPassProblem` tells the two `409` by `details[0].issue`, never by the sentence; `404`, `429` (with its wait) and `400` have their own cases. **A lost answer is not a failure:** a dropped connection, a `5xx` or a `200` that cannot be read is `outcomeUnknown`, because the code works once and cannot be read again. `VisitorPassModel` keeps what was typed so the person can try again, and if the next try for the same code answers `already-redeemed` it says the first one may have used it and to ask reception for another code (another code does not say it). `VisitorPassForm` holds the contract's rules (document 4–20 letters and digits, name 1–120, the five kinds of document, code `KL-V-XXXX-XXXX` without `0 O 1 I`, grouped as reception reads it). The document and the name are personal data (Ley 1581): memory only, `wipe()` empties them when the form closes or the pass is redeemed, nothing is written to disk or logs. `VisitorPassEnd` gives Mapa's "hoy"/"mañana" and the time. Not yet: the form, the way in from the login and Mapa's line (PR 2); the demo's answer is Swift 2's.
**Visitor day pass (#456), PR 2: the form and the way in.** The login has "Visito la universidad: entrar con un código" (only where the build has a visitor-pass service), which opens `VisitorPassView`: code (grouped as typed), kind of document, number and name, each error under its field, what the data is for and that it is deleted after 30 days. The form does not close while sending (no X, no drag): the answer would find an emptied form. `wipe()` bumps an epoch, so a failed answer that arrives after it writes nothing and a `200` still hands the token over (the pass is spent). Name and number are counted in UTF-16 units, like the service. A pass opens Mapa alone, never asks for a profile, survives closing and opening while the token is good, and when it ends (`checkVisitorPass()` on every return to the foreground, or found over at launch) the login says "Tu pase de visitante terminó…" without trying to renew (tested). Mapa says "Tu pase de visitante termina hoy/mañana a las HH:mm." Captures `visitante-*` in `docs/screenshots/visitante/`, invented data only. Not yet: the demo's answer (Swift 2), the profile photo (its own issue).
**Profile photo (#459), PR 1: data, no screen yet.** `LocalAvatar` keeps one pair of JPEGs per account (the 512 px photo and the original it was cropped from) in the app's own Application Support folder, so another account on the same phone never sees it; what is written is encoded again from pixels, so no location, camera or date goes with it; the folder and files are left out of the iCloud backup and protected until first unlock (Android does not exclude its `avatars/` yet: Kotlin issue opened). A save changes both files or neither (both are written to temporaries first and put in place together, the old original goes back if the photo cannot be); `remove` says whether both are gone. `PictureReader` flattens transparency once, on white; it reads a picked file as a thumbnail of at most 1600 px made while reading (the whole picture is never decoded), with the EXIF orientation applied, and refuses a picture that is damaged (ImageIO calls a cut-short file complete, so the file is mapped and walked by its structure to a JPEG's end marker or a PNG's `IEND`, so data after the picture, like a motion photo's video, is fine and an EXIF thumbnail's own end does not hide a real cut), too small (shorter side under 64 px) or unreadable, each with its own reason; nothing is logged. `AvatarCrop` is the framing arithmetic of Android's `AvatarCrop.kt` (zoom 1 to 4, never past the picture's edge). Not yet: Perfil's sheet, Ajustar, Inicio's photo (PR 2); the server's `avatarUrl` is out of #459.

**Profile photo (#459), PR 2a: Ajustar and the model, not yet reachable from Perfil.** `AvatarAdjustView` frames the picked picture in a round window: drag, pinch or the zoom bar (1 to 4 times), and for VoiceOver the bar adjusts by swipes and the picture moves with four named actions; at accessibility text sizes the buttons stack. `ProfilePhotoModel` holds the state: `useAccount` clears everything at once and reloads off the main thread; an old pick or load never overwrites a newer choice and a picture chosen for one account is never saved for another; saving and removing run off the main thread and failures are told (`couldNotSave`, `couldNotRemove`). `LocalAvatar` is now a plain `Sendable` class (no actor) so it can be used off the main thread. Perfil, Inicio, Quitar and the `PickerField` border come in PR 2b. Captures with invented pictures in `docs/screenshots/foto-perfil/`.

**Profile photo (#459), PR 2b: Perfil and Inicio.** The avatar in Perfil's card (a pencil on it) opens "Tu foto": `PhotosPicker` (no gallery permission; the picture is copied to a file of ours that the model reads and deletes), Ajustar, and Quitar with a confirmation and a notice if the files could not be deleted; the sheet says the photo stays only on this phone and is lost if the app is deleted. Inicio's avatar shows the same photo, or the initials. `Workspace.photo` is born with the workspace from `Services.avatar` (the real app gives it `LocalAvatar.standard()`), takes the account from the loaded profile and is nil for a visitor and where a build gives no store (the app and the demo both get `LocalAvatar.standard()` from `AppModel.live`). Ajustar: Cancelar and sliding the sheet away are off while saving, the failure notice is announced by VoiceOver, the frame sits outside the scroll view so a drag never competes with scrolling, and a drag and a pinch that end one after the other are settled together (`AvatarFraming`, pure and tested). `PickerField` now has the same border as the other fields in every form. A choice takes its turn when it is made, before the picture is brought over (it can take long from iCloud), shows a wait with Cancelar, and an old one is thrown away with its copy; closing the sheet, however it is closed, forgets what was being adjusted and any notice; the `pick-*` copies an app closed too soon left in the temporary folder are deleted when the sheet opens; the sheet cannot be slid away while adjusting or saving. `KAppDemoUITests/DemoProfilePhotoTests` drives it on the demo build with the system's picker, at normal and large text: pick, drag vertically (the sheet stays and the picture moves), keep, see it in Perfil and Inicio, remove (it needs pictures in the simulator's library: invented ones go in with `simctl addmedia`).

**Visitor's "Salir" (#468, row 1).** A visitor has Mapa alone, so "Salir" sits on its band (as on Android) and asks first: the code already worked once, and getting back in needs a new one from Recepción. `AppModel.leaveAsVisitor()` calls `SessionManager.leavePass()`, which forgets the pass from the Keychain and from memory at once and asks nothing of the server (a pass has no refresh token to revoke, and nothing waits for the network, so a bad connection cannot keep anybody in). It is not the pass ending: the login says nothing. Only a visitor can use it; a member's way out is still Cerrar sesión. The band's button is capped at xxxLarge so the title is not pushed out, has a 44 pt target and the label "Salir del mapa" for VoiceOver. Captures in `docs/screenshots/visitante-salir/`. The on-screen test arrives when Swift 2 wires the pass in the demo.

**The map's name for a room (#468, row 5).** SINU gives a room as a code; when it has a dash ("P2-A", not a door number like "405") the map may know it by a name. `RoomNames` (one per `Workspace`, shared by Inicio and Horario like `Walks`) asks `GET /api/map/spaces/{room}` once per building and room code, only for codes; the class is drawn with SINU's code at once and the name replaces it when it arrives, so nothing waits or flickers. Each question is a task kept by key: who asks while it is out waits for that same task, and a view that goes away does not cancel it for the others. The views ask with their own `.task(id: RoomNames.askKey(classes))` (building and room of each code), apart from the walks, so a moved room asks again and a slow walk delays no name. A `404` is kept as answered (not asked again); no network or a server failure is asked again on a later appearance. Captures in `docs/screenshots/nombre-salon/` (made-up data, the contract's `P2-SALA-COMPUTO-1`). `Walks` still has the cancelled-shared-request problem: pending, not touched here. A name equal to the code, or empty, is ignored. `RoomText.text` is the same table as Android: "Sin salón asignado", "Salón 405", "Salón 405 · place", "Sala · place". Used in Inicio, the Horario rows and the axis blocks (also their VoiceOver label).

**Course detail in the semáforo (#468, row 6).** The tapped course's card (on the canvas, and in the Lista's sheet) has "Ver detalle", which opens `CourseDetailView`: SINU's own status (`sinuStatus`), the period as `2026-2`, the grade on the 0..50 scale as `4,1`, credits, weekly hours read as a decimal (`4,5`, never an integer), the area and, once SINU filled an elective slot, the slot's name; and the note "El estado y la nota vienen de SINU. KApp no los cambia.". What SINU does not give is left out, not made up. Pure functions in `CourseDetail` (tested); at accessibility sizes each row stacks label over value. Captures in `docs/screenshots/detalle-materia/` (the invented demo student on the real 1015 pensum).
3. **Lost objects (#380, contract 1.0.3), four steps:** 1. look (data layer first, then the Buscar screen), 2. claim and Mis reclamos, 3. delivery code, 4. hand in an object. Data layer done in its PR: `APIClient.rawRequest` hands back the status, `Retry-After` and `Date` of any answer; `LostFoundProblem` keeps apart what the contract keeps apart (502, 504, a 503 without `Retry-After` and, in a list, a 404 of the whole route are `unavailable`, never an empty list; a 503 with `Retry-After` is `busy`; the hand-in's 403 is one `codeRejected`; 429 carries its wait; a 400 names its field); `RemoteLostFoundService` reads categories and items with the cursor sent back as it came; `canUseLostAndFound` admits only student, professor and staff. The service is off on the dev server, so a service that does not answer is said, not drawn empty. **Buscar screen (PR 1b):** `LostFoundModel` (a new filter starts again, a cursor goes back as it came, a page that fails keeps what was shown, an answer for an older filter or a cancelled read never replaces the newer one and never says "Sin conexión"), `LostFoundView` (category and building filters read from the API and the map, stacked at accessibility sizes; four empty wordings; one message per problem), and a "Más" row at the end of Inicio, only for student, professor and staff, shown even when the timetable could not be read. Captures `objetos-*` in `docs/screenshots/objetos-perdidos/`. A refused token that cannot be renewed is one request, never two. The Más row itself was not captured (Inicio needs a signed-in workspace). **Claims, logic first (PR 2a, no screen yet):** `ClaimModel` checks 10 to 500 characters after trimming before sending, ignores a second tap while one send runs, and after a lost answer reads the claims again (`Arrival`: only a new id on that object proves it arrived, whatever its state; a look-alike is not proof; with no ids from before or an unreadable list nothing is affirmed or offered); one `409` is one message unless the list shows an open claim of mine (already claimed). `MyClaimsModel` lists (a failed read is never empty, a failed refresh keeps the claims and says they may be old) and retires one claim at a time, reading the list again after any refusal so the screen shows where it really stands. Ids go into paths percent-encoded. **Claim screens (PR 2b):** "Buscar / Mis reclamos" switch in `LostFoundView`; "Reclamar" on each object opens `ClaimSheet` (counter in UTF-16 units as the service counts, text kept through every refusal, button off while sending, closing with text asks first, one message per state: checking, not sent, not known, already claimed, one 409 text that says no reason). `MyClaimsSection` lists states En revisión / Confirmado / Rechazado / Retirado / Recogido / Estado sin leer; a rejected claim says its state and nothing else; closing the form is disabled while a send runs (it would not stop the send), and closing when the claim is already sent or not known does not ask to discard; before a send, offline and unavailable say "Tu reclamo no se envió"; "Retirar reclamo" is a quiet red text action (6.4:1 light, 6.8:1 dark) and always asks first (different text for pending and confirmed); a retire whose answer was lost and whose list cannot be read says "No pudimos confirmar si se retiró". Captures `reclamo-*` and `mis-reclamos-*` in `docs/screenshots/objetos-perdidos/` (light, dark, accessibility3), and `pantalla-*` with the Buscar / Mis reclamos switch. The system's retire confirmation dialog and the keyboard were not captured. **Delivery code (PR 3):** a confirmed claim shows "Estoy en el mostrador", which opens `DeliverySheet`; the code is asked for with a tap ("Pedir mi código"), never on its own and never on opening, because asking again kills the previous code. `RemoteLostFoundService.issueDeliveryCode` shows a code only for a `201` (a `200` is `failed`; a `409` is "not confirmed", no code). The time left is `expiresAt` minus the answer's `Date` header (`DeliveryWindow`, clamped to 0...10 minutes, 10 minutes if either is missing), counted with `CLOCK_MONOTONIC_RAW` (`man clock_gettime`: like `CLOCK_MONOTONIC`, which "will continue to increment while the system is asleep", but "unaffected by frequency or time adjustments"; only `CLOCK_UPTIME_RAW` stops in sleep) and ticked every second on screen; VoiceOver reads the minute, not the second. The code is erased on leaving and on going to the background, and covered ("Código oculto") while the app is inactive and while `UIScreen.isCaptured`. `IssuedCode` never prints its code (`description`, `dump`, failed assertions: tested). **What iOS cannot prevent: a screenshot** (there is no `FLAG_SECURE`); the code works once, lasts ten minutes and Reception checks the carné or cédula. Captures `codigo-*`; the cover for an inactive app is drawn with a test override, since a hosted view is never in an active scene, and the app-switcher snapshot was not captured. The claims are read again once whenever the code sheet closes (`onDismiss`: the X, the button or the swipe). At accessibility sizes the code is two lines of four at 76 pt, the desk button is 104 pt tall and `PrimaryButton` wraps its label in two lines instead of cutting it. The code is not selectable, copyable, draggable or shared: nothing in the app uses `textSelection`, `NSUserActivity` (Handoff), `UIPasteboard`, `ShareLink` or drag, and the code text says `.textSelection(.disabled)`. **Hand in an object, logic first (PR 4a, no screen yet):** `RemoteLostFoundService.handIn` and `myHandIns` (`POST /items`, `GET /me/handed-in`; the `403` of the hand-in is one `codeRejected`). `HandInForm.issues(now:)` applies the contract before anything is sent, so a code is not tried against the limited attempts on a form that would be refused: code of eight characters from the alphabet without lookalikes (spaces ignored, upper-cased), description 5 to 300 UTF-16 units, category and building required, a space only with its floor, a date neither in the future nor older than 30 days (the form takes no future at all, not the 5 minutes the server forgives). `HandInModel` reads my hand-ins before sending and sends nothing if that fails; a lost answer is confirmed by a new id on the list (`Arrival.ofHandIn`), `notSent` only after a list that was read, `unsure` when it cannot be read, and from `unsure` nothing is sent: `recheck()` reads again against the ids from before that send and ends in `sent`, `notSent` or `unsure`, never a POST; the ids of an unresolved send are kept for a resend of the same object (everything but the code), so a resend whose read already shows the new id is `sent` without a second POST, and a `403` after a lost answer reads first (a new id is `sent`, none is the code's refusal, unreadable is `unsure`); another object forgets them; the form's dates come from `AppClock` (the demo is in another month); one `403` message under the code; a `400` goes under the field it names (`place.*` to place); a `429` is a wait counted with the monotonic clock, announced once (`announcedWait`) while `waitSeconds` ticks. `HandedInModel` lists "Entregados" (a failed read is never empty; a failed refresh keeps the list and says it may be old). **Hand-in screens (PR 4b):** "Buscar / Mis reclamos / Entregados" (a menu instead of segments at accessibility sizes); "¿Encontraste algo?" in Buscar opens `HandInSheet`; the Inicio row now says "Busca lo que perdiste o entrega lo que encontraste". Fields in order: what it is (categories from the API), description (5 to 300), where (building, floor and space from the map; the space reads the floor and, if the map cannot be read, the form goes on without it), when (date picker between 30 days ago and now, from `AppClock`), and the code last. Each error sits under its field and VoiceOver goes to the first; the code's `403` is one text; `unsure` offers "Revisar de nuevo" (never "Enviar"); during a `429` the button is off, the wait is announced once and the seconds below are silent; closing is off while a send runs and asks first when something was written; a sent form says what follows (the object stays at Reception and shows in Entregados). Entregados shows only category, place, day and state (En Recepción, Reservado, Entregado a su dueño). Captures `entrega-*`, `entregados-*` and `pantalla-*` in `docs/screenshots/objetos-perdidos/`. The date picker's own popover and the keyboard were not captured.
4. Keep this file current after each merge.

Done since the stack: CI for iOS (#294, #320), Inicio with the whole day and Horario on a time axis (#315, #328,
#334), type that follows Dynamic Type, dark mode (#329, #341). Two classes never overlap, so no sample or capture
draws them.

**Words like Android's (#468, rows 11, 14, 17 and 19).** Perfil says under the card where the data comes from (Microsoft for name and e-mail, SINU for the academic data when there is any) and that a mistake is fixed there. Horario's class sheet uses "Docente", "Hora", "Dónde es", "Sin escaleras", "Solo por escaleras" and "17070 · grupo 51" (it agrees now with the directions' own "Sin escaleras"). The Mapa search says "Mostrando N de M". The login's visitor entry is two steps, the question "¿Vienes de visita?" and then "Tengo un código de visitante"; the demo smoke test finds the entry by the second. (The earlier "Visito la universidad: entrar con un código" in the paragraphs above is the old wording.)

**"Tu semestre" on Inicio (#468, row 4).** Under the day (and above "Más"), a student sees the semáforo's summary: "Semestre N", the percent of the plan (rounded, 78.9 is 79), a bar of passed and in-progress credits and the three counts under "Créditos" (aprobados, en curso, restantes, with the singular), the percent marked "del plan". Only `GET /api/semaphore/me/summary`: nothing from the profile, so there is no programme line and no count of courses in progress (Android has both). Until the summary is read, or when it cannot be (`SemesterModel.figures` stays nil), the card is not drawn and never says zero; a failed refresh keeps what was read. A plan without credits says nothing. It is only for a role with the Semáforo tab, and the whole card (and "Ver semáforo") opens it. One VoiceOver element with level, percent and the three counts. Captures in `docs/screenshots/tu-semestre/` (made-up figures).

**Mapa's menu and Cómo llegar like Android's (#468, rows 2 and 3).** The Edificio menu names each building with its levels ("Edificio Central · 6 niveles") and the chooser says the chosen building's address and, on its own line, its levels under its name (no address is not made up). The plan stays in view: Mapa still opens on the menus, not on Android's list of buildings (decision on row 2). Cómo llegar shows "Ala" and "Dirección" above the steps when the map gives them. The wing is said by its name (`Building.wings`, read forgivingly: missing or odd is none), in the row and in the last step ("está en Piso 4, Ala central"), and by its code only when the building does not name it. The class sheet's cases where the room cannot be placed use Android's sentences word for word (`ClassSheetText`): no room, sede not on the map, room not on the map, and the map not answering. Not done: Android's separate full-screen Cómo llegar with Pasos / Plano tabs; iOS keeps the card on the Mapa tab (decision on row 3). Captures in `docs/screenshots/mapa-direccion-niveles/`.

**Horario at the sizes below the accessibility ones (#468, row 15).** First captures at xLarge, xxLarge and xxxLarge, Día and 2 días (`docs/screenshots/horario-texto-intermedio/`, made-up classes): the axis's hour labels broke in two ("08:0" and "0") from xLarge, and in 2 días a long course name is cut ("COMPUTADO…") at every size, with the full name in the class sheet. The labels now stay on one line (they shrink a little before breaking). The axis gives way to the list of classes from xxxLarge, not only at accessibility sizes: xxxLarge (1.35) is the first size over Android's 1.3 switch, and xxLarge (1.23) still holds with the labels fixed. The cut names in 2 días are left as they are: dropping the axis for them would take it away from everyone at xLarge, where it works.

**Class names on the axis, and the view picker (#468 follow-up).** A class card on Horario's axis now gives its name as many lines as its own height holds, less the room line, which is never given up (`LessonLines.nameLines`, pure and tested for 45 min, 1 h, 1 h 30 and 2 h at normal size and xxLarge; the name keeps at least one line and at most four). A word wider than the column shrinks to 0.8 before it is cut. A 45-minute class in a narrow 2 días column still cuts a long name (the class sheet has it whole). From xxLarge the Día / 2 días / Semana / Mes picker is two rows of two, so "Semana" no longer touches the pill's edge. Captures in `docs/screenshots/horario-nombres-dos-dias/`.

**What is left open on iOS (the #468 differences are all done).** #135: migrate to auth 1.0.0 (sign in with Microsoft and renew the session). #310: the UX review of 2026-12-24, "make every screen comfortable". #477: the chosen profile photo that once never arrived in the simulator (the new `KAppDemoUITests/DemoProfilePhotoTests.swift` needs at least one photo in the simulator library and is for Swift 2 to wire into the demo). Also pending: `Walks` has the same cancelled-shared-request problem `RoomNames` had (a view that leaves cancels the shared request), and the visitor "Salir" on-screen UI test waits for Swift 2 to wire the demo.
