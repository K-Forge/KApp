# The public edge

nginx in front of the gateway, for the phones. It lets through only the operations marked `phone` in `routes.json` and answers 404 to everything else, in the same words whether
the route does not exist or is for the portal only.

- `routes.json` — every operation of `docs/api/*.openapi.yaml`, `phone` or `excluded` with a reason. What is `phone` is what the Kotlin and Swift clients call.
- `generate.py` — writes `nginx.conf` from it. `python3 generate.py --check` fails when the committed file is not what `routes.json` says.
- `check_clients.py` — reads the Kotlin and Swift sources and fails when a call is not marked `phone`, when a route marked `phone` is called by neither, or when a call is written in a way it cannot read. CI runs it (`Edge routes`).
- `Dockerfile` — nginx's unprivileged build, pinned by digest. Run it read-only, with `--cap-drop ALL`, `no-new-privileges` and a `tmpfs` on `/tmp`.

Closed on purpose for now, and opened in the pull requests that make a client call them: the notices (`/api/notifications/**`, for the apps that register devices) and the rest of the campus (`/api/map/campuses/**`: its list, structures and survey; only its ground is open, for Inicio).

To open a route: change it in `routes.json` in the pull request that makes a client call it, run `python3 generate.py`, commit both.

What the configuration does, besides listing routes:

- Refuses before comparing any path with an encoded `/`, `\`, `.`, `%` or control byte, a `;`, a backslash, a doubled slash, or `.` / `..` as a segment. The query is data and is not looked at.
- `merge_slashes off`, and the request is forwarded as written: the route compared is the route forwarded.
- An id in a path is one segment of letters, digits, `.`, `_`, `~` and `-`, not starting with a dot. A campus is its name: words of letters (with Spanish accents) and digits, single spaces between them, 64 bytes at most.
- Compresses the campus's ground (the same for everybody, and about 144 KB), and no other answer.
- Takes only the methods each route lists (405 otherwise) and bodies of 32 KB (413 otherwise).
- Passes on only `Authorization`, `Content-Type`, `Accept` and `If-None-Match` (and the body's length): any other header of the caller, listed or not, is dropped, so an internal header added tomorrow is not one a caller can bring. `Host` is the gateway's own address. The gateway is told the address the edge saw.
- nginx's own errors (bad request, too slow, too large) come in the same JSON envelope, with nothing of the server in them.
- Logs the caller's address, the method, a route code (`rNNN`, never the path: a visitor's pass code is in one), the status and the time. No query, no `Authorization`, no body.

## The caller's address, and the limits

Funnel reaches the edge from the loopback and replaces `X-Forwarded-For` with the address of the connection, so the edge takes that header from the loopback and from nowhere else.
This comes from reading Tailscale's code (`ipn/ipnlocal/serve.go`), not from a measurement.

| Limit | Value | Over it |
|---|---|---|
| Requests per address | 50 a second, bursts of 500 | 429 with `Retry-After` |
| Requests in flight per address | 100 | 429 with `Retry-After` |
| Requests in flight in all | 400 | 429 with `Retry-After` |

Behind the edge, each service also limits the requests of one signed-in account: 600 a minute, or `KAPP_RATE_LIMIT_PER_ACCOUNT` (0 turns it off).

The limits are wide because many phones share the campus's address. A caller left with the loopback address has no per-address limit: it would be one limit for everybody.

**First check after turning the edge on, before anything else.** From a phone on mobile data, send one request with an invented header (`X-Forwarded-For: 203.0.113.99`) and read `docker logs kapp-edge`:
the line must show the phone's public address, not `127.0.0.1`, not a `100.x` address and not the invented one. If it does not, turn the edge off (`kapp edge off`, or `tailscale funnel --https=8443 off`).

**Not limited: what the edge refuses itself.** A 404 (no such route) and a 405 are answered before anything is counted (`return` runs in nginx's rewrite phase, the limits
later), so a flood of invalid addresses is not slowed down and can rotate the log.

The log therefore holds the callers' full addresses. It stays only in the container's rotated log (10 MB, three files).
