#!/usr/bin/env bash
# Builds and tests the iOS client on a simulator, the way CI does it. Usage, from anywhere in the repository:
#
#   scripts/ios-test.sh <results-dir>
#
# The simulator is booted and waited for first, each scheme is built once, tests never run on cloned simulators, and the
# demo's unit tests run apart from the ones that drive its screens. A run is repeated, once, in a single case: the test
# runner died before any test started. A test that ran and failed is never repeated: that would hide real races.
set -euo pipefail

results=${1:?usage: ios-test.sh <results-dir>}
device=${IOS_DEVICE:-iPhone 17}
runner_died='The test runner crashed while preparing to run tests'
mkdir -p "$results"
cd "$(dirname "$0")/../app/frontend/mobile/swift"

# The newest runtime's device of that name, which is what xcodebuild picks for a destination by name.
udid=$(xcrun simctl list devices available -j | DEVICE="$device" python3 -c '
import json, os, re, sys
found = [(tuple(int(n) for n in re.findall(r"\d+", runtime)), d["udid"])
         for runtime, devices in json.load(sys.stdin)["devices"].items() if ".iOS-" in runtime
         for d in devices if d["name"] == os.environ["DEVICE"]]
print(max(found)[1] if found else "")
')
[ -n "$udid" ] || { echo "no available simulator named $device" >&2; exit 1; }

boot() { xcrun simctl bootstatus "$udid" -b; }

xcb() { # <action> <scheme> [more arguments]
  local action=$1 scheme=$2
  shift 2
  xcodebuild "$action" -project KApp.xcodeproj -scheme "$scheme" -destination "platform=iOS Simulator,id=$udid" \
    -derivedDataPath "$results/derived" CODE_SIGNING_ALLOWED=NO "$@"
}

run_tests() { # <name> <scheme> [more arguments]
  local name=$1 scheme=$2 attempt log began=$SECONDS
  shift 2
  for attempt in 1 2; do
    log="$results/$name-$attempt.log"
    if xcb test-without-building "$scheme" -parallel-testing-enabled NO \
      -resultBundlePath "$results/$name-$attempt.xcresult" "$@" 2>&1 | tee "$log"; then
      echo "== $name: $((SECONDS - began)) s"
      return 0
    fi
    if [ "$attempt" = 2 ] || ! grep -qF "$runner_died" "$log" || grep -qE "^(Test Case '|◇ Test )" "$log"; then
      echo "== $name failed after $((SECONDS - began)) s" >&2
      return 1
    fi
    echo "::warning::$name: the test runner died before any test started; restarting the simulator and trying once more"
    xcrun simctl shutdown "$udid" || true
    boot
  done
}

build() { # <scheme>
  local began=$SECONDS
  xcb build-for-testing "$1"
  echo "== build $1: $((SECONDS - began)) s"
}

began=$SECONDS
boot
echo "== boot: $((SECONDS - began)) s"
build KApp
run_tests app KApp
build 'KApp Demo'
run_tests demo-unit 'KApp Demo' -only-testing:KAppDemoTests
# The screens' tests leave a picture of each screen beside the results: how the app looks is seen without a Mac.
mkdir -p "$results/shots"
TEST_RUNNER_DEMO_SHOTS_DIR="$(cd "$results/shots" && pwd)" run_tests demo-screens 'KApp Demo' -only-testing:KAppDemoUITests
