# 005 — Record the pr-gate verdict outside `.git/`

Status: accepted (2026-12-03). Amends [004](004-push-gate-hook.md) on where the verdict lives.

## Context
The M7 pilot run of ship-change stopped at step 8. Claude Code refuses writes under `.git/` as "sensitive file", and an unattended (`claude -p`) run has nobody to approve them. Three files lived there: the pr-gate verdict, the commit message and the PR body. The same session showed that Claude Code also refuses a Bash command with a shell variable it cannot check before running (`$?`) and a compound command where any part is not allowed, and git-ship.md used both.

## Decision
- **Location.** pr-gate writes `<full sha> <verdict>` to `<worktree top level>/.devflow/pr-gate-verdict` and creates `.devflow/.gitignore` (`*`) when it is missing. The commit message and the PR body go to `commit-msg.txt` and `pr-body.md` in the run folder. Nothing is written under `.git/` any more.
- **Precedence, shared by the hook and ship-change §4.** The new file is read first. When it exists, even if it is empty, a directory or a dangling link, it alone decides: there is no fallback. Only when it does not exist is the old `$(git rev-parse --git-path pr-gate-verdict)` read, so older installs and copies of pr-gate keep working.
- **Per worktree.** A linked worktree has its own top level and so its own verdict. Where there is no work tree (a bare repo, or a command run inside `.git`), only the old location applies.
- **One plain command per line.** All of git-ship.md is rewritten to literal paths and plain commands: no `&&`, `||`, `;`, pipes, `$(…)`, `$?`, shell variables, `test` or `echo`. Files given to git live in the ignored run folder.
- **Tighter §4.** §4 accepted any verdict but `request-changes`, while the hook accepts only `approve` and `approve-with-comments`. It now accepts only those two.
- **Preflight.** §0 stops the run when `.devflow/pr-gate-verdict` is not ignored, and pr-gate reports a MEDIUM finding for the same case, so a tracked `.gitignore` that does not cover the file cannot commit a verdict.
- Deny messages, exit codes and `DEVFLOW_PUSH_GATE_PARSER` are unchanged.

## Consequences
- Old hook with new pr-gate: the old hook says "no pr-gate verdict" until the session restarts or `/reload-plugins` runs. New hook with an old copy of pr-gate: interactively the `.git` write prompts and succeeds, and the hook falls back to it. Unattended, the `.git` write is refused as before and the run stops with pr-gate's command.
- An existing `.devflow/pr-gate-verdict` wins over a verdict that an old copy of pr-gate writes under `.git/`. Two cases:
  - **Different SHA** (the new file is from an earlier commit): the hook and §4 deny with "verdict is for …". That fails closed.
  - **Same SHA** (an earlier `devflow:pr-gate` run on this HEAD left `<HEAD> approve`, then an old copy reviewed the same HEAD and wrote `<HEAD> request-changes` under `.git/`): the new file's approve wins and the hook allows the push, even though the later review blocked. ship-change acts on the `PUSH:` line of the reply, so it is not affected. The risk is a manual push by Claude outside ship-change. The fix is the same: run the current `devflow:pr-gate`, which overwrites the new file; install-and-update.md has troubleshooting rows.
- Inside `.git`, an old approve beats a request-changes in a worktree's new file, because there is no work tree to find the new file from.
- The verdict is now writable without an approval prompt. That weakens the guardrail a little, but ADR 004 already calls the hook a guardrail and not a security boundary. The verdict holds a SHA and one word, and the SHA binds it to one commit, so a stale or hand-edited verdict for another commit is still denied.
- The eval fixture `push-gate-allows` still writes the old location, so it exercises the fallback through the real hook.
- A hand-written `grep -x` in §4 matches any line, while the hook reads line 1. A malformed multi-line file could pass §4 and still be denied by the hook. That fails closed.

## Contingency
pr-gate writes the verdict with `mkdir -p` and `printf >` Bash commands, and its `tools:` stays `Read, Grep, Glob, Bash`. The fallback was to give pr-gate `Write`, limited to the two `.devflow/` files.

**Settled 2026-12-03, not needed.** Claude Code checks a `>` redirect as a file edit. Under `--permission-mode dontAsk`, `printf … > .devflow/probe.txt` was refused with only `Bash(printf *)`, and ran with `Edit(.devflow/**)`, `Edit(/.devflow/**)` or `Edit(//<absolute path>/.devflow/**)` added. An unattended `devflow:pr-gate` then recorded its own verdict for the merge of this change into `dev`. The documented unattended set includes `Edit`, so pr-gate keeps its read-only `tools:` line.
