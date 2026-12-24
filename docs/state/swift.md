# Swift State

> Owner: Swift. Refreshed by Core on 2026-12-18 from Swift's hand-over, `develop` at `126e0a7`. Every PR below was built and tested on
> Brian's Mac with Xcode 27.3 (iPhone 17 Pro simulator). Nothing is merged yet.
>
> **2026-12-24, by Core:** the whole stack is in `develop` (#269, #283, #287, #290), so the table and the merge order
> below are history. 80 unit tests pass on the simulator. Next: #294 (CI), then #131.

---

## Status

**Resumed in 2026-11** from clean branches off `develop`. The old `feature/mobile-swift` (at `a5031fc`) is a
read-only archive: never merge it, never rewrite it. Its two `ios:` commits with a tool trailer stay there and do not
reach `develop`.

The work is a stack of three PRs, each based on the one before it:

| PR | Issue | Branch | Base | State |
|---|---|---|---|---|
| #269 | (foundation) | `feature/ios-client-foundation` | `develop` | Approved by Core, CI green, waiting for Brian to merge it |
| #283 | #137 user 1.2.0 | `feature/ios-profile-roles` | `feature/ios-client-foundation` | Ready, CI green |
| #287 | #135 auth 1.2.0 | `feature/ios-microsoft-sign-in` | `feature/ios-profile-roles` | Ready, CI green, opened 2026-12-18 |
| #290 | #133 schedule 2.0.2 | `feature/ios-timetable` | `feature/ios-microsoft-sign-in` | Ready, reviewed by Core, fixes pushed 2026-12-23 |

- **#269:** the Xcode project (file-system synchronized groups, bundle `co.edu.konradlorenz.kapp`), the design
  system, `APIClient` (mocks on `:4000`, `-KAppAPI local` for `:8080`, `-KAppBaseURL`), and the tab shell.
- **#283:** profile roles as on Kotlin. Student sees all five tabs, professor has no Semáforo, staff and "Sin rol" see
  Perfil, Inicio and Mapa, and a visitor sees Mapa alone. Inicio's greeting and the "Sin rol" message, Perfil from
  `GET /api/users/me`, and a mock-profile picker (`Prefer: example=…`).
- **#287:** sign-in through the fake OIDC server of the local stack (PKCE S256, client `kapp-app-dev`, redirect
  `kapp-dev://oidc/callback`, private browser session). The session is kept in the Keychain, renewed two minutes
  early, one renewal at a time, and a `401` is renewed once and retried. A refused refresh token sends the user to
  the login with "Tu sesión expiró". A visitor's pass never renews, and sign-out calls `POST /auth/logout`. 46 unit
  tests. About 870 lines, above the 100–400 guideline, because session, sign-in and app wiring only work together.
- **#290:** Horario, read-only, from `GET /api/schedule/me` and `/week`, as Kotlin's Timetable: day, two days, week and
  month, and a class's room from `GET /api/map/spaces/{room}` (`404` is "not on the map yet"). Pull to refresh reads
  the whole timetable again and keeps the month's marks if that read fails. "Today" follows the calendar when the app
  returns to the foreground, without moving the person off a week they chose. Tested with unit tests and by decoding
  the Prism mocks (no Docker). The sede in the week rows changes to the map's building name once a class is opened:
  one decision with Kotlin, #293.
- **Not tried on a running app yet:**
  - #283 as professor and staff against the mocks (only the student was tried, 2026-11-25);
  - #287 end to end against `scripts/run-locally.sh` with the fake OIDC users `estudiante`, `profesor`,
    `administrativo` and one with no role.

  Both need Docker, which Brian starts. Agents must not open Docker Desktop. Prism without Docker
  (`npx @stoplight/prism-cli mock`) works for the mocks only.

---

## Waiting on Brian

1. **Register the iOS app in the test tenant**, for MSAL (README rule 10): bundle id `co.edu.konradlorenz.kapp`,
   redirect `msauth.co.edu.konradlorenz.kapp://auth`. Until then the fake OIDC server stands in. Once registered,
   one PR swaps `OIDCSignIn` for MSAL behind the same `MicrosoftSignIn` protocol (`KApp/SignIn/`). The tenant and
   client ids go in launch arguments or an untracked config, never in the repo.
2. **Merge #269, then #283, then #287, then #290**, in that order.
3. **Start Docker** when the end-to-end runs above can happen.

---

## Pending decisions

- **Stacked PRs and the squash-only queue.** When #269 is squashed into `develop`, `.github/workflows/restack.yml`
  rebases #283 onto the new `develop` and retargets it, and then does the same for #287. If that workflow is skipped
  (it needs the restack App's client id), a worker does it by hand with `git rebase --onto` and a force-push of the
  PR's own branch, only with Brian's OK.
- **#287's size.** It could be split into session and sign-in PRs if Brian wants smaller ones. As written, each
  commit is one step.
- **Semáforo redesign.** It exists only as a private page Brian owns. Until he finds it, #131 follows Kotlin's
  Semáforo screen.
- **iOS demo mode.** Kotlin has a `demo` variant (`DemoBackend` serving assets). iOS has none, and nothing in the
  queue asks for one. Decide before any delivery that has to show iOS without a server.
- **CI.** No macOS job builds or tests iOS, so every iOS check runs on Brian's Mac.

---

## Next

1. Run the two end-to-end checks above as soon as Docker is up. Record the results in #283 and #287.
2. **#133 schedule 2.0.2:** a read-only timetable from SINU, stacked on #287 (or from `develop` once the stack is
   in). Follow Kotlin's Timetable: day, two-day, week and month views (#184), and tapping a class opens its room
   from `GET /api/map/spaces/{room}`, where a `404` means the room is not on the map yet (#231). It replaces the
   Horario placeholder in `KApp/Features/`.
3. **#131 semaphore 2.0.2:** the read-only semáforo with "Debe repetirse" and the plan level rules of #253. A
   PENDING course cannot be planned before the student's level, and a FAILED course only in the next period.
4. **#197:** draw any floor from the map API with `docs/design/map-style.json`, following Kotlin's renderer
   (#196, #200, #206, #217, #219).
5. Keep this file current in a docs PR after each merge of the stack.
