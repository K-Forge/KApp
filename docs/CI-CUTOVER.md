# The day CI stops running on pull requests

While the repository is public, GitHub-hosted runners cost nothing, so `ci.yml` keeps running on every pull request,
and `scripts/verify.sh` is an extra. The day the repository becomes private on the Free plan (2,000 minutes a month
included, against roughly 5,000 spent in two busy days of December 2026), the pull request checks have to move to
this computer. Everything below is prepared; none of it is done.

## What changes, in this order

1. **Rulesets first** (Brian, in the repository settings). The `develop` and `main` rulesets require the checks
   `Build and test microservices (JDK 21)`, `Lint OpenAPI contracts`, `Build and test the admin portal`,
   `Pensum seed matches its transcriptions` and `Git conventions`. A job that never reports leaves a pull request
   waiting forever. On a private repository of the Free plan the rulesets do not apply at all, so this step is the
   same as removing them; do it before the next step, never after.
2. **`ci.yml`** stops listening. Replace its `on:` block with:

   ```yaml
   on:
     workflow_dispatch:
   ```

   That drops `push`, `pull_request` and `merge_group`. Nothing else in the file changes, so a manual run (Actions,
   Run workflow) still builds everything, and `verify.sh` keeps mirroring the same jobs. `changes` and every job
   keep their `if:` conditions, which a manual run satisfies by running all of them.
3. **What stays on GitHub**, because it is cheap or only GitHub can do it:
   - `conventions.yml`, job `Git conventions` (about 1 minute). `CONTRIBUTING in sync` may go.
   - `dev-images.yml`: images of `develop`, built when a pull request merges there.
   - `direct-push.yml`: goes red when a commit reaches `main` or `develop` without a pull request.
   - `restack.yml` (about 1 minute a merge) stays while stacked pull requests are still used.
4. **Merging**. With no merge queue (it tests on the runners that are no longer used), Core merges with
   `gh pr merge --squash` only when `local/verify` is `success` on the pull request's current head commit:

   ```bash
   gh api repos/K-Forge/KApp/commits/<head sha>/statuses --jq '[.[] | select(.context == "local/verify")][0] | .state'
   ```

   The author runs `scripts/verify.sh` on the pushed branch, merged with `develop` first. The status is the word of
   whoever ran it, not proof; a reviewer who doubts it runs the script again.

## Things that stop working or change

- The end-to-end job read the layer cache that `dev-images.yml` writes. After the change nothing on GitHub runs
  it; `verify.sh` builds the images locally with Docker's own cache.
- `verify.sh` needs Docker answering for `backend` and `e2e`, and never starts Docker Desktop. When it does not
  answer, those jobs did not run and no status is published.
- The README's CI badge shows nothing useful once the repository is private.

## Going back

Put the `on:` block of `ci.yml` back from git (`push` and `merge_group` on `main` and `develop`, `pull_request`
into both), then the rulesets. One pull request, one file.
