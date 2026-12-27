"""Refuses a Bash command that pushes to main or develop. Reads the PreToolUse JSON on stdin.

Exit 0 lets the command run; exit 1 refuses it (the wrapper turns that into exit 2). It reads the command the way
the shell would (shlex, one simple command at a time), so `git -C . push`, `git -c k=v push`, an env prefix,
`+develop`, `HEAD:develop`, `refs/heads/develop`, `:develop`, `--delete develop`, `--all` and `--mirror` are all
caught. Pushing a working branch is untouched, and so is `gh pr merge`, which merges on GitHub rather than pushing.

Known false positive: a heredoc read by an interpreter or a shell (`python3 <<'E'`, `bash <<'E'`) is read as
commands, so a script whose text spells out a push to main or develop is refused. Write that file with the
Edit or Write tool instead of a heredoc.
"""
import json
import re
import shlex
import subprocess
import sys

PROTECTED = {"main", "develop"}
SEPARATORS = {";", "&&", "||", "|", "&", "\n", "(", ")"}
# Options that take their value as the next word, before the git subcommand or after `push`.
GIT_OPTIONS_WITH_VALUE = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path"}
# --force-with-lease and --signed take their value only with `=`, so they never swallow the next word.
PUSH_OPTIONS_WITH_VALUE = {"--repo", "--receive-pack", "--exec", "-o", "--push-option"}
# A shell or `eval` runs the string it is given, so the strings are checked too.
SHELLS = {"bash", "sh", "zsh", "dash", "ksh", "eval"}


def refuse(why):
    print(f"Refused: {why}. main and develop only change through a pull request; push a working branch instead.",
          file=sys.stderr)
    sys.exit(1)


def target_branch(refspec):
    """The remote branch a refspec updates: 'a:b' -> b, '+develop' -> develop, 'refs/heads/x' -> x."""
    dst = refspec.split(":", 1)[-1] if ":" in refspec else refspec
    dst = dst.lstrip("+")
    return dst.removeprefix("refs/heads/")


def current_branch(cwd):
    try:
        out = subprocess.run(["git", "-C", cwd or ".", "symbolic-ref", "--short", "-q", "HEAD"],
                             capture_output=True, text=True, timeout=5)
        return out.stdout.strip()
    except Exception:
        return ""


def check_push(args, cwd):
    """args are the words after `push`."""
    positional, delete = [], False
    skip = False
    for word in args:
        if skip:
            skip = False
            continue
        if word in ("--all", "--mirror", "--branches"):
            refuse(f"`git push {word}` would also update main or develop")
        if word in ("-d", "--delete"):
            delete = True
        elif word in PUSH_OPTIONS_WITH_VALUE:
            skip = True
        elif word.startswith("-"):
            continue
        else:
            positional.append(word)
    # positional is [remote, refspec...]; with no refspec git pushes the current branch (push.default).
    refspecs = positional[1:]
    if not refspecs and current_branch(cwd) in PROTECTED:
        refuse("a bare `git push` from main or develop")
    for spec in refspecs:
        branch = target_branch(spec)
        if branch in ("HEAD", "@"):
            branch = current_branch(cwd)
        if branch in PROTECTED:
            refuse(f"`{spec}` updates {branch}" + (" (delete)" if delete else ""))
        if "*" in spec:
            refuse(f"the pattern `{spec}` could match main or develop")


HEREDOC = re.compile(r"<<-?\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\1")
RUNS_ITS_BODY = re.compile(r"\b(bash|sh|zsh|eval|source|python3?|ruby|node|perl)\b")


def without_heredoc_bodies(command):
    """A heredoc body is text for another program (a PR description, a commit message), not commands, unless
    that program is a shell or an interpreter. Dropping the body keeps a message that mentions `git push` from
    tripping the hook, and an apostrophe in it from breaking the parser."""
    out, end = [], None
    for line in command.split("\n"):
        if end is not None:
            if line.strip() == end:
                end = None
            continue
        out.append(line)
        m = HEREDOC.search(line)
        if m and not RUNS_ITS_BODY.search(line):
            end = m.group(2)
    return "\n".join(out)


def check_command(command, cwd):
    # A newline ends a command like `;` does; shlex would treat it as plain whitespace.
    command = without_heredoc_bodies(command).replace("\n", " ; ").replace("`", " ; ")
    try:
        lexer = shlex.shlex(command, posix=True, punctuation_chars=True)
        lexer.whitespace_split = True
        words = list(lexer)
    except ValueError:
        # Unbalanced quotes: a command that is not a push is none of our business, but a push never goes unread.
        if re.search(r"\bgit\b[^\n;&|]*\bpush\b", command):
            refuse("the command could not be read, and it contains a push")
        return
    simple, current = [], []
    for w in words:
        if w in SEPARATORS or w.endswith(";"):
            if w not in SEPARATORS and w[:-1]:
                current.append(w[:-1])
            simple.append(current)
            current = []
        else:
            current.append(w)
    simple.append(current)
    for cmd in simple:
        for k, w in enumerate(cmd):
            if w in SHELLS:
                # bash -c "...", eval "...": look inside every string given to it.
                for arg in cmd[k + 1:]:
                    if " " in arg:
                        check_command(arg, cwd)
            # `git` can be anywhere in a simple command: after then, do, {, env, command, time, sudo...
            if w == "git" or w.endswith("/git"):
                check_git(cmd[k + 1:], cwd)


def check_git(args, cwd):
    """args are the words after `git`: skip git's own options, then look at the subcommand."""
    i, skip = 0, False
    while i < len(args):
        w = args[i]
        if skip:
            skip = False
        elif w in GIT_OPTIONS_WITH_VALUE:
            skip = True
        elif w.startswith("-"):
            pass
        else:
            break
        i += 1
    if i < len(args) and args[i] == "push":
        check_push(args[i + 1:], cwd)


def main():
    data = json.load(sys.stdin)
    if data.get("tool_name") not in (None, "Bash"):
        return
    check_command(data.get("tool_input", {}).get("command", ""), data.get("cwd", ""))


if __name__ == "__main__":
    main()
