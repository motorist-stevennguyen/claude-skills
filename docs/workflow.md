# The ship-change workflow

For developers using `/devflow:ship-change`. The skill itself is the source of truth: [SKILL.md](../plugins/devflow/skills/ship-change/SKILL.md). This page explains what you'll see and what you decide.

## Start, approve, resume, stop

```
/devflow:ship-change add rate limiting to the login endpoint
/devflow:ship-change resume <slug> approve     # approve a run that stopped at the gate
/devflow:ship-change resume <slug>             # continue a run that stopped for another reason
/devflow:retro <what went wrong>               # retrospective on demand
```

After `setup.sh --mode link` the names are bare: `/ship-change`, `/retro`.

You decide **once**: at step 4, after the plan has been reviewed. Before that, Claude may ask up to 3 questions. After you approve, the run goes on alone until the PR is open or a limit stops it. It never merges.

To stop a run, answer **Stop** at the gate, or interrupt the session. Nothing is pushed before pr-gate approves in step 8. A run stopped earlier leaves at most a local `feat/<slug>` branch: uncommitted changes, or its one commit if it stopped at pr-gate. Your original branch is untouched.

## The steps

| # | Step | Who | What you see |
|---|---|---|---|
| 0 | Preflight | Claude | Checks the repo, default branch, `origin`, dirty files, test command |
| 1 | Intake + risk tier | Claude | Up to 3 questions; the tier and why |
| 2 | Plan | `feature-architect` (high-risk) or Claude | `02-plan.md` |
| 3 | Plan review | `tech-lead-reviewer` ∥ `regression-reviewer` (by tier) | Findings P1, P2 …; up to 2 revise rounds |
| 4 | **Approval** | **You** | Summary, test strategy, open findings → Approve / Change / Stop |
| 5 | Implement + unit tests | `pattern-coder` on a new `feat/<slug>` branch | Tests first, then code |
| 6 | Test | Claude runs the project's test command | Up to 2 fix rounds |
| 7 | Code review | `tech-lead-reviewer` ∥ `regression-reviewer` on the diff | Findings C1, C2 …; up to 2 fix rounds |
| 8 | 1 commit → pr-gate → push → PR | Claude + `pr-gate` | One commit; the push hook checks pr-gate's verdict; PR URL |
| 9 | Retrospective | `retrospective` | Only when something went wrong. You choose whether to keep its edits. |

## Risk tiers: how much review a change gets

| Tier | When | Reviews | Rough cost |
|---|---|---|---|
| trivial | ≤ 2 files, no behaviour change (typo, docs, test-only, an unread config value) | none, but pr-gate still runs | lowest: pr-gate only |
| standard | Any other behaviour change | tech-lead on the plan and on the code | medium: 2 opus reviews + sonnet implementer |
| high-risk | Changes what clients or other services receive, migrations, auth, jobs, money, cross-repo contracts | feature-architect plans; tech-lead ∥ regression-reviewer on the plan and on the code | highest: 5+ agent runs, 3 on opus |

Some changes are never trivial: dependencies and lockfiles, CI/deploy, Docker and infra, env keys and flags, migrations, auth config, strings clients may match on. When Claude is unsure, it takes the higher tier. A reviewer can raise the tier. After your approval, a raise re-opens the gate.

## Loop limits

| Loop | Max rounds |
|---|---|
| Plan revise | 2, then the open findings come to you at the gate |
| Test fix | 2 |
| Code-review fix | 2 |
| pr-gate fix | 1 |
| pr-gate verdict re-run (verdict SHA ≠ HEAD) | 1 |

When a limit is hit, the run stops with `State: stopped at step N — <reason>` and runs the retrospective. It continues only when you say how: `resume <slug>` plus your instruction.

## Where everything lands

```
.devflow/runs/<YYYY-MM-DD>-<slug>/
├── run-report.md        # State, tier, counters, branch, SHAs, files, timeline
├── 00-brief.md
├── 02-plan.md
├── 03-plan-review.md    # -r2 suffix for repeat rounds
├── 05-implement.md
├── 06-test.md
├── 07-code-review.md
├── 08-pr-gate.md
└── 09-retrospective.md  # only if step 9 ran
```

`.devflow/` contains a `.gitignore` of `*`, so it is never committed. It lives outside `.claude/` and `.git/` because Claude Code protects writes there.

## Git: what the run will and won't do

- **Will:** create a new branch `feat/<slug>` (or your project's naming), squash its work to **one commit**, push only that branch (any re-push uses an explicit-SHA lease), and open a PR (`gh`) or print a compare URL.
- **Won't:** commit to an existing branch, touch commits made before the run, use `git add -A`, force-push without a lease, push any other branch, or merge.
- **Files you already changed** before the run are listed at preflight, and you choose to include them or stop.
- **The push gate:** the plugin's hook blocks any `git push` Claude runs unless pr-gate approved that exact commit. See [README → The push gate](../README.md#the-push-gate).

## Non-interactive runs (`claude -p`, CI)

There's no one to ask, so the run writes its questions into the brief as **Open questions**, with the answers it assumed. It stops at step 4 with `State: waiting for approval` and prints the `resume … approve` command. Read the plan, then resume with approval in an interactive session.

## Your project's rules win

The skill reads `CLAUDE.md`, `CLAUDE.local.md`, `AGENTS.md` and `CONTRIBUTING.md`, and follows them where they conflict with the skill (branch names, commit format, test command, never-run list). See [project-setup.md](project-setup.md) for what to add.
