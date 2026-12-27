# Backend State

> Owner: Backend. Refreshed by Core on 2026-12-18 from Backend's hand-over, `develop` at `126e0a7` (v0.3.0). Nothing
> has merged since 2026-11-20: "In flight" lists what waits on Brian.

---

## Built and working in `develop`

| Service | Contract | What it does | Latest migration |
|---|---|---|---|
| auth-service | auth 1.3.0 | Microsoft sign-in through `POST /auth/microsoft`, checked by `MicrosoftIdTokenVerifier` (RS256, iss, aud, exp; #102, #104). The PORTAL client requires a permission. Rotating refresh tokens with family revocation on reuse (#82). `GET /auth/sign-in-options` (#141). Password sign-in only behind `KAPP_LOCAL_SIGN_IN`, and 404 when it is off (#83). One profile role (STUDENT, PROFESSOR, STAFF, or UNASSIGNED when the directory says nothing, #252) plus permissions (ADMIN, RECEPTION, MAINTENANCE, MODERATION, WELLBEING). `KAPP_FIRST_ADMINS` grants the first ADMIN. `PUT /auth/admin/accounts/{id}/roles`, synced to user-service (#103). Admin endpoints for accounts, temporary passwords (#116), invitation codes (hidden in the portal, #257; removed in #255) and visitor passes | V005 |
| user-service | user 1.2.2 | Profiles without identity document or phone. `academic` is read-only from the test SINU (#76–#80). `PUT /internal/users/{id}/roles` | V003 |
| semaphore-service | semaphore 2.0.2 | SINU course statuses, read-only through `SinuRecordPort` and `FakeSinuRecordAdapter` (#79). Editable plans at `/me/plans` (`plannedLevel` 1 to 12; a pending course not before the current level, a failed one only in the next period, #253). The catalogue of the 23 pensums; a prerequisite may name an elective slot (#323; the plans print Énfasis I-II-III and Área profesional I-II-Práctica) | V011 |
| schedule-service | schedule 2.0.2 | Current classes only: `/me`, `/me/day`, `/me/week`, `/me/periods`, from the test SINU (`SinuTimetablePort`, #78). No database | none |
| map-service | map 3.10.0 (#252, #213, #300) | Buildings, floors, layouts, spaces, types, campuses, ground, structures and survey. ETag. `sinuSedes` (#77). `labelPoint` on every drawn space. `verticalCode` and `GET /api/map/buildings/{code}/vertical-cores` (#213). `GET /api/map/directions` (#300): steps with a `kind` and a `precision`, never sentences (ADR 0011) | V018 (`verticalCode` on 78 stairs, lifts and ramps, #309) |
| api-gateway | none | Routes by name, with no registry (#64). Answers 500 when a service is down (#157) | none |

- **Local helpers:** fake OIDC (mock-oauth2-server on `:8090`, with test users for student, professor and staff;
  #102) and the Prism mocks on one port, `:4000` (#40).
- **Admin portal (`web-admin`):**
  - Microsoft PKCE sign-in plus `/auth/callback` (#141);
  - renewal across tabs, and sign-out (#142);
  - entry by any permission, a menu by permission, and `sectionGuard` (#169);
  - the permissions editor in Users (#172);
  - a CSP and security headers, guarded by `check-security-headers` in `pnpm test` (#179);
  - bilingual, guarded by `check-i18n`.
- **Tests:** about 900 in the full backend reactor, 143 in map-service, and 234 in the portal. All green on the last
  full run.
- **Dependencies on 2026-11-04:**
  - springdoc 2.10.0 (#150);
  - Angular 22.2.4/22.2.5 and other npm patches (#152);
  - vitest 5 is pending in #153.

---

## Infrastructure

- **Compose:**
  - project `kapp-<KAPP_STACK>` (#146);
  - profiles `mock`, `core`, `academic`, `map`, `full` and `dev`;
  - every service reaches the shared Atlas development cluster;
  - fake OIDC by default;
  - `local-db` (ADR 0010, #240): a local MongoDB for evaluation and offline runs only, started by
    `scripts/run-locally.sh` or `.ps1` with secrets generated on that computer. Walkthrough in `docs/RUN-LOCALLY.md`.
- **Dev server (LABB):**
  - follows `develop` through GHCR images (`dev-images` publishes 7 services, schedule included; #156) and the agent
    in `deploy/dev-server/`;
  - runs the gateway, auth, user, semaphore, schedule, map and the portal;
  - Microsoft-only sign-in against the test tenant (#62, #148), with `KAPP_LOCAL_SIGN_IN=false`;
  - four real sign-ins passed on 2026-10-20, and `verify-hive` reports 0 failures.
- **Map data:** edited in the portal, and backed up into the seeds with `export-map-snapshot.py`.

---

## Done on 2026-11-05

- **EC floor 1** (#183, then #193): traced from Brian's sketch, with rooms squared by `scripts/plan-tracing/regular.py`
  (walls level or plumb, shared walls on one line, stacked stairs and lifts as anchors). V016 loads it and keeps the
  old floor in `map_replaced_floors`. #218 redraws its auditorium wing (below).
- **Re-registering P1 later** regenerates it from the sketch: copy any room edited in the portal into
  `traced/ec-p1-a-mano.json` first (after `export-map-snapshot.py`), or it is lost.
- **#155 closed:** Horario works on the dev server for the Microsoft-signed-in test student (#203: the dev server's
  compose gave schedule-service its neighbours' URLs, Feign timeouts are read again, the pensum is read once).
  Brian verified it on the emulator.

## Done on 2026-11-19

- **#221 (#218):** EC P1's auditorium redrawn from its plan's walls (`scripts/plan-tracing/wip/aud_walls.py`), the
  floor's outline, and the Carrera 9A exit. `P1-9A-PASILLO`, `P1-9A-RAMPA` and `P1-9A-ESCALERA` and the booth's
  place are **provisional** until Brian takes `in-09` to `in-19` (84 to 94 in the survey sheet). The gate is #248.
- **#252 (#249):** `ROLE_UNASSIGNED`, read access to the map and `/api/users/me` only; the portal shows "Sin rol".
- **#253 (#250):** the two plan level rules in `AcademicPlanService.place`, from `PlanLevels`.
- **#257 (#255):** the portal's invitation codes page hidden.

## Done on 2026-12-24

- **#309 (#213):** V018 loads `verticalCode` on 78 stairs, lifts and ramps of the seeds (EC, CPC1, JAAB, BI, MU). EC's
  stairs A, B and C each reach only some floors; its lifts reach P1 to P8.
- **#300:** `GET /api/map/directions` (map 3.10.0), `DirectionsService` and `WalkEstimate`. Precision is `ROOM` when
  placed, `WING`, `FLOOR`, or `BUILDING` for a placeholder space. Cores are never chained; options come lifts, ramps,
  stairs, then by `verticalCode`. `stepFree` is `UNKNOWN` until a floor is checked. Tests on the real seeds
  (`DirectionsTest`) and on fixtures (`DirectionsFixtureTest`).
- **Search order (#317):** ties break by building, floor and code, so a result never shows on two pages.

- **#285:** the portal's Usuarios page reads `GET /auth/sign-in-options` and shows "Temporary password" and "Create an
  account" only when `localSignIn` is true. It hides both while the answer is pending and when it could not be read,
  the opposite of the login page, because a button that can only fail is worse than none. The bulk actions have no
  password action, so they are unchanged. PR on `bugfix/portal-password-actions`.
- **#292:** user 1.2.2 adds an `unassigned` example (`ROLE_UNASSIGNED`, invented person) to `GET /api/users/me`, so the
  Android demo can show "Sin rol". Additive. The Android demo itself is not touched. PR on
  `feature/user-no-role-example`.

- **#61, lost-and-found contract 1.0.0 (#345):** `docs/api/lost-and-found.openapi.yaml`, with its Prism mock (port 4016),
  the portal's API console entry and the Spanish for it. No service yet. Core approved these choices: 2 claims per
  object and 3 open per person; `ROLE_UNASSIGNED` and visitors refused; only `ROLE_RECEPTION` reads descriptions
  (not `ROLE_ADMIN`); 8-character codes; 5 wrong hand-in codes per 15 minutes and 10 wrong delivery codes per 10;
  a `400` does not spend the code; Reception can release a confirmed claim; nobody decides on their own claim or
  hand-in; Reception sees institutional e-mails (never members, never a notice).

- **#61, lost-and-found-service, step 1 (skeleton):** module on port 8087 with its own database
  (`MONGO_LOST_AND_FOUND_URI`, no Atlas account yet), `@EnableMongock`, Compose profile `lost-and-found`, gateway route
  `/api/lost-and-found/**` (default URL, so no running service needs a new variable) and `GET /categories`. Built and
  off: the dev server does not run it and the image is not in `dev-images`. Access is `ROLE_STUDENT`, `ROLE_PROFESSOR`,
  `ROLE_STAFF` or `ROLE_RECEPTION`; `ROLE_ADMIN` is not Reception.
- **#61, step 2a (codes):** the `codes` collection holds only an HMAC-SHA256 of each code under
  `KAPP_LOST_AND_FOUND_CODE_SECRET` (32 characters or more; no default, and the service does not start without it
  except in the `local` profile, which makes a random one per run). `CodeService.spend` is one conditional
  `findAndModify`; `AttemptLimiter` counts an attempt before the code is looked at and gives it back for a right
  code, so a burst of guesses stops at the limit; `CodeGate` spends the code and does the authorised work in one
  transaction. `POST /reception/handin-codes` issues them. Wrong, expired and used are one `InvalidCodeException`
  (403); past the limit is a `429` with `Retry-After`. Tests: two simultaneous spends, a burst of 40 guesses.
  A transaction that MongoDB aborts for a write conflict runs again (`TransactionRunner`, up to 6 times, then `503`
  with `Retry-After`); the work inside can therefore run more than once, so it writes only to MongoDB and its ids are
  drawn before. The attempt stays counted only for an invalid code.
- **#61, step 2b (hand-in):** `POST /api/lost-and-found/items` (lost-and-found 1.0.1 adds its `503`). The form is
  validated whole before `CodeGate` is called, so a `400` neither spends the code nor counts; the object, its
  `HANDED_IN` event and the spent code are one transaction. Repositories extend the bare `Repository` and a test
  (`NothingIsEverDeletedTest`) fails if one can delete or if main code calls a removal. Place names are null until step 3
  checks the places against map-service. Next: the lists, then places.
- **#61, step 2c (lists):** `GET /items` (what is `IN_STORAGE`, newest first, filtered by `categoryCode` and `buildingCode`)
  and `GET /me/handed-in`, by opaque cursor tied to its filters (`PageCursor`: instant, id and a fingerprint of the
  filters; another filter, a stranger's cursor or `limit` out of 1 to 50 is `400`). Neither list has the description, an
  e-mail or who handed the object in (`ItemViews`, and tests that read the raw body). V003 adds the storage index.
  Lost-and-found 1.0.2: a `foundAt` up to 5 minutes ahead is kept as the server's time, and a new object is written
  with `insert`. 
- **#61, step 3 (places):** `MapPort` / `FeignMapPort` ask map-service (`GET /buildings/{code}`, `GET /spaces/{code}`) with the
  caller's own token, the only Feign edge of the service (AGENTS.md). A building, floor or space the map does not know,
  or a space on another floor, is `400` with the field; a map that cannot answer is `503` with `Retry-After`; both are
  decided before `CodeGate`, so they neither spend the code nor count. The names are stored with the object at
  hand-in (lost-and-found 1.0.3). Timeouts 1 s / 2.5 s. Next: claims (step 4).
- **#61, step 4a (create a claim):** `POST /items/{itemId}/claims`. The limits (2 per person per object, 3 open per
  person) are unique indexes, not counts: a claim takes an `attempt` (1 or 2) on its object and a `slot` (1 to 3) among
  the person's open claims, and two requests that pick the same place collide, the transaction runs again and the second
  counts what the first left (`WriteConflicts` now treats a duplicate key as retryable too). **Whoever makes a claim
  final must `$unset` its `slot`** (steps 5 and 6), or the person keeps that place. One 409 message for the finder, a
  limit and a late claim, so the answer never says who handed the object in; the claim, its `CLAIM_SUBMITTED` event and a
  `claimsSent` touch on the object (which serialises it against a confirmation) are one transaction. Next: `GET
  /me/claims` and cancel (4b).
- **#61, step 4b (my claims, cancel):** `GET /me/claims` (own claims, newest first, cursor tied to the filter, a rejected
  one shows only its status) and `POST /me/claims/{claimId}/cancel`. A description is now measured after the strip
  (`"          a"` is 400). **`ClaimTransitions.move` is the only place a claim changes status and loses its `slot`**; cancel,
  reject, release and deliver (steps 5 and 6) must call it, and a test scans the sources so no other class can `$unset`
  a slot. It is one update conditional on the status the caller expects, so two simultaneous cancels leave one event.
  Cancelling a confirmed claim also puts the object back from `RESERVED` to `IN_STORAGE` and voids its delivery code,
  in the same transaction. Objects change by field updates only: `ItemRepository.save` is gone, because a save would
  erase `claimsSent`. A claim that is not yours is the same 404 as one that does not exist. Next: Reception (step 5).
- **#61, step 5a (Reception reads):** `GET /reception/items` (every object, filter by status and category, newest first,
  with `pendingClaims`) and `GET /reception/claims` (`PENDING` by default, oldest first; any other state newest first),
  with the descriptions, e-mails and, on a claim, `rejectionReason` (a new field of the stored claim, written by step 5b).
  Only `ReceptionListService` builds these views, only `ReceptionListsController` serves them, and their DTOs hide the
  text from `toString`. Cursors are tied to list and filter; V005 adds the claims index (objects already have V003's). Next: confirm, reject and
  release (5b).
- **#61, step 5b (Reception decides):** `POST /reception/claims/{id}/confirm|reject|release`, all in
  `ReceptionDecisionService`. Each moves the claim with `ClaimTransitions.move` (conditional on the status expected) and
  the object with `moveItem` (confirm `IN_STORAGE`→`RESERVED`, release the reverse), plus one event with who did it, in
  one transaction; two confirmations on one object leave one, because the second `moveItem` finds it reserved and the
  whole transaction rolls back. Nobody decides on their own claim (409, the same as every other refusal); an unknown
  claim is 404. A reason is 5 to 300 characters after the strip. The rejection reason is kept on the claim and in the
  event, never in `GET /me/claims`; a release keeps its reason in the event only. Releasing voids the delivery code and
  leaves the other pending claims in the queue. A confirmed claim keeps its `slot`. Next: delivery (step 6).
- **#61, step 6 (delivery):** `POST /me/claims/{id}/delivery-code` (owner of a `CONFIRMED` claim; a new code voids the old
  ones; the claim is touched with a conditional `$inc codesIssued`, so it collides with a release or a cancellation made
  at the same time and no live code is left on a claim that ended) and `POST /reception/deliveries`, through `CodeGate`:
  the attempt is counted outside the transaction and refunded on any failure that is not a bad code, so a rolled-back
  delivery does not undo the count nor keep the code spent. In one transaction: claim `CONFIRMED`→`COMPLETED`, object
  `RESERVED`→`DELIVERED`, every other pending claim `CANCELLED`, all through `ClaimTransitions` (places given back), one
  event each. Reception cannot deliver its own claim (409, code not spent). Next: notices by outbox (step 8).
- **#61, step 8a (a topic for lost objects, notification 1.0.1):** `TopicCatalog` gains `LOST_AND_FOUND` (not locked) with
  `CLAIM_CONFIRMED`, `CLAIM_REJECTED`, `CLAIM_CANCELLED` and `HANDED_IN_DELIVERED`; targets `CLAIM` (claim id) and
  `HANDED_IN_ITEM` (object id). Silencing its push leaves the notice in the inbox (`LostAndFoundTopicTest`). Next: the
  outbox in lost-and-found (8b).
- **#61, step 8b (notices by outbox):** what a change owes is saved in the same transaction (`notificationOutbox`; the
  message's id is the history event's id, so one event leaves at most one notice and the idempotency key is
  `lost-and-found:<eventId>`), and `NotificationDispatcher` sends it later, outside every transaction, with growing waits
  up to an hour: a notification-service that is down delays a notice and never blocks or undoes a change. A sent
  message becomes `SENT` and a TTL on `sentAt` drops it after 7 days (no other collection has a TTL, and the code never
  deletes); a 400 stays `DEAD`, with a log of id and type only. Who is told: the owner when Reception confirms or
  rejects the claim, releases it, or the object goes to somebody else; whoever handed the object in, when it is
  delivered. The owner's own withdrawal tells nobody. The texts are in `Notices`, in «tú», with no description, reason,
  e-mail, object or actor. **Off by default:** with `KAPP_NOTIFICATION_SERVICE_URL` empty nothing is written and no queue
  grows, so **when it is switched on, no notice goes out for what happened before**. Set the same `KAPP_INTERNAL_TOKEN`
  as notification-service, which must already have the `LOST_AND_FOUND` topic (notification 1.0.1), or its types are
  refused with 400 and kept `DEAD`. Step 7 (history) was written with each step: events in the same transaction, and
  `NothingIsEverDeletedTest`. The read of the history was not there until step 7b.
- **#61, step 7b (history read):** `GET /reception/items/{itemId}/history`, oldest first, with who did each thing and
  Reception's reason where there is one; an unknown object is 404; Reception only. Next: the issues for the Kotlin, Swift and portal clients (step 9).

### lost-and-found-service: the plan, in small pull requests

For whoever builds it. Model it on `notification-service` (same layers, same security, same tests); the contract is
the spec, and every rule below is in its description.

1. **Skeleton:** module and Dockerfile, `@EnableMongock`, `MONGO_LOST_AND_FOUND_URI` and Compose profile
   `lost-and-found` (no Atlas account yet: Brian creates it), gateway route `/api/lost-and-found/**`, the `dev-images`
   entry (the dev server stays untouched), and `GET /categories` (a constant list; `photoAllowed` false for
   `DOCUMENT`, `ID_CARD`, `BANK_CARD`).
2. **Codes and hand-in:** the `codes` collection (kind, hash, owner, `expiresAt` with a TTL index, `usedAt`), spent
   by one atomic `findAndModify`; wrong-attempt counters per account and window (a TTL document, `429` with
   `Retry-After`, even for a right code); `POST /reception/handin-codes`; `POST /items` (validate everything
   **before** spending the code); `GET /items` (cursor, as notifications do) and `GET /me/handed-in`. One `403`
   body for wrong, expired and used.
3. **Places:** validate `buildingCode`, `floorCode` and `spaceCode` against map-service and add the names. That is a
   new Feign edge (map is read-only reference data, called with the caller's own token like schedule does); keep it
   behind a port so tests use a fake, and answer `503` when the map is down. Name it in AGENTS.md's edge list.
4. **Claims:** `POST /items/{id}/claims`, `GET /me/claims`, cancel; the limits (2 per object, 3 open) and the
   rule that the finder cannot claim. `404` for an id that is not yours. The e-mails come from `CurrentUser.email()`
   (the token's `email` claim) and are stored at creation.
5. **Reception:** the lists with descriptions and e-mails, confirm, reject, release, with the state machine in one
   class and `409` for everything else, and the rule that nobody acts on their own claim. Confirming sets the item
   `RESERVED` in the same transaction; two confirms on one object must not both win (a conditional update).
6. **Delivery:** `POST /me/claims/{id}/delivery-code` (a new code voids the old one) and
   `POST /reception/deliveries`; delivering closes the other pending claims as `CANCELLED`.
7. **History:** an append-only `itemEvents` collection written in the same transaction as every change above (do it
   with each step, not at the end). No repository method deletes; add an architecture test that fails if one does.
8. **Notices:** through the outbox pattern of user-service, to `/internal/notifications` (owner: confirmed, rejected,
   cancelled; finder: delivered). No detail, no reason, no e-mail in `title` or `body`. Needs the notification topics.
9. **Then:** issues for Kotlin, Swift and the portal (Reception's desk screen), and photos with MinIO later.

Things to keep in mind: codes and e-mails never go in logs; hash codes with an HMAC and a server secret (a bare hash
of eight characters is guessable offline); the Testcontainers tests run only in CI; Docker Desktop stays quit.

## Damage reports (#397)

Contract 1.0.0 is `docs/api/damage-reports.openapi.yaml` (#401); the Prism mock is on `:4017`. The service
(`report-service`, off on the dev server) follows in small pull requests, modelled on `lost-and-found-service`:

1. **Done (skeleton PR):** module on `:8088`, `MONGO_REPORT_URI` (Compose profile `report`, no Atlas account yet),
   gateway route `/api/damage-reports/**` (`KAPP_REPORT_SERVICE_URL`, default by name, so no
   existing service needs a new variable), and `GET /categories`. Off on the dev server. It joins `dev-images`'s
   `SERVICES` only when it is switched on there, as with notification and lost-and-found.
2. **Create is done (PR 2a):** `POST /reports` with the place checked against map-service (`503` when it is down), the
   open cap kept by a conditional increment of a per-account `reportQuota` document, "one open per category and
   place" by the partial unique index on `openKey`, and 5 new in 24 h counted inside the same transaction. Closing a
   report must `$unset` its `openKey` and decrement the quota in the same transaction. `description` is returned only to
   the author until validated.
   **The lists are done (PR 2b):** `GET /reports` (open states by default, `status` only a public one, place filters at
   or below the place and each needs the level above, newest first), `GET /me/reports` and `GET /reports/{id}`. What is
   public is decided in the query: a `DISMISSED` or `WITHDRAWN` report of another is never fetched (`400` by `status`,
   `404` by id). The cursor carries a fingerprint of the filters and of the list (public or own), and a cursor of
   another filter or list is `400`. `affectedByMe` is read from the affected documents (the author's own is always true), and
   `dismissalReason` is `null` until maintenance can dismiss.
3. **"Also affects me" is done (PR 3):** `PUT` and `DELETE /reports/{id}/affected`. The affected document's id is
   report and person together, written with an upsert, so joining twice counts once. The report's `affectedCount` is
   moved by a conditional update on its own document (status open) in the same transaction, written before the
   quota and the log so a collision wastes the least, with 20 attempts instead of 6, which is the revision
   counter Core asked for: a resolve or withdraw writes that document too, so MongoDB aborts the second and it is run
   again. The author is already counted (`409` for them); a final report is frozen (`409`); what is not visible is
   `404`. 60 real changes an hour, counted in the same transaction after touching the account's `reportQuota`
   document (`429` with `Retry-After`); a repeat that changes nothing is not a change. The lists now read
   `affectedByMe` from the affected documents. Withdraw and resolve add their own race tests against joining when
   they land.
4. **Closing moves are done (PR 4):** `POST /reports/{id}/withdraw` (author alone, `REPORTED`, nobody else joined),
   `POST /maintenance/reports/{id}/resolve` and `/dismiss` (reason 10 to 300, never the author). One class,
   `ReportMoves`, does the five things a closing needs in one transaction: the conditional update on the state (two
   moves at once, the second is `409`), `$unset` of `openKey`, the author's `reportQuota.open` down by one (once,
   because only the winner gets there), the history event, and the report document written so a racing join aborts
   and retries against the closed report. `dismissalReason` is read from the `DISMISSED` event, only for its author.
   `AppendOnlyTest` fails on any delete in the service except taking a person off a report. **Validate and start are done (PR 5a):** the same
   `ReportMoves.move` now separates *moving* from *closing*: only a closing removes `openKey` and frees the author's
   place, so validating and starting keep both (`ValidateTest` shows it). The outbox, the affected people and the quota collections are made ahead by `V004_ReportCollections`, so two first writes at once do not collide creating them. Validating writes one `reportOutbox` document
   (`REPORT_VALIDATED`, id = kind + report, author, report, 10 points, time) in the same transaction, with nothing a
   person typed in it; no one delivers it yet and it needs no new variable. Nobody validates their own report (`409`).
   **Maintenance's reads are done (PR 5b):** `GET /maintenance/reports` (every state, with text, author and the
   dismissal reason; the `REPORTED` queue oldest first, everything else newest first; same filters and the same cursor
   fingerprint as the member lists, so a cursor of another filter or list is `400`), `GET /maintenance/reports/{id}`
   and `GET .../history` (oldest first; two events in one millisecond keep the order of a report's life, then id).
   An unknown `status` or category is `400`, in the member list too: a typo is not an empty list. The reasons of a page
   come from one query for the whole page. `actorId` only appears here, never in a member route.
5. **Done in PR 2a, 3 and 5a:** the limits (5 new in 24 h, 60 changes an hour, 10 open, one open per category and
   place) and the points event in the outbox. Only the notices are left: they wait for the notification topic.

Core approved `WITHDRAWN` and that maintenance cannot validate or dismiss its own report (#401). Rules for the
service, from Core's review:

- Counting `affected` documents is not enough for "withdraw only if nobody else joined" and "a final report's count
  is frozen": two simultaneous transactions do not see each other. Joining and leaving also write the report's own
  document in the same transaction (a revision counter conditioned on the status), so Mongo detects the collision
  and the call is retried, then `503` with `Retry-After`. Tests with real threads: join against withdraw, join
  against resolve, and two people joining at once (both `200`, count +2).
- "One open report per category and place" needs a partial unique index, and "10 open" per account needs a
  guarantee in the database too, not a read first. Test: two identical simultaneous `POST` give one `201` and one `409`.
- Texts and e-mails never go in logs, notices or the points event of the outbox.

## Portal: Reception's lost-and-found desk (#381)

Built in four small PRs by the Portal session, against lost-and-found 1.0.3 and its Prism mock (port 4016, run with
`prism mock` from npm, no Docker). One page, `/lost-and-found`, in the menu for `ROLE_RECEPTION` alone.

- **PR 1 (foundation):** `LostAndFoundService`, `deskProblem` (what each status means at the desk) and the page shell.
  `ApiError` gains `retryAfterSeconds`, read from `Retry-After`.
  - *Not available* is only a `502`, a `504`, or a `503` the gateway sent (no `Retry-After`, its fixed words). A `500` is
    "we could not read", and status `0` is the person's connection. None of them shows an empty list.
  - A `503` with `Retry-After` is the service being busy: nothing was spent.
  - The `409` and the `403` are never explained by one cause: the contract merges several on purpose.
  - **Open:** the gateway's CORS (`CorsConfig`) exposes no headers, so a browser on another origin cannot read
    `Retry-After` (portal on :4300, gateway on :8080). The page then says "wait a few minutes" on a `429` without a
    number, and tells a busy `503` from an off one by the gateway's words. Fix is `setExposedHeaders(Retry-After)`
    in the gateway, not done here.
- **PR 2 (hand-in code and objects):** `HandInCodeComponent` and `ItemsPanelComponent`. The Generate button takes the focus
  on opening and Enter makes the code, shown in two groups of four and counting down to the answer's `expiresAt`. The
  code is one signal: dropped on expiry, on hiding and on leaving; never in the address, console, storage or clipboard.
  Objects: filters by state and category, cursor paging, and each object's history oldest first. Who did an event is
  named only where its type says so (Reception for confirmed, rejected, released and delivered; the claimant for a
  claim sent and a delivery code issued); a hand-in or a cancellation shows the short account id.
  Prism 5.16.0 answers `415` to a POST with a body where the contract has no `requestBody`, so `handin-codes` and
  `confirm` send none.
- **PR 3 (claims queue):** `ClaimsPanelComponent`: the claimant's description beside the object's, the claimant's e-mail,
  Confirm in one click, Reject and Release with a reason (5 to 300 characters once trimmed). Reception has not yet judged
  whether the person is the owner, so the screen says "claimant" ("quien reclama"), never "owner". It says who sees the
  reason before it is written: Reception only; the claimant is told the claim was rejected, or cancelled, and not why
  (contract 1.0.3). The identity-card reminder shows on confirmed claims only: that is when the person is at the desk.
  - **Nothing is said before the list is read.** A `409` (the contract keeps three causes together) or an answer that
    never came is settled when the list has been read again, for every such decision at once, and says what that read
    showed. A claim that is gone may be your decision, somebody else's or a cancellation by the claimant; one missing
    from a page that has more after it (the `CONFIRMED` list is newest first) is "we do not know". A filter change in
    between says it could not check.
  - A decision that lands while a read is out makes one more read, so the stale list cannot bring the claim back.
  - Every decision makes the objects list read itself again, and with it the open histories of objects still listed.
  - A failed write says it could not be done; "not an empty list" is for reads only.
  - The filter also lists `CONFIRMED` claims, where Release is. Each message and button names its claim.
- **PR 4 (delivery, `feature/portal-lost-found-delivery`):** "Deliver an object" opens the Confirmed list, with a filter by
  e-mail over the claims already read (in memory, never in the URL). A row's Deliver shows the claimant's e-mail first, to
  hold against the identity card, and only after "It matches" the code field. Captures: `docs/design/portal-lost-and-found/pr4-*`.
  - **The code lives in one signal**, is normalised, checked against its alphabet before sending, and is emptied from the
    field as soon as it is sent whatever the answer; never in the URL, console or storage. One 403 text for wrong, expired or used.
  - **The request lives in the panel**, not the form: closing, filtering, typing in the e-mail box or a refresh that drops the
    claim cannot cancel it, and its answer is always shown. Cancel does nothing while it is out.
  - **A delivery that closed another claim than the chosen one** is a warning, not a success: "do not hand over anything yet",
    the e-mail the code was for, to compare with the card, and what to do if it does not match. Nothing says the chosen claim was delivered.
  - **A `429` locks every delivery form** for the `Retry-After` seconds (countdown computed from the clock, in no live region, announced only when
    it starts and ends; when the header is missing, a guess of a minute that ends saying we do not know and to try again). The busy `503` says nothing was spent.
  - **A lost answer says nothing until the list is read again**; then it says what the read showed (still confirmed: not
    handed over; gone: may already be handed over, check the history before asking for another code; more pages: unknown).
  - A decision remembers the filter it was taken in: if the list changed meanwhile, it reads again instead of removing the claim.

## Lift names of Edificio Central (#392)

- One name per lift on every floor: `EC-ASC-BANOS` is "Ascensor grande (junto a los baños)" and `EC-ASC-CENTRAL` is
  "Ascensores pequeños (junto a las escaleras)". The names they had are aliases, so search still finds them.
  Codes, `verticalCode`, shapes, the graph and `P1-ASC-NORTE` did not change.
- **How the correction reaches a database that has data:** no migration. `V007_TracedCampus` reloads `db/seed/map/`
  at every start when its fingerprint changes. A floor nobody edited is replaced by the seed; on one somebody
  worked on, `FloorMerge` keeps what they typed (a name they changed stays) and takes the rest from the seed. A floor
  whose last load is unknown is left as it is and named in the log. It needs no new variable.
- `VerticalCodeTableTest` fails if two floors name one lift differently. Docker is off on the Mac, so the
  Testcontainers tests ran only in CI.

## In flight

- **notification-service (#60), four parts.** Contract (#327), inbox and internal endpoint (#330), preferences and
  devices (#331) and the push port (#335) are in `develop`; the user-service outbox is this PR (#333).
  - *Service.* Needs `MONGO_NOTIFICATION_URI` (Compose profile `notification`; no Atlas account exists yet). A new
    notification is pushed to the person's phones when the topic's preference allows it. The push runs in its own
    small executor (2 threads, queue of 200): when full it is dropped with a log line that names only the notice,
    and the call still answers. A rejected token removes its device. The only adapter is `NoopPushSender` (no
    Firebase yet), so nothing is sent.
  - *user-service outbox.* A transactional outbox (`notificationOutbox`, V005) written in the same transaction as a
    role or permission change, and a dispatcher that posts it to `/internal/notifications` with a key made from the
    message id. A newer notice of the same type replaces the one still waiting, so a late retry never tells a
    role the person no longer has. It is OFF while `KAPP_NOTIFICATION_SERVICE_URL` is empty (the default, and what
    the dev server has): no outbox write, no transaction, nothing sent. A 400 sets the message aside as `DEAD`; 5xx,
    401 and network errors retry with a wait that doubles up to an hour.
  - The dev server stays untouched until Brian decides to deploy notification-service.

| PR / branch | Issue | State |
|---|---|---|
| #266 | #241 | `KAPP_FIRST_ADMINS` grants ADMIN only to a new account, or to one with no permission whose roles no admin ever set; auth 1.2.1. Green |
| #268 | #246 | Fake OIDC only with `local-db`; `StandInSignInGuard` stops auth-service on Atlas with a non-Microsoft issuer; auth V006 and user V004 delete the `@kforge.dev` accounts and profiles; `create-dev-accounts.sh` removed. Green |
| #271 | #255 | Invitation codes removed everywhere; auth V007 drops the collection; `/auth/register` stays for local development only, with no code, and gives `ROLE_UNASSIGNED`; auth 1.3.0. Green, conflicts after #266 (see `core.md`) |
| #272 | #157 | The gateway answers 503 when a service is down and 504 on a timeout, with the ApiError body; `docs/api/README.md`. Green |
| #273 | none | `docs/state/backend.md` as of 2026-11-25. **Superseded by this file: close it, do not merge** |
| #280 | #245 | Usuarios redesign: profile and permission columns, a side panel, bulk actions, confirm dialogs. Screenshots in `app/frontend/web-admin/docs/screenshots/usuarios-245/` |
| #281 | #143 | The profile's program name is the catalog's (`ProgramNames`, kept an hour), with SINU's spelling as the fallback; user 1.2.1. The dev-server compose gives user-service `KAPP_SEMAPHORE_SERVICE_URL` |
| #282 | #198 | The portal's `CATEGORY_COLORS` generated from `docs/design/map-style.json` |
| #284 | #213 | Contract: `verticalCode` and `GET /api/map/buildings/{code}/vertical-cores`; map 3.9.0 |
| #289 | #213 | map-service: `verticalCode` through every layer, `SpaceRules`, `FloorMerge`, `GET /api/map/buildings/{code}/vertical-cores`, snapshot export, and `VerticalCoreTest`. Testcontainers tests run only in CI; waits on #284's contract |

## Pending decisions

- Testcontainers integration tests run only in CI while Docker Desktop is quit on the Mac.

## Map direction (Brian, 2026-11-04)

- **Visual reference:** Mappedin and similar flat 2D indoor maps, not 3D. The shared style is
  `docs/design/map-style.json`, and the renderer plan is issue #194.
- **Goal after the shapes: point-to-point routes across floors.** Data must grow toward walkways as real spaces,
  openings that connect units to walkways, and vertical connections between levels. IMDF (OGC CS 20-094) is the
  reference model, not adopted wholesale. Backend's proposal for this is the last comment on #183.
- **Inputs:** the sketches and the survey live only on Brian's Mac (see `core.md`).

### Other

- `feature/kubernetes-kind` (#59) is stale: one commit from 2026-09-23, from before Eureka was removed.

---

## Phases

| Phase | Issue | Status |
|---|---|---|
| 0–2 | #54, #55 | Done |
| 3 · Microsoft sign-in, refresh tokens, roles and permissions | #56 | Done and closed (#141, #142, #169, #172, #179, #148, #156) |
| 4 · End-to-end journeys per profile | #57 | The journeys run in CI; not yet a required check (see above) |
| 5 · EC floors faithful to reality | #58 | P1 done (#183, #193; auditorium from its plan in #218). P2 to P8 wait for Brian's sketches |
| 6 · Kubernetes with kind, and production | #59 | Branch stale. Production waits on IT's server decision |
| 7 · notification-service | #60 | Built and off. Needs Firebase, and APNs needs the Apple account |
| 8 · Points, voice, damage reports, lost and found | #61 | Lost and found: service built and off, screens in #379 to #381. The rest not started |

---

## Known debt

- #157: the gateway should answer 503, not 500.
- #143: one program name; the catalogue and SINU spell it differently.
- Not in an issue yet:
  - the team's development accounts have ADMIN but no profile role (legacy data; fixable with the editor);
  - local password sign-in opens an APP session (30 days) even from the portal;
  - `render-map-base`'s campus PNG drops to 1x to stay under 1 MB.

---

## Next

1. **#213, service (#289):** open and ready; wait for CI (the Testcontainers tests run only there) and for #284's
   contract decision on the `verticalCode` pattern.
2. **#213, data:** `verticalCode` on the ~90 stairs, lifts and ramps (EC 45, CPC1 16, JAAB 13, BI 12, MU 5), from each
   floor spec's `stack` in `scripts/plan-tracing`, in a migration plus the seeds through `export-map-snapshot.py`.
3. **#213, portal:** a `verticalCode` field in the space editor, shown only for CIRCULATION types.
4. **#256:** an outline on every EC floor, traced with `scripts/plan-tracing` like #221, never by eye. The overlays go
   to Core before the PR.

## Portal: maintenance desk (#415)

- **PR 1 (`feature/portal-maintenance-queue`):** `/maintenance`, read only, for `ROLE_MAINTENANCE` alone (`ROLE_ADMIN` alone neither
  sees the entry nor enters the route). Opens on `status=REPORTED`, oldest first, and says so. Filters by state, category and
  place (floor needs the building, space needs the floor); names come from the map API and `GET /categories`. "Not available",
  "could not read" and "no reports" are three different messages (`deskProblem` is reused from Reception). Paging by `nextCursor`;
  a new filter drops the cursor and a stale answer is ignored. The text and the e-mail stay on screen only. Captures in
  `docs/design/portal-maintenance/`.
- **PR 2 (`feature/portal-maintenance-moves`):** validate, start, resolve and dismiss in the report's detail. Each state offers only what
  the contract allows; an own report offers no validate or dismiss. Validate, resolve and dismiss ask first (start does not); validate says
  the text becomes public; dismiss needs 10 to 300 characters counted as the server does and keeps the reason if the request fails.
  `409` and "no answer" (0, 500, 502, 504) read the report again and say where it stands, repeating nothing; `503` says nothing was done.
  The row shows the new state until the list is refreshed. Captures `docs/design/portal-maintenance/pr2-*`.
- **PR 3 (`feature/portal-maintenance-history`):** the history, folded inside the detail and read only when opened (and again after a
  move, if open): what happened, when, from which state to which, oldest first as it arrives, the dismissal reason. Who: "You", "Whoever
  sent the report" or "Another person from maintenance" (the contract gives an id, never shown nor looked up). An unknown event type is
  shown as it comes. Also: a move answered while its detail was closed and reopened now shows its result. The end-to-end path is a
  whole-page test with the real route and guards and a hand-answered API (the portal has no browser tests). Closes #415.
- **Next:** #57 (notices and points delivery for the reports service).

## End-to-end journeys (#57)

`app/backend/e2e/` is a Maven module outside the reactor (JUnit, Java's HTTP client, Jackson). The `e2e` job of
`ci.yml` builds the images from the commit, starts the `local-db` stack (project `kapp-e2e`) and goes through the
gateway with the test sign-in. Keys and passwords are generated in the run; `collect-logs.sh` fails the job when a
service log holds a token, an address or a generated secret. It is **not a required check yet**: that was planned
after about ten green runs on `develop`.

| Journey | PR |
|---|---|
| Student: sign-in and renewal, semáforo, plan with an elective, timetable, the room of a class on the map | #486 |
| Professor: the sections they teach, their rooms, `403` on the semáforo | #550 |
| Administrative staff: the map only | #551 |
| Visitor: a day pass, the map only | #552 |
| Lost and found: hand-in to delivery, Reception's desk | #557 |
| Damage reports: from the author to resolved, Maintenance's desk | #559 |

The same job also checks access rules per operation, other people's data, the gateway's perimeter and the public edge.
`estudiante2` is a second student in `fake-oidc/config.json`; the test SINU serves every student the same record, so
the journeys prove that what each one creates is separate, not that the records differ.

A journey must not leave notices on `estudiante` or `estudiante2`: `OwnershipTest` reads their inboxes.

## Access tokens: issuer and audience (#506)

- Every service checks `iss` (default `https://kapp.konradlorenz.edu.co`, `KAPP_JWT_ISSUER`) and `aud` (default `kapp`, `KAPP_JWT_AUDIENCE`) of an access token, in the shared decoder of `common`. A blank
  value is the same as none. The compose files pass neither, so every service uses the defaults.
- auth-service issues `aud: kapp`. A token with **no** `aud` is still accepted, for the ones issued before; one with another `aud` is refused.
- **A2 (require `aud`) is waiting.** An access token lasts 1 hour (`KAPP_JWT_TTL`), a visitor's 24 hours. The images of #506 (`86c1570`) finished publishing on **2026-12-26 at 23:13:11 UTC**; that is the
  publication time, **not** the deployment time. The deployment is **to be confirmed** by Core. A2 is not merged before that and 24 hours after it.

## Public edge for the phones (#492)

- `app/backend/edge/`: `routes.json` decides every operation of `docs/api` as `phone` (what the Kotlin and Swift clients call) or `excluded` with its reason; `generate.py` writes `nginx.conf` from it
  (`--check` fails when they differ); `EdgeRoutesTest` fails when the file and the contracts disagree; `EdgeTest` asks a running edge in the CI `e2e` job.
- To open a route, change `routes.json` in the pull request that makes a client call it, and run `python3 app/backend/edge/generate.py`.
- Not switched on anywhere. The compose profile, `kapp edge on|off|status`, the published image and the README come next; Brian authorises turning it on.
