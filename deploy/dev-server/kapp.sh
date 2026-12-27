#!/usr/bin/env bash
# kapp: the dev server by hand, from the host itself - an SSH session from a phone is enough.
# install.sh puts it in /usr/local/bin/kapp.
#
#   kapp status          what runs, how much each takes, and how much the host has left
#   kapp stop            stop the whole server, the map's four and the extras; it stays stopped
#   kapp start           start the map's four again, and the extras if they were on
#   kapp extras on       start users, the semaphore and the timetable, if there is room
#   kapp extras off      stop them again
#   kapp extras          whether they are on
#   kapp edge on         open the public entry for the phones (Tailscale Funnel on 8443), if nothing else uses it
#   kapp edge off        close it: Funnel first, then the container
#   kapp edge status     whether it is open, and what Funnel and Serve say
#
# The extras are off unless switched on. They ask the host for up to ~800 MB more, so `on` checks
# it has that and a margin before starting them, and the agent switches them off on its own if the
# host later runs short: whatever else the host runs comes first.
set -euo pipefail
# KAPP_DIR is for test-kapp.sh, which runs this against a temporary directory and stand-ins for docker and tailscale.
KAPP_DIR=${KAPP_DIR:-/opt/kapp}
cd "$KAPP_DIR" 2>/dev/null || { echo "KApp is not installed here ($KAPP_DIR)" >&2; exit 1; }
[[ $EUID -eq 0 || -n ${KAPP_TEST:-} ]] || exec sudo "$0" "$@"

EXTRAS=(user-service semaphore-service schedule-service)
# The public entry: the edge listens on this host's loopback, and a Funnel on this public port forwards to it. 443 and
# 8080 are Serve's own (the portal and the gateway, inside the tailnet) and are never touched here.
EDGE_PORT=18443
FUNNEL_PORT=8443
ALL_PROFILES=extras,edge
# What the three may take (their mem_limit) and what the host keeps besides: below this, no.
NEED_MB=$((256 + 288 + 256 + 400))

# KAPP_MEMINFO is for test-kapp.sh too, so that what it tries does not depend on the memory of who runs it.
available_mb() { awk '/^MemAvailable:/ {print int($2 / 1024)}' "${KAPP_MEMINFO:-/proc/meminfo}"; }
is_on() { [[ -e .extras ]]; }
edge_is_on() { [[ -e .edge ]]; }

# What this host's profiles are, for a compose command that must not drop the other one.
profiles() {
  local p=()
  is_on && p+=(extras)
  edge_is_on && p+=(edge)
  (IFS=,; echo "${p[*]:-}")
}

status() {
  COMPOSE_PROFILES=$ALL_PROFILES docker compose ps --format 'table {{.Name}}\t{{.Status}}'
  echo
  docker stats --no-stream --format 'table {{.Name}}\t{{.MemUsage}}' | grep -E 'NAME|kapp-' || true
  echo
  echo "extras: $(is_on && echo on || echo off)   edge: $(edge_is_on && echo on || echo off)   available on the host: $(available_mb) MB"
  [[ -e .extras-auto-off ]] && echo "($(cat .extras-auto-off))"
  [[ -e .stopped ]] && echo "(the whole server is stopped on purpose)"
  return 0
}

extras_on() {
  [[ -e .stopped ]] && { echo "The server is stopped: 'kapp start' first." >&2; exit 1; }
  for key in MONGO_USER_URI MONGO_SEMAPHORE_URI; do
    grep -q "^$key=." .env || { echo "$key is missing in /opt/kapp/.env: run kapp-dev.sh install from the Mac" >&2; exit 1; }
  done
  local free
  free=$(available_mb)
  if (( free < NEED_MB )); then
    echo "Not now: the host has $free MB available and the extras need $NEED_MB MB with its margin." >&2
    echo "Whatever else runs here comes first. Try again when it has more room." >&2
    exit 1
  fi
  echo "Pulling users, the semaphore and the timetable..."
  if ! COMPOSE_PROFILES=extras docker compose pull -q "${EXTRAS[@]}"; then
    echo "Their images are not published for this branch yet: GitHub Actions builds them on the next push." >&2
    exit 1
  fi
  touch .extras
  rm -f .extras-auto-off
  COMPOSE_PROFILES=extras docker compose up -d "${EXTRAS[@]}"
  echo -n "Starting (about a minute)"
  for _ in $(seq 1 60); do
    healthy=$(COMPOSE_PROFILES=$ALL_PROFILES docker compose ps --format '{{.Service}} {{.Health}}' "${EXTRAS[@]}" | grep -c ' healthy$' || true)
    [[ "$healthy" == "${#EXTRAS[@]}" ]] && { echo; echo "On: users, programs and pensums answer through the gateway."; return 0; }
    echo -n "."
    sleep 5
  done
  echo
  echo "Still starting; 'kapp status' shows how they are doing."
}

