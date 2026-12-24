# Core State

> Owner: Core. As of 2026-12-18, `develop` at `126e0a7` (v0.3.0). Written for the session rotation of that day.

Core orchestrates. It asks the other sessions for their state, orders the work, reviews every agent pull request
(as a comment titled "Revisión de Docs/Chore"), and tells Brian which ones are ready to merge. Brian merges and
decides. Decisions are recorded in issues or pull requests.

From 2026-11-05 all sessions are local (see the README). Kotlin goes first, and Swift resumes when the Android
app is finished. Core rotates the worker sessions when a purpose is done or they get heavy, and stays the
long-lived session itself (README, "One session, one purpose").

---

## Where things stand (2026-12-18)

v0.3.0 was delivered on 2026-11-20 (the Tercera entrega of DAM): tag `v0.3.0` on `main`, release published, the
course document and ZIP outside the repository. **Nothing has merged into `develop` since then.** 20 pull requests
wait on Brian (the merge order is below). The sessions were rotated on 2026-12-18 to Sonnet 5.5 with one purpose
each (README, "Sessions").

### Queues, one purpose per session

| Area | Next purposes, in order | Where the detail is |
|---|---|---|
| Backend | #213: service (branch `feature/vertical-code-service`, tests missing), then the seed data, then the portal field; then #256; then #285 | `backend.md`, "Next" |
| Kotlin | #270 (compileSdk 37.1 and the Compose BOM) once Brian installs Android 37.1; then #132 and #196 housekeeping | `kotlin.md`, "Next" |
| Swift | The end-to-end checks of #283 and #287 once Docker is up, then #133, then #131, then #197 | `swift.md`, "Next" |

At most two of them work at the same time.

### Merge order of the open pull requests

Squash each one into `develop`. A pull request into `develop` closes no issue: close the issue by hand after the
merge.

1. **#261:** v0.3.0 back into `develop`.
2. **#263, #275, #278:** Dependabot (actions, Maven, npm). **Not #279:** its Compose BOM needs Android 37.1 (#270).
3. **#266** (#241).
4. **#268** (#246). When the-hive takes it, **V006/V004 delete the `@kforge.dev` accounts from Atlas**. Its body
   has a read-only query to list them first.
5. **#271** (#255), after #266. It conflicts in `docs/api/CHANGELOG.md` and `auth.openapi.yaml` (auth 1.2.1 →
   1.3.0): a worker merges `develop` into it first.
6. **#272** (#157). Conflicts in `docs/api/CHANGELOG.md` once a contract PR lands before it.
7. **#280** (#245), **#282** (#198).
8. **#281** (#143). Conflicts in `docs/api/CHANGELOG.md`. After the merge, reinstall the-hive's compose (below).
9. **#284** (#213, contract). Fix its `verticalCode` pattern first (`backend.md`). Conflicts in
   `docs/api/CHANGELOG.md`.
10. **#267, #274, #286:** Kotlin.
11. **#269**, then **#283**, then **#287**: a stack. After each squash, `restack.yml` rebases and retargets the
    next one onto `develop`. If it does not, a worker does it, only with Brian's OK to force-push that PR's branch.
12. **#273:** close it, do not merge. This folder supersedes it.
13. **#288**, this folder's refresh: it touches only `docs/state/`, so it can go first, before the new sessions open.

Every `docs/api/CHANGELOG.md` conflict is the same kind: two entries added at the top. Keep both, newest first.

### Issues to close by hand after the merges

#241, #246, #255, #157, #245, #143, #198. #213 stays open until its data and portal pull requests merge.

## Waiting on Brian

- **Merging** the pull requests above, in that order.
- **the-hive's compose, after #281:** the agent never touches `/opt/kapp/compose.yaml`, so
  `KAPP_SEMAPHORE_SERVICE_URL` arrives only after the compose is reinstalled (`kapp-dev.sh install`, then
  `docker compose up -d`). Until then, the profile shows SINU's program name.
- **#268 deletes the `@kforge.dev` accounts from Atlas** as soon as the-hive runs it.
- **Android 37.1** in Android Studio's SDK Manager, for #270 (`kotlin.md`, "Waiting on Brian").
- **The iOS app in the test tenant**, for MSAL on iOS (#135): Entra → App registrations → KApp → Authentication →
  iOS / macOS, bundle id `co.edu.konradlorenz.kapp`. Swift uses the fake sign-in until then.
- **Done on 2026-12-18:** the first launch of Xcode 27.3 (`sudo xcodebuild -runFirstLaunch`).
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

1. Review each pull request a worker opens, post "Revisión de Docs/Chore", and pass the worker's report to Brian
   exactly as it came (README, "The report to Core").
2. Open the next worker session from the queues above when one finishes. Never more than two at once.
3. Relay "necesita Opus" to Brian as a question. He decides.
4. Keep this folder current after each batch of merges, and close the issues above by hand.
5. Rotate itself past roughly 200 thousand tokens, or when compacted.
