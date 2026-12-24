# Core State

> Owner: Core. As of 2026-12-24, `develop` at `ca44a04`.

Core orchestrates. It orders the work, reviews every agent pull request (as a comment titled "Revisión de
Docs/Chore"), and opens and archives the worker sessions. Decisions are recorded in issues, pull requests or ADRs.

**Since 2026-12-24 Core also merges into `develop` and decides contracts and architecture**, on Brian's word. The
exceptions are the-hive and any other infrastructure, which stay untouched until Brian says they are ready.
Releases to `main` and anything that costs money or leaves the project are still Brian's.

---

## The direction: from the next class to its door (#297)

KApp's value is joining what SINU has (the timetable, the pensum) with what only KApp has (the campus map): where a
class is, how to get there and when to leave. [ADR 0011](../adr/0011-directions-say-only-what-the-map-knows.md)
says how, and why the app never points at a guessed door.

| Order | Issue | Area | State |
|---|---|---|---|
| 1 | #298 "Cómo llegar" opens the class's room | Kotlin | Done (#305) |
| 2 | #299 "Ubicar salones" in the portal | Backend | Done (#304) |
| 3 | #213 `verticalCode`: the portal keeps it, and its data | Backend | Done (#307, #309) |
| 4 | #302 search the campus | Kotlin | #308, in review |
| 5 | #300 `GET /api/map/directions` (map 3.10.0) | Backend | Next |
| 6 | #301 directions screen, with when to leave | Kotlin | Needs #300 |

## Comfortable screens (#310)

Brian asked on 2026-12-24 for a semáforo like the canvas he keeps by hand, and for every screen to be comfortable.
The prototype is [Semaforo-lienzo.html](../design/mobile/Semaforo-lienzo.html). It replaces an earlier redesign as a
vertical list, which hid the chains between courses.

| Order | Issue | Area |
|---|---|---|
| 1 | #311 the semáforo as a canvas (absorbs #303) | Kotlin |
| 2 | #312 Inicio shows the whole day | Kotlin |
| 3 | #313 Horario on a time axis (settles #293) | Kotlin |
| 4 | #314 small fixes in Mapa and Cómo llegar | Kotlin |
| 5 | #294 iOS CI, then #315 Inicio and Horario, then #131 the canvas | Swift |

Then #60 (notifications) and #61 (community). Also open: #296 (profile photo), #256, #285, #292 and #197.

## Merged on 2026-12-24

#295 (Android 37.1), #271, #272, #281, #284, #289 (backend chain; auth 1.3.0, user 1.2.1, map 3.9.0) and #269, #283,
#287, #290 (the iOS stack). #273 and #291 were closed as replaced. Then #304 to #307 and #309. Issues
closed: #133, #143, #157, #213, #255, #270, #298, #299, and #303, absorbed by #311.

- `restack.yml` works: after a squash it rebases and force-pushes the pull requests stacked on it. When it finds a
  conflict it leaves the branch alone and comments. Core then merges `develop` into the branch, with no force-push.
- #135 and #137 stay open until the iOS sign-in is tried end to end with the fake OIDC users, which needs Docker.

## Waiting on Brian

- **Matching rooms on the plan**, once the-hive is ready: Edificio Central has 71 teaching rooms
  with no place. It is the one piece no agent can do.
- **CPC1's P1 stairs:** "Escalera principal" and "de emergencia" are swapped against the other floors. Which names are
  right has to be seen in the building. Until then they carry no `verticalCode`.
- **the-hive's compose**: the agent there never touches `/opt/kapp/compose.yaml`, so `KAPP_SEMAPHORE_SERVICE_URL`
  (#281) arrives only when the compose is reinstalled. Until then the profile shows SINU's program name. Nothing
  breaks.
- **One real Microsoft sign-in** on Android with MSAL 8.7.1 (#295).
- **Android platform 37.1** on the computers of whoever builds the app.
- **The iOS app in the test tenant**, for MSAL on iOS (#135): Entra → App registrations → KApp → Authentication →
  iOS / macOS, bundle id `co.edu.konradlorenz.kapp`. Swift uses the fake sign-in until then.
- **The 9A measures** (84 to 94 in the survey sheet), for the provisional Carrera 9A exit of EC P1 (#221, #248).
- **Sketches for EC floors 2 to 8**, in `Sketchs/` (phase 5, #58).
- **Outside the repository:**
  - with Gabriel Cruz Parra (IT): access to the real SINU, the institutional Entra ID tenant, and the production
    server;
  - the Firebase project and the Apple Developer account, needed by phases 7 and 8.

---

## Housekeeping for Core

- **Second delivery of 2026-10-23:** Brian confirmed on 2026-11-04 that it was handed in. #158 and its
  sub-issues #163, #164 and #165 can be closed by hand. #163 holds Santiago's requirements review, which is worth
  keeping linked.
- **#43:** the mocks already run on one port (#40), so it is done in practice. Close it.
- **#132:** tick the boxes that can be checked. Its last item waits for the interactive map.
- **Swift sub-issues:** `[Swift]` sub-issues equivalent to the Kotlin delivery issues #176 to #178 do not exist
  yet.
- **Stale docs:**
  - `docs/PROGRESS.md` was last updated on 2026-10-11;
  - the "Current State" section of `AGENTS.md` still describes phase 3 as in progress (it is done; #56 is closed).
  - Refresh both from these files in a docs pull request.
- **Thesis proposal (anteproyecto):** the "current state of the project" draft is on Brian's Mac (see below). Its
  figures date from 2026-10-29: 331 commits, 104 merged pull requests, 5 contracts, about 900 backend, 234 portal
  and 118 Android tests. Refresh them right before it is handed in. Keep separating what was tested against real
  services from what only runs on simulated data. Since 2026-11-05 the timetable is **tested against the dev
  server** (#155), no longer simulated only. Core \| Local added the Mappedin and IMDF references to the draft.
- **References for the thesis proposal's future work** (Brian, 2026-11-04):
  - **Mappedin** (https://www.mappedin.com): the reference for the indoor map, for its flat, clean 2D style and its
    point-to-point wayfinding. MapsIndoors was considered and set aside, because its 3D style is not the goal;
  - **IMDF**, the Indoor Mapping Data Format (OGC Community Standard 20-094, https://docs.ogc.org/cs/20-094/): the
    reference for the map's data model.
  - Cite both where the proposal describes the map and its routes.

---

## Only on Brian's Mac

Cloud sessions cannot read these. Ask a local session, or ask Brian to attach the file to an issue.

- **Agent memory of the local sessions**, under the local project's memory folder. The state it held on
  2026-10-29 is now in this folder.
- **`~/Documents/KApp/`:**
  - `anteproyecto/estado-actual-2026-10-29.md`: the draft above;
  - `levantamiento edificios/`: the building survey (`KAPP_SURVEY`). For the Edificio Central, `Originales/` holds
    the plans and `Sketchs/` the pencil sketches (P1 is drawn; P2 to P8 are untouched copies).
    `renders-p1-2026-10-22/` holds the before and after renders of floor 1;
  - `entrega-dam/`: the source of the delivery `.docx`, its diagrams and review captures;
  - `documentos-ti/`: the sources of the IT office documents. The neutral part is in `docs/ti/`.
- **The `.env` files** of the backend worktrees, and the dev server's configuration. Never read or print them.
- **The worktrees** in `../KApp-worktrees/`: `docs`, `backend`, `mobile-kotlin` and `mobile-swift`.

---

## Next for Core

1. Review each pull request a worker opens, post "Revisión de Docs/Chore", and merge it when it is approved and green.
2. Open the next worker from the table above when one finishes. Never more than two at once.
3. Keep this folder current after each batch of merges, and close the issues by hand.
4. Rotate itself past roughly 200 thousand tokens, or when compacted.
