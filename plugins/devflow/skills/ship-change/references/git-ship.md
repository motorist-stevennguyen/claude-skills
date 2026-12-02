# Git procedures for ship-change

Run these exactly. `<x>` means a value from the run report. **stop** means: stop the run, tell the user what failed, and set `State:` in the run report. Do not work around it.

`<repo root>` is the output of `git rev-parse --show-toplevel` in §0. `<run folder>` is `<repo root>/.devflow/runs/<date>-<slug>` (absolute). Run one plain command per Bash call, with literal paths and values filled in: no `&&`, `||`, `;`, pipes, `$(…)`, `$?` or shell variables. An unattended run refuses a compound command unless every part is allowed, and refuses variables it cannot check, and nobody can approve either. Where a line below has a `#` comment, read the comment as the instruction; do not type it. Files you hand to git (the commit message, the PR body) go in `<run folder>`, never under `.git/`, which Claude Code protects.

Contents: §0 Preflight · §1 Work branch · §2 Make new files visible to reviewers · §3 One commit · §4 Verify the pr-gate verdict · §5 Push and open the PR · §6 Resume check

## 0. Preflight

```bash
git rev-parse --show-toplevel                  # fails → stop: not a git repo
git symbolic-ref -q HEAD                       # fails → stop: detached HEAD
git branch --show-current                      # current_branch
git rev-parse HEAD                             # preflight_head
git remote get-url origin                      # fails → has_origin: no
GIT_TERMINAL_PROMPT=0 git fetch origin --quiet # only if has_origin; fails → note "offline" (push will be retried at §5)
git symbolic-ref --short refs/remotes/origin/HEAD   # prints origin/main → default_branch=main; fails → next line
git remote show origin                              # fallback: read the "HEAD branch:" line
# no origin or still nothing: main if `git rev-parse -q --verify refs/heads/main` succeeds, else master the same way, else ask
git status --porcelain
```

**Base of the work branch.** The run always creates a new branch, so pick what it starts from:

| Situation | base_ref | pr_base |
|---|---|---|
| has_origin, on the default branch | `origin/<default_branch>` | `<default_branch>` |
| has_origin, on another branch | Ask in step 1: **(a)** branch off `origin/<default_branch>` (recommended), or **(b)** stack on `<current_branch>`. For (b), `git rev-parse -q --verify refs/remotes/origin/<current_branch>` must succeed and `git rev-list origin/<current_branch>..<current_branch>` must be empty, otherwise ask the user to push their commits first. | (a) `<default_branch>` · (b) `<current_branch>` |
| has_origin: no | `<current_branch>` (local) | none: no push, no PR. Say so at step 4. |

**Dirty tree.** If `git status --porcelain` lists anything, ask in step 1: are these changes part of this request (they become `included_files`, are planned, reviewed and committed), or should the user commit or stash them first? Never stash, reset or discard them yourself. After this, every changed path in the tree is either an included file or the run's own work, which §3 relies on.

**Run-state folder.** Use the Write tool to create `<repo root>/.devflow/.gitignore` containing the single line `*` (skip if it exists), then:
```bash
git -C <repo root> check-ignore -q .devflow/runs/x             # exit 0 → ignored; else stop
git -C <repo root> check-ignore -q .devflow/pr-gate-verdict    # exit 0 → ignored; else stop: tell the user to ignore it in .devflow/.gitignore
```
This touches neither the project's `.gitignore` nor anything under `.claude/` or `.git/`, which Claude Code protects.

## 1. Work branch

```bash
git rev-parse -q --verify refs/heads/<work_branch>              # succeeds → name taken: next slug suffix
git ls-remote --exit-code --heads origin <work_branch>          # has_origin only; exit 0 → name taken: next slug suffix
git switch --no-track -c <work_branch> <base_ref>               # refuses → stop
git rev-parse HEAD                                              # start_sha
```

`work_branch` is `feat/<slug>` unless the project names branches another way. Never switch onto a branch that already exists.

## 2. Make new files visible to reviewers

Reviewers read `git diff HEAD`, which ignores untracked files. Run this after step 5 and after every fix round:

```bash
git ls-files --others --exclude-standard
git add -N -- <path> [<path> …]       # intent-to-add, for each listed path that is in run_files
```

Any untracked path that is not in `run_files`: resume `pattern-coder` and ask whether it belongs to the change (then add it to `run_files`) or is a leftover it must delete. If it stays unexplained, stop.

