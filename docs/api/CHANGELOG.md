# API contracts: changelog

What changed in each contract under `docs/api/`, newest first. A version that breaks a client also
gets its own GitHub issue, labelled `contract`, with the migration for each client.

The contracts are the source of truth: the mocks serve them as soon as they merge
(`app/backend/microservices/mock/README.md`), and the services implement them in the pull requests
that follow. Until a service has caught up, its contract describes where it is going, not where it is.

## January 2027: notification 1.0.2 (additive, #397)

- **A topic for damage reports, `DAMAGE_REPORTS`**, not locked, with the types `REPORT_VALIDATED`, `REPORT_STARTED`,
  `REPORT_RESOLVED` and `REPORT_DISMISSED`, and the target kind `REPORT` (the report's id). Only the author of the
  report is told; the text carries the category and the place, never the description or the reason of a dismissal.

**Migrating a client:** nothing to do. A client that tolerates unknown values, as the contract asks, shows them already.

## December 2026: damage-reports 1.0.0 (new contract, #397)

- **New contract, `damage-reports.openapi.yaml`**, for `report-service`: anyone at the university says what is
  broken and where, and maintenance answers with a state everybody can see. Contract first: no service yet.
  - **Reporting:** `GET /api/damage-reports/reports` (the open reports, filterable by place: the app shows them
    **before** sending), `POST` to send one, `GET .../reports/{reportId}`, `GET .../categories` and
    `GET .../me/reports`. The place is the map's own and is checked against it; a map that cannot answer is `503`
    with `Retry-After`, never an unchecked place.
  - **Also affects me:** `PUT` and `DELETE .../reports/{reportId}/affected`. Idempotent, once per person, and the
    count is the number of different accounts, so two people joining at once both succeed. A final report's
    count is frozen; the author is already counted.
  - **States:** `REPORTED`, `VALIDATED`, `IN_PROGRESS`, `RESOLVED`, `DISMISSED`, and `WITHDRAWN`. Only maintenance
    moves the first five (`validate`, `start`, `resolve`, `dismiss` with a required reason the author reads);
    every other move is `409`. The history is add only (`GET .../maintenance/reports/{reportId}/history`).
  - **Who sees what:** the public list has the category, the place, the day, the state and how many are
    affected. **The free text is `null` for everybody but its author until maintenance validates the report.**
    Who reported is seen only by maintenance and the author. A dismissed or withdrawn report is `404` to others.
  - **Limits against floods:** 5 new reports in 24 hours and 60 joins or leaves an hour per account (`429` with
    `Retry-After`); 10 open reports and one open report per category and place (`409`).
  - **Choices the issue left open:** `WITHDRAWN`, a sixth state only the author moves, only from `REPORTED` and
    only while nobody else joined; a maintenance person cannot validate or dismiss their own report;
    `ROLE_ADMIN` reads nothing of it, only `ROLE_MAINTENANCE` does.
  - Points are an event in the service's outbox when a report is validated, and notices go through
    `notification-service`; neither is an endpoint here. No photo: it arrives as an addition with the file storage.
- The Prism mock is the eighth, on port 4017 (`KAPP_MOCK_DAMAGE_REPORTS_PORT`), and the portal's console lists it.

**Migrating a client:** nothing exists to migrate from. Build against the mock on `http://localhost:4000/api/damage-reports`.

## December 2026: notification 1.0.1 (additive, #61)

- **A topic for lost objects, `LOST_AND_FOUND`**, not locked: a person may silence its push, and the inbox keeps the
  notice anyway. Its types are `CLAIM_CONFIRMED`, `CLAIM_REJECTED`, `CLAIM_CANCELLED` and `HANDED_IN_DELIVERED`; its
  targets, `CLAIM` and `HANDED_IN_ITEM`.

**Migrating a client:** nothing breaks. A client already draws the topics it receives and opens the inbox for a
target it does not know; the settings screen shows one more row.

## December 2026: lost-and-found 1.0.3 (additive, #61)

- **The place is checked against the map before a code is spent.** An unknown building, floor or space (or a
  space that is not on that floor) is `400`, and a map that cannot answer is `503` with `Retry-After`; neither spends
  the code nor counts as an attempt. Responses carry the map's names.

**Migrating a client:** nothing breaks. A client treats the `503` of `POST /items` as "try again".

## December 2026: lost-and-found 1.0.2 (additive, #61)

- **`foundAt` up to 5 minutes in the future** is accepted, as a phone clock that runs fast, and kept as the
  server's time. Further ahead is still `400`, and so is anything older than 30 days.

**Migrating a client:** nothing breaks; a form that was `400` for a clock a few minutes ahead now goes through.

## December 2026: lost-and-found 1.0.1 (additive, #61)

- **`503` with `Retry-After`** on the two operations that spend a code, `POST /items` and
  `POST /reception/deliveries`: requests that collide on one code are settled in turn, and if they keep
  colliding the answer is `503`, never a `403`, and the code is not spent.

**Migrating a client:** nothing breaks. A client treats a `503` there as "try again".

## December 2026: map 3.10.0 (additive, #300)

- **`GET /api/map/directions?to=&toBuilding=`**, optionally `fromBuilding` and `stepFree`: how to get to a
  space, as steps with a `kind` (`WALK_TO_BUILDING`, `ENTER`, `TAKE_VERTICAL`, `FIND_SPACE`) and the data
  for it. **No sentences and no line on the plan**: each client writes its own text (ADR 0011).
- **`precision`**: `ROOM`, `WING`, `FLOOR` or `BUILDING`, how exactly the space is known. A client shows
  it, and draws only a `ROOM`.
- **A stair or lift is named only when its `verticalCode` stands on both floors.** Several that serve
  come in a fixed order (lifts, then ramps, then stairs, then by `verticalCode`) that is not a
  recommendation. With none, the step is left out.
- **`stepFree`**: `YES`, `NO` or `UNKNOWN`. Every floor is `UNKNOWN` today, so the answer is too.
- **`walk`**, between two buildings that have a footprint: `metres` and `minutes`, both estimates (the
  straight line between the footprints times 1.3, at 1.2 m/s).
- `toBuilding` is required: the same room code exists in more than one building.
- **`from`**, a space of `fromBuilding`, counts only when `fromBuilding` is `toBuilding`: the trip then starts on
  that space's floor. Without it, inside the building, the answer is `FIND_SPACE` alone: where the person is is
  not guessed. With another starting building it is ignored.
- **Names for the screen:** `destination.floorName` and `buildingAddress`; `ENTER` has `floorName` and
  `entrances` (`spaceCode` and `name`); `TAKE_VERTICAL` has `fromFloorName`, `toFloorName` and a `name` on each
  option. A client never has to show a code.
- The examples are real answers about the surveyed campus, and a test asks the service for each.

**Migrating a client:** nothing breaks. A client that shows directions builds its sentences from the
steps and says the `precision`; it never draws a path.

## December 2026: map 3.9.0 (additive, #213)

- **`verticalCode`** on `Space`, `SpaceRequest` and `LayoutSpace`: the same value on every floor for
  one stair, lift or ramp, such as `EC-ESC-PRINCIPAL`. Optional. Only a type of the `CIRCULATION`
  category may carry it (`400` otherwise), and at most one space per floor (`409`, or `400` inside a
  layout save).
- **`GET /api/map/buildings/{code}/vertical-cores`**: a building's stairs, lifts and ramps, each with
  the floors it reaches, lowest first. A stair that reaches only some floors lists only those.

The service, the seed data and the portal's editor follow in their own pull requests: until then the
field is absent and the list is empty.

**Migrating a client:** nothing breaks. A client that draws routes between floors groups spaces by
`verticalCode`, or reads the list.

## December 2026: lost-and-found 1.0.0 (new contract, #61)

- **New contract, `lost-and-found.openapi.yaml`**, for `lost-and-found-service`, the first of the community
  features. Reception keeps the objects; every handover is closed by a one-time code Reception enters.
  - **Hand-in:** `POST /api/lost-and-found/reception/handin-codes` (Reception, valid 15 minutes, once) and
    `POST /api/lost-and-found/items`, the form (category, description, a place on the map, when), which is
    accepted **only with that code**.
  - **Public list:** `GET /api/lost-and-found/items` shows **category, place and day, and nothing else**: never
    the description, the photo or who handed it in. `GET .../categories` says which categories never take a
    photo (documents, identity cards, bank cards).
  - **Claim:** `POST .../items/{itemId}/claims` (the owner describes the object), `GET .../me/claims`,
    `POST .../me/claims/{claimId}/cancel`, and `POST .../me/claims/{claimId}/delivery-code`, which answers
    only for a **confirmed** claim, with a code valid for 10 minutes. The app never shows a code on its own.
  - **Reception (`ROLE_RECEPTION`):** lists with both descriptions, `confirm`, `reject` with a reason, and
    `POST .../reception/deliveries` with the owner's code, which answers *Entrega confirmada*. **A rejected claim
    tells the owner nothing about what failed.**
  - **States:** `IN_STORAGE`, `RESERVED`, `DELIVERED` for an object; `PENDING`, `CONFIRMED`, `REJECTED`,
    `CANCELLED`, `COMPLETED` for a claim. Every other move is `409`.
  - **The history is add only:** `GET .../reception/items/{itemId}/history`. Nothing in the API deletes anything.
  - **Codes:** eight characters without lookalikes, stored only as a hash, single use, limited attempts (`429`
    with `Retry-After`), and one `403` body for a wrong, an expired and a used code.
  - **Choices the issue left open:** claims are limited to 2 per object and 3 open per person; the unassigned
    role and visitors are refused; `ROLE_ADMIN` does not read descriptions, only `ROLE_RECEPTION` does.
- **The desk, as it really is:**
  - `POST .../reception/claims/{claimId}/release`, with a required `reason`: a `CONFIRMED` claim becomes
    `CANCELLED`, the object goes back to storage and to the list, any live delivery code stops working,
    and the history gets `CLAIM_RELEASED`. The owner is told it was cancelled, not why. Cancelling a
    confirmed claim as the owner also voids the live code.
  - **Nobody decides on their own:** whoever handed an object in cannot claim it, and a person with
    `ROLE_RECEPTION` cannot confirm, reject, release or close the delivery of their own claim (`409`).
  - `handedInByEmail`, `claimantEmail` (and `claimantEmail` in `Delivery`): the institutional e-mail, taken
    from the token, only in Reception's routes, so it can be checked against an identity card. `deliveries`
    closes the record; the check happens before, on the queue of confirmed claims.
  - An object brought by somebody with no account is handed in by Reception, with its own account and code.
- **Not here:** photos (they arrive with the file storage, as an addition), the service, and the notices, which
  go through the outbox of #60.
- The Prism mock is `mock-lost-and-found` (port 4016, route `/api/lost-and-found/` on the mock gateway), and the
  portal's API console lists the contract, with its Spanish in `es-api.ts`.

**Migrating a client:** nothing yet; the service follows. Build the list, the form, the claim and the code screen
against the mock, and show a code only from `201`. Treat an unknown `categoryCode`, `status` or event `type` as
data to show, not as an error.

## December 2026: user 1.2.2 (additive, #292)

- **`GET /api/users/me` has an `unassigned` example**: a member whose profile role is `ROLE_UNASSIGNED`,
  with no permission and `academic: null`. The mocks serve it, so a client can draw the screens of a
  member the directory did not classify. The data is invented. No shape changes.

**Migrating a client:** nothing to do. The Android demo may add the example to its accounts.

## December 2026: user 1.2.1 (#143)

- **`academic.programName` is the catalog's name.** SINU says which program a student is in; the
  academic catalog says what it is called. The profile showed SINU's sentence case ("Ingeniería de
  sistemas") while the semáforo showed the catalog's ("Ingeniería de Sistemas"). Both now show the
  catalog's. SINU's spelling is the fallback when the catalog does not know the program or cannot
  be reached. Prose only; no shape changes.

**Migrating a client:** nothing to do. Inicio, Perfil and Semáforo now get the same text.

## November 2026: every contract, 503 and 504 from the gateway (#157)

- **Any route can answer `503` when its service is down, and `504` when it answers too late**, with
  the `ApiError` body. Before, the gateway answered Spring's `500` and its own body, so a client
  could not tell a fault from a service that was down for a moment. [README.md](README.md) holds the
  table. No contract version changes: no operation's shape does.

**Migrating a client:** treat `503` and `504` from any route as "try again in a moment", not as an
error. `500` is still a fault.

## November 2026: auth 1.3.0 (#255)

- **Invitation codes are gone.** `/auth/admin/invitation-codes` and
  `/auth/admin/invitation-codes/{code}`, with the `InvitationCode` and `InvitationCodeRequest`
  schemas, are removed. They were development only and answered `404` on the dev server and in
  production. Members sign in with Microsoft, and a visitor gets a day pass, which does not change.
- **`POST /auth/register` needs no code.** `RegistrationRequest` loses `invitationCode`. It is
  still development only, and the account has no profile role (`ROLE_UNASSIGNED`) until an
  administrator gives it one. A client that still sends a code is not refused: the field is
  ignored.

**Migrating a client:** drop any screen or call for invitation codes. Nothing else changes.

## November 2026: auth 1.2.1 (#241)

- **The first administrators only start a server.** An address in the server's list of first
  administrators gets `ROLE_ADMIN` when its account is created, or when its account holds no
  permission and no administrator has set its roles. Before, it got `ROLE_ADMIN` back at every
  sign-in, so taking it away in the portal did not stick. Prose only; no shape changes.

## December 2026: notification 1.0.0 (new contract, #60)

- **New contract, `notification.openapi.yaml`**, for `notification-service`. Everything a client
  reads or writes is under `/api/notifications/me`: no route takes a person's id, so nobody reads
  another inbox, administrators included.
  - `GET /api/notifications/me`: the inbox, newest first, paged by **opaque cursor**
    (`limit` 1 to 50, `unreadOnly`), with `nextCursor` and `unreadCount` on every page. The order
    is `createdAt` then `id`, descending, and does not depend on whether a notice is read, so a
    notice that arrives while the reader pages never lands in the middle: nothing is skipped or
    repeated, and it shows when the first page is read again. A cursor is bound to its filter.
  - `GET /api/notifications/me/unread-count`, for the bell's badge.
  - `PUT /api/notifications/me/items/{notificationId}/read` and `POST /api/notifications/me/read-all`
    (optionally `upTo`, so a notice the person has not seen stays unread). Both idempotent.
  - `GET /api/notifications/me/preferences` and `PUT .../preferences/{topic}`: push on or off by
    topic. The inbox always keeps every notice. `ACCOUNT` (role and permission changes) is `locked`.
  - `POST /api/notifications/me/devices` and `DELETE .../devices/{deviceId}`: register a phone's
    push token (idempotent by token; a token belongs to one account at a time; at most 10 per
    person) and remove it at sign-out. The token is never returned.
  - A notification is a `type`, a short Spanish `title` and `body` with nothing sensitive (they
    are the push), a `target` (`kind` and `id`) so each client opens its own screen, and
    `expiresAt`, 90 days after `createdAt`.
- **Internal, no gateway route:** `POST /internal/notifications`, with `X-Internal-Token`, idempotent
  by `idempotencyKey`, closed with `401` while the service has no token configured. Documented so
  the producers build against one description; no client calls it.
- The Prism mock is `mock-notification` (port 4015, route `/api/notifications/` on the mock
  gateway), and the portal's API console lists the contract, with its Spanish in `es-api.ts`.

**Migrating a client:** nothing yet; the service follows in the next pull requests. Build the
inbox, the settings and the device registration against the mock. Treat an unknown `type`,
`topic` or `target.kind` as data to show, not as an error.

## November 2026: semaphore 2.0.2 (#250)

- **Two rules on `PUT /api/semaphore/me/plans/{planId}/placements/{pensumItemCode}`**, for a plan
  over the student's own pensum, answered with `400` and the issue on `plannedLevel`:
  - a `PENDING` course cannot be planned before the level the student is in;
  - a `FAILED` course goes only to the next period, since it has to be taken again.

  The student's level is the highest one with a course `IN_PROGRESS`; with none in progress, the
  level after the highest one with a course `PASSED`. The next period is the level after it while
  a course is in progress, and the student's own level between periods.
- **Access, written down:** the catalog refuses `ROLE_UNASSIGNED` as well as `ROLE_GUEST`. Its
  `x-roles` never listed it.

**Migrating a client:** offer a failed course only the next period, and a pending one only the
student's level and later. The test SINU's student failed Lógica Digital y Microprocesadores
(`31506`): it goes to level 6.

## November 2026: auth 1.2.0, user 1.2.0, map 3.8.0, schedule 2.0.2 (additive, #249)

- **New profile role: `ROLE_UNASSIGNED`.** A member the Microsoft directory does not classify signs
  in with it, instead of `ROLE_STAFF`: testers saw such accounts as "Administrativo". It is still
  exactly one profile role per account. A profile role an administrator chose still wins, and an
  administrator cannot give `ROLE_UNASSIGNED` (`ProfileRole` does not list it).
- **auth 1.2.0 and user 1.2.0:** `Role` lists `ROLE_UNASSIGNED`. `GET` and `PATCH /api/users/me`
  accept it: the account's own profile, with no academic block.
- **map 3.8.0:** every read accepts `ROLE_UNASSIGNED`; writes stay `ROLE_ADMIN`.
- **schedule 2.0.2:** says that `ROLE_UNASSIGNED` is refused everywhere, as it already was. The
  semáforo and the catalog refuse it too; their `x-roles` never listed it.

**Migrating a client:** treat `ROLE_UNASSIGNED` as a profile role that opens the map and the
profile, and nothing academic. A client that does not know it yet should not take it for staff.

## November 2026: map 3.7.0 (additive)

- **New:** `Space.labelPoint`, on every space that has a `shape`: in a floor, in a space's detail
  and in search results. It is where the label and icon go, the point inside the shape farthest
  from its walls (the pole of inaccessibility, as the polylabel algorithm finds it), in whole
  units. The centre of `bounds` falls outside an L-shaped room; `labelPoint` never does.
- **New example:** `CentralGroundFloor`, the first floor of the Edificio Central as the dev server
  serves it, is now the first example of `GET /api/map/buildings/{code}/floors/{floorCode}`. The
  mocks serve it, so every client draws the same real floor: rooms in L, a trapezoid wing, doors,
  corridors, spaces not identified yet and four spaces not drawn yet (#195).
- **Example updated (#218):** `CentralGroundFloor` follows the floor as it is redrawn: the
  auditorium's wing follows the walls of its own plan, the floor has its `outline` (the building's
  walls, with the passage to the Carrera 9A), and only the two corridors that run where the floor
  is open are left. The auditorium's hall, Audiovisuales and lobby follow Brian's marks over its plan:
  `P1-26` to `P1-29` are gone (solid concrete, nothing to draw), and the way down to the Carrera 9A
  gate has three provisional spaces, `P1-9A-PASILLO`, `P1-9A-RAMPA` and `P1-9A-ESCALERA`. The shapes
  and label points of the wing change; the schema does not.

**Migrating a client:** draw each label and icon at `labelPoint`. Keep the centre of `bounds` only
as a fallback for a server that does not send it yet.

## October 2026: auth 1.1.0 (additive)

- **New:** `GET /auth/sign-in-options`, public. It says where Microsoft's sign-in is for the server, and
  whether password sign-in is open. The admin portal reads it to draw its sign-in page.

Nothing to migrate.

## October 2026: user 1.1.0 (additive, internal)

- **New:** `PUT /internal/users/{id}/roles`. The Auth API calls it when an administrator changes an
  account's roles, so the directory shows them. Service-to-service only: no client calls it.

Nothing to migrate.

## October 2026: semaphore 2.0.1 (additive)

- **New:** `GET /api/catalog/pensums` lists every pensum without its items (`PensumSummary`),
  for pickers and listings. The service always had it, and the portal reads it; now the
  contract says so. Any authenticated role except `ROLE_GUEST`, like every catalog read.

Nothing to migrate.

## October 2026: schedule 2.0.1

- `Section.color`: two courses of one timetable never share a colour while there are colours
  left. Each course still starts from a colour of its own, which it keeps from one period to the
  next. Nothing to migrate.

## October 2026: the 2.0 set

KApp stops being an academic record the student edits and becomes a reader of SINU, the
university's academic system. Members sign in with Microsoft. Four contracts break, once and
together, before the mobile clients connect; the map grows without breaking.

| Contract | From | To | Breaks |
|---|---|---|---|
| `semaphore.openapi.yaml` | 1.0.0 | 2.0.0 | Yes |
| `schedule.openapi.yaml` | 1.0.0 | 2.0.0 | Yes |
| `auth.openapi.yaml` | 0.3.0 | 1.0.0 | Yes |
| `user.openapi.yaml` | 0.2.0 | 1.0.0 | Yes |
| `map.openapi.yaml` | 3.5.0 | 3.6.0 | No |

### semaphore 2.0.0

The semáforo is read from SINU and is read-only, except for the student's plans.

- **Removed:**
  - `PUT /api/semaphore/me/courses/{code}`: statuses come from SINU;
  - `POST` and `DELETE /api/semaphore/me/electives/{pensumItemCode}`: SINU says which course filled
    a slot already taken, and a plan says which one is meant for a slot ahead;
  - `GET /api/semaphore/{userId}`: nobody reads another student's semáforo, administrators
    included;
  - every catalog write except the import: `POST /api/catalog/programs`, `PUT` and `DELETE`
    `/api/catalog/programs/{programCode}`, `POST /api/catalog/pensums`, `PUT` and `DELETE`
    `/api/catalog/pensums/{pensumCode}`. The catalog is SINU's; the import stays as its backup.
- **Identifiers:** `code` is gone from every item. `pensumItemCode` addresses an item everywhere,
  fixed course or elective slot, and is never shown; `sinuCode` is the code a client shows, and
  is `null` where the real one is not known. `prerequisites` hold `pensumItemCode`s. The placement
  path is now `/api/semaphore/me/plans/{planId}/placements/{pensumItemCode}`.
- **Statuses:** `POSTPONED` (*aplazada*) joins `PASSED`, `IN_PROGRESS`, `PENDING` and `FAILED`.
  Every entry carries `sinuStatus`, the status as SINU writes it.
- **Grades** are optional and read-only: `null` unless SINU provides one.
- **`GET /api/semaphore/me`** returns `StudentSemaphore`:
  - with `source` (`SINU`, or `TEST` for the invented data served while SINU is not open) and
    `readAt`;
  - without `studentCode`, `updatedAt` or the `reconciliation` block.
  - Entries replace `resolvedCode` with `resolvedSinuCode`.
- **New:** `GET /api/catalog/pensums/{pensumCode}/electives?period=` lists the semester's elective
  bank.
- **Plans:** a placement may carry `electiveSinuCode` for an elective slot, and comes back with
  `electiveOffered`.
- `ROLE_STAFF` reads the catalog like `ROLE_PROFESSOR`, and nothing else here.

**Migrating a client:**
- remove marking a course's status or grade, and resolving an elective by hand;
- address items by `pensumItemCode` and show `sinuCode`, or the name when it is `null`;
- paint `POSTPONED`;
- show that the data is not real when `source` is `TEST`.

### schedule 2.0.0

The timetable is read from SINU and is read-only. Choosing courses happens in SINU.

- **Removed:**
  - `POST` and `DELETE /api/schedule/me`, and every route under `/api/schedule/me/enrollments`:
    nothing is written;
  - `GET /api/schedule/{userId}`;
  - the `409` overlap rule, with nothing written there is nothing to refuse.
- **Renamed:** `Enrollment` is now `Section`, under `sections`, and `enrollmentId` is `sectionCode`,
  SINU's own identifier of a course and group.
- **Identifiers:** `courseCode` is now `sinuCode`, and `pensumItemCode` may be `null`.
- **Meetings:** they lose `meetingId` and gain `blocks`, the number of 45-minute blocks. SINU's
  hours are those blocks.
- **Buildings:** `campus` is now `sede`, as SINU writes it, plus `buildingCode`, the KApp building
  it maps to. A class opens its room with `GET /api/map/spaces/{room}?buildingCode=…`; the same
  room number exists in more than one building.
- **The schedule:** it carries `source` and `readAt`. It loses its `id`, and `programCode`,
  `pensumCode` and `level` are `null` on a professor's timetable.
- **Who:** `ROLE_STUDENT` sees the sections they take and `ROLE_PROFESSOR` the ones they teach.
  `ROLE_STAFF` and `ROLE_ADMIN` alone get `403`. `SchedulePeriodSummary.enrollmentCount` is
  `sectionCount`.

**Migrating a client:**
- remove building a timetable, adding and removing courses, and the overlap error;
- read `sections`;
- open a room with `buildingCode` and `room`.

### auth 1.0.0

Members sign in with Microsoft; KApp keeps issuing its own tokens.

- **New:**
  - `POST /auth/microsoft` takes the ID token Microsoft returns at the end of its sign-in (OIDC,
    authorization code with PKCE), and `client`: `APP` or `PORTAL`;
  - `POST /auth/refresh` renews with a refresh token that rotates; reusing one revokes its family;
  - `POST /auth/logout` revokes it;
  - `PUT /auth/admin/accounts/{userId}/roles` sets an account's profile role and permissions.
- **Tokens:** `TokenResponse` gains `refreshToken` and `refreshExpiresIn`, both `null` for a
  visitor. The access token still lasts an hour, and the client renews it before then. A session
  lasts 30 days from its last use in the apps, a working day in the portal.
- **Roles** are a profile role, `ROLE_STUDENT`, `ROLE_PROFESSOR` or `ROLE_STAFF` (new), plus any
  permissions: `ROLE_ADMIN`, `ROLE_RECEPTION`, `ROLE_MAINTENANCE`, `ROLE_MODERATION` and
  `ROLE_WELLBEING`. A token may carry several, for example `[ROLE_STAFF, ROLE_ADMIN]`.
- **Development only:** password sign-in, registration, verification, invitation codes and
  temporary passwords answer `404` unless local sign-in is enabled. Their shapes change only
  where roles did: `AccountRequest.role` is `profileRole`, `TemporaryPassword.role` is `roles`,
  and registration and accounts take no `studentCode` or `programCode`.
- **Visitor passes:** issued and read with `ROLE_RECEPTION` as well as `ROLE_ADMIN`.

**Migrating a client:**
- sign in with Microsoft (MSAL or AppAuth) and send the ID token to `/auth/microsoft`;
- keep the refresh token in the Keychain on iOS, or in encrypted storage on Android, and call
  `/auth/refresh` before `expiresIn` runs out;
- call `/auth/logout` on sign-out;
- decide the tabs by the profile role in `roles`. Against the mocks, any ID token signs in.

### user 1.0.0

- **Removed:** `identification`, `phone` and `studentCode`. KApp stores no identity document, phone
  number or student code.
- **Roles:** `role` is now `roles`, a list.
- **Academic block:** `academic` carries `programCode`, `programName`, `pensumCode` and
  `currentLevel`, read from SINU, for a student only.
- **Editing:** `PATCH /api/users/me` takes `avatarUrl` and nothing else. Names come from Microsoft
  at sign-in.
- **The directory** (`GET /api/users`, `GET /api/users/{userId}`, the status change) returns
  `DirectoryEntry`, with nothing academic.
- **Internal:** `POST /internal/users` takes `roles` and no `academic`.

**Migrating a client:**
- drop the document and the phone;
- read `roles` as a list;
- edit only the avatar.

### map 3.6.0 (additive)

- `Building.sinuSedes`: the names SINU gives the building as a sede.
- `ETag` on the reads of buildings, a building, a floor and the ground. Send it back in
  `If-None-Match` to get `304` while nothing changed.
- `ROLE_STAFF` reads the map like every other member.

Nothing to migrate. Caching with `ETag` is optional and saves data.
