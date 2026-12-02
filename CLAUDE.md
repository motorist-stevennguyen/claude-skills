# claude-skills (devflow plugin) — rules for working in this repo

- This repo is its own git repository. Never run git commands that target the parent home-folder repo.
- Plugin source lives in `plugins/devflow/`. Edit agents only in `plugins/devflow/agents/` and skills only in `plugins/devflow/skills/`; never edit installed copies under `~/.claude/`.
- Plugin agents and skills are namespaced: `devflow:<name>`. Use that form in docs and in skill bodies.
- Follow `docs/01-research-skill-anatomy.md` for skill format: description ≤ 1,024 chars, SKILL.md < 500 lines, references one level deep.
- Plugin and marketplace names must not start with `claude-`, `anthropic-` or `cc-plugin-`.
- Before every commit run: `claude plugin validate plugins/devflow --strict && claude plugin validate . --strict` (and `shellcheck` on any changed `.sh`). Both must pass. When `plugins/devflow/scripts/push-gate.sh` changes, also run `tests/push-gate.test.sh` with `/bin/bash` (macOS bash 3.2). When `tests/run-evals.sh` changes, run `/bin/bash tests/run-evals.test.sh` (free: a stub `claude`, no eval usage). When `setup.sh` changes, run `/bin/bash tests/setup.test.sh --with-plugin`. It uses a throwaway HOME, so never test setup.sh against the real `~/.claude`. When a skill, agent or hook changes, run `tests/run-evals.sh`. It costs usage: say so before running `--all`. Reports stay local (`--no-publish`).
- Bump `version` in `plugins/devflow/.claude-plugin/plugin.json` (only there, not in marketplace.json) and add a CHANGELOG entry for every release.
- Scripts must run on macOS bash 3.2 and Linux: no GNU-only flags.
- Docs: `docs/authoring-skills.md` and `docs/authoring-agents.md` are the house rules for skills and agents. When a change alters user-facing behaviour, update `docs/workflow.md` or `docs/install-and-update.md` in the same commit. Record design decisions as a new `docs/decisions/NNN-*.md`.
- CI (`.github/workflows/ci.yml`) runs the same checks on Linux, plus shellcheck. shellcheck isn't installed locally, so CI is the first place it runs.