stop_all() {
  # The agent leaves a stopped server alone, so it does not start it again two minutes later.
  touch .stopped
  # The public entry closes with the rest: Funnel first, so nothing outside reaches a server that is going down.
  local rc=0
  funnel_close || rc=1
  COMPOSE_PROFILES=$ALL_PROFILES docker compose stop
  echo "Stopped: the whole server is down until 'kapp start'. The host's other work is untouched."
  return $rc
}

start_all() {
  rm -f .stopped
  COMPOSE_PROFILES=$(profiles) docker compose up -d
  # The entry was on before the stop, so it comes back with the server: a person turned it on.
  if edge_is_on && ! funnel_open; then
    echo "The server started, but the public entry did not open. 'kapp edge status' shows what Funnel says." >&2
    exit 1
  fi
  echo "Started: the map's four$(is_on && echo ' and the extras')$(edge_is_on && echo ' and the public edge'). The gateway answers in about a minute."
}

extras_off() {
  rm -f .extras .extras-auto-off
  COMPOSE_PROFILES=extras docker compose rm -sf "${EXTRAS[@]}" >/dev/null 2>&1 || true
  echo "Off: users, the semaphore and the timetable are stopped. The map, the portal and signing in keep running."
}

FUNNEL_TIMEOUT=${KAPP_FUNNEL_TIMEOUT:-30}
CLOSE_BY_HAND="tailscale funnel --https=$FUNNEL_PORT off"

# Every call to Tailscale that opens, closes or reads has a time limit: with Funnel not allowed on the node, both
# `funnel --bg` and `funnel off` wait for somebody to follow a link and never come back.
ts() { timeout "$FUNNEL_TIMEOUT" tailscale "$@"; }

# Whether Funnel's status says the public port is open to the internet. A Serve on that port, listed there too as
# "tailnet only", is not.
funnel_is_open() {
  local status
  status=$(ts funnel status 2>&1) || return 2
  grep -qE ":$FUNNEL_PORT \(Funnel on\)" <<<"$status"
}

# The other way round, and stricter, for closing: whether anything on the public port could still be public - every
# line that names it, unless it says "tailnet only". Returns 2 when the status cannot be read at all: an unreadable
# status is not a closed entry.
funnel_may_be_open() {
  local status
  status=$(ts funnel status 2>&1) || return 2
  grep -E ":$FUNNEL_PORT([^0-9]|$)" <<<"$status" | grep -qv "(tailnet only)"
}

# Opens the Funnel and checks it is there before saying so. A Funnel that is not enabled on the account may print a
# link and wait for somebody to follow it, so it gets a time limit, and whatever it printed is shown.
funnel_open() {
  local out
  if ! out=$(ts funnel --bg --https="$FUNNEL_PORT" "http://127.0.0.1:$EDGE_PORT" 2>&1); then
    echo "Funnel did not open (it said, or the $FUNNEL_TIMEOUT s ran out):" >&2
    sed 's/^/  /' <<<"$out" >&2
    return 1
  fi
  if ! funnel_is_open; then
    echo "Funnel said nothing wrong, but its status does not list port $FUNNEL_PORT as public (or cannot be read): not calling it open." >&2
    return 1
  fi
}

# `--https=<port> off` turns off that one Funnel. `funnel reset` clears the whole configuration, which could take
# Serve's 443 and 8080 with it, so it is never used here. Closed means Funnel's status was read afterwards and does
# not list the port as public, whatever the close itself did or how long it took: anything else is said, with the
# command to run by hand, and returns 1.
funnel_close() {
  command -v tailscale >/dev/null || return 0
  local out listed
  out=$(ts funnel --https="$FUNNEL_PORT" off 2>&1) || true
  funnel_may_be_open && listed=0 || listed=$?
  if [[ $listed != 1 ]]; then
    echo "NOT CLOSED: Funnel $( [[ $listed == 0 ]] && echo "still lists port $FUNNEL_PORT" || echo "status could not be read" )." >&2
    [[ -n "$out" ]] && sed 's/^/  tailscale said: /' <<<"$out" >&2
    echo "Close it by hand now: sudo $CLOSE_BY_HAND   (then check: tailscale funnel status)" >&2
    return 1
  fi
}

