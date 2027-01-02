#!/usr/bin/env bash
#
# Runs on this computer the checks .github/workflows/ci.yml runs on GitHub, for the paths the branch touches, and
# publishes the commit status `local/verify` on the branch's head commit: success when every check passed, failure
# when one did not.
#
#   scripts/verify.sh             # what the branch changed against its base, then the status
#   scripts/verify.sh --dry-run   # only say what it would run
#   scripts/verify.sh --all       # every job, as a push to main does
#   scripts/verify.sh --only backend,portal   # some jobs; never publishes
#   scripts/verify.sh --no-status # run, publish nothing
#   scripts/verify.sh --base REF  # compare with REF (default: the pull request's base, or origin/develop)
#
# The status is published only when ALL of this holds, and the script says which part failed when one does not:
#   - the working tree was clean before the jobs and is still clean after them;
#   - HEAD is the commit the remote branch points to, and it is the same commit before and after the jobs;
#   - HEAD already contains the tip of its base branch, fetched at the start and again just before publishing:
#     CI tests a pull request merged with its base, so a branch that is behind has not been tried the same way.
# A status that says `success` also needs every job to have run and passed, none skipped by a flag. When the
# conditions above hold and a job failed, `failure` is published, so an earlier green on that commit is replaced.
#
# What the status is NOT: proof. It is the word of whoever ran this script with a token that may write statuses.
# Nothing on GitHub checks that the jobs ran. It tells Core "the person who pushed this ran the same checks", and
# a reviewer who doubts it runs the script again.
#
# One run at a time on the computer (/tmp/kapp-verify.lock): two at once would share the e2e stack and starve the
# machine. iOS also goes through /tmp/kapp-simulator.lock, so it never takes the simulator from the Swift session.
# Never opens a window and never starts Docker Desktop: if Docker does not answer, the jobs that need it fail and
# say so. Python's PyYAML lives in a virtual environment under ~/.cache/kapp-verify, never in the system Python.
#
# Keep the path table in `plan` and the commands in `run_job` in step with ci.yml (job `changes` and each job).
set -uo pipefail
SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")

CONTEXT=local/verify
DRY=false ALL=false PUBLISH=true BASE='' ONLY='' PLAN_STDIN=false
ARGS=("$@")

while [ $# -gt 0 ]; do
  case $1 in
    --dry-run) DRY=true ;;
    --all) ALL=true ;;
    --no-status) PUBLISH=false ;;
    --only) shift; ONLY=${1:-}; PUBLISH=false ;;
    --base) shift; BASE=${1:-} ;;
    --plan) PLAN_STDIN=true ;;          # reads changed paths on stdin and prints the jobs (the tests use it)
    -h | --help) sed -n 2,32p "$0"; exit 0 ;;
    *) echo "verify: unknown option $1" >&2; exit 2 ;;
  esac
  shift
done

# The jobs, cheapest first, for the paths in $FILES. Mirrors the `changes` job of ci.yml, including that a
# change to ci.yml itself calls for every job.
plan() {
  touched() { printf '%s\n' "$FILES" | grep -qE "^(\.github/workflows/ci\.yml|$1)"; }
  if $ALL; then echo "openapi pensums portal backend e2e android ios"; return; fi
  out=''
  touched 'docs/api/' && out="$out openapi"
  touched 'docs/pensums/|app/backend/microservices/semaphore-service/src/main/resources/db/seed/pensums/' && out="$out pensums"
  touched 'app/frontend/web-admin/|docs/api/|docs/design/map-style\.json|package\.json|pnpm-lock\.yaml' && out="$out portal"
  touched 'app/backend/|docs/api/' && out="$out backend"
  touched 'app/backend/|docs/api/|scripts/generate-dev-secrets\.sh|scripts/generate-jwt-keys\.sh' && out="$out e2e"
  touched 'app/frontend/mobile/kotlin/|docs/design/map-style\.json' && out="$out android"
  touched 'app/frontend/mobile/swift/|scripts/ios-test\.sh|app/frontend/mobile/kotlin/app/src/demo/assets/|docs/design/(map-style|campus-buildings)\.json|docs/api/(auth|user|schedule|map|semaphore)\.openapi\.yaml' && out="$out ios"
  echo $out
}

