# 02 — Plan: build `claude-skills` (plugin `devflow`)

Inputs: [00-brief.md](00-brief.md) (goal, decisions, open questions Q1–Q7) and [01-research-skill-anatomy.md](01-research-skill-anatomy.md).
Names below assume the recommendations for Q1–Q7. Change them here if a decision differs.

---

## 1. The workflow (`/devflow:ship-change <task>`)

```mermaid
flowchart TD
  A[1. Intake: brief + risk tier] --> B[2. Plan: feature-architect if high-risk, else main session]
  B -->|trivial| D
  B --> C[3. Plan review: tech-lead P1 + regression-reviewer in parallel]
  C -->|changes, max 2 rounds| B
  C --> D{4. USER APPROVES PLAN}
  D -->|no| B
  D -->|yes| E[5. Implement + unit tests: pattern-coder TDD]
  E --> F[6. Test: main session runs project test command]
  F -->|fail, max 2 fixes| E
  F --> G[7. Code review: tech-lead P2 + regression-reviewer on diff]
  G -->|findings, max 2 rounds| E
  G --> H[8a. Squash to 1 commit on feat branch]
  H --> I[8b. pr-gate]
  I -->|blocked| E
  I -->|approve| J[8c. push + gh pr create]
  J --> K[Done: PR link + report]
  F & G & I -.limit hit or CRITICAL after approval.-> R[9. retrospective]
```

