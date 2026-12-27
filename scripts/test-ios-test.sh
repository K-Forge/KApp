#!/usr/bin/env bash
# Checks when scripts/ios-test.sh repeats a run, with a stand-in xcodebuild and xcrun. No Mac needed.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "${tmp:?}"' EXIT
failures=0

cat > "$tmp/xcrun" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  *"list devices"*) echo '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-27-0":[{"name":"iPhone 17","udid":"OLD"}],"com.apple.CoreSimulator.SimRuntime.iOS-27-3":[{"name":"iPhone 17","udid":"NEW"}]}}' ;;
esac
STUB

# Each test run takes the next line of $SCRIPT: pass, died, red or died-late.
cat > "$tmp/xcodebuild" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$CALLS"
[ "$1" = test-without-building ] || exit 0
n=$(($(cat "$COUNT") + 1)); echo "$n" > "$COUNT"
case "$(sed -n "${n}p" "$SCRIPT")" in
  died) echo "Runner (1) encountered an error (The test runner crashed while preparing to run tests: handleStalledWait)"; exit 65 ;;
  died-late) echo "Test Case '-[A.B testC]' started."; echo "The test runner crashed while preparing to run tests"; exit 65 ;;
  red) echo "Test Case '-[A.B testC]' failed (1 seconds)."; exit 65 ;;
  *) echo "Test Case '-[A.B testC]' passed (1 seconds)." ;;
esac
STUB
chmod +x "$tmp/xcrun" "$tmp/xcodebuild"

check() { # <name> <expected exit> <expected test runs> <outcome per run...>
  local name=$1 want=$2 runs=$3 got
  shift 3
  printf '%s\n' "$@" > "$tmp/script"
  echo 0 > "$tmp/count"
  : > "$tmp/calls"
  PATH="$tmp:$PATH" SCRIPT="$tmp/script" COUNT="$tmp/count" CALLS="$tmp/calls" \
    bash "$here/ios-test.sh" "$tmp/results" > "$tmp/out" 2>&1
  got=$?
  if [ "$got" = "$want" ] && [ "$(cat "$tmp/count")" = "$runs" ]; then
    echo "ok   $name"
  else
    echo "FAIL $name: exit $got (want $want), $(cat "$tmp/count") test runs (want $runs)"
    failures=$((failures + 1))
  fi
}

check "all green: three test runs"                 0 3 pass pass pass
grep -q 'id=NEW' "$tmp/calls" || { echo "FAIL it did not pick the newest runtime"; failures=$((failures + 1)); }
check "the runner died before any test: once more" 0 4 pass pass died pass
check "it died twice: red"                         1 2 died died
check "a test failed: never repeated"              1 1 red
check "it died after a test started: not repeated" 1 1 died-late

[ "$failures" = 0 ] || exit 1
