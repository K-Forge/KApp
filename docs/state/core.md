# Core State

> Owner: Core. As of 2026-12-27 at midday, `develop` at `5c98e5b`.

Core orchestrates. It orders the work, reviews every agent pull request (as a comment titled "Revisión de
Docs/Chore"), and gives each worker session its next purpose. Decisions are recorded in issues, pull requests or ADRs.

**Since 2026-12-24 Core also merges into `develop` and decides contracts and architecture**, on Brian's word. The
exceptions are the server and any other infrastructure, where every change needs Brian's yes.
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
| 4 | #302 search the campus | Kotlin | Done (#308) |
| 5 | #300 `GET /api/map/directions` (map 3.10.0) | Backend | Done (#317, #318) |
| 6 | #301 directions screen, with when to leave | Kotlin | Done (#344, #350, #355, #360). To try on a real phone |

## Comfortable screens (#310)

Brian asked on 2026-12-24 for a semáforo like the canvas he keeps by hand, and for every screen to be comfortable.
The prototype is [Semaforo-lienzo.html](../design/mobile/Semaforo-lienzo.html). It replaces an earlier redesign as a
vertical list, which hid the chains between courses.

Lines on the canvas: one kind only, solid, for the prerequisites printed in the official plans (`docs/pensums/`).

## The queue

**iOS goes first until it is polished, and then Android copies it** (Brian, 2026-12-26). Solving each problem once saves
quota. His iPhone 16e and his Android phone (an LG with a 720x1520 screen and Android 10) always get the real app from
the latest `develop`, never the demo, which is for people who look from the internet. The LG reaches the dev server
over USB for now; the iPhone waits for the public entrance (#492).

**The server is called LABB** (renamed from the-hive on 2026-12-27). It runs KApp and its monitoring, nothing else.

**The app is portrait only, on both platforms.** The active tab always shows its name, and an icon has to be what it
opens.

| Area | Now | Then |
|---|---|---|
| Swift | The bottom bar like the approved mock-up (#516, #541), the CI's screen tests (#537), normal capitals in course names (#535), and the live Inicio (#496): the model of "now" (#523), the top bar (#540), the body (#542) and the campus drawing (#543). The map behind Inicio is in review (#546). The Microsoft sign-in (#507, #513) starts on Brian's iPhone and cannot finish until the public entrance is open | What Android has and iOS does not (#468, #469), then letting each person choose the bar's shortcuts. Brian asks this session directly for the details he sees while trying the app |
| Backend | #492 the public entrance, see below: the code is complete. Now: `kapp edge` must not wait forever for Tailscale. The campus ground may be kept by the phone (#545, in review) | Then the rest of #57 |
| Kotlin | On hold, session open. Last: portrait only, the active tab's name at 320 dp and a real traffic light for Semáforo (#510) | The bottom bar's changes and the live Inicio, copied from iOS once they are polished; #499, #416, #469, #396, #393, #462, #465 |
| Portal (area Backend) | The Backend session has it. #415 maintenance's desk: the queue and one report are in (#481). Now: the four moves. #381 Reception's desk is complete | The history of a report and an end-to-end journey |

**The public entrance (#492)** lets the phones reach the dev server without a VPN. It is an nginx that lets through only
the routes and headers the apps use, and it is off until Brian says so. Everything below has to be in `develop` first:

| Piece | State |
|---|---|
| Tokens: issuer and audience checked by every service | Done (#506) |
| The role is checked before the body is read, and every operation is tested against its access rule | Done (#512, #505) |
| The list of routes and the nginx configuration | Done (#518) |
| The switch on the dev server, `kapp edge on` and `off` | Done, off (#519) |
| Every person with and without the role on each operation, and other people's data | Done (#521, #522, #524) |
| Forged headers, odd addresses, and each service asked directly | Done (#528, #529) |
| How long a session outlives its revocation | Measured (#525): the access token works until it expires, up to about an hour; renewal is cut at once |
| Nothing private in the logs | Done (#526, #527) |
| Limits at the edge, on sign-in and passes, and per session | Done (#532, #533, #534) |
| The campus ground reaches the phones, compressed | Done (#544) |
| Reinstalling the server's compose | Done on 2026-12-27, from `55759af` |
| Switching it on | Waits for Brian to allow Tailscale Funnel for the server |

The first `kapp edge on` failed because Funnel is not allowed for the server's tag, and its undo waited forever on
Tailscale. The entrance is closed.

The first check once it is on is that the edge's log shows a phone's real public address (`app/backend/edge/README.md`).
The limits rely on it, and it is known only from reading Tailscale's code. If it fails, the entrance goes off.

**A shorter access token (15 minutes instead of an hour)** can now be decided. What it needed is in: the portal renews
before giving up (#531) and a renewal whose answer was lost is forgiven for 30 seconds (#534). Brian decides, after the
public entrance has been tried.

**Community (#61)** goes in this order: lost-and-found, damage reports, voice, points. Damage reports have
"also affects me" and no shared engine for votes and comments yet (#397). Photos wait for the file storage.

**The lost-and-found service is complete and off** (#345 to #378; plan and rules in [backend.md](backend.md)): handing
in, claiming, Reception's decisions, delivery with a code, the history, and notices through an outbox. Its screens are
#379 (Android), #380 (iOS, complete) and #381 (portal, complete). The portal deploys itself from `develop` while the service is off, so its
page must say that the service is not available, never show an empty list.

**The semáforo is complete on iOS** (#131 closed): canvas, Lista, Planear and electives (#367, #376). Not yet tried with
fingers or VoiceOver on a real iPhone.

**The map is complete on iOS** (#197 closed): any floor from the API, with gestures (#404), the list for VoiceOver and
the search. "Cómo llegar" and when to leave are in too (#409 closed: #410, #419, #425, #430). Not yet tried on a real
iPhone either.

**Also complete on iOS, and not yet tried on a real iPhone:** lost objects (#380), damage reports (#417, which Android
does not have yet), entering as a visitor with Reception's code (#456) and the profile photo (#459). #468 compares both
apps screen by screen and says who adopts what: iOS's part is there, Android's is #469. One failure of the photo in the
simulator was not explained and has to be tried on a real iPhone (#477).

#311 is complete in `develop` and stays open until Brian tries Planear on a real phone.

**Notifications (#60)** are built and off. In `develop`: the contract (#327), the inbox (#330), preferences and
devices (#331), the push port (#335) and the user-service outbox (#333). Nothing is sent and the dev server does not
run the service. It waits for the Firebase project, an Atlas account and Brian's word on the server.

**Two classes never overlap** (Brian, 2026-12-24): SINU does not allow it. Only a university event or a club meeting
could coincide with a class, so Horario's side-by-side columns are for those. No crossing classes in sample data.

Waiting for something outside the code: #58, #220 and #248 (sketches and measures), and #59 (production server).

## Merged on 2026-12-24

#295 (Android 37.1), #271, #272, #281, #284, #289 (backend chain; auth 1.3.0, user 1.2.1, map 3.9.0) and #269, #283,
#287, #290 (the iOS stack). #273 and #291 were closed as replaced. Then #304 to #309, #316 to #322 (iOS CI is #320),
#324, #326 (Planear), #327, #328 (iOS Inicio), #330 to #333 (#332 is Kotlin's Inicio), #334
(iOS Horario), #335, #336 and #342 (Horario on Android), #338 to #341, and #343 to #363. Issues closed: #133,
#143, #157, #213, #255, #270, #285, #292 to #294, #298, #299, #300, #302, #312, #313, #315, #323, #329, and #303,
absorbed by #311.

On 2026-12-25: #364 to #368, #370 to #378, #382 to #391, #394, #395, #398 to #408, #410 to #414, #418 to #423, and #425 to #448. Issues closed: #44, #45,
#131, #194, #197, #296, #301, #314, #369, #380, #381, #409 and #392 (one name per central lift on every floor).

On 2026-12-26: #449 to #455, #457, #458, #460, #461, #463, #464, #466, #467, #470 to #476, #478 to #491,
#493, #495, #497, #498, #500 to #515, #517 and #518. On 2026-12-27: #516 and #519 to #544. Issues closed on the 26th: #47, #137, #417, #424, #456,
#459 and #494.

- **A code that goes into a URL path is checked first.** Feign does not encode a slash in a path variable, so a place
  code could change which resource map-service was asked for. Both services that name a place now accept only the map's
  own kind of code and check that the answer is about what was asked (#411, #414).
- `restack.yml` works: after a squash it rebases and force-pushes the pull requests stacked on it. When it finds a
  conflict it leaves the branch alone and comments. Core then merges `develop` into the branch, with no force-push.
- **The iOS job needs up to 60 minutes** (#474). With the old limit of 30 it could not finish both suites. The first
  complete green run of `develop` with both was at `ed4f2e2`. Every merge cancels the run before it, so Core lets one
  finish after each batch.
- **The iOS job may never start.** On 2026-12-24 GitHub had no `xcode-27` runner for hours. The job is not a required
  check, and it shows red once GitHub gives up waiting. Core runs it again.
- The demo's screen tests used to fail to start on GitHub ("Failed to launch"). #537 fixed it: `scripts/ios-test.sh`
  runs both suites in about 30 minutes.
- **Full suites run on GitHub, not on the Mac** (2026-12-27). Running both iOS suites locally on every change overheated
  Brian's Mac. Locally: only the tests of what changed, one simulator, no Gradle, emulators or Docker.
- **GitHub may cancel the iOS job after 15 minutes** when it finds no Mac runner. That is not a failure of the code:
  `gh run rerun <run> --failed`.
- **One simulator at a time.** Three test runs at once left the Mac unusable on 2026-12-25. Every local iOS test, by any
  session, goes through `lockf -k /tmp/kapp-simulator.lock xcodebuild test … -parallel-testing-enabled NO`.
- The iOS app is registered in the test tenant since 2026-12-26, so MSAL on iOS (#135) can go on.

- **Pushes to `main` and `develop` are refused on this computer** by a git hook and a Claude hook (#514), and
  `direct-push.yml` flags a push that has no pull request (#517). Images are built only on `develop` (#517).
- **`scripts/verify.sh` runs CI's checks locally** and publishes the `local/verify` status (#515). The backend and
  end-to-end jobs need Docker running and have not been tried through it yet.
- **Only Brian writes to the repository** since 2026-12-26. The rest of the team reads.

## Waiting on Brian

- **The phones**: both are connected and take the app. Pending: a second Android phone to compare, and a complete
  Microsoft sign-in, which on the iPhone waits for the public entrance.
- **The university's word on animating the K** (#496): it is its logo.
- **Opening the public entrance** (#492): he said yes. He has to allow Funnel for the server in Tailscale.
- **The portal's Microsoft sign-in**: its new address has to be added as a redirect in Entra. The phones do not need it.
- **Matching rooms on the plan**, on the server: Edificio Central has 71 teaching rooms
  with no place. It is the one piece no agent can do.
- **A release to `main`**, after he tries the phones: GitHub's three dependency alerts (one critical) are on `main` and
  close with it.
- **The profile photo on a real Android phone** (#296, fixed in #389): the original failure was not reproduced.
- **CPC1's P1 stairs:** "Escalera principal" and "de emergencia" are swapped against the other floors. Which names are
  right has to be seen in the building. Until then they carry no `verticalCode`.
- **One real Microsoft sign-in** on Android with MSAL 8.7.1 (#295).
- **Android platform 37.1** on the computers of whoever builds the app.
- **The 9A measures** (84 to 94 in the survey sheet), for the provisional Carrera 9A exit of EC P1 (#221, #248).
- **The photos of the plans**: `levantamiento edificios/` is almost entirely in iCloud only. Brian downloads the folder
  from Finder, and then #256 resumes.
- **Sketches for EC floors 2 to 8**, in `Sketchs/` (phase 5, #58).
- **Outside the repository:**
  - with Gabriel Cruz Parra (IT): access to the real SINU, the institutional Entra ID tenant, and the production
    server;
  - the Firebase project and the Apple Developer account, needed by phases 7 and 8.

---

## Housekeeping for Core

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
2. Give each worker its next purpose from the queue above when it finishes one. The sessions are fixed.
3. Keep this folder current after each batch of merges, and close the issues by hand.
4. Stay: Core no longer rotates. After a compaction, read this file first.
