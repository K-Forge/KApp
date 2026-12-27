#!/usr/bin/env bash
#
# Takes the logs of every service of the journeys' stack, checks them for what must never be in a log, and writes a
# redacted copy to the directory it is given. It exits 1 when it found any of it, even if the journeys were green: a
# service that starts logging a token or an address is a finding, not a detail.
#
# What it looks for, by kind: a JWT, an e-mail address, a value after the words of the sign-in exchange (refresh_token, id_token,
# access_token, code_verifier), a Bearer header, and the values generated for this run (the database passwords, the
# internal token and the signing key). It says the service and the kind and how many times. It never says the line.
#
#   collect-logs.sh <output directory>
set -uo pipefail

out=${1:?usage: collect-logs.sh <output directory>}
here="$(cd "$(dirname "$0")" && pwd)"
dir="$here/../microservices"
mkdir -p "$out"
cd "$dir"

compose() {
  KAPP_STACK=e2e KAPP_PROJECT=kapp-e2e docker compose --profile local-db --profile academic --profile map --profile notification --profile lost-and-found --profile report "$@"
}

# A check that read nothing must not say "clean": every way of reading nothing below is a failure of its own.
fail() { echo "collect-logs: $1" >&2; exit 1; }

# The values generated for this run, one per line, in the environment of the checker and nowhere else. The three kinds
# must all be there: without them the check for a leaked secret would look for nothing.
secrets=""
found_kinds=0
[ -f .env ] || fail "there is no .env with the values generated for this run, so a leaked value could not be found"
for kind in 'MONGO_.*_PASSWORD' 'KAPP_INTERNAL_TOKEN' 'KAPP_JWT_PRIVATE_KEY'; do
  seen=0
  while IFS= read -r line; do
    value=${line#*=}; value=${value#\'}; value=${value%\'}
    if [ -n "$value" ]; then secrets+="$value"$'\n'; seen=1; fi
  done < <(grep -E "^${kind}=" .env)
  [ "$seen" = 1 ] && found_kinds=$((found_kinds + 1))
done
[ "$found_kinds" = 3 ] || fail "the .env does not hold all three kinds of generated value (database password, internal token, signing key)"

services=$(compose config --services) || fail "docker compose could not list the stack's services"
[ -n "$services" ] || fail "the stack lists no services"
for needed in api-gateway auth-service user-service semaphore-service schedule-service map-service notification-service lost-and-found-service report-service; do
  grep -qx "$needed" <<< "$services" || fail "the stack lists no service called $needed"
done

for service in $services; do
  compose logs --no-color --no-log-prefix "$service" > "$out/$service.raw" 2>&1 \
    || fail "docker compose could not read the log of $service"
  case "$service" in
    api-gateway|auth-service|user-service|semaphore-service|schedule-service|map-service|notification-service|lost-and-found-service|report-service)
      [ -s "$out/$service.raw" ] || fail "the log of $service is empty, so there was nothing to check"
      # A service that started says so; an error from compose instead of a log would not.
      grep -q "Started " "$out/$service.raw" || fail "the log of $service does not show that it started, so it is not a log"
      ;;
  esac
done

KAPP_E2E_SECRETS="$secrets" python3 - "$out" <<'PY'
import os, re, sys, pathlib

out = pathlib.Path(sys.argv[1])
secrets = [s for s in os.environ.get("KAPP_E2E_SECRETS", "").split("\n") if len(s) >= 8]
kinds = {
    "a JWT": re.compile(r"eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]*"),
    "an e-mail address": re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}"),
    "a sign-in exchange field": re.compile(r"(refresh_token|id_token|access_token|code_verifier)[\"']?\s*[:=]\s*[\"']?[A-Za-z0-9._~+/-]{20,}", re.I),
    "a Bearer header": re.compile(r"Bearer\s+[A-Za-z0-9._~+/=-]{10,}"),
}
found = []
for raw in sorted(out.glob("*.raw")):
    service = raw.stem
    text = raw.read_text(errors="replace")
    redacted = text
    for kind, pattern in kinds.items():
        n = len(pattern.findall(text))
        if n:
            found.append(f"{service}: {kind} x{n}")
            redacted = pattern.sub("[redacted]", redacted)
    n = sum(text.count(s) for s in secrets)
    if n:
        found.append(f"{service}: a value generated for this run x{n}")
        for s in secrets:
            redacted = redacted.replace(s, "[redacted]")
    (out / f"{service}.log").write_text(redacted)
    raw.unlink()

if found:
    print("The logs hold data that must not be there (the lines are not shown; look at the redacted artifact):")
    for line in found:
        print("  " + line)
    sys.exit(1)
print("The logs of every service are clean.")
PY