edge_on() {
  [[ -e .stopped ]] && { echo "The server is stopped: 'kapp start' first." >&2; exit 1; }
  command -v tailscale >/dev/null || { echo "Tailscale is not installed here: there is nothing to open the entry with." >&2; exit 1; }
  # Refuse when the public port is taken: by something that is not this entry, we do not touch it.
  if ! edge_is_on; then
    local serve funnel
    if ! serve=$(ts serve status 2>/dev/null) || ! funnel=$(ts funnel status 2>/dev/null); then
      echo "Tailscale's status could not be read, so whether port $FUNNEL_PORT is free is unknown: not opening anything." >&2
      exit 1
    fi
    if grep -q ":$FUNNEL_PORT" <<<"$serve"$'\n'"$funnel"; then
      echo "Port $FUNNEL_PORT is already used by a Serve or Funnel on this host: not opening anything." >&2
      exit 1
    fi
  fi
  if ! edge_is_on && ss -ltn "sport = :$EDGE_PORT" | grep -q LISTEN; then
    echo "Something already listens on 127.0.0.1:$EDGE_PORT: not starting the edge." >&2
    exit 1
  fi
  echo "Pulling the edge..."
  if ! COMPOSE_PROFILES=edge docker compose pull -q edge; then
    echo "Its image is not published for this branch yet: GitHub Actions builds it when the change reaches develop." >&2
    exit 1
  fi
  # .edge is written last, when the entry is really open: a failure on the way must not leave a file that a later
  # `kapp start` would read as "somebody asked for it".
  undo() { COMPOSE_PROFILES=edge docker compose rm -sf edge >/dev/null 2>&1 || true; rm -f .edge; }
  if ! COMPOSE_PROFILES=$(profiles),edge docker compose up -d edge; then
    echo "The edge did not start." >&2
    undo; exit 1
  fi
  echo -n "Starting"
  for _ in $(seq 1 30); do
    [[ "$(COMPOSE_PROFILES=edge docker compose ps --format '{{.Health}}' edge)" == healthy ]] && break
    echo -n "."
    sleep 2
  done
  echo
  if [[ "$(COMPOSE_PROFILES=edge docker compose ps --format '{{.Health}}' edge)" != healthy ]]; then
    echo "The edge is not healthy: not opening the entry. 'docker logs kapp-edge' says why." >&2
    undo; exit 1
  fi
  if ! funnel_open; then
    funnel_close || true
    undo; exit 1
  fi
  touch .edge
  echo "On: the phones' routes answer through Funnel on port $FUNNEL_PORT. 'kapp edge status' shows it."
}

# Funnel first, then the container: nothing is left pointing at a stopped edge. The container stops either way: with
# it down nothing reaches the gateway, even if Funnel could not be closed. Serve's 443 is looked at after.
edge_off() {
  local rc=0
  funnel_close || rc=1
  rm -f .edge
  COMPOSE_PROFILES=edge docker compose rm -sf edge >/dev/null 2>&1 || true
  if (( rc == 0 )); then
    echo "Off: the public entry is closed (Funnel's status no longer lists port $FUNNEL_PORT) and the edge is stopped."
  else
    echo "The edge container is stopped, so nothing reaches the gateway through it, but the entry is NOT confirmed closed." >&2
  fi
  if command -v tailscale >/dev/null; then
    echo "What Serve still has (443 and 8080 should be here):"
    ts serve status 2>/dev/null | sed 's/^/  /' || echo "  (could not be read)"
  fi
  return $rc
}

edge_status() {
  echo "edge: $(edge_is_on && echo on || echo off)"
  COMPOSE_PROFILES=edge docker compose ps --format 'table {{.Name}}\t{{.Status}}' edge 2>/dev/null || true
  if command -v tailscale >/dev/null; then
    echo "funnel:"; ts funnel status 2>&1 | sed 's/^/  /' || echo "  (could not be read)"
    echo "serve:"; ts serve status 2>&1 | sed 's/^/  /' || echo "  (could not be read)"
  fi
}

case "${1:-status} ${2:-}" in
  "edge on") edge_on ;;
  "edge off") edge_off ;;
  "edge "|"edge status") edge_status ;;
  "status "*) status ;;
  "stop "*) stop_all ;;
  "start "*) start_all ;;
  "extras on") extras_on ;;
  "extras off") extras_off ;;
  "extras "|"extras status") echo "extras: $(is_on && echo on || echo off)   available on the host: $(available_mb) MB" ;;
  *)
    sed -n '2p;4,14p' "$0" | sed 's/^# \{0,1\}//'
    exit 2 ;;
esac
