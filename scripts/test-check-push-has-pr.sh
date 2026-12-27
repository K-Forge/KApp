#!/usr/bin/env bash
# Tests scripts/check-push-has-pr.sh with a stub for `gh`, so nothing talks to GitHub.
#   scripts/test-check-push-has-pr.sh
set -u
repo=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted '$3', got '$2'"; fails=$((fails + 1)); fi; }

mkdir "$work/bin"
cat > "$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
# One answer per call, taken from the front of $ANSWERS ("fail" makes the call fail); the last one repeats.
answer=$(head -1 "$ANSWERS"); [ "$(wc -l < "$ANSWERS")" -gt 1 ] && sed -i.bak 1d "$ANSWERS"
[ "$answer" = fail ] && exit 1
echo "$answer"
STUB
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH" ANSWERS="$work/answers" REPO=owner/name SHA=0123456789abcdef TRIES=3 PAUSE=0 BRANCH=develop ACTOR=someone

run() { printf '%s\n' "$@" > "$ANSWERS"; bash "$repo/scripts/check-push-has-pr.sh" > "$work/out" 2>&1; echo $?; }
check "one pull request: passes"                "$(run 1)" "0"
check "two pull requests: passes"               "$(run 2)" "0"
check "none, asked three times: red"            "$(run 0)" "1"
check "  the message names the branch and who"  "$(grep -c 'reached develop with no pull request, pushed by someone' "$work/out")" "1"
check "none at first, then one (lag): passes"   "$(run 0 0 1)" "0"
check "GitHub cannot be asked: red, not a pass" "$(run fail)" "2"
check "an error, then an answer: passes"        "$(run fail 1)" "0"
check "an error, then none: red as no pull request" "$(run fail 0)" "1"

if [ "$fails" -eq 0 ]; then echo "All checks passed."; else echo "$fails failed."; exit 1; fi