if $PLAN_STDIN; then FILES=$(cat); plan; exit 0; fi

cd "$(git rev-parse --show-toplevel)" || exit 2

# One run at a time on this computer. Wait for the other one, and say so; KAPP_VERIFY_LOCK_WAIT=0 gives up at once.
if ! $DRY && [ -z "${KAPP_VERIFY_LOCKED:-}" ]; then
  lock=${KAPP_VERIFY_LOCK:-/tmp/kapp-verify.lock}
  wait=${KAPP_VERIFY_LOCK_WAIT:-}
  # lockf on macOS, flock on Linux (CI runs the tests there); both give up with 75 when they must not wait.
  if command -v lockf > /dev/null 2>&1; then
    locker=(lockf); [ -n "$wait" ] && locker+=(-t "$wait")
  else
    locker=(flock -E 75); if [ "$wait" = 0 ]; then locker+=(-n); elif [ -n "$wait" ]; then locker+=(-w "$wait"); fi
  fi
  echo "verify: waiting for $lock if another run holds it..." >&2
  KAPP_VERIFY_LOCKED=1 "${locker[@]}" "$lock" "$SELF" "${ARGS[@]+"${ARGS[@]}"}"
  rc=$?
  [ "$rc" -eq 75 ] && echo "verify: another run holds the lock (not waiting)." >&2
  exit "$rc"
fi

docker_answers() {
  docker info >/dev/null 2>&1 &
  pid=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  if kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null; return 1; fi
  wait "$pid"
}
# A job that could not start returns NOT_RUN: it proves nothing about the commit, so it is neither a pass nor a failure.
NOT_RUN=99
need_docker() {
  docker_answers && return 0
  echo "verify: Docker does not answer. This script never starts Docker Desktop; start or unpause it yourself." >&2
  return "$NOT_RUN"
}

# A copy of HEAD in a temporary directory: the jobs that write files run there, never in this checkout.
EXPORT=''
export_head() {
  EXPORT=$(mktemp -d) || return 1
  git archive HEAD | tar -x -C "$EXPORT"
}

