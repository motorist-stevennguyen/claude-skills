# claude-skills — the `devflow` plugin for Claude Code

A reviewed, test-first development workflow for Claude Code, packaged so any project can use it.

```
tell what → plan → 2 plan reviews → you approve → implement + unit tests → test
→ 2 code reviews → squash to 1 commit → pr-gate → push + PR → (retrospective if something went wrong)
```

> **Status: v0.1.0 release candidate (milestone M7).** The agents, `/devflow:ship-change`, `/devflow:retro`, `ai-task-router`, the push-gate hook, `setup.sh`, an eval suite, CI and the docs are in place. Two pilot runs of ship-change shipped real changes to this repo.
> Findings and the open list: [docs/02-plan.md](docs/02-plan.md#findings-from-m7-pilot).

## Use

```
/devflow:ship-change add rate limiting to the login endpoint
/devflow:ship-change resume <slug> approve     # continue a run that is waiting for approval
/devflow:retro the migration dropped a column still in use
```

`ship-change` sizes the risk first (trivial, standard or high-risk) and runs only the reviewers that tier needs. It stops once, for your approval of the plan. Run state and every agent report go to `.devflow/runs/<date>-<slug>/`, which ignores itself in git (it holds a `.gitignore` of `*`). See [docs/workflow.md](docs/workflow.md).

In a team repo, add the project's test command, never-run list and consumer repos to its `CLAUDE.md` first: [docs/project-setup.md](docs/project-setup.md).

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

With the plugin installed, every `git push` that Claude runs, in any repo, is blocked unless the `pr-gate` agent approved that exact commit. pr-gate records `<sha> <verdict>` in `.devflow/pr-gate-verdict` at the worktree's top level (creating `.devflow/.gitignore` of `*` when it is missing, so the file is never committed), and the hook compares it with the commit being pushed. The hook and ship-change read that file first. When it does not exist, they read the older location, the repo's git directory (`git rev-parse --git-path pr-gate-verdict`; `.git/pr-gate-verdict` in a normal clone), so copies of pr-gate that were installed earlier still count. When the new file exists it alone decides, even if it is empty or stale. Claude Code refuses writes under `.git/` in unattended runs, which is why the verdict moved ([decision 005](docs/decisions/005-verdict-outside-git-dir.md)). New commits after the review need a new pr-gate run. You can always push yourself from a terminal; the gate only applies to Claude. A permission rule you already have (for example `ask` for `Bash(git push *)`) still applies on top of it.

The gate reads the command text. It sees pushes in compound commands, subshells, `$(…)`, `sh -c`, `xargs`, after `cd`, and with `git -C`. It does not see pushes made by shell aliases, functions, `eval` or scripts. It's a guardrail against skipping the review, not a security boundary.

## Install

Needs git and Claude Code. Editing `settings.json` or `CLAUDE.md` also needs python3.

```bash
git clone https://github.com/motorist-stevennguyen/claude-skills && cd claude-skills
./setup.sh --dry-run        # see what it would do
./setup.sh                  # install the plugin for your user
```

| Command | What it does |
|---|---|
| `./setup.sh` | Plugin mode, user scope. Adds the `devflow-tools` marketplace (from GitHub, or from the clone with `--source local`) and installs `devflow`. Skills are `/devflow:ship-change` and `/devflow:retro`. |
| `./setup.sh --scope project --project <repo>` | Plugin mode for a team repo. Writes the repo's `.claude/settings.json`: commit it, and each teammate runs `claude plugin install devflow@devflow-tools --scope project` once. |
| `./setup.sh --mode link` | Symlinks the skills and agents into `~/.claude` and adds the hooks to `~/.claude/settings.json`. Names are bare (`/ship-change`), and edits in the clone take effect at once. User scope only. Don't move the clone. |
| `./setup.sh --check` | Shows what is installed, link counts, hooks, copies that conflict, and missing tools. |
| `./setup.sh --uninstall` | Undoes the install for the same `--mode`, `--scope` and `--project`, and restores what it moved. |

Add `--yes` to accept every prompt, for example in scripts.

**What setup asks before changing.** Each step needs a yes, or `--yes`, and is backed up to `~/.claude/backups/devflow-<time>/`:
- Moving agent or skill copies with devflow's names out of `~/.claude/agents/` and `~/.claude/skills/`. An old copy would be picked whenever something asks for the bare name.
- Removing a duplicate ai-task-router reminder hook from `~/.claude/settings.json`.
- In plugin mode, renaming `` `pr-gate` `` to `` `devflow:pr-gate` `` (and the other agents) in `~/.claude/CLAUDE.md`.

**Update:** `git pull && claude plugin marketplace update devflow-tools && claude plugin update devflow@devflow-tools`. In link mode, `git pull` is enough. Team rollout, uninstall and troubleshooting: [docs/install-and-update.md](docs/install-and-update.md).

Plain CLI install without cloning: `claude plugin marketplace add motorist-stevennguyen/claude-skills && claude plugin install devflow@devflow-tools`.

## Docs

| For | Read |
|---|---|
| Using the workflow | [workflow.md](docs/workflow.md): steps, the gate, tiers, loop limits, resume, where reports land |
| Installing | [install-and-update.md](docs/install-and-update.md): modes, scopes, team rollout, update, uninstall, troubleshooting |
| Adopting it in a repo | [project-setup.md](docs/project-setup.md) and [templates/project-CLAUDE.md](templates/project-CLAUDE.md) |
| Writing skills | [authoring-skills.md](docs/authoring-skills.md): **the best-practice guide** |
| Writing agents | [authoring-agents.md](docs/authoring-agents.md) |
| Testing and CI | [testing-skills.md](docs/testing-skills.md) |
| Why it's built this way | [decisions/](docs/decisions/): 001 plugin + setup.sh, 002 one human gate, 003 risk tiers, 004 push hook, 005 verdict location |
| Background | [00 — Brief](docs/00-brief.md) · [01 — Research](docs/01-research-skill-anatomy.md) · [02 — Plan](docs/02-plan.md) |

## Develop

```bash
claude plugin validate plugins/devflow --strict && claude plugin validate . --strict
tests/push-gate.test.sh                  # push-gate hook tests (bash 3.2+)
tests/setup.test.sh [--with-plugin]      # setup.sh tests in a throwaway HOME
tests/run-evals.test.sh                  # run-evals.sh filter tests (stub claude, free)
tests/run-evals.sh [--all | --case X | --tag X]   # claude plugin eval suite (costs usage; --all needs Linux)
claude --plugin-dir plugins/devflow      # try local changes without installing
```

## License

MIT. See [LICENSE](LICENSE).
