#!/usr/bin/env bash
# Tries kapp.sh and agent.sh against stand-ins for docker, tailscale and ss, in a temporary directory: what each
# command asks them to do, in what order, with which profiles. Needs no Docker and no Tailscale, and touches nothing
# of this host.
#
#   deploy/dev-server/test-kapp.sh
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/kapp"
log="$work/calls.log"

# docker: records the profiles and the arguments; `ps` says the edge is healthy; `pull` can be made to fail.
cat > "$work/bin/docker" <<'S'
#!/usr/bin/env bash
echo "docker[${COMPOSE_PROFILES-unset}] $*" >> "$CALLS"
case "$*" in
  *"ps --format {{.Health}}"*) echo healthy ;;
  *"ps --format {{.Service}} {{.Health}}"*) cat "$KAPP_DIR/.health" 2>/dev/null || true ;;
  *pull*) [[ -e "$KAPP_DIR/.pull-fails" ]] && exit 1 ;;
  *"up -d edge"*) [[ -e "$KAPP_DIR/.up-fails" ]] && exit 1 ;;
esac
exit 0
S
# tailscale: records, and keeps what `funnel status` says in a file: opening writes the 8443 line, closing removes it.
# A test can make any step fail (.funnel-open-fails, .funnel-off-fails), hang (.funnel-open-hangs, .funnel-off-hangs,
# .funnel-status-hangs), leave the entry open after a close that said nothing (.funnel-sticky), open something that is
# not public (.funnel-private) or make `funnel status` unreadable (.funnel-status-fails).
cat > "$work/bin/tailscale" <<'S'
#!/usr/bin/env bash
echo "tailscale $*" >> "$CALLS"
case "$1 $2" in
  "serve status") cat "$KAPP_DIR/.serve-status" 2>/dev/null || true ;;
  "funnel status")
    [[ -e "$KAPP_DIR/.funnel-status-hangs" ]] && exec sleep 20
    [[ -e "$KAPP_DIR/.funnel-status-fails" ]] && { echo "failed to connect" >&2; exit 1; }
    cat "$KAPP_DIR/.funnel-status" 2>/dev/null || true ;;
  "funnel --bg")
    [[ -e "$KAPP_DIR/.funnel-open-hangs" ]] && exec sleep 20
    [[ -e "$KAPP_DIR/.funnel-open-fails" ]] && { echo "Funnel is not enabled on this account: visit https://login.example/enable" >&2; exit 1; }
    said="Funnel on"; [[ -e "$KAPP_DIR/.funnel-private" ]] && said="tailnet only"
    echo "https://host.example:8443 ($said)" > "$KAPP_DIR/.funnel-status" ;;
  "funnel --https=8443")
    [[ -e "$KAPP_DIR/.funnel-off-hangs" ]] && exec sleep 20
    [[ -e "$KAPP_DIR/.funnel-off-fails" ]] && { echo "could not reach tailscaled" >&2; exit 1; }
    [[ -e "$KAPP_DIR/.funnel-sticky" ]] || rm -f "$KAPP_DIR/.funnel-status" ;;
esac
exit 0
S
# timeout: the real one is not on every machine this runs on.
cat > "$work/bin/timeout" <<'S'
#!/usr/bin/env bash
limit=$1; shift
"$@" & pid=$!
( sleep "$limit"; kill "$pid" 2>/dev/null ) > /dev/null 2>&1 & watcher=$!
wait "$pid"; code=$?
kill "$watcher" 2>/dev/null; wait "$watcher" 2>/dev/null
[[ $code -eq 143 ]] && exit 124
exit $code
S
printf '#!/usr/bin/env bash\ncat "$KAPP_DIR/.ss" 2>/dev/null || true\n' > "$work/bin/ss"
for stub in sudo flock; do printf '#!/usr/bin/env bash\nexit 0\n' > "$work/bin/$stub"; done
chmod +x "$work/bin/"*
export PATH="$work/bin:$PATH" CALLS="$log" KAPP_DIR="$work/kapp" KAPP_TEST=1

fail() { echo "FAIL: $*" >&2; echo "--- calls:" >&2; cat "$log" >&2; exit 1; }
reset() { rm -rf "$work/kapp"; mkdir -p "$work/kapp"; : > "$log"; printf 'KAPP_DEV_BRANCH=develop\n' > "$work/kapp/.env"; }
kapp() { bash "$here/kapp.sh" "$@" > "$work/out.txt" 2>&1; }
saw() { grep -qF -- "$1" "$log" || fail "expected: $1"; }
never() { ! grep -qF -- "$1" "$log" || fail "unexpected: $1"; }
line_of() { grep -nF -- "$1" "$log" | head -1 | cut -d: -f1; }

