# Changelog

## 0.1.0 — 2026-12-02 (unreleased)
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
### Known gaps
no `setup.sh` (M4), no evals (M5).
- If `~/.claude/settings.json` already has the ai-task-router reminder hook, installing the plugin shows the reminder twice. setup.sh (M4) will remove the duplicate.
