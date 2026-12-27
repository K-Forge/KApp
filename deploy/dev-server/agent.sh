#!/usr/bin/env bash
# Keeps a KApp dev server on the images CI published for its branch. Run by kapp-dev-agent.timer
# every two minutes, as root, from /opt/kapp; safe to run by hand.
#
# 1. Pulls the branch's images (.github/workflows/dev-images.yml tags them with the branch).
# 2. If any changed, checks that each was built from a commit on that branch, by the label CI puts
#    on it and the repository's public history. An image tagged with the branch by any other
#    build is refused, and nothing restarts.
# 3. Restarts what changed, and drops the images it replaced - only KApp's, never another's.
#
# It never changes compose.yaml or .env: what the containers may do on the host is decided at
# install, by a person, not by whoever pushes next. A server stopped on purpose - README.md's
# `stop` leaves /opt/kapp/.stopped - stays stopped.
#
# The extras (users, the semaphore and the timetable) follow the branch too while somebody has them on
# (`kapp extras on` leaves /opt/kapp/.extras). When the host's available memory drops under
# EXTRAS_FLOOR_MB the agent switches them off itself, and says so in the journal and in
# `kapp status`: whatever else the host runs comes first.
set -euo pipefail
cd "$(dirname "$0")"
[[ -e .stopped ]] && exit 0
# One run at a time: the timer and a person running it by hand would recreate the same containers.
exec 9>.agent.lock
flock -n 9 || exit 0
# The same order for sort whatever the host's locale.
export LC_ALL=C

# The profiles that are on: `extras` (kapp extras on) and `edge` (kapp edge on) are added to one another, so
# keeping one up to date never drops the other. The edge is never switched off by the agent: a person opened it.
profiles=()
EXTRAS_FLOOR_MB=300
if [[ -e .extras ]]; then
  available=$(awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo)
  if (( available < EXTRAS_FLOOR_MB )); then
    rm -f .extras
    COMPOSE_PROFILES=extras docker compose rm -sf user-service semaphore-service schedule-service >/dev/null 2>&1 || true
    echo "switched off on $(date '+%F %R') by the agent: only $available MB were left on the host" > .extras-auto-off
    echo "extras switched off: only $available MB available on the host" >&2
  else
    profiles+=(extras)
  fi
fi
[[ -e .edge ]] && profiles+=(edge)
COMPOSE_PROFILES=$(IFS=,; echo "${profiles[*]:-}")
export COMPOSE_PROFILES

setting() { sed -n "s/^$1=//p" .env | tail -1; }
REPO=$(setting KAPP_DEV_REPO); REPO=${REPO:-K-Forge/KApp}
BRANCH=$(setting KAPP_DEV_BRANCH)
[[ -n "$BRANCH" ]] || { echo "KAPP_DEV_BRANCH is not set in /opt/kapp/.env" >&2; exit 1; }

docker compose pull -q

# What changed is any configured image the containers are not running yet. Compared against the
# containers rather than against the previous run, so a run that pulled and then failed - or the
# first run on a new branch, whose images were not here before - still recreates them next time.
# `docker image inspect -f` prints an empty line for an image that does not exist (Docker 29), so
# only the first line counts and an empty one is a missing image.
running=$(docker compose ps -a -q | xargs -r docker inspect -f '{{.Image}}' | sort -u)
changed=()
for img in $(docker compose config --images | sort); do
  id=$(docker image inspect -f '{{.Id}}' "$img" 2>/dev/null | head -1 || true)
  [[ -n "$id" ]] || { echo "no image $img after the pull" >&2; exit 1; }
  grep -qxF "$id" <<<"$running" || changed+=("$img")
done
if (( ${#changed[@]} == 0 )) && [[ -n "$(docker compose ps -q --status running)" ]]; then
  exit 0
fi

# Built from the branch? The compare API says "behind" or "identical" when the image's commit is in
# the branch's history. Unauthenticated, it allows 60 calls an hour: only a changed image costs one.
head=$(curl -fsS -H 'Accept: application/vnd.github.sha' "https://api.github.com/repos/$REPO/commits/$BRANCH")
for img in "${changed[@]}"; do
  rev=$(docker image inspect -f '{{ index .Config.Labels "org.opencontainers.image.revision" }}' "$img")
  status=$(curl -fsS "https://api.github.com/repos/$REPO/compare/$head...$rev" \
    | python3 -c 'import json, sys; print(json.load(sys.stdin)["status"])')
  if [[ "$status" != behind && "$status" != identical ]]; then
    echo "refusing $img: built from $rev, which is not on $BRANCH (at $head): $status" >&2
    exit 1
  fi
done

docker compose up -d --remove-orphans
docker image prune -f --filter "label=org.opencontainers.image.source=https://github.com/$REPO" >/dev/null
echo "on $BRANCH at ${head::7}: $(docker compose ps --format '{{.Service}}={{.Status}}' | tr '\n' ' ')"
