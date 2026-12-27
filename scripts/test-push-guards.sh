#!/usr/bin/env bash
# Tests the two brakes against pushing to main or develop: .githooks/pre-push and the Claude Code hook in
# .claude/hooks/. Everything happens in a throwaway directory with a local bare repository as the remote; it never
# talks to GitHub. Run it after changing either brake: scripts/test-push-guards.sh
set -u
repo=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fails=0

git init -q --bare "$work/remote.git"
git init -q -b develop "$work/clone"
cd "$work/clone"
git config user.name test && git config user.email test@example.com
git commit -q --allow-empty -m "chore: seed"
git branch main
git remote add origin "$work/remote.git"
git push -q origin main develop          # seeded before the hook is on
# Only pre-push is installed here: the other hooks in .githooks/ look for scripts that this clone does not have.
mkdir "$work/hooks" && cp "$repo/.githooks/pre-push" "$work/hooks/"
git config core.hooksPath "$work/hooks"
# Both protected branches are ahead of the remote, so every push below has something to send: git does not call
# pre-push for a ref that is already up to date.
git switch -q main && git commit -q --allow-empty -m "chore: ahead on main"
git switch -q develop && git commit -q --allow-empty -m "chore: ahead on develop"
git switch -q -c chore/work

# expect <allowed|refused> <description> <command...>
expect() {
  want=$1; what=$2; shift 2
  if "$@" >/dev/null 2>&1; then got=allowed; else got=refused; fi
  if [ "$got" = "$want" ]; then echo "ok    $what"; else echo "FAIL  $what: wanted $want, got $got"; fails=$((fails + 1)); fi
}

echo "-- pre-push, against a bare remote"
git commit -q --allow-empty -m "chore: work"
expect allowed "working branch"                git push origin chore/work
expect allowed "working branch, HEAD:name"     git push origin HEAD:refs/heads/chore/other
expect allowed "delete a working branch"       git push origin --delete chore/other
expect refused "develop"                       git push origin develop
expect refused "main"                          git push origin main
expect refused "HEAD:develop"                  git push origin HEAD:develop
expect refused "+develop"                      git push origin +develop
expect refused "refs/heads/develop"            git push origin refs/heads/develop
expect refused "HEAD:refs/heads/main"          git push origin HEAD:refs/heads/main
expect refused "chore/work:develop"            git push origin chore/work:develop
expect refused "delete with :develop"          git push origin :develop
expect refused "delete with --delete"          git push origin --delete develop
expect refused "--all"                         git push --all origin
expect refused "--mirror"                      git push --mirror origin
expect refused "git -C"                        git -C "$work/clone" push origin develop
expect refused "git -c"                        git -c push.default=current push origin develop
expect allowed "--no-verify (known gap)"       git push --no-verify origin develop
git switch -q develop
expect refused "bare push standing on develop" git push
git switch -q chore/work

echo "-- Claude Code hook"
claude_hook() { printf '{"tool_name":"Bash","cwd":"%s","tool_input":{"command":%s}}' "$work/clone" "$(python3 -I -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$1")" | "$repo/.claude/hooks/block-protected-push.sh"; }
for c in "git push origin develop" "git push origin +develop" "git push origin HEAD:develop" "git push origin refs/heads/main" \
         "git -C . push origin develop" "git -c push.default=current push origin main" "FOO=1 git push origin develop" \
         "git push --all" "git push --mirror" "git push origin :develop" "git push origin --delete main" \
         "cd /tmp && git push origin develop" "echo hi; git push origin main" "git push 'origin' 'develop'" \
         "git push origin refs/heads/*:refs/heads/*" "git push origin HEAD:\"develop"; do
  expect refused "hook: $c" claude_hook "$c"
done
# Wrapped in something else: a lease, a keyword, a prefix command, a subshell, a shell string.
for c in "git push --force-with-lease origin develop" "git push --signed origin develop" \
         "if true; then git push origin develop; fi" "for x in 1; do git push origin develop; done" \
         "{ git push origin develop; }" "env git push origin develop" "command git push origin develop" \
         "time git push origin develop" "sudo git push origin develop" 'echo `git push origin develop`' \
         'echo $(git push origin develop)' 'bash -c "git push origin develop"' "sh -c 'git push origin develop'" \
         "zsh -lc 'git push origin develop'" 'eval "git push origin develop"' \
         $'cat <<\'E\' | bash\ngit push origin develop\nE'; do
  expect refused "hook: ${c//$'\n'/ / }" claude_hook "$c"
done
git switch -q develop
expect refused "hook: bare push on develop"    claude_hook "git push"
expect refused "hook: HEAD on develop"         claude_hook "git push origin HEAD"
git switch -q chore/work
for c in "git push" "git push -u origin chore/work" "git push --force-with-lease origin chore/work" \
         "git push origin HEAD" "git push origin feature/develop-notes" "git push origin chore/maintain-main" \
         "gh pr merge 12 --squash" "git status" "echo push to develop" "git log --oneline develop" \
         "git commit -m x && git push origin chore/work" "git push --force-with-lease origin chore/work" \
         "bash -c 'echo hi'" "git commit -m 'never run git push origin develop'" "if true; then git push origin chore/work; fi" \
         $'cat <<\'E\'\nIt\'s a note: git push origin develop\nE' \
         $'gh pr create --body-file - <<\'E\'\nnever git push origin main\nE\n'; do
  expect allowed "hook: ${c//$'\n'/ / }" claude_hook "$c"
done
# A heredoc body is text, unless a shell reads it; and what follows the heredoc is still checked.
expect refused "hook: push after a heredoc"     claude_hook $'cat <<\'E\'\nnote\nE\ngit push origin develop'
expect refused "hook: push inside a bash heredoc" claude_hook $'bash <<\'E\'\ngit push origin develop\nE'
expect refused "hook: unreadable quotes, a push" claude_hook "git push origin develop 'x"
expect allowed "hook: unreadable quotes, no push" claude_hook "echo it's fine"

if [ "$fails" -eq 0 ]; then echo "All checks passed."; else echo "$fails failed."; exit 1; fi
