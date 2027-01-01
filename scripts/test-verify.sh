#!/usr/bin/env bash
# Tests scripts/verify.sh without running a single real check and without talking to GitHub: the jobs are replaced
# through KAPP_VERIFY_RUNNER, `gh` is a stub that records what it was asked, and the remote is a local bare repository.
#   scripts/test-verify.sh
set -u
repo=$(cd "$(dirname "$0")/.." && pwd)
script=${KAPP_VERIFY_SCRIPT:-$repo/scripts/verify.sh}      # another version of the script, to see a test fail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fails=$((fails + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: wanted '$3', got '$2'"; fi; }
has() { case $2 in *"$3"*) ok "$1" ;; *) bad "$1: '$3' not in '$2'" ;; esac; }

echo "-- which jobs a change calls for"
plan() { printf '%s\n' "$@" | "$script" --plan; }
check "docs only"                 "$(plan docs/RUNBOOK.md)" ""
check "a contract"                "$(plan docs/api/map.openapi.yaml)" "openapi portal backend e2e ios"
check "a service"                 "$(plan app/backend/microservices/map-service/pom.xml)" "backend e2e"
check "the portal"                "$(plan app/frontend/web-admin/src/app/app.ts)" "portal"
check "android"                   "$(plan app/frontend/mobile/kotlin/app/build.gradle.kts)" "android"
check "ios"                       "$(plan app/frontend/mobile/swift/KApp/App.swift)" "ios"
check "a pensum transcription"    "$(plan docs/pensums/transcriptions/x.yaml)" "pensums"
check "the shared map style"      "$(plan docs/design/map-style.json)" "portal android ios"
check "ci.yml calls for all"      "$(plan .github/workflows/ci.yml)" "openapi pensums portal backend e2e android ios"
check "two areas"                 "$(plan docs/RUNBOOK.md app/frontend/web-admin/x.ts app/frontend/mobile/swift/y.swift)" "portal ios"

echo "-- running and publishing"
git init -q --bare "$work/remote.git"
git init -q -b develop "$work/clone"
cd "$work/clone" || exit 1
git config user.name test && git config user.email test@example.com
mkdir scripts && cp "$script" scripts/verify.sh
git add -A && git commit -q -m "chore: seed" && git remote add origin "$work/remote.git"
git push -q origin develop
git clone -q -b develop "$work/remote.git" "$work/other" && git -C "$work/other" config user.name other && git -C "$work/other" config user.email other@example.com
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
[ "$1" != "${NOTRUN_JOB:-}" ] || exit 99          # could not start (Docker down): neither a pass nor a failure
[ "$1" != "${DIRTY_JOB:-}" ] || echo x > stray.txt
[ "$1" != "${COMMIT_JOB:-}" ] || git commit -q --allow-empty -m "chore: made while the jobs ran"
if [ "$1" = "${MOVE_BASE_JOB:-}" ]; then
  git -C "$OTHER" commit -q --allow-empty -m "chore: develop moved while the jobs ran" && git -C "$OTHER" push -q origin develop
fi
exit 0
RUN
chmod +x "$work/runner"
export PATH="$work/bin:$PATH" KAPP_VERIFY_RUNNER="$work/runner" GH_LOG="$work/gh.log" RUN_LOG="$work/run.log" OTHER="$work/other"
export KAPP_VERIFY_LOCK="$work/lock" KAPP_VERIFY_LOCK_WAIT=5

run() { : > "$GH_LOG"; : > "$RUN_LOG"; "$@" > "$work/out.log" 2>&1; echo $?; }
head=$(git rev-parse HEAD)
sent() { sed 's/ -f description=.*//' "$GH_LOG"; }

check "all pass: exit 0"                 "$(run scripts/verify.sh)" "0"
check "  ran the planned jobs, in order" "$(tr '\n' ' ' < "$RUN_LOG")" "openapi portal backend e2e ios "
check "  published success on HEAD"      "$(sent)" "api repos/owner/name/statuses/$head -f state=success -f context=local/verify"

check "a job fails: exit 1"              "$(FAIL_JOB=backend run scripts/verify.sh)" "1"
check "  publishes failure on HEAD"      "$(sent)" "api repos/owner/name/statuses/$head -f state=failure -f context=local/verify"

check "a job that could not run: exit 4" "$(NOTRUN_JOB=backend run scripts/verify.sh)" "4"
check "  publishes nothing, not even a failure" "$(cat "$GH_LOG")" ""
has   "  says what did not run"          "$(cat "$work/out.log")" "did not run: backend"
check "  a real failure beside it: exit 1" "$(NOTRUN_JOB=backend FAIL_JOB=portal run scripts/verify.sh)" "1"
check "  still publishes the failure"    "$(sent)" "api repos/owner/name/statuses/$head -f state=failure -f context=local/verify"

