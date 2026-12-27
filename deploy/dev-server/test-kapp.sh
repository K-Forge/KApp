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
  *pull*) [[ -e "$KAPP_DIR/.pull-fails" ]] && exit 1 ;;
esac
exit 0
S
# tailscale: records; `status` shows what the test put in the file.
cat > "$work/bin/tailscale" <<'S'
#!/usr/bin/env bash
echo "tailscale $*" >> "$CALLS"
case "$1 $2" in
  "serve status") cat "$KAPP_DIR/.serve-status" 2>/dev/null || true ;;
  "funnel status") cat "$KAPP_DIR/.funnel-status" 2>/dev/null || true ;;
esac
exit 0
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

echo "all good"
