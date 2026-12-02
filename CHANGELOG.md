# Changelog

## 0.1.0 — 2026-12-03
### Added
- Marketplace `devflow-tools` and plugin `devflow` skeleton.
- Agents moved in from `~/.claude/agents/`: feature-architect, tech-lead-reviewer, regression-reviewer, pattern-coder, pr-gate, retrospective (content unchanged).
- Skill `ai-task-router` moved in from `~/.claude/skills/`; paths updated for plugin and link installs.
- Planning docs: brief, research, plan.
- Skill `ship-change`: the 9-step workflow with risk tiers, one human gate (plan approval), loop limits, resumable run reports, exact git procedures (`references/git-ship.md`) and agent brief templates (`references/briefs.md`).
- Skill `retro`: user-triggered retrospective.
- Run state lives in a self-ignoring `.devflow/runs/` folder, because Claude Code protects `.claude/` and `.git/`.
- The run always works on a new branch it creates. Every push uses a lease with an explicit SHA, and a post-commit check catches files left out of the commit.
- MIT license.
- Push-gate hook (`hooks/hooks.json` + `scripts/push-gate.sh`): blocks any `git push` Claude runs unless pr-gate approved the exact commit. It handles compound commands, `cd`, `git -C`, named refspecs, tags, deletes and dry runs. Tests are in `tests/push-gate.test.sh`.
- The plugin now ships the ai-task-router UserPromptSubmit reminder hook.
- `setup.sh`: plugin mode (user, project or local scope; GitHub or local source) and link mode (user scope). Also `--check`, `--dry-run`, `--yes`, and `--uninstall`, which replays a recorded manifest. Each change is confirmed and backed up first. Tests are in `tests/setup.test.sh`.
- Push gate also catches subshells, brace groups, `if/then`, `$(…)`, backticks, `sh -c`, `xargs`, `!`, `sudo`, `nice`, `timeout` and `\git`, and reports an empty verdict file clearly.
- Eval suite (`plugins/devflow/evals/`, run with `tests/run-evals.sh`): trigger, push-gate block and allow, and ship-change standard and high-risk pipeline cases.
- ship-change: in non-interactive runs, intake questions become open questions shown at the approval stop.
- setup.sh writes through a symlinked `settings.json`, keeps non-ASCII text, and leaves unrelated empty hook groups alone. It checks the plugin install for the exact scope and project, and can uninstall for a project folder that no longer exists.
- CI (`.github/workflows/ci.yml`): validate, shellcheck, push-gate and setup tests on every push and PR. The full eval suite runs on pushes to `main` and on demand; it needs the `CLAUDE_CODE_OAUTH_TOKEN` secret.
- Docs: workflow, install and update, project setup (with `templates/project-CLAUDE.md`), authoring skills (the best-practice guide), authoring agents, testing, and ADRs 001–004.
### Fixed
- `tests/run-evals.sh`: a `--case` (name glob) or `--tag` you pass now replaces the default tag filter; on macOS it used to add `--tag sandbox-safe` as well, so `--case push-gate-allows` ran 0 cases. On macOS a selection that includes a needs-git case (or a `--case` pattern the script cannot check) now exits 1 with a message instead of running nothing. `--all` is unchanged. Tests are in `tests/run-evals.test.sh` (stub `claude`, no eval usage).
- Unattended runs no longer write under `.git/`, which Claude Code refuses as a sensitive file. pr-gate records its verdict in `.devflow/pr-gate-verdict` at the worktree top level (and creates `.devflow/.gitignore` when missing). The push-gate hook reads that file first and, when it does not exist, falls back to the old `git rev-parse --git-path pr-gate-verdict`, so older installs keep working. When the new file exists it decides alone. The commit message and the PR body go to the run folder ([decision 005](docs/decisions/005-verdict-outside-git-dir.md)).
- git-ship.md uses one plain command per line, with no `&&`, `||`, `;`, pipes, `$(…)`, `$?` or shell variables, which unattended runs refuse. §4 now checks the verdict the same way the hook does: the same files in the same order, and only `approve` or `approve-with-comments`.
- Docs give an `--allowedTools` set for an unattended resume and say that compound commands are refused when any part is not allowed (`docs/workflow.md`, `docs/testing-skills.md`).
- M7 pilot: two `/devflow:ship-change` runs on this repo produced the `run-evals.sh` fix and the verdict move. Findings and the open list are in docs/02-plan.md ("Findings from M7").
- ai-task-router: the agent-precedence line now describes namespaced plugin agents.
### Known gaps
- CI is red at its shellcheck step, which had never run before this release, so the Linux test steps after it have not run yet either. Fixes go into 0.1.1.
- The permission set for an unattended run has not been proven by a full `claude -p` ship-change run yet. Proven parts: an unattended pr-gate records its verdict when the run allows `Edit` for `.devflow/` (a `>` redirect counts as an edit), and ADR 005's fallback is not needed.
- The verdict is now writable without an approval prompt (ADR 005).
- Local plugin-mode users may need to reinstall the plugin to pick up this change, because the plugin cache may be keyed by version and the version is not bumped.
- The 3 `needs-git` eval cases are unverified until the CI `evals` job runs them on Linux.
- The push gate does not see pushes made by shell aliases, functions, `eval` or scripts.
