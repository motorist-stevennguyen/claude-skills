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
### Known gaps
- No push-gate hook (M3), no `setup.sh` (M4), no evals (M5).
- The router's UserPromptSubmit reminder hook still lives in `~/.claude/settings.json`; the plugin will ship it in M3.