## 3. One commit

All of this run's work becomes exactly one commit on top of `start_sha`.

```bash
git merge-base --is-ancestor <start_sha> HEAD     # fails → stop: history changed under the run
git rev-list <start_sha>..HEAD                    # must be empty or exactly <run_commit>; anything else → stop
git status --porcelain                            # empty AND HEAD == <run_commit> → nothing new: skip to §4
git status --porcelain                            # every path listed must be in run_files; any other → stop
git reset --soft <start_sha>                      # only when the rev-list above printed <run_commit>
git add -- <run_files>                            # stages new, changed and deleted paths; never -A or .
git diff --cached --name-only                     # must list only run_files
# write the commit message with the Write tool to <run folder>/commit-msg.txt, then:
git commit -F <run folder>/commit-msg.txt
git rev-list --count <start_sha>..HEAD            # must print 1; else stop
git status --porcelain                            # must print nothing (an " A" line = a run file was missed); else stop
git rev-parse HEAD                                # record as run_commit
```

`run_files` lists both paths of a rename, and deleted paths too. Commit message: match `git log --oneline -15` (Conventional Commits if the project uses them). Subject at most 72 characters, a body with what and why, then the attribution trailer from the session's instructions.

## 4. Verify the pr-gate verdict

```bash
git -C <repo root> rev-parse HEAD --show-toplevel --git-path pr-gate-verdict
# line 1 = <sha>; line 2 = <top>; line 3 = <old path> (relative → prefix "<repo root>/")
ls -d <top>/.devflow/pr-gate-verdict      # exit 0 (anything there, even a broken link) → <path> = this file; else <path> = <old path>
grep -x -e '<sha> approve' -e '<sha> approve-with-comments' <path>   # prints a line → OK; no output or an error → not OK
```

This checks the same files in the same order as the push-gate hook: the new file decides whenever it exists, even if it is empty or broken (`grep` on a directory or a dangling link errors, so that is not OK). Only when it does not exist is the old git-directory file used. Not OK: run pr-gate once more for this HEAD. If pr-gate reports that its write was refused, do not run it again: stop and give the user the command it names. Still not OK → stop and go to step 9. Never push without OK. (`grep -x` matches any line, while the hook reads only line 1, so a malformed multi-line file could pass here and the hook would still deny the push. That fails closed.)

## 5. Push and open the PR

Only when `has_origin: yes`.

Before any push below, check from the run report that `<work_branch>` differs from `<default_branch>` and from `<pr_base>`. Equal → stop.

```bash
git push -u origin <work_branch>                                     # first push → then git rev-parse HEAD → record pushed_sha
git push --force-with-lease=<work_branch>:<pushed_sha> origin <work_branch>   # only when §3 replaced an already-pushed commit; record the new pushed_sha
```

Never push without a lease value, and never use plain `--force`. A rejected push means someone else pushed to the branch: stop.

**PR:**
```bash
# write the PR body with the Write tool to <run folder>/pr-body.md, then:
gh --version                                                       # fails → no gh: use the compare URL below
gh pr list --head <work_branch> --state open --json url -q '.[0].url'   # prints a URL → open PR exists, the push updated it: done
gh pr create --base <pr_base> --head <work_branch> --title "<commit subject>" --body-file <run folder>/pr-body.md
```

Without `gh`: build the repo URL from `git remote get-url origin` (turn `git@github.com:o/r.git` or `https://github.com/o/r.git` into `https://github.com/o/r`), give the user `<repo-url>/compare/<pr_base>...<work_branch>?expand=1`, and print the body from `<run folder>/pr-body.md` so they can paste it. For a non-GitHub remote, give the branch name and the body.

Never merge, approve or close the PR.

## 6. Resume check

Run after §0 when resuming. Any mismatch → stop and tell the user what changed.

| Recorded state | Must hold |
|---|---|
| Before step 5 (no work branch yet) | `current_branch` and `preflight_head` unchanged; `git status --porcelain` lists exactly `included_files` |
| Step 5 or later | On `<work_branch>`; `git merge-base --is-ancestor <start_sha> HEAD`; `git rev-list <start_sha>..HEAD` is empty or `<run_commit>`; every path in `git status --porcelain` is in `run_files` |
| `pushed_sha` recorded | `git ls-remote --heads origin <work_branch>` shows `<pushed_sha>` |
