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
# What GitHub answers: the pull requests that brought the commit, merged or not, into any base.
merged_here='{"number":505,"merged_at":"2026-12-26T20:00:00Z","base":{"ref":"develop"}}'
merged_main='{"number":300,"merged_at":"2026-12-20T20:00:00Z","base":{"ref":"main"}}'
open_here='{"number":518,"merged_at":null,"base":{"ref":"develop"}}'

check "merged into this branch: passes"         "$(run "[$merged_here]")" "0"
check "two merged here: passes"                 "$(run "[$merged_here,$merged_here]")" "0"
check "merged here and one still open: passes"  "$(run "[$merged_here,$open_here]")" "0"
check "none, asked three times: red"            "$(run '[]')" "1"
check "  the message names the branch and who"  "$(grep -c 'reached develop with no merged pull request, pushed by someone' "$work/out")" "1"
check "only an open pull request: red"          "$(run "[$open_here]")" "1"
check "merged into another base only: red"      "$(run "[$merged_main]")" "1"
check "merged elsewhere plus one open: red"     "$(run "[$merged_main,$open_here]")" "1"
check "none at first, then merged (lag): passes" "$(run '[]' '[]' "[$merged_here]")" "0"
check "GitHub cannot be asked: red, not a pass" "$(run fail)" "2"
check "an error, then an answer: passes"        "$(run fail "[$merged_here]")" "0"
check "an error, then none: red as no pull request" "$(run fail '[]')" "1"
check "an answer that is not a list: red"       "$(run 'not json')" "2"

if [ "$fails" -eq 0 ]; then echo "All checks passed."; else echo "$fails failed."; exit 1; fi