reset
kapp edge on
saw "docker[edge] compose pull -q edge"
saw "tailscale funnel --bg --https=8443 http://127.0.0.1:18443"
[[ -e "$KAPP_DIR/.edge" ]] || fail ".edge was not written"
(( $(line_of "docker[edge] compose ps") < $(line_of "tailscale funnel --bg") )) || fail "the entry opened before the edge was healthy"

echo "taken: a Serve on the public port is not touched"
reset
echo "https://host.example:8443 (tailnet only)" > "$KAPP_DIR/.serve-status"
kapp edge on && fail "edge on went ahead with 8443 taken"
never "tailscale funnel --bg"
[[ ! -e "$KAPP_DIR/.edge" ]] || fail ".edge written while refused"

echo "taken: something listens on the edge's own port"
reset
echo "LISTEN 0 4096 127.0.0.1:18443" > "$KAPP_DIR/.ss"
kapp edge on && fail "edge on went ahead with 18443 taken"
never "docker[edge] compose up"

echo "off: Funnel first, then the container, never a reset"
reset; touch "$KAPP_DIR/.edge"
kapp edge off
saw "tailscale funnel --https=8443 off"
never "reset"
(( $(line_of "tailscale funnel --https=8443 off") < $(line_of "rm -sf edge") )) || fail "the container stopped before Funnel closed"
[[ ! -e "$KAPP_DIR/.edge" ]] || fail ".edge still there"
saw "tailscale serve status"

echo "stop closes the entry before anything else stops; start brings it back"
reset; touch "$KAPP_DIR/.edge"
kapp stop
(( $(line_of "tailscale funnel --https=8443 off") < $(line_of "compose stop") )) || fail "stop did not close the entry first"
: > "$log"; rm -f "$KAPP_DIR/.stopped"
kapp start
saw "tailscale funnel --bg --https=8443"

echo "the four combinations of extras and edge, in start and in the agent"
for extras in 0 1; do for edge in 0 1; do
  reset
  [[ $extras == 1 ]] && touch "$KAPP_DIR/.extras"
  [[ $edge == 1 ]] && touch "$KAPP_DIR/.edge"
  want=; [[ $extras == 1 ]] && want=extras
  [[ $edge == 1 ]] && want=${want:+$want,}edge
  kapp start
  saw "docker[$want] compose up -d"
  : > "$log"
  cp "$here/agent.sh" "$KAPP_DIR/agent.sh"
  touch "$KAPP_DIR/.pull-fails"
  # extras need memory available: the stand-in has the host's own /proc/meminfo, which on a small CI runner could
  # switch them off, so only the combinations that do not depend on it are asserted for the agent.
  (cd "$KAPP_DIR" && bash ./agent.sh > /dev/null 2>&1) || true
  if [[ $extras == 0 ]]; then saw "docker[$want] compose pull -q"; fi
done; done

echo "off says it is closed only when Funnel really is"
reset; touch "$KAPP_DIR/.edge" "$KAPP_DIR/.funnel-off-fails"; echo "https://host.example:8443 (Funnel on)" > "$KAPP_DIR/.funnel-status"
kapp edge off && fail "edge off said it was done when the close failed"
grep -qF "tailscale funnel --https=8443 off" "$work/out.txt" || fail "the message does not give the command to close it by hand"
grep -q "^Off: the public entry is closed" "$work/out.txt" && fail "it said closed"
saw "rm -sf edge"
reset; touch "$KAPP_DIR/.edge" "$KAPP_DIR/.funnel-sticky"; echo "https://host.example:8443 (Funnel on)" > "$KAPP_DIR/.funnel-status"
kapp edge off && fail "edge off said it was done with 8443 still open"
grep -qF "tailscale funnel --https=8443 off" "$work/out.txt" || fail "no manual command with 8443 still open"
reset; touch "$KAPP_DIR/.edge" "$KAPP_DIR/.funnel-status-fails"
kapp edge off && fail "edge off said it was done with Funnel's state unreadable"
reset; touch "$KAPP_DIR/.edge" "$KAPP_DIR/.funnel-off-fails"; echo "https://host.example:8443 (Funnel on)" > "$KAPP_DIR/.funnel-status"
kapp stop && fail "stop said it was done when the entry did not close"
saw "compose stop"

