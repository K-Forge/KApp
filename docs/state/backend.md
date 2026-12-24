# Backend State

> Owner: Backend. Refreshed by Core on 2026-12-18 from Backend's hand-over, `develop` at `126e0a7` (v0.3.0). Nothing
> has merged since 2026-11-20: "In flight" lists what waits on Brian.

---

## Built and working in `develop`

| Service | Contract | What it does | Latest migration |
|---|---|---|---|
| auth-service | auth 1.2.0 | Microsoft sign-in through `POST /auth/microsoft`, checked by `MicrosoftIdTokenVerifier` (RS256, iss, aud, exp; #102, #104). The PORTAL client requires a permission. Rotating refresh tokens with family revocation on reuse (#82). `GET /auth/sign-in-options` (#141). Password sign-in only behind `KAPP_LOCAL_SIGN_IN`, and 404 when it is off (#83). One profile role (STUDENT, PROFESSOR, STAFF, or UNASSIGNED when the directory says nothing, #252) plus permissions (ADMIN, RECEPTION, MAINTENANCE, MODERATION, WELLBEING). `KAPP_FIRST_ADMINS` grants the first ADMIN. `PUT /auth/admin/accounts/{id}/roles`, synced to user-service (#103). Admin endpoints for accounts, temporary passwords (#116), invitation codes (hidden in the portal, #257; removed in #255) and visitor passes | V005 |
| user-service | user 1.2.0 | Profiles without identity document or phone. `academic` is read-only from the test SINU (#76–#80). `PUT /internal/users/{id}/roles` | V003 |
| semaphore-service | semaphore 2.0.2 | SINU course statuses, read-only through `SinuRecordPort` and `FakeSinuRecordAdapter` (#79). Editable plans at `/me/plans` (`plannedLevel` 1 to 12; a pending course not before the current level, a failed one only in the next period, #253). The catalogue of the 23 pensums | V010 |
| schedule-service | schedule 2.0.2 | Current classes only: `/me`, `/me/day`, `/me/week`, `/me/periods`, from the test SINU (`SinuTimetablePort`, #78). No database | none |
| map-service | map 3.8.0 (#252) | Buildings, floors, layouts, spaces, types, campuses, ground, structures and survey. ETag. `sinuSedes` (#77). `labelPoint` on every drawn space | V017 (EC P1's auditorium, outline and Carrera 9A exit, #221) |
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
- **Dev server (the-hive):**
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

## In flight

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
| branch `feature/vertical-code-service`, no PR | #213 | map-service: the field through every layer, `SpaceRules`, `FloorMerge`, the vertical-cores read, `export-map-snapshot.py`. Compiles; **no new tests yet** |

## Pending decisions

- **#284's contract:** the `verticalCode` pattern forbids `""`, but its text says "send empty to untie". The service
  accepts `^$|^[A-Za-z0-9][A-Za-z0-9-]*$`. Fix the pattern in #284 before it merges.
- Testcontainers integration tests run only in CI while Docker Desktop is quit on the Mac.
- `user.openapi.yaml` has no `unassigned` example, so the Kotlin demo cannot show "Sin rol". A contract change, if
  wanted.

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
| 4 · End-to-end journeys per profile | #57 | Not started |
| 5 · EC floors faithful to reality | #58 | P1 done (#183, #193; auditorium from its plan in #218). P2 to P8 wait for Brian's sketches |
| 6 · Kubernetes with kind, and production | #59 | Branch stale. Production waits on IT's server decision |
| 7 · notification-service | #60 | Not started. Needs Firebase, and APNs needs the Apple account |
| 8 · Points, voice, damage reports, lost and found | #61 | Not started |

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

1. **#213, service (`feature/vertical-code-service`):** add tests in a new `VerticalCoreTest`, styled like
   `MapBusinessRulesTest`:
   - a STAIRS space with a code works, and an OFFICE space with one answers 400;
   - the same code twice on one floor answers 409;
   - a layout save with the same code twice answers 400;
   - vertical-cores is grouped with the lowest floor first, empty when there are none, and 404 for an unknown building;
   - `FloorMergeTest` keeps the code;
   - the route is in `MapAuthorizationMatrixTest`.
   Then open the PR (Refs #213).
2. **#213, data:** `verticalCode` on the ~90 stairs, lifts and ramps (EC 45, CPC1 16, JAAB 13, BI 12, MU 5), from each
   floor spec's `stack` in `scripts/plan-tracing`, in a migration plus the seeds through `export-map-snapshot.py`.
3. **#213, portal:** a `verticalCode` field in the space editor, shown only for CIRCULATION types.
4. **#256:** an outline on every EC floor, traced with `scripts/plan-tracing` like #221, never by eye. The overlays go
   to Core before the PR.
5. **#285:** hide "Contraseña temporal" in the portal when local sign-in is off.
