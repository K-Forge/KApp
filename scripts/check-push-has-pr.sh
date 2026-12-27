#!/usr/bin/env bash
# Says whether a commit that reached a branch came through a pull request. Run by .github/workflows/direct-push.yml
# on every push to main or develop, with GH_TOKEN, REPO, SHA and BRANCH (and ACTOR, only for the message).
#
# GitHub answers `GET /repos/{repo}/commits/{sha}/pulls` with the pull requests that contain the commit, merged or
# still open, into any branch. Only a pull request that was MERGED INTO THIS BRANCH counts: the head of a pull
# request that is still open is on that list too, so someone pushing it straight to develop would otherwise pass,
# and so would a develop pushed straight to main. A squash, merge-queue or release merge made on GitHub has one; a
# `git push` straight to the branch has none (the first commit of this repository answers an empty list). The
# association can lag a moment behind the merge, so an answer with none that counts is asked again TRIES times,
# PAUSE seconds apart, before it is believed.
#
# Exit 0: it has a pull request. Exit 1: it has none, and the run goes red. Exit 2: GitHub could not be asked, which
# also goes red: a check that cannot look must not look like a pass.
#
# This only tells. It cannot undo the push, and anyone who can push can also change this file in the same push.
set -u
: "${REPO:?}" "${SHA:?}" "${BRANCH:?}"
tries=${TRIES:-4}
pause=${PAUSE:-15}
unreadable=true
for i in $(seq 1 "$tries"); do
  if json=$(gh api "repos/$REPO/commits/$SHA/pulls" 2> /dev/null) \
    && count=$(printf '%s' "$json" | python3 -I -c 'import json, os, sys
prs = json.load(sys.stdin)
print(sum(1 for p in prs if p.get("merged_at") and p["base"]["ref"] == os.environ["BRANCH"]))' 2> /dev/null) \
    && [ -n "$count" ]; then
    unreadable=false
    if [ "$count" -gt 0 ]; then echo "${SHA:0:7} came through $count pull request(s) merged into $BRANCH."; exit 0; fi
  fi
  [ "$i" -lt "$tries" ] && sleep "$pause"
done
if $unreadable; then
  echo "::error::Could not ask GitHub whether ${SHA:0:7} came through a pull request."
  exit 2
fi
echo "::error title=Pushed without a pull request::${SHA:0:7} reached $BRANCH with no merged pull request${ACTOR:+, pushed by $ACTOR}. main and develop only change through a pull request: look at the commit, and revert it through one if it should not be there."
exit 1
