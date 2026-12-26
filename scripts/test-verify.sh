#!/usr/bin/env bash
# Tests scripts/verify.sh without running a single real check and without talking to GitHub: the jobs are replaced
# through KAPP_VERIFY_RUNNER, `gh` is a stub that records what it was asked, and the remote is a local bare repository.
#   scripts/test-verify.sh
set -u
repo=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fails=$((fails + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: wanted '$3', got '$2'"; fi; }

echo "-- which jobs a change calls for"
plan() { printf '%s\n' "$@" | "$repo/scripts/verify.sh" --plan; }
check "docs only"                 "$(plan docs/RUNBOOK.md)" ""
check "a contract"                "$(plan docs/api/map.openapi.yaml)" "openapi portal backend e2e ios"
check "a service"                 "$(plan app/backend/microservices/map-service/pom.xml)" "backend e2e"
check "the portal"                "$(plan app/frontend/web-admin/src/app/app.ts)" "portal"
check "android"                   "$(plan app/frontend/mobile/kotlin/app/build.gradle.kts)" "android"
check "ios"                       "$(plan app/frontend/mobile/swift/KApp/App.swift)" "ios"
check "a pensum transcription"    "$(plan docs/pensums/transcriptions/x.yaml)" "pensums"
check "ci.yml calls for all"      "$(plan .github/workflows/ci.yml)" "openapi pensums portal backend e2e android ios"
check "two areas"                 "$(plan docs/RUNBOOK.md app/frontend/web-admin/x.ts app/frontend/mobile/swift/y.swift)" "portal ios"

echo "-- running and publishing"
git init -q --bare "$work/remote.git"
git init -q -b develop "$work/clone"
cd "$work/clone" || exit 1
git config user.name test && git config user.email test@example.com
mkdir scripts && cp "$repo/scripts/verify.sh" scripts/
git add -A && git commit -q -m "chore: seed" && git remote add origin "$work/remote.git"
git push -q origin develop
git switch -q -c chore/try && mkdir -p docs/api && echo a > docs/api/map.openapi.yaml
git add -A && git commit -q -m "feat: change a contract" && git push -q origin chore/try

mkdir "$work/bin"
cat > "$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
case $1 in
  pr) exit 1 ;;                                   # no pull request: the base is origin/develop
  repo) echo "owner/name" ;;
  api) echo "$*" >> "$GH_LOG" ;;
esac
STUB
chmod +x "$work/bin/gh"
cat > "$work/runner" <<'RUN'
#!/usr/bin/env bash
echo "$1" >> "$RUN_LOG"
[ "$1" != "${FAIL_JOB:-}" ] || exit 1
[ -z "${DIRTY_JOB:-}" ] || [ "$1" != "$DIRTY_JOB" ] || echo x > stray.txt
RUN
chmod +x "$work/runner"
export PATH="$work/bin:$PATH" KAPP_VERIFY_RUNNER="$work/runner" GH_LOG="$work/gh.log" RUN_LOG="$work/run.log"

run() { : > "$GH_LOG"; : > "$RUN_LOG"; "$@" > "$work/out.log" 2>&1; echo $?; }
head=$(git rev-parse HEAD)

check "all pass: exit 0"                 "$(run scripts/verify.sh)" "0"
check "  ran the planned jobs, in order" "$(tr '\n' ' ' < "$RUN_LOG")" "openapi portal backend e2e ios "
check "  published on HEAD"              "$(sed 's/ -f description=.*//' "$GH_LOG")" "api repos/owner/name/statuses/$head -f state=success -f context=local/verify"

check "a job fails: exit 1"              "$(FAIL_JOB=backend run scripts/verify.sh)" "1"
check "  published nothing"              "$(cat "$GH_LOG")" ""

check "dry run runs nothing"             "$(run scripts/verify.sh --dry-run)" "0"
check "  and publishes nothing"          "$(cat "$RUN_LOG" "$GH_LOG")" ""

check "--only runs part: exit 3"         "$(run scripts/verify.sh --only portal)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""
check "--no-status: exit 3"              "$(run scripts/verify.sh --no-status)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""

echo dirty > stray.txt
check "dirty tree before: exit 3"        "$(run scripts/verify.sh)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""
rm stray.txt

check "a job dirties the tree: exit 3"   "$(DIRTY_JOB=backend run scripts/verify.sh)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""
rm -f stray.txt

git commit -q --allow-empty -m "chore: not pushed yet"
check "HEAD not pushed: exit 3"          "$(run scripts/verify.sh)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""
git push -q origin chore/try

git switch -q develop
check "on develop: exit 3"               "$(run scripts/verify.sh --all)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""

git switch -q -c chore/docs-only develop && echo b > note.md && git add -A && git commit -q -m "docs: a note" && git push -q origin chore/docs-only
check "docs only: nothing to run, status published" "$(run scripts/verify.sh)" "0"
check "  ran nothing"                    "$(cat "$RUN_LOG")" ""
check "  published"                      "$(wc -l < "$GH_LOG" | tr -d ' ')" "1"

if [ "$fails" -eq 0 ]; then echo "All checks passed."; else echo "$fails failed."; exit 1; fi
