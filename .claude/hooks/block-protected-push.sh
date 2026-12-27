#!/usr/bin/env bash
# PreToolUse hook for Bash (see .claude/settings.json). Claude Code sends the tool call as JSON on stdin; exit 2
# refuses the call and shows stderr to the agent. It fails closed: if the check cannot run, a push is refused.
# Commands that do not mention "push" are let through without starting Python.
input=$(cat)
case $input in *push*) ;; *) exit 0 ;; esac
printf '%s' "$input" | python3 -I "$(dirname "$0")/block-protected-push.py"
[ $? -eq 0 ] || exit 2
