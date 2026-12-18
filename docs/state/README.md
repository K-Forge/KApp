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
| [`core.md`](core.md) | Core | The sessions and their roles, open pull requests, decisions waiting on Brian, housekeeping, and what exists only on Brian's Mac |
| [`backend.md`](backend.md) | Backend | Services and contract versions, infrastructure, the backend phases, debt, next steps |
| [`kotlin.md`](kotlin.md) | Kotlin | Screens and what each was tested against, build variants, debt, next steps |
| [`swift.md`](swift.md) | Swift | The iOS client being ported onto the current contracts, and its next steps |

Each file starts with the date and the `develop` commit it was written against. Anything older than about a week
should be checked against GitHub before acting on it.

---

## Sessions

KApp is worked on from **local sessions on Brian's Mac**. A cloud session is the exception, for a long task while the
Mac is off. Since 2026-12-18 every session runs on **Sonnet 5.5, medium effort, standard context** (not the 1M one),
with Remote Control on, to spend fewer tokens. None of them changes model on its own (see "Needs Opus" below).

| Session | Role | Works on |
|---|---|---|
| Core | **Coordinates.** Plans, keeps this folder current, reviews every agent pull request, tells Brian what to merge, writes issues, and opens and archives the worker sessions. Does not write feature code | `docs/`, `.github/`, `README.md`, `AGENTS.md`, `scripts/` for the repository |
| Backend | **Works**, one purpose at a time | `app/backend/`, `app/frontend/web-admin/`, `docs/api/`, `docs/map/`, `docs/pensums/` |
| Kotlin | **Works**, one purpose at a time. The only one that runs the Android emulator on Brian's Mac, and turns it off when done | `app/frontend/mobile/kotlin/` |
| Swift | **Works**, one purpose at a time. Runs the iOS simulator, and shuts it down when done | `app/frontend/mobile/swift/` |

**At most two worker sessions work at the same time.** Core opens the next one when one finishes.

The Mac-only files (survey sketches, renders, the thesis proposal draft, `.env` files) are listed in `core.md`.

---

## One session, one purpose

Every message a session receives re-reads its whole history, so a long session spends more tokens on each turn than
a fresh one with the same knowledge. The knowledge does not live in the history: it lives in this folder, in the
issues and in the pull requests.

**Workers (Backend, Kotlin, Swift) get one purpose each:** one issue or one pull request, never a queue. When it is
done, the worker reports to Core (format below), updates its area's file in this folder, pushes everything, and is
archived. Core opens a fresh session for the next purpose, with the same name and an opening message that names the
purpose, passes on what the previous session handed over, and says "read `docs/state/README.md` and
`docs/state/<area>.md` first".

**Core rotates itself** with the same hand-over when its conversation passes roughly 200 thousand tokens or is
compacted: it updates `core.md`, writes the opening message for the new Core, and tells Brian, who archives the old
one.

**Before a session is archived** it has pushed everything (work that exists only in a session is lost when it ends)
and its area's file says what is in flight, what waits on Brian, the pending decisions and the exact next step.

### Needs Opus

A worker stops and reports to Core **"necesita Opus"**, with the reason, when:

- a task fails twice for the same cause; or
- the task touches API contracts, security or architecture.

Core asks Brian, and Brian decides. No session changes model on its own.

### The report to Core

When a worker finishes its purpose, or stops, it sends Core exactly this, with no other text:

```
PR: number and title, or "ninguno"
Cambia: at most 25 words
CI: verde, rojo or corriendo
Me toca: what it needs from Brian, or "nada"
Sigue: the next step, at most 15 words
```

Core passes that report to Brian as it is, without rewriting it.

---

## How sessions talk

| From | To | Channel |
|---|---|---|
| a local session | another local session, Core included | `ListAgents`, then `SendMessage` to the session's name ("Core", "Backend", "Kotlin", "Swift") or its id |
| a worker session | Core | `SendMessage` to "Core" with the report above |
| any session | everyone, durably | A GitHub issue or pull request comment. A closed session receives nothing, so anything that must survive goes to GitHub |

A session's usage limit can stop it mid-task. That is one more reason to push work and write state often.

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
7. **Brian merges.** He uses "Squash and merge" with the bypass box. Never use "Enable auto-merge": with the current
   rulesets it waits forever. A pull request into `develop` does not close its issue; close it by hand after the
   merge.
8. **Brian does not see the text written before a question**, only the question itself. Put everything he needs to
   decide inside the question.
9. **Workers report to Core, not to Brian,** in the report format above. Core reviews the pull request, posts
   "Revisión de Docs/Chore" and tells Brian what to merge. A worker asks Brian directly only for something only he
   can do on the emulator, the simulator or in the admin portal.
10. **Development runs on Atlas, with Microsoft sign-in against the test tenant.** The `local-db` profile, the fake
    OIDC server and `scripts/run-locally.sh` are only for evaluators who have none of our accounts (ADR 0010). Never
    develop against them, and never point fake sign-in at Atlas.

---

## Keeping this folder current

- **Each area owns its file** and may edit it from its own worktree, in the pull request whose work it describes.
  That is the one exception to "a chat never touches another chat's worktree".
- **Update your file when** a pull request of yours opens, merges or changes direction, when something starts
  waiting on someone, and before a session ends or nears its usage limit.
- **Core owns `core.md` and this README**, and refreshes all four files in a pull request of its own when they
  drift, for example after a batch of merges.
- **Write facts and pointers**: what is true now, with issue and pull request numbers. Keep the history in git.
  Delete a line once it stops being true.
- **Never write** credentials, tokens, `.env` lines, internal hostnames, personal data, or paths to shared drives.