check "dry run runs nothing"             "$(run scripts/verify.sh --dry-run)" "0"
check "  and publishes nothing"          "$(cat "$RUN_LOG" "$GH_LOG")" ""

check "--only runs part: exit 3"         "$(run scripts/verify.sh --only portal)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""
check "--only and a failure: exit 1"     "$(FAIL_JOB=portal run scripts/verify.sh --only portal)" "1"
check "  published nothing"              "$(cat "$GH_LOG")" ""
check "--no-status: exit 3"              "$(run scripts/verify.sh --no-status)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""

echo dirty > stray.txt
check "dirty tree before: exit 3"        "$(run scripts/verify.sh)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""
check "  and a failure there: exit 1"    "$(FAIL_JOB=backend run scripts/verify.sh)" "1"
check "  publishes nothing either"       "$(cat "$GH_LOG")" ""
rm stray.txt

check "a job dirties the tree: exit 3"   "$(DIRTY_JOB=backend run scripts/verify.sh)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""
rm -f stray.txt

before=$(git rev-parse HEAD)
check "a commit made during the run: exit 3" "$(COMMIT_JOB=backend run scripts/verify.sh)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""
has   "  says HEAD moved"                "$(cat "$work/out.log")" "HEAD moved"
git reset -q --hard "$before"

git commit -q --allow-empty -m "chore: not pushed yet"
check "HEAD not pushed: exit 3"          "$(run scripts/verify.sh)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""
git push -q origin chore/try

echo "-- the base branch moves on"
git -C "$work/other" commit -q --allow-empty -m "chore: develop moved" && git -C "$work/other" push -q origin develop
check "behind its base: exit 3"          "$(run scripts/verify.sh)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""
has   "  says to merge it first"         "$(cat "$work/out.log")" "merge it first"
check "  a failure there: exit 1"        "$(FAIL_JOB=backend run scripts/verify.sh)" "1"
check "  publishes nothing either"       "$(cat "$GH_LOG")" ""
git merge -q --no-edit origin/develop && git push -q origin chore/try
check "merged with the base: exit 0"     "$(run scripts/verify.sh)" "0"
check "  published"                      "$(wc -l < "$GH_LOG" | tr -d ' ')" "1"
check "base moves during the run: exit 3" "$(MOVE_BASE_JOB=backend run scripts/verify.sh)" "3"
check "  published nothing"              "$(cat "$GH_LOG")" ""
git merge -q --no-edit origin/develop && git push -q origin chore/try

echo "-- one run at a time"
if command -v lockf > /dev/null 2>&1; then lockf "$KAPP_VERIFY_LOCK" sleep 4 & else flock "$KAPP_VERIFY_LOCK" sleep 4 & fi
sleep 1
check "another run holds the lock: exit 75" "$(KAPP_VERIFY_LOCK_WAIT=0 run scripts/verify.sh)" "75"
check "  ran nothing"                    "$(cat "$RUN_LOG")" ""
wait

echo "-- the pensum seed"
git switch -q -c chore/pensums develop
mkdir -p docs/pensums/tools app/backend/microservices/semaphore-service/src/main/resources/db/seed/pensums
seed=app/backend/microservices/semaphore-service/src/main/resources/db/seed/pensums/p.json
cat > docs/pensums/tools/build_seed.py <<'PY'
from pathlib import Path
root = Path(__file__).resolve().parents[3]
(root / "app/backend/microservices/semaphore-service/src/main/resources/db/seed/pensums/p.json").write_text("generated\n")
PY
echo generated > $seed
git add -A && git commit -q -m "feat: a seed" && git push -q origin chore/pensums
unset KAPP_VERIFY_RUNNER; export KAPP_VERIFY_PYTHON=python3
check "a seed that matches: passes (exit 3, --only never publishes)" "$(run scripts/verify.sh --all --only pensums)" "3"
echo stale > $seed && git commit -q -a -m "fix: make the seed stale" && git push -q origin chore/pensums
echo "uncommitted work" > $seed
check "a stale seed fails: exit 1"       "$(run scripts/verify.sh --all --only pensums)" "1"
check "  and the checkout's changes are still there" "$(cat $seed)" "uncommitted work"
check "  nor was anything else touched"  "$(git status --porcelain)" " M $seed"

if [ "$fails" -eq 0 ]; then echo "All checks passed."; else echo "$fails failed."; exit 1; fi
