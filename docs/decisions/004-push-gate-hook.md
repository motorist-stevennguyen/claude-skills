# 004 — Enforce pr-gate with a PreToolUse hook

Status: accepted (2026-12-02); verdict location amended by [005](005-verdict-outside-git-dir.md)

## Context
"Run pr-gate before every push" was a rule in CLAUDE.md. Rules in text are followed most of the time, not every time. After the single human gate ([002](002-single-human-gate.md)), the push happens unattended, so "most of the time" isn't enough.

## Decision
The plugin ships a PreToolUse hook on Bash (`scripts/push-gate.sh`):
- pr-gate writes `<full sha> <verdict>` to `<worktree top level>/.devflow/pr-gate-verdict`. The hook reads that file first and, when it does not exist, falls back to `$(git rev-parse --git-path pr-gate-verdict)`, where this decision first put it (see [005](005-verdict-outside-git-dir.md)).
- The hook finds every `git push` in the command and blocks it (exit 2) unless the verdict is approve or approve-with-comments **for the exact commit being pushed**.
- It parses the command itself: compound commands, subshells, `$(…)`, backticks, `sh -c`, `xargs`, `env`/`sudo`/`timeout` wrappers, `cd` and `git -C`. It does not rely on the hook's best-effort `if` filter.
- It fails closed (`onFailure: block`). Commands without "push" take a fast path.
- JSON parsing uses jq, then python3, then sed, so it works on a bare macOS.

## Consequences
- It is a guardrail, not a security boundary. It can't see pushes made through aliases, shell functions, `eval` or scripts. The README says so.
- It applies to every repo where the plugin is enabled, not only ship-change runs. Any new commit after the review needs a new pr-gate run.
- Humans can always push from their own terminal.
- A user's own `ask` rule for `git push` still applies on top of the hook.
- Test coverage: `tests/push-gate.test.sh` (each parser), and the `push-gate-blocks` and `push-gate-allows` eval cases.
