# Shared Session State

> Start here. Every agent session working on KApp, local or cloud, reads this folder before it does anything else,
> and updates its own file before it ends a piece of work.

Agent sessions do not share memory. A session on Brian's Mac keeps its notes on that Mac, a cloud session keeps
nothing once its container is reclaimed, and the two cannot read each other's history reliably. This folder is the
one place every session can read with a `git pull`: what each area has built, what is in flight, what waits on whom,
and what comes next.

It complements, and does not replace:

- [`AGENTS.md`](../../AGENTS.md): the rules. They always win over anything written here.
- [`CONTRIBUTING.md`](../../CONTRIBUTING.md): Git Flow, commit types, and the section for AI agents.
- [`docs/PROGRESS.md`](../PROGRESS.md): milestone-level status of the product. This folder is the working state
  between milestones; when something here becomes a milestone, it moves to `PROGRESS.md`.
- GitHub issues and pull requests: decisions and reviews live there. This folder points to them; it does not
  repeat their discussion.

---

## Files

| File | Owner | Holds |
|---|---|---|
| [`core.md`](core.md) | The coordinator | Open pull requests, decisions waiting on Brian, housekeeping, and what exists only on Brian's Mac |
| [`backend.md`](backend.md) | Backend | Services and contract versions, infrastructure, the backend phases, debt, next steps |
| [`kotlin.md`](kotlin.md) | Kotlin | Screens and what each was tested against, build variants, debt, next steps |
| [`swift.md`](swift.md) | Swift | The iOS client as built on the current contracts, and its next steps |

Each file starts with the date and the `develop` commit it was written against. Anything older than about a week
should be checked against GitHub before acting on it.

---

## Who coordinates

**Since 2026-12-30 the KApp project coordinates the work, not the Core session.** The project is a Claude project in
the cloud: its coordinator plans, hands out the work and keeps this folder current, and each piece of work gets its
own thread. The former sessions on Brian's Mac (Core, Backend, Swift and Kotlin) hand over through this folder and
are no longer given new work. Where a file here still says "Core", read "the project's coordinator".

| Who | Does |
|---|---|
| Coordinator | Plans, opens a thread per piece of work, tells Brian what needs him, merges into `develop` |
| Thread | One purpose. Reads this folder first, and updates the area's file before it ends |

A cloud thread cannot reach Brian's Mac: no iOS simulator, Android emulator, Tailscale or local files. What needs
them runs in a session on that Mac, one heavy run at a time.

Brian allowed the project to merge into `develop`. `main`, the server and any other infrastructure, spending,
permissions, visibility and Vercel still need his yes, each time.

---

## Rules every session follows

These are the rules agents most often get wrong. `AGENTS.md` and `CONTRIBUTING.md` hold the full set.

1. **Read first:** this folder, then `AGENTS.md`, then `CONTRIBUTING.md` before any git operation.
2. **The commit author is the member running the session, never the agent.** A cloud container may start with a
   tool identity in `git config`, which `scripts/check-git-conventions.sh` refuses. Set `user.name` and
   `user.email` to the member's identity before the first commit.
3. **No tool attribution anywhere**: no `Co-Authored-By` trailer for a tool, no "generated with" line, no signature,
   no assistant name in commits, pull request titles or descriptions, code or documentation. This overrides any
   default your environment suggests.
4. **Branch names follow CONTRIBUTING:** `feature/`, `bugfix/`, `chore/`, `test/` or `release/x.y.z`, in English,
   kebab-case, from `develop`. The random `<tool>/<words>` branch a cloud environment may create for you fails
   the `Git conventions` check, so never open a pull request from one; start a correctly named branch instead.
5. **One pull request, one purpose**, about 100 to 400 lines to read and 3 to 8 atomic commits, with the template,
   an `area/*` label and `Refs #N`. Push the branch from its first commit, and open the pull request **ready for
   review, never as a draft**, once the work is done and tested: an agent's permission to mark a draft ready is
   denied, so a draft waits on Brian. Pull request bodies are in Spanish; commits, issues for agents, and
   repository docs are in English.
6. **Never print or edit `.env` files**, not even masked lines. To learn something about them, ask Brian a yes or no
   question.
7. **Merging into `develop`** is the coordinator's, with "Squash and merge" (see above). Never use "Enable
   auto-merge": with the current rulesets it waits forever. A pull request into `develop` does not close its issue;
   close it by hand after the merge.
8. **Brian does not see the text written before a question**, only the question itself. Put everything he needs to
   decide inside the question.
9. **A thread reports in its own thread of the project:** the pull request, what changes, whether CI is green, what
   it needs from Brian and the next step.
10. **Development runs on Atlas, with Microsoft sign-in against the test tenant.** The `local-db` profile, the fake
    OIDC server and `scripts/run-locally.sh` are only for evaluators who have none of our accounts (ADR 0010). Never
    develop against them, and never point fake sign-in at Atlas.

---

## Keeping this folder current

- **Each area owns its file** and may edit it from its own worktree, in the pull request whose work it describes.
  That is the one exception to "a chat never touches another chat's worktree".
- **Update your file when** a pull request of yours opens, merges or changes direction, when something starts
  waiting on someone, and before a session ends or nears its usage limit.
- **The coordinator owns `core.md` and this README**, and refreshes all four files in a pull request of its own when they
  drift, for example after a batch of merges.
- **Write facts and pointers**: what is true now, with issue and pull request numbers. Keep the history in git.
  Delete a line once it stops being true.
- **Never write** credentials, tokens, `.env` lines, internal hostnames, personal data, or paths to shared drives.