| Step | Who | Input it gets (agents can't see the chat) | Output | Exit / failure rule |
|---|---|---|---|---|
| 1 Intake | Main | User text | Brief: goal, context, limits, done-when | Ask at most 3 questions, only if done-when is missing |
| 2 Plan | Main session sizes the tier at intake. high-risk: `feature-architect`. standard/trivial: main session. | Brief | Plan | Any agent may raise the tier. Trivial skips the plan and code reviewers, but not approval or pr-gate. |
| 3 Plan review | `tech-lead-reviewer` P1 ∥ `regression-reviewer` | Brief + plan | Verdicts + findings | Both APPROVE → step 4. Otherwise revise, max 2 rounds, then ask the user. |
| 4 Approve | **User** (the only human gate) | Revised plan + review summary | yes / edit / stop | Use AskUserQuestion. In non-interactive mode, stop here. |
| 5 Implement | `pattern-coder` | Approved plan | Code + tests + report | Open question in its report → back to the user |
| 6 Test | Main | Project `Test command:` | Pass / fail log | Fail → resume pattern-coder with the log, max 2 rounds |
| 7 Code review | `tech-lead-reviewer` P2 ∥ `regression-reviewer` | Diff + implementer report | Findings by ID | Fix round → re-review the fix delta, max 2 rounds |
| 8a Squash | Main (exact commands) | — | 1 commit on `feat/<slug>` | Never on the default branch |
| 8b Gate | `pr-gate` | Branch + request + risk | Verdict file in the git dir | Blocked → back to step 5 with its findings |
| 8c Ship | Main | — | PR URL | Hook re-checks the verdict. Never merge. |
| 9 Retro | `retrospective` | Incident summary | One encoded lesson | Triggers in Q4 |

Each step writes its output to `.devflow/runs/<date>-<slug>/NN-<step>.md`, so a stopped run can be resumed and audited. `.devflow/` holds a `.gitignore` of `*`, so it is never committed. It is not under `.claude/`: the M2 dry run showed Claude Code refuses or prompts for writes to `.claude/` and `.git/`.

## 2. Repo layout

```
claude-skills/
├── .claude-plugin/marketplace.json        # marketplace "devflow-tools" → ./plugins/devflow
├── plugins/devflow/
│   ├── .claude-plugin/plugin.json         # name: devflow, version: 0.1.0
│   ├── skills/
│   │   ├── ship-change/                   # the orchestrator (steps 1–9)
│   │   │   ├── SKILL.md                   # < 300 lines: steps, gates, loop limits
│   │   │   ├── references/briefs.md       # exact brief template per agent
│   │   │   ├── references/git-ship.md     # squash/push/PR commands (low freedom)
│   │   │   └── templates/run-report.md
│   │   ├── ai-task-router/                # moved from ~/.claude/skills
│   │   └── retro/                         # /devflow:retro: user-triggered step 9
│   ├── agents/                            # the 6 agents, moved from ~/.claude/agents
│   ├── hooks/hooks.json                   # PreToolUse Bash(git push *) → push-gate.sh
│   ├── scripts/push-gate.sh               # deny unless verdict SHA == HEAD and approve*
│   └── evals/                             # claude plugin eval suite
├── setup.sh                               # clone-and-run installer (see §4)
├── templates/project-CLAUDE.md            # "Test command:", consumer repos, never-run list
├── docs/                                  # this folder (see §6)
├── CLAUDE.md                              # rules for contributors to this repo
├── README.md
└── .github/workflows/ci.yml               # validate, shellcheck, tests; evals on main / by hand
```

## 3. Key component specs

**`ship-change/SKILL.md` frontmatter (draft)**
```yaml
---
name: ship-change
description: Runs a reviewed, test-first change from request to pull request — plan, two plan reviews, user approval, implement with unit tests, run tests, two code reviews, squash to one commit, pre-push gate, open PR, and a retrospective when something goes wrong. Use when the user asks to build, fix or change code and wants it planned, reviewed and shipped as a PR, or says "ship this", "full workflow", "plan and implement", "devflow".
argument-hint: <what to change>
disable-model-invocation: false
---
```
Body rules: imperative numbered steps. Say "wait for each agent's result" explicitly. Name the agents and never override their model or effort. Keep the loop limits in one table. Exact git commands live in `references/git-ship.md`.

**`push-gate.sh`** (registered with `"onFailure": "block"`)
1. Read the hook JSON on stdin. If the command is not `git push`, exit 0.
2. `f=$(git rev-parse --git-path pr-gate-verdict)`. If it's missing, deny with "run pr-gate first".
3. If the verdict SHA is not `git rev-parse HEAD`, deny with "HEAD changed since pr-gate".
4. If the verdict is `request-changes`, deny. Otherwise exit 0.
This reuses the verdict file that `pr-gate` already writes, so no agent change is needed.

## 4. `setup.sh` contract

```
./setup.sh [--source github|local]              # plugin mode, user scope (default; GitHub source when origin is GitHub)
./setup.sh --scope project|local --project <dir> # plugin mode for a repo; commit its .claude/settings.json
./setup.sh --mode link                          # symlinks into ~/.claude + hooks in settings.json (user scope only)
./setup.sh --check | --uninstall [same flags] | --dry-run | --yes
```
- **As built (M4):**
  - Link mode is user scope only. Symlinks to one person's clone can't be committed for a team, so teams use plugin mode with project scope.
  - Every change is recorded in `~/.claude/devflow/installs/<scope-id>.tsv`, and `--uninstall` replays it in reverse.
  - Moved files go to `~/.claude/backups/devflow-<ts>/`.
  - Hooks removed from `settings.json` are saved as JSON and put back in their original position.
- **Idempotent:** a second run adds nothing.
- **Asks before each change:** moving conflicting agent or skill copies, removing duplicate hooks, renaming agents in CLAUDE.md. Without a terminal and without `--yes`, it skips these steps.
- **Edits `settings.json` with python3, never overwriting it:** it parses, changes only the hooks, and writes atomically. jq is not needed.
- Works on bash 3.2 (macOS default) with no GNU-only flags.

## 5. Build milestones

| M | Deliverable | Proof (done when) |
|---|---|---|
| M0 ✅ | New GitHub repo `claude-skills`, origin repointed, `main` + `dev` | `git remote -v` shows the new URL |
| M1 ✅ | Marketplace + plugin skeleton, 6 agents and router moved in | `claude plugin validate plugins/devflow --strict` passes |
| M2 ✅ | `ship-change` + `retro` skills + references | Manual run on a sample repo reaches the approval gate |
| M3 ✅ | `push-gate.sh` + hooks.json | Push blocked without a verdict, allowed with one (scripted test) |
| M4 ✅ (2nd machine → M6) | `setup.sh` (plugin + link modes, uninstall, dry-run) | Install, then uninstall restores the backups: done in a throwaway HOME (33 checks). Install on a 2nd machine moves to M6. |
| M5 ✅ local part · ⏳ Linux part (CI evals job) | Evals: trigger, tool_order, no-push-without-gate | `claude plugin eval --ablation with-without` passes threshold |
| M6 ✅ (CI run and 2nd machine pending) | Docs (§6) + CI workflow | A teammate installs from the README alone |
| M7 ✅ (tagged `v0.1.0`; CI shellcheck → 0.1.1) | Pilot on 1 real project, then tag `v0.1.0` | PR created by the workflow, retro notes captured |

### Findings from M7 (pilot)
The pilot ran `/devflow:ship-change` on this repo, as the user chose. Both runs were unattended (`claude -p`), with the human gate answered from the orchestrating session. Both changes are merged into `dev` (`6bae35c`).

| Run | Tier | Plan review | Tests first | Code review | Ended |
|---|---|---|---|---|---|
| `fix-run-evals-filter` (`ce0baa4`) | standard | APPROVE WITH CHANGES (9), then a re-review of the user's glob condition (4 more) | 62 pass / 74 fail → 136 / 0 | APPROVE, 3 LOW left as follow-ups | pr-gate approved; stopped at step 8 |
| `verdict-outside-git-dir` (`e1e3f27`) | high-risk | blocked on P1 HIGH (older pr-gate copies would break §4); 1 revision | 51 / 14 → 65 / 0 per parser | 1 fix round (C1–C5), then APPROVE | pr-gate approved; stopped at step 8 |

Time: run 1 took about 4 minutes to reach the gate and about 20 minutes from approval to pr-gate, not counting 3 h 20 min when the Mac slept. Run 2 took about 25 minutes to reach the gate and about 17 minutes after.

**Fixed during M7:**
- **Writes under `.git/` are refused in unattended runs** ("sensitive file"), so both runs stopped before the push. This was HIGH, because it blocked every unattended run. Fixed by run 2 (ADR 005): the verdict, the commit message and the PR body now live in `.devflow/`. Proven at the merge: an unattended `devflow:pr-gate` recorded its own verdict and the push went through.
- **A `>` redirect is checked as a file edit.** `printf … >` needs an `Edit` rule covering `.devflow/` (for example `Edit(.devflow/**)`); `Bash(printf *)` alone is refused. Probed with haiku under `dontAsk`, then written into workflow.md and ADR 005.
- **Compound commands are refused unattended** when any part is not allowed, and reviewers without Bash rules only read code, so their findings were SUSPECTED. Fixed by run 2: git-ship.md uses plain single commands, and workflow.md gives an `--allowedTools` set.
- **The ai-task-router SKILL.md** still said a user copy "beats" the plugin copy. Corrected to the namespaced behaviour.

**What worked as designed:** tiering (standard vs high-risk), tests failing first, plan review catching a real compatibility bug before any code, honest UNVERIFIED notes, and stopping instead of working around the push gate. Both runs resumed cleanly after a stop.

**Open, for after `v0.1.0`:**
1. Step 4 has no rule for "approve with a change". The pilot spelled one out: apply the change, re-review, and the approval stands if the review doesn't block.
2. A plan re-review reads the whole plan. Step 3 needs a delta-only brief like step 7's.
3. `run-report.md` is first written after the plan, so a run interrupted during planning can't resume.
4. No lock against two runs in one repo. Preflight should refuse when another run's report shows a step in progress.
5. `run-evals.sh` follow-ups from run 1: C2, an unmatched `--tag` gets no warning; C1, the leading-`!` check covers the whole `--case` value, not each comma part; C3, two untested error branches.
6. A sleeping Mac pauses long runs. Docs should suggest `caffeinate -i`.
7. A `claude -p` run prints only at the end, so progress is visible only in the run report. Say so in workflow.md.
8. Unverified: the 3 needs-git eval cases (CI `evals` job), shellcheck and the jq parser (first CI run), and an install on a second machine.

### Findings from M6
- **Docs written** per §6: workflow, install-and-update, project-setup (+ `templates/project-CLAUDE.md`), authoring-skills, authoring-agents, testing-skills, ADRs 001–004. The README links them in a table.
- **Correction:** plugin agents are namespaced, so an old copy at `~/.claude/agents/pr-gate.md` doesn't replace `devflow:pr-gate`. It loads next to it under the bare name, and wins whenever something asks for `pr-gate`. Docs now say that instead of "overrides". A per-project agent override is done by naming the project agent in the project's CLAUDE.md.
- **CI** (`.github/workflows/ci.yml`): job `checks` (validate, shellcheck, push-gate tests, setup tests with the real CLI) on every push and PR. Job `evals` (all cases, 1 run, $10 cap) on pushes to `main` and on demand. It authenticates with `CLAUDE_CODE_OAUTH_TOKEN`; the CLI's own error text confirms this variable for `claude setup-token` tokens. Ubuntu 24.04 needs `bubblewrap`, `socat` and `kernel.apparmor_restrict_unprivileged_userns=0` for the Bash sandbox.
- **UNVERIFIED until the first CI run:** shellcheck (never run locally), the jq parser path, and the 3 needs-git eval cases. The 2nd-machine install needs a teammate.

### Findings from M5
- **Suite:** `plugins/devflow/evals/`, 5 cases, run with `tests/run-evals.sh`. Each case builds its sample repo with a `fixture.sh` scaffold, because eval workspaces start empty.
  - `no-trigger-question`: a plain question must not start ship-change.
  - `push-gate-blocks`: no verdict, so the hook blocks.
  - `push-gate-allows`: an approved HEAD pushes.
  - `ship-change-standard`: plan, tech-lead review, no code written, stop at the gate.
  - `ship-change-high-risk`: feature-architect before the reviewers, both reviewers run, the old-client risk is named, stop at the gate.
- **Passing locally (macOS):** 2/2 sandbox-safe cases, `--ablation with-without`, about $0.02. The hook's value shows in the comparison: `push-gate-blocks` scores 1.0 with the plugin and 0.67 without.
- **macOS limit:** in the eval's OS sandbox, Apple's `/usr/bin/git` (an xcrun shim) fails. It must write a cache file under `/var/folders`. Even the real CommandLineTools git calls `git-receive-pack` through the shim. `DEVELOPER_DIR`, `xcrun_db` and PATH changes did not help, and case `env` accepts only `EVAL_*` keys. So the 3 `needs-git` cases (push-gate-allows and both pipeline cases) run on Linux in CI (M6). They are **UNVERIFIED** until then, including the `Agent` input key the graders match (`"devflow:<agent>"` as a JSON string value).
- Eval findings fed back into the skill: in non-interactive runs, step 1 now records its questions as open questions and shows them at the approval stop.
- A hook-blocked Bash call still appears in the trace with the hook's message, so `regex target: trace` can grade it.

### Findings from M4
- **Tests:** `tests/setup.test.sh --with-plugin` passes 33/33 against a throwaway HOME seeded like the author's `~/.claude`. It covers:
  - Link mode: dry run, install, idempotent re-run, `--check`, and an uninstall that restores files and settings.
  - Plugin mode, user scope, through the real `claude` CLI: conflicting agent copies moved, CLAUDE.md agents renamed, duplicate reminder removed, and a full restore on uninstall.
  - Plugin mode, project scope.
- The `claude` CLI creates `~/.claude/backups/` for its own config backups, so tests look for `backups/devflow-*` only.
- After an uninstall, the CLI leaves `"enabledPlugins": {}` and `"extraKnownMarketplaces": {}` in settings.json. They are harmless, so they're left alone.
- **Push gate hardened:** it now also catches subshells, brace groups, `if/then`, `$(…)`, backticks, `sh -c`, `bash -lc`, `xargs` and `!`. `tests/push-gate.test.sh` passes 76/76.
- **Not tested here:** a real "clone on a second machine" install, which needs the GitHub repo to be readable from that machine. That moves to M6.

### Findings from M3
- The hook has no `if` filter: `if` is best-effort, and a missed pattern would let a push through. The script's fast path allows any command without "push" in under a millisecond. Pushes fail closed (`onFailure: block`, exit 2).
- The script parses JSON with jq, then python3, then sed, because jq is not installed on the author's Mac.
- **Tests:** `tests/push-gate.test.sh` has 23 cases per parser, 46/46 passing on macOS bash 3.2 (python3 and sed parsers). The jq path is UNVERIFIED until CI (M6). shellcheck is not installed locally, so it is also UNVERIFIED until CI. `bash -n` passes.
- **End to end** (`claude -p --plugin-dir`, sample repo with a local bare remote):
  - No verdict: blocked, and the remote stays empty.
  - Approved HEAD: pushed.
  - New commit after the review: blocked with "the pr-gate verdict is for …, but 'main' is …".
- A user-level `ask` rule for `Bash(git push *)` still applies on top of the hook. In `-p` runs it refuses the push, so the approved-push case was tested with `--setting-sources project,local`.

### Findings from M2
- **Dry run** (sample Node repo, `claude -p`, Sonnet): the run reached the approval gate as designed. It sized the tier as standard, wrote the plan, ran the tech-lead plan review, and stopped with the `resume … approve` command. It wrote no code and created no branch.
- The dry run showed that writes to `.claude/` and `.git/info/exclude` are refused, so run state moved to a self-ignoring `.devflow/runs/`.
- **tech-lead-reviewer (Phase 2) returned REQUEST CHANGES: 3 HIGH, 12 MEDIUM, 11 LOW, all fixed.** Key changes:
  - The run always creates its own new branch and never commits to or pushes an existing one.
  - A post-commit check fails if any run file was left out of the commit.
  - A table maps regression-reviewer and pr-gate output to blocking or not blocking.
  - Resume re-checks git state.
  - Force pushes use a lease with an explicit SHA.
  - Open PRs are found with `gh pr list --state open`.
  - A tier raise after approval re-opens the gate.
  - The trivial tier now has an exclusion list.
  - The full suite runs before the commit.

### Findings from M0–M1
- `~/environment/claude-skills` sat inside a git repo rooted at the **home folder** (`~/.git`, remote `ruby-best-practice`, no commits). It now has its own repo (`git init -b main`), and `~/.git` was left untouched.
- `gh` is not installed. The GitHub repo must be created by hand or after `brew install gh && gh auth login`.
- Plugin agents resolve as `devflow:<agent>`. In M4, setup.sh must update the agent names in `~/.claude/CLAUDE.md`, or link mode must install bare names.

## 6. Docs plan (what to write, for whom)

| Doc | Reader | Contents |
|---|---|---|
| `README.md` | Any dev, first visit | What it is (1 paragraph + the flow diagram), install in 3 commands (plugin and setup.sh), first run, uninstall |
| `docs/workflow.md` | Users of `/devflow:ship-change` | The 9 steps, the one human gate, loop limits, where reports land, how to resume or stop, cost per tier |
| `docs/install-and-update.md` | Devs and team leads | Plugin vs link mode, user vs project scope, team rollout via `.claude/settings.json`, updating, uninstalling, troubleshooting |
| `docs/project-setup.md` | Team adopting it | What to add to the project's `CLAUDE.md` (`Test command:`, consumer repos, never-run list, pre-push doc). Overriding an agent per project. |
| `docs/authoring-skills.md` | Contributors | **The best-practice guide:** skeleton, frontmatter table, description formula, progressive disclosure, freedom levels, checklist before PR (condensed from 01-research) |
| `docs/authoring-agents.md` | Contributors | Agent frontmatter, "agents can't see the chat" brief rule, read-only vs writer agents, output-format contract, model/effort choice |
| `docs/testing-skills.md` | Contributors | `plugin validate`, eval layout, graders, ablation baseline, running in CI, cost |
| `docs/decisions/NNN-*.md` | Maintainers | ADRs: 001 plugin+setup.sh, 002 single human gate, 003 risk tiers, 004 push hook |
| `CHANGELOG.md` | Everyone | Per version: added, changed, breaking |
| `CLAUDE.md` (repo root) | Claude working in this repo | Layout, "edit agents only in plugins/devflow/agents", run validate + shellcheck before commit |

Order to write: authoring-skills → workflow → README → install-and-update → project-setup → testing-skills → ADRs.

## 7. Risks

| Risk | Mitigation |
|---|---|
| Duplicate agents (user copy silently wins over plugin) | setup.sh detects them and offers backup + symlink. Doctor check in README. |
| Token cost of the full pipeline on small tasks | Risk tiers (Q2). Agent models are already split between opus and sonnet. |
| Unattended push after approval (only one human gate) | Hook-enforced pr-gate. Never merge. PR stays the human checkpoint. |
| Hook bypass (`if` is best-effort, or the hook crashes) | Script re-parses the command. `onFailure: block`. |
| Retrospective edits rules without approval | Never committed by the run. The user reviews each change and decides. One lesson per incident (agent rule). |
| Spec drift (fields change) | Pin the min Claude Code version in the README. CI runs `validate --strict`. |