E2E_PROFILES='--profile local-db --profile academic --profile map --profile notification --profile lost-and-found --profile report'
# Brings down only the e2e stack of the copy and deletes the copy, with the .env of generated keys inside it. Runs
# when the job ends and when it is interrupted.
e2e_cleanup() {
  [ -n "$EXPORT" ] || return 0
  if [ -d "$EXPORT/app/backend/microservices" ]; then
    (cd "$EXPORT/app/backend/microservices" \
      && KAPP_STACK=e2e KAPP_PROJECT=kapp-e2e KAPP_LOCAL_SIGN_IN=false KAPP_NOTIFICATION_SERVICE_URL=http://notification-service:8086 KAPP_FAKE_SINU_SECOND_STUDENT=estudiante2@kforge.dev docker compose $E2E_PROFILES down -v --remove-orphans > /dev/null 2>&1)
  fi
  rm -rf "$EXPORT"
  EXPORT=''
}

# The end-to-end journeys run in the copy: they write a throwaway .env, and the real one holds the team's secrets.
run_e2e() {
  export_head || return 1
  trap 'e2e_cleanup' EXIT
  trap 'e2e_cleanup; exit 130' INT TERM
  # KAPP_LOCAL_SIGN_IN=false is what a server runs, as ci.yml sets it (with the notice address and the second test student): the password routes answer 404.
  inside() { (cd "$EXPORT" && KAPP_STACK=e2e KAPP_PROJECT=kapp-e2e KAPP_LOCAL_SIGN_IN=false KAPP_NOTIFICATION_SERVICE_URL=http://notification-service:8086 KAPP_FAKE_SINU_SECOND_STUDENT=estudiante2@kforge.dev "$@"); }
  rc=0
  inside bash -c 'bash scripts/generate-dev-secrets.sh --local-db e2e > app/backend/microservices/.env 2> /dev/null \
    && bash scripts/generate-jwt-keys.sh > /dev/null' || rc=1
  if [ "$rc" -eq 0 ]; then
    for s in api-gateway auth-service user-service semaphore-service schedule-service map-service notification-service lost-and-found-service report-service; do
      inside docker build -q -f "app/backend/microservices/$s/Dockerfile" -t "kapp/$s:e2e" app/backend/microservices > /dev/null || { rc=1; break; }
    done
  fi
  if [ "$rc" -eq 0 ]; then
    inside bash -c "cd app/backend/microservices && docker compose $E2E_PROFILES up -d --no-build --wait --wait-timeout 300" \
      && inside app/backend/microservices/mvnw -B -ntp -f app/backend/e2e/pom.xml verify || rc=1
    inside app/backend/e2e/collect-logs.sh "$EXPORT/e2e-logs" || rc=1
  fi
  e2e_cleanup
  trap - EXIT INT TERM
  return "$rc"
}

# The pensum seed is regenerated in the copy and compared with what is committed; this checkout is not touched.
run_pensums() {
  cache=${KAPP_VERIFY_CACHE:-$HOME/.cache/kapp-verify}
  py=${KAPP_VERIFY_PYTHON:-}
  if [ -z "$py" ]; then
    if [ ! -x "$cache/venv/bin/python" ]; then
      mkdir -p "$cache" && python3 -m venv "$cache/venv" && "$cache/venv/bin/pip" install -q pyyaml \
        || { echo "verify: could not make the PyYAML environment in $cache" >&2; return 1; }
    fi
    py=$cache/venv/bin/python
  fi
  export_head || return 1
  seed=app/backend/microservices/semaphore-service/src/main/resources/db/seed/pensums
  rc=0
  (cd "$EXPORT" && "$py" docs/pensums/tools/build_seed.py > /dev/null) || rc=1
  if [ "$rc" -eq 0 ] && ! diff -r "$seed" "$EXPORT/$seed" > /dev/null; then
    echo "verify: the pensum seed is out of date. Run docs/pensums/tools/build_seed.py and commit the result." >&2
    rc=1
  fi
  rm -rf "$EXPORT"; EXPORT=''
  return "$rc"
}

run_job() {
  if [ -n "${KAPP_VERIFY_RUNNER:-}" ]; then "$KAPP_VERIFY_RUNNER" "$1"; return; fi   # the tests' seam
  case $1 in
    openapi) npx --package=@redocly/cli@latest redocly lint docs/api/*.yaml ;;
    pensums) run_pensums ;;
    portal) (cd app/frontend/web-admin && pnpm install --frozen-lockfile && pnpm test && pnpm build) ;;
    backend) need_docker && (cd app/backend/microservices && ./mvnw -B -ntp verify) ;;
    e2e) need_docker && run_e2e ;;
    android) (cd app/frontend/mobile/kotlin && ./gradlew :app:testDebugUnitTest :app:assembleDebug :app:lintDebug :app:assembleDemo :app:lintDemo) ;;
    ios)
      results=$(mktemp -d) || return 1
      rc=0
      for scheme in KApp 'KApp Demo'; do
        (cd app/frontend/mobile/swift && lockf /tmp/kapp-simulator.lock xcodebuild test -project KApp.xcodeproj \
          -scheme "$scheme" -destination 'platform=iOS Simulator,name=iPhone 17' \
          -resultBundlePath "$results/$(printf '%s' "$scheme" | tr -d ' ').xcresult" CODE_SIGNING_ALLOWED=NO) || { rc=1; break; }
      done
      rm -rf "$results"; return "$rc" ;;
  esac
}

branch=$(git symbolic-ref --short -q HEAD || true)
head=$(git rev-parse HEAD)
pr_base=''
if command -v gh > /dev/null && [ -n "$branch" ]; then
  pr_base=$(gh pr view "$branch" --json baseRefName --jq .baseRefName 2> /dev/null || true)
fi
base=${BASE:-origin/${pr_base:-develop}}
# The tip of the base as it is now: a stale origin/develop would hide that the branch fell behind.
fetch_base() { case $base in origin/*) git fetch -q origin "${base#origin/}" 2> /dev/null ;; esac; }
fetch_base
base_in_head() { git merge-base --is-ancestor "$base" HEAD; }

FILES=$(git diff --name-only "$(git merge-base "$base" HEAD)" HEAD) || { echo "verify: cannot compare with $base" >&2; exit 2; }
jobs=$(plan)
[ -n "$ONLY" ] && jobs=$(printf '%s\n' $jobs | grep -xE "$(printf '%s' "$ONLY" | tr ',' '|')" | tr '\n' ' ')

echo "verify: ${branch:-detached} at ${head:0:7} against $base; jobs: ${jobs:-none}"
$DRY && exit 0

clean_tree() { [ -z "$(git status --porcelain)" ]; }
clean_before=true; clean_tree || clean_before=false

failed='' notrun=''
for job in $jobs; do
  echo "== $job"
  started=$SECONDS
  run_job "$job"; rc=$?
  if [ "$rc" -eq 0 ]; then echo "== $job: passed in $((SECONDS - started)) s"
  elif [ "$rc" -eq "$NOT_RUN" ]; then echo "== $job: DID NOT RUN"; notrun="$notrun $job"
  else echo "== $job: FAILED after $((SECONDS - started)) s"; failed="$failed $job"; fi
done

# Whether a status may be published at all, and if not, why.
why=''
$PUBLISH || why="--no-status or --only"
$clean_before || why="the working tree had uncommitted changes before the jobs"
clean_tree || why="the working tree has uncommitted changes after the jobs"
[ "$(git rev-parse HEAD)" = "$head" ] || why="HEAD moved while the jobs ran (it was ${head:0:7}): run again"
[ -n "$branch" ] || why="HEAD is detached"
case $branch in main | develop) why="$branch is not a working branch" ;; esac
if [ -z "$why" ]; then
  fetch_base
  base_in_head || why="$base has commits this branch does not: merge it first, then run again"
fi
if [ -z "$why" ]; then
  remote=$(git ls-remote origin "refs/heads/$branch" 2> /dev/null | cut -f1)
  [ "$remote" = "$head" ] || why="HEAD is not what origin/$branch points to: push first"
fi

if [ -n "$failed" ]; then
  echo "verify: failed:$failed." >&2
  if [ -z "$why" ]; then
    repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner) || exit 1
    gh api "repos/$repo/statuses/$head" -f state=failure -f context="$CONTEXT" -f description="Failed on $(date '+%F %R'):$failed" > /dev/null \
      && echo "verify: published $CONTEXT as failure on ${head:0:7}." >&2
  else
    echo "verify: no status published: $why." >&2
  fi
  exit 1
fi

if [ -n "$notrun" ]; then
  echo "verify: did not run:$notrun (Docker does not answer). Nothing says whether they pass, so no status is published." >&2
  exit 4
fi
if [ -n "$why" ]; then echo "verify: passed, but no status published: $why." >&2; exit 3; fi

repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner) || { echo "verify: gh cannot name the repository" >&2; exit 3; }
desc="Ran on $(date '+%F %R'): ${jobs:-nothing to run}"
gh api "repos/$repo/statuses/$head" -f state=success -f context="$CONTEXT" -f description="$desc" > /dev/null \
  || { echo "verify: could not publish the status" >&2; exit 3; }
echo "verify: published $CONTEXT on ${head:0:7}."