echo "on: a Funnel that fails or hangs is shown, not hidden, and leaves nothing on"
reset; touch "$KAPP_DIR/.funnel-open-fails"
kapp edge on && fail "edge on went ahead when Funnel failed"
grep -qF "not enabled on this account" "$work/out.txt" || fail "Funnel's own message was not shown"
[[ ! -e "$KAPP_DIR/.edge" ]] || fail ".edge left behind after a failed open"
saw "rm -sf edge"
reset; touch "$KAPP_DIR/.funnel-open-hangs"
KAPP_FUNNEL_TIMEOUT=1 kapp edge on && fail "edge on went ahead when Funnel hung"
[[ ! -e "$KAPP_DIR/.edge" ]] || fail ".edge left behind after a hung open"
# opened without complaint, but what Funnel's status then says about 8443 is that it is private
reset; touch "$KAPP_DIR/.funnel-private"
kapp edge on && fail "edge on said On without seeing 8443 as public in Funnel's status"
saw "tailscale funnel --bg"
[[ ! -e "$KAPP_DIR/.edge" ]] || fail ".edge left behind when the open could not be checked"
reset; touch "$KAPP_DIR/.funnel-status-fails"
kapp edge on && fail "edge on went ahead without knowing whether 8443 is free"
never "tailscale funnel --bg"

echo "a Tailscale that never answers does not hang kapp"
export KAPP_FUNNEL_TIMEOUT=1
# Funnel not allowed on the node: opening waits for ever, and so does the close that undoes it.
reset; touch "$KAPP_DIR/.funnel-open-hangs" "$KAPP_DIR/.funnel-off-hangs"
SECONDS=0
kapp edge on && fail "edge on went ahead when Funnel hung"
(( SECONDS < 15 )) || fail "edge on took $SECONDS s with a Funnel that hangs"
[[ ! -e "$KAPP_DIR/.edge" ]] || fail ".edge left behind"
saw "rm -sf edge"
reset; touch "$KAPP_DIR/.edge" "$KAPP_DIR/.funnel-off-hangs"
kapp edge off || fail "edge off with nothing listed: the close hung, and the status says closed"
grep -q "^Off: the public entry is closed" "$work/out.txt" || fail "it did not say closed"
reset; touch "$KAPP_DIR/.edge" "$KAPP_DIR/.funnel-off-hangs"; echo "https://host.example:8443 (Funnel on)" > "$KAPP_DIR/.funnel-status"
kapp edge off && fail "edge off said closed with 8443 still public"
grep -q "^NOT CLOSED" "$work/out.txt" || fail "it did not say NOT CLOSED"
reset; touch "$KAPP_DIR/.edge" "$KAPP_DIR/.funnel-off-hangs"
kapp stop || fail "stop with a close that hangs and nothing listed"
saw "compose stop"
reset; touch "$KAPP_DIR/.edge" "$KAPP_DIR/.funnel-status-hangs"
kapp edge off && fail "edge off said closed with a status that never came"
grep -q "^NOT CLOSED" "$work/out.txt" || fail "it did not say NOT CLOSED"
unset KAPP_FUNNEL_TIMEOUT

echo "a Serve of the tailnet's own on 8443 is not a Funnel"
reset; touch "$KAPP_DIR/.edge" "$KAPP_DIR/.funnel-sticky"; echo "https://host.example:8443 (tailnet only)" > "$KAPP_DIR/.funnel-status"
kapp edge off || fail "edge off took a private Serve for an open Funnel"

echo "on: a container that does not come up leaves no .edge, so a later start opens nothing"
reset; touch "$KAPP_DIR/.up-fails"
kapp edge on && fail "edge on went ahead when the container did not start"
[[ ! -e "$KAPP_DIR/.edge" ]] || fail ".edge left behind after a failed up"
never "tailscale funnel --bg"

echo "extras: On only when every one of them is healthy"
# No waiting: a sleep that returns at once, only for these cases (the timeout stand-in needs the real one).
mkdir -p "$work/nosleep"; printf '#!/usr/bin/env bash\nexit 0\n' > "$work/nosleep/sleep"; chmod +x "$work/nosleep/sleep"
printf 'MemAvailable: 8388608 kB\n' > "$work/meminfo"
extras_with() {
  reset; printf 'MONGO_USER_URI=x\nMONGO_SEMAPHORE_URI=x\n' >> "$KAPP_DIR/.env"
  printf '%s\n' "$@" > "$KAPP_DIR/.health"
  PATH="$work/nosleep:$PATH" KAPP_MEMINFO="$work/meminfo" kapp extras on
}
extras_with "user-service healthy" "semaphore-service healthy" "schedule-service healthy"
grep -q "^On:" "$work/out.txt" || fail "all healthy and it did not say On"
extras_with "user-service healthy" "semaphore-service healthy" "schedule-service starting"
grep -q "^On:" "$work/out.txt" && fail "it said On with one of them still starting"
grep -q "^Still starting" "$work/out.txt" || fail "it did not say it is still starting"

echo "all good"
