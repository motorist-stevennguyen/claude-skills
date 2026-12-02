# claude-skills — the `devflow` plugin for Claude Code

A reviewed, test-first development workflow for Claude Code, packaged so any project can use it.

```
tell what → plan → 2 plan reviews → you approve → implement + unit tests → test
→ 2 code reviews → squash to 1 commit → pr-gate → push + PR → (retrospective if something went wrong)
```

> **Status: v0.1.0 in progress (milestone M3).** The agents, `/devflow:ship-change`, `/devflow:retro`, `ai-task-router` and the push-gate hook are packaged, validated and tested.
> `setup.sh` and evals come in M4–M5. See [docs/02-plan.md](docs/02-plan.md).

## Use

```
/devflow:ship-change add rate limiting to the login endpoint
/devflow:ship-change resume <slug> approve     # continue a run that is waiting for approval
/devflow:retro the migration dropped a column still in use
```

`ship-change` sizes the risk first (trivial, standard or high-risk) and runs only the reviewers that tier needs. It stops once, for your approval of the plan. Run state and every agent report go to `.devflow/runs/<date>-<slug>/`, which ignores itself in git (it holds a `.gitignore` of `*`). See [the skill](plugins/devflow/skills/ship-change/SKILL.md).

## What's inside

| Component | Name in Claude Code | Model / effort | Role |
|---|---|---|---|
| Agent | `devflow:feature-architect` | opus / high | Writes the plan, never code |
| Agent | `devflow:tech-lead-reviewer` | opus / high | Reviews the plan (Phase 1) and the code (Phase 2) |
| Agent | `devflow:regression-reviewer` | sonnet / high | Traces every caller of what changed |
| Agent | `devflow:pattern-coder` | sonnet / high | Implements the approved plan, tests first |
| Agent | `devflow:pr-gate` | sonnet / medium | Pre-push review, records a verdict for the push hook |
| Agent | `devflow:retrospective` | sonnet / medium | Fixes the process after a mistake |
| Skill | `/devflow:ship-change` | session model | Runs the whole workflow, one human gate |
| Skill | `/devflow:retro` | session model | Collects an incident and runs the retrospective agent |
| Skill | `/devflow:ai-task-router` | — | Picks tool, model and effort per task |

## The push gate

With the plugin installed, every `git push` that Claude runs, in any repo, is blocked unless the `pr-gate` agent approved that exact commit. pr-gate records `<sha> <verdict>` in `.git/pr-gate-verdict`, and the hook compares it with the commit being pushed. New commits after the review need a new pr-gate run. You can always push yourself from a terminal; the gate only applies to Claude. A permission rule you already have (for example `ask` for `Bash(git push *)`) still applies on top of it.

## Install (plugin)

Requires Claude Code 2.1.269 or later.

```bash
claude plugin marketplace add motorist-stevennguyen/claude-skills
claude plugin install devflow@devflow-tools --scope user      # or --scope project for a team
```

From a local clone: `claude plugin marketplace add ./claude-skills`.

Note: if you already have agents with the same names in `~/.claude/agents/`, those win over the plugin copies. Keep one copy only.

## Install (clone and run) — coming in M4

```bash
git clone https://github.com/motorist-stevennguyen/claude-skills && cd claude-skills && ./setup.sh
```

## Docs

- [00 — Brief](docs/00-brief.md): goal, limits, done-when, decisions
- [01 — Research](docs/01-research-skill-anatomy.md): how skills, agents and plugins are built
- [02 — Plan](docs/02-plan.md): workflow spec, layout, milestones, docs plan

## Develop

```bash
claude plugin validate plugins/devflow --strict && claude plugin validate . --strict
tests/push-gate.test.sh                  # push-gate hook tests (bash 3.2+)
claude --plugin-dir plugins/devflow      # try local changes without installing
```

## License

MIT. See [LICENSE](LICENSE).
