# Set up a project for devflow

For teams adopting `/devflow:ship-change` in a repo. devflow works without any of this. But the agents can't ask questions after you approve the plan, so every fact they would otherwise guess should be written down where they read it.

## 1. Add project facts to `CLAUDE.md`

Every devflow agent reads the project's `CLAUDE.md`, `CLAUDE.local.md`, `AGENTS.md` and `CONTRIBUTING.md` first, and their rules override the agent's. Copy [templates/project-CLAUDE.md](../templates/project-CLAUDE.md) into your `CLAUDE.md` and fill it in.

| Line | Who uses it | Without it |
|---|---|---|
| `Test command:` | ship-change steps 6 and 8 | Claude infers it from `package.json`, `Makefile` or CI, and asks you to confirm at intake |
| Targeted tests, lint, type check | pattern-coder, pr-gate | Only the full suite runs; lint is skipped or guessed |
| **Never run here** | Every agent, and step 6 | Defaults only: no deploys, real migrations, external services or package installs |
| **Consumers of this repo** | regression-reviewer, feature-architect | Only callers inside this repo are traced, so a broken mobile client is missed |
| Branches and commits | ship-change step 8 | `feat/<slug>`, and a commit message in the style of `git log` |
| **Pre-push review** | pr-gate | pr-gate uses its default checks (secrets, debug leftovers, tests, linters) |
| Known traps | tech-lead-reviewer, regression-reviewer | Reviewers find the traps the hard way |

The rows in bold matter most for high-risk changes.

## 2. Let reviewers read the consumers

regression-reviewer can only trace callers it can read. If clients live in other repos, clone them next to this one and name their paths under **Consumers**. For example, with `../mobile-app` and `../admin-web`, it will grep them. If they can't be cloned, name what they read (endpoints, fields, events), and the reviewer will flag changes to those as UNVERIFIED instead of passing them.

## 3. Turn it on for the team

```bash
./setup.sh --scope project --project <repo>     # from your devflow clone
git -C <repo> add .claude/settings.json CLAUDE.md && git -C <repo> commit -m "Enable devflow"
```
See [install-and-update.md](install-and-update.md#roll-out-to-a-team-repo).

## 4. Override an agent for this project (optional)

Plugin agents are namespaced. A copy at `.claude/agents/pr-gate.md` does not replace `devflow:pr-gate`: it shows up next to it as a separate agent named `pr-gate`. To make ship-change use your copy, say so in `CLAUDE.md`, because project rules win: "devflow: use the project agent `pr-gate` instead of `devflow:pr-gate`." Use this sparingly:
- Typical reason: a different `model:` or `effort:`, for example pr-gate on opus for a payments repo.
- Prefer putting project rules in `CLAUDE.md`. All agents read it, and it doesn't drift from plugin updates.
- A copy no longer gets plugin updates. Keep its output format intact (see [authoring-agents.md](authoring-agents.md#output-is-a-contract)), because ship-change parses it. A pr-gate copy must still write the verdict file the push hook reads: `<worktree top>/.devflow/pr-gate-verdict`. A copy that is not updated yet (it writes under `.git/`) can be outranked by an earlier `devflow:pr-gate` verdict for the same commit, so update the copy, or delete `.devflow/pr-gate-verdict` before using the old copy.

In link mode the names are bare, so a project agent with the same name does take precedence over the linked one in `~/.claude/agents/`.

## 5. Pre-push procedure (optional)

If your team has a pre-push checklist, put it in a file (for example `docs/ai/pre-push-review.md`) and point to it from `CLAUDE.md`. pr-gate follows it exactly and adds no steps of its own. It must still end with `PUSH: allowed` or `PUSH: blocked (…)`, and write the verdict file (`<worktree top>/.devflow/pr-gate-verdict`), because the push hook reads it.

## 6. Keep run state out of git

Nothing to do: `.devflow/` ignores itself. If your repo has a strict "no untracked files" CI check, add `.devflow/` to `.gitignore` too.
