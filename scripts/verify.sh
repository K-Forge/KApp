#!/usr/bin/env bash
#
# Runs on this computer the checks .github/workflows/ci.yml runs on GitHub, for the paths the branch touches, and
# when every one passed publishes the commit status `local/verify` on the branch's head commit.
#
#   scripts/verify.sh             # what the branch changed against its base, then the status
#   scripts/verify.sh --dry-run   # only say what it would run
#   scripts/verify.sh --all       # every job, as a push to develop does
#   scripts/verify.sh --only backend,portal   # some jobs; never publishes
#   scripts/verify.sh --no-status # run, publish nothing
#   scripts/verify.sh --base REF  # compare with REF (default: the pull request's base, or origin/develop)
#
# The status is published only when ALL of this holds, and the script says which part failed when one does not:
#   - every job the changed paths call for ran and passed (none skipped by a flag);
#   - the working tree was clean before the jobs and is still clean after them;
#   - HEAD is the commit the remote branch points to, so the status lands on what a reviewer sees on GitHub.
#
# What the status is NOT: proof. It is the word of whoever ran this script with a token that may write statuses.
# Nothing on GitHub checks that the jobs ran. It tells Core "the person who pushed this ran the same checks", and
# a reviewer who doubts it runs the script again.
#
# Never opens a window and never starts Docker Desktop: if Docker does not answer, the jobs that need it fail
# and say so. iOS goes through lockf /tmp/kapp-simulator.lock, so two checkouts never boot the simulator at once.
#
# Keep the path table in `plan` and the commands in `run_job` in step with ci.yml (job `changes` and each job).
set -uo pipefail

CONTEXT=local/verify
DRY=false ALL=false PUBLISH=true BASE='' ONLY='' PLAN_STDIN=false

while [ $# -gt 0 ]; do
  case $1 in
    --dry-run) DRY=true ;;
    --all) ALL=true ;;
    --no-status) PUBLISH=false ;;
    --only) shift; ONLY=${1:-}; PUBLISH=false ;;
    --base) shift; BASE=${1:-} ;;
    --plan) PLAN_STDIN=true ;;          # reads changed paths on stdin and prints the jobs (the tests use it)
    -h | --help) sed -n 2,26p "$0"; exit 0 ;;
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
  touched 'app/frontend/mobile/kotlin/' && out="$out android"
  touched 'app/frontend/mobile/swift/|app/frontend/mobile/kotlin/app/src/demo/assets/|docs/api/(auth|user|schedule|map|semaphore)\.openapi\.yaml' && out="$out ios"
  echo $out
}

if $PLAN_STDIN; then FILES=$(cat); plan; exit 0; fi

cd "$(git rev-parse --show-toplevel)" || exit 2

docker_answers() {
  docker info >/dev/null 2>&1 &
  pid=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
  if kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null; return 1; fi
  wait "$pid"
}
need_docker() {
  docker_answers && return 0
  echo "verify: Docker does not answer. This script never starts Docker Desktop; start or unpause it yourself." >&2
  return 1
}

# The end-to-end journeys run in a copy of HEAD exported to a temporary directory, never in this checkout: they
# write a throwaway .env, and the real one holds the team's secrets.
run_e2e() {
  tmp=$(mktemp -d) || return 1
  git archive HEAD | tar -x -C "$tmp" || { rm -rf "$tmp"; return 1; }
  rc=0
  (
    cd "$tmp" || exit 1
    export KAPP_STACK=e2e KAPP_PROJECT=kapp-e2e
    bash scripts/generate-dev-secrets.sh --local-db e2e > app/backend/microservices/.env 2> /dev/null || exit 1
    bash scripts/generate-jwt-keys.sh > /dev/null || exit 1
    for s in api-gateway auth-service user-service semaphore-service schedule-service map-service; do
      docker build -q -f "app/backend/microservices/$s/Dockerfile" -t "kapp/$s:e2e" app/backend/microservices > /dev/null || exit 1
    done
    profiles='--profile local-db --profile academic --profile map'
    code=0
    (cd app/backend/microservices && docker compose $profiles up -d --no-build --wait --wait-timeout 300) \
      && app/backend/microservices/mvnw -B -ntp -f app/backend/e2e/pom.xml verify || code=1
    app/backend/e2e/collect-logs.sh "$tmp/e2e-logs" || code=1
    (cd app/backend/microservices && docker compose $profiles down -v --remove-orphans > /dev/null 2>&1)
    exit "$code"
  ) || rc=1
  rm -rf "$tmp"
  return "$rc"
}

run_job() {
  if [ -n "${KAPP_VERIFY_RUNNER:-}" ]; then "$KAPP_VERIFY_RUNNER" "$1"; return; fi   # the tests' seam
  case $1 in
    openapi) npx --package=@redocly/cli@latest redocly lint docs/api/*.yaml ;;
    pensums)
      python3 -c 'import yaml' 2> /dev/null || { echo "verify: needs PyYAML (python3 -m pip install pyyaml)" >&2; return 1; }
      seed=app/backend/microservices/semaphore-service/src/main/resources/db/seed/pensums
      python3 docs/pensums/tools/build_seed.py \
        && { git diff --quiet -- "$seed" || { git checkout -q -- "$seed"; echo "verify: the pensum seed is out of date" >&2; return 1; }; } ;;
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
FILES=$(git diff --name-only "$(git merge-base "$base" HEAD)" HEAD) || { echo "verify: cannot compare with $base" >&2; exit 2; }
jobs=$(plan)
[ -n "$ONLY" ] && jobs=$(printf '%s\n' $jobs | grep -xE "$(printf '%s' "$ONLY" | tr ',' '|')" | tr '\n' ' ')

echo "verify: ${branch:-detached} at ${head:0:7} against $base; jobs: ${jobs:-none}"
$DRY && exit 0

clean_tree() { [ -z "$(git status --porcelain)" ]; }
clean_before=true; clean_tree || clean_before=false

failed=''
for job in $jobs; do
  echo "== $job"
  started=$SECONDS
  if run_job "$job"; then echo "== $job: passed in $((SECONDS - started)) s"; else echo "== $job: FAILED"; failed="$failed $job"; fi
done

if [ -n "$failed" ]; then echo "verify: failed:$failed. No status published." >&2; exit 1; fi

# Everything passed. Say why a status is still not published, or publish it.
why=''
$PUBLISH || why="--no-status or --only"
$clean_before || why="the working tree had uncommitted changes before the jobs"
clean_tree || why="the working tree has uncommitted changes after the jobs"
[ -n "$branch" ] || why="HEAD is detached"
case $branch in main | develop) why="$branch is not a working branch" ;; esac
if [ -z "$why" ]; then
  remote=$(git ls-remote origin "refs/heads/$branch" 2> /dev/null | cut -f1)
  [ "$remote" = "$head" ] || why="HEAD is not what origin/$branch points to: push first"
fi
if [ -n "$why" ]; then echo "verify: passed, but no status published: $why." >&2; exit 3; fi

repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner) || { echo "verify: gh cannot name the repository" >&2; exit 3; }
desc="Ran on $(date '+%F %R'): ${jobs:-nothing to run}"
gh api "repos/$repo/statuses/$head" -f state=success -f context="$CONTEXT" -f description="$desc" > /dev/null \
  || { echo "verify: could not publish the status" >&2; exit 3; }
echo "verify: published $CONTEXT on ${head:0:7}."
