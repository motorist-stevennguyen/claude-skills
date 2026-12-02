# Changelog

## 0.1.0 — 2026-12-02 (unreleased)
### Added
- Marketplace `devflow-tools` and plugin `devflow` skeleton.
- Agents moved in from `~/.claude/agents/`: feature-architect, tech-lead-reviewer, regression-reviewer, pattern-coder, pr-gate, retrospective (content unchanged).
- Skill `ai-task-router` moved in from `~/.claude/skills/`; paths updated for plugin and link installs.
- Planning docs: brief, research, plan.
### Known gaps
- No `/devflow:ship-change` orchestrator yet (M2), no push-gate hook (M3), no `setup.sh` (M4), no evals (M5).
- The router's UserPromptSubmit reminder hook still lives in `~/.claude/settings.json`; the plugin will ship it in M3.
