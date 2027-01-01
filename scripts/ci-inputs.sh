#!/usr/bin/env bash
# Lets the merge queue and a push to develop skip a CI job whose inputs already passed it, on the pull request or on an earlier push.
# ci.yml (job `changes`) is the caller; every job that passes leaves an artifact named passed-<job>-<key>.
#
#   scripts/ci-inputs.sh key <regex>          a hash of the files in HEAD whose path matches; nothing if none does
#   scripts/ci-inputs.sh passed <job> <key>   exit 0 when <job> passed with exactly that key; needs GH_TOKEN and REPO
#
# The key covers the contents of the files, not the commit, so a squash merge keeps it when develop did not move
# under the pull request in the paths the job reads, and changes it when it did: then the job runs again.
# That is only as good as the regex, which must name every file the job reads.
#
# An artifact from a fork's run never counts. Any doubt, an unreadable answer included, means the job runs.
set -euo pipefail

case ${1:-} in
  key)
    files=$(git -c core.quotePath=false ls-tree -r --full-tree HEAD | RE="$2" awk -F'\t' '$2 ~ ENVIRON["RE"]')
    [ -n "$files" ] || exit 0
    printf '%s\n' "$files" | git hash-object --stdin
    ;;
  passed)
    [ -n "${3:-}" ] || exit 1
    count=$(gh api "repos/$REPO/actions/artifacts?name=passed-$2-$3&per_page=100" --jq \
      '[.artifacts[] | select((.expired | not) and .workflow_run.head_repository_id == .workflow_run.repository_id)] | length') || exit 1
    [ "$count" -gt 0 ]
    ;;
  *)
    echo "usage: ci-inputs.sh key <regex> | passed <job> <key>" >&2
    exit 2
    ;;
esac
