# End-to-end journeys

One journey per profile, through the gateway, against the running stack: the seams between services, which no
service's own tests cross (the lesson of S13 in [SECURITY-AUDIT.md](../../../docs/SECURITY-AUDIT.md)). #57.

It is a Maven module **outside the reactor**: `app/backend/microservices/pom.xml` does not list it, so the
backend's `./mvnw verify` never starts it. It needs a stack up, which the backend build does not have.

| Journey | What it covers |
|---|---|
| `StudentJourneyTest` | sign in through the test OIDC (code + PKCE), renew and the old refresh token stops working, semáforo, a plan with an elective read back and deleted, another student cannot see it, the room of a class opened on the map |
| `ProfessorJourneyTest` | own profile, only the sections they teach, the room of one of them, `403` on the semáforo and the administrator's desk |
| `StaffJourneyTest` | the map (a building, a room found and opened), `403` on what belongs to students and administrators |
| `VisitorJourneyTest` | a day pass: sign in, read the map, nothing else |
| `LostAndFoundJourneyTest` | hand-in by code, claims, Reception's decisions and delivery; nobody reads another's description |
| `DamageReportJourneyTest` | report, join, validate, start and resolve or dismiss; the desk is Maintenance's and nobody rules on their own |

The other test classes check access rules per operation, other people's data, the gateway's perimeter and the edge.

## What it runs against

The `local-db` stack (local MongoDB as a replica set), the fake OIDC server ([fake-oidc](../microservices/fake-oidc/README.md))
and the test SINU built into the services. Nothing of Atlas, no secret of the repository and no server of the team.

## Running it

In CI, the `e2e` job of `.github/workflows/ci.yml` does all of this. It runs when the backend, the contracts, the
compose file or this module change. Locally, with Docker running:

```bash
scripts/run-locally.sh up                       # the stack, with a .env generated on this computer
cd app/backend/microservices
./mvnw -B -ntp -f ../e2e/pom.xml verify         # the journeys
```

The addresses are the compose defaults (`http://localhost:8080` for the gateway, `http://localhost:8090/kapp` for
the test sign-in); `KAPP_E2E_GATEWAY` and `KAPP_E2E_OIDC` point it elsewhere.

## Rules the journeys keep

- Everything goes through the gateway, with the token auth-service issued, as a client does.
- Nothing prints a token, a code, an address or a body. A failure says the step and the status.
- A journey can run twice on the same stack: what it creates has a name of its own and is deleted at the end,
  even when it fails.
- `collect-logs.sh` checks the services' logs for tokens, addresses and the secrets generated for the run, and
  fails the job if it finds any, even when the journeys pass.
