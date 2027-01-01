#!/usr/bin/env bash
# Tests scripts/ci-inputs.sh in a throwaway repository, with a stub for `gh` that answers from a file.
#   scripts/test-ci-inputs.sh        (needs jq)
set -u
repo=$(cd "$(dirname "$0")/.." && pwd)
script=$repo/scripts/ci-inputs.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0
check() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "FAIL  $1: wanted '$3', got '$2'"; fails=$((fails + 1)); fi; }

git init -q -b develop "$work/clone" && cd "$work/clone" || exit 1
git config user.name test && git config user.email test@example.com
mkdir -p app docs && echo one > app/a.txt && echo one > docs/b.md
git add -A && git commit -q -m "chore: seed"
first=$("$script" key '^app/')

echo "-- the key"
echo two > docs/b.md && git commit -q -am "docs: other paths"
check "another path keeps it"      "$("$script" key '^app/')" "$first"
git commit -q --amend -m "docs: another message"
check "another commit keeps it"    "$("$script" key '^app/')" "$first"
echo two > app/a.txt && git commit -q -am "chore: change"
second=$("$script" key '^app/')
check "a changed file changes it"  "$([ "$second" != "$first" ] && echo yes)" "yes"
echo one > app/a.txt && git commit -q -am "chore: revert"
check "the old content, the old key" "$("$script" key '^app/')" "$first"
echo x > app/señal.txt && git add -A && git commit -q -m "chore: accent"
check "a non-ASCII name counts"    "$([ "$("$script" key '^app/')" != "$first" ] && echo yes)" "yes"
check "no file, no key"            "$("$script" key '^nothing/')" ""

echo "-- whether it passed"
mkdir "$work/bin"
cat > "$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
[ -f "$ANSWER" ] || exit 1
jq -r "$4" "$ANSWER"
STUB
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH" REPO=owner/name ANSWER="$work/answer.json"
passed() { "$script" passed backend "${1-abc}" > /dev/null 2>&1; echo $?; }
answer() { printf '{"artifacts":[{"expired":%s,"workflow_run":{"repository_id":1,"head_repository_id":%s}}]}' "$1" "$2" > "$ANSWER"; }

answer false 1; check "a run of this repository"  "$(passed)" "0"
answer false 2; check "a fork's run"              "$(passed)" "1"
answer true 1;  check "an expired one"            "$(passed)" "1"
answer false 1; check "no key"                    "$(passed '')" "1"
echo '{"artifacts":[]}' > "$ANSWER"; check "never passed" "$(passed)" "1"
rm "$ANSWER";   check "GitHub does not answer"    "$(passed)" "1"

if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
