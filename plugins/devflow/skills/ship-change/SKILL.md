---
name: ship-change
description: Runs one code change from request to pull request through a reviewed, test-first pipeline — sizes the risk, writes a plan, has it reviewed, waits for the user's approval, implements with unit tests, runs the project's tests, has the diff reviewed, squashes to one commit, runs the pre-push gate, pushes and opens a PR, and starts a retrospective when the pipeline fails. Use when the user asks to "ship", "plan, review and PR", "run the full workflow", "devflow" or "ship-change" a feature, fix or refactor, or wants a change planned and reviewed before any code is written. Not for questions, explanations or edits the user wants made directly without review.
argument-hint: <what to change> | resume <slug> [approve]
---

# Ship a change: plan → review → approve → implement → test → review → gate → PR

You are the orchestrator. The devflow agents do the planning, coding and reviewing; you brief them, run the tests, keep the state and talk to the user.

## Rules for the whole run

1. **Agent names.** Use the agents as they appear in your agent list: `devflow:<name>` when devflow is installed as a plugin, `<name>` when it was installed by `setup.sh --mode link`. Never pass a `model` or `effort` override: each agent's frontmatter is its routing.
2. **Agents cannot see this conversation.** Every brief is self-contained. Use the templates in [references/briefs.md](references/briefs.md): read that file once at step 1.
3. **Wait for every agent.** Do not start a step until the previous step's agents have returned. Where a step runs two reviewers, send both Agent calls in one message and wait for both results.
4. **One human gate: plan approval (step 4).** Before it, ask the user anything you need. After it, run unattended until the PR is open or a stop condition is hit. Anything that would change the approved plan (a tier raise, a behaviour-affecting open question, a new file outside the plan) re-opens step 4 instead of continuing. Never merge the PR.
5. **Loop limits.** Counters live in the run report and survive `resume`. When a limit is hit, stop, report, and go to step 9. A run stopped on a limit continues only when the user's own message says how.

   | Loop | Max fix rounds | Counts |
   |---|---|---|
   | Plan revise (step 3) | 2 | each re-review |
   | Test fix (step 6) | 2 | each failing test run in step 6 |
   | Code-review fix (step 7) | 2 | each fix round, including the test re-runs inside it |
   | pr-gate fix (step 8) | 1 | each fix round, including the test re-runs inside it |
   | pr-gate verdict re-run ([git-ship.md §4](references/git-ship.md#4-verify-the-pr-gate-verdict)) | 1 | each extra pr-gate run because the verdict file did not match HEAD |

6. **Git safety.** Follow [references/git-ship.md](references/git-ship.md) exactly for every git command (low freedom). The run always works on a NEW branch it creates. It never commits to an existing branch, never touches commits made before the run, never uses `git add -A`, never plain `--force`, and never pushes any branch but its own.
7. **Evidence.** Report only checks you or an agent actually ran. Everything else is UNVERIFIED, with the reason.
8. **State.** One folder per run: `.devflow/runs/<YYYY-MM-DD>-<slug>/`. The slug is kebab-case, `[a-z0-9-]`, at most 40 characters, and unique: append `-2`, `-3`… if the folder or branch exists. Save each step's output as `NN-<step>.md`; a repeat round gets a suffix (`03-plan-review-r2.md`) so nothing is overwritten. Keep `run-report.md` (from [templates/run-report.md](templates/run-report.md)) current, including `State:`, the counters and `run_files`. Never keep run state under `.claude/` or `.git/`: Claude Code protects those folders, so writes there prompt or fail. This includes the commit message, the PR body and the pr-gate verdict.
9. **Project rules win.** The project's `CLAUDE.md`, `CLAUDE.local.md`, `AGENTS.md` and `CONTRIBUTING.md` override this skill where they conflict, such as branch naming, commit format, test commands or a pre-push procedure.

## Resume

If `$ARGUMENTS` starts with `resume <slug>`:
1. Find `.devflow/runs/*-<slug>/run-report.md`. If several match, list them and ask which.
2. Re-run the preflight ([git-ship.md §0](references/git-ship.md#0-preflight)) and the resume check ([§6](references/git-ship.md#6-resume-check)). On a mismatch, stop and tell the user what changed.
3. Report `State:` in one line and continue from that step, with the counters as recorded.

`resume <slug> approve` counts as the step-4 approval only when the word `approve` comes from the user's own message and the run is waiting at step 4. Otherwise start at step 0 with `$ARGUMENTS` as the request.

## Step 0 — Preflight

Run [git-ship.md §0](references/git-ship.md#0-preflight). Stop and ask the user if a check fails. Record `default_branch`, `base_ref`, `has_origin`, `preflight_head` and any `included_files` in the run report.

Find the test command, in this order: a `Test command:` line in the project's `CLAUDE.md` or `AGENTS.md`; the project's documented test script (`package.json` scripts, `Makefile`, `Rakefile`, `bin/` scripts, CI config). If you had to infer it, confirm it with the user in step 1, because nobody can be asked after step 4. Note any "never run" list in the project's instructions.

## Step 1 — Intake

Turn the request into a brief: **Goal, Context, Limits, Done when, Out of scope**. Read only what you need to fill it. If the request lacks a done-when or a deciding fact, ask at most 3 questions in one AskUserQuestion call; include the branch question from §0 and the test-command confirmation in the same call when needed. If AskUserQuestion is unavailable (non-interactive run), write the questions under **Open questions** in the brief with your assumed answer, and show them at step 4, where the run stops anyway. Pick the slug, create the run folder (§0 shows how) and save `00-brief.md`.

**Already implemented?** If the requested change already sits in the working tree (for example, Claude edited the files earlier in this session and the user now says "ship this"), those files are `included_files`. The plan in step 2 describes that change, and step 5 only adds missing tests.

Size the risk, then save the tier and the reason in the run report:

| Tier | When | Plan by | Plan review | Code review |
|---|---|---|---|---|
| **high-risk** | Changes what clients, other services or repos receive; schema migration; auth, permissions or data exposure; background jobs or schedules; money or payments; cross-repo contracts | `feature-architect` | `tech-lead-reviewer` Phase 1 ∥ `regression-reviewer` | `tech-lead-reviewer` Phase 2 ∥ `regression-reviewer` |
| **standard** | Anything else that changes behaviour | You (format below) | `tech-lead-reviewer` Phase 1 | `tech-lead-reviewer` Phase 2 |
| **trivial** | At most 2 files, no behaviour change for any caller: typo, comment, docs, test-only, or a config value that a grep shows nobody reads | You, in 3–5 lines | none | none (pr-gate still runs) |

Never trivial: dependency or lockfile changes, CI/CD or deploy files, Dockerfiles and infra, env keys and feature flags, migrations, security or auth config, user-visible strings that clients may match on. When unsure between two tiers, take the higher one.

**Tier raises.** A reviewer may raise the tier. Before step 4, add the steps the new tier needs and continue. After step 4, stop and re-open step 4 with the reason and a revised plan.

## Step 2 — Plan

- high-risk: brief `feature-architect`. Its Open Questions go to the user in step 4.
- standard: write the plan yourself with these sections: **Risk tier and why · Requirements, open questions, assumptions · Test cases (file, case, how it fails today) · Implementation (exact files, config keys, copy keys) · Verification (each done-when item and its proof)**.
- trivial: 3–5 lines naming the files, the change and the check that proves it.

Save as `02-plan.md`. The plan names every file to change (plus `included_files`). For every done-when item it names the proof: a test, a static check or a post-deploy check.

## Step 3 — Plan review

Run the reviewers the tier names, in parallel, with the plan-review briefs (they include `00-brief.md`). Merge the findings into `03-plan-review.md` with IDs (P1, P2, …), severity and the reviewer that raised each. Read each reviewer's result with **Reading reviewer results** below.

- Not blocking: go to step 4.
- Blocking: revise the plan (for high-risk, resume `feature-architect` with the finding IDs) and re-review. After 2 revise rounds, take the open findings to the user in step 4.

### Reading reviewer results

| Reviewer | Blocking when | Not blocking when |
|---|---|---|
| tech-lead-reviewer | Verdict REJECT or REQUEST CHANGES, or any HIGH/CRITICAL finding | APPROVE, or APPROVE WITH CHANGES after you applied every change |
| regression-reviewer | `Regression Risk: HIGH` or `CRITICAL`, or any `[BREAKING]` / `[SILENT BREAK]` with confidence ≥ 80 | Risk NONE/LOW/MEDIUM and only `[LIKELY SAFE]` items or items below confidence 80 (list these in the findings file) |
| pr-gate | Last line `PUSH: blocked (…)`, or verdict Request changes | `PUSH: allowed` |

## Step 4 — Approval (the human gate)

Show the user, in chat: the tier and why, the plan's files and approach in at most 15 lines, the test strategy, open findings or questions, whether a push and PR are possible (`has_origin`), and the path to `02-plan.md`. Then ask with AskUserQuestion: **Approve** / **Change the plan** (they say what) / **Stop**.

- Approve: record it in the run report with the time, and continue.
- Change: revise. A change to files, contracts, tests or tier goes back to step 3. A wording-only change comes straight back here.
- Stop: set `State: stopped by user` and end.
- AskUserQuestion is unavailable or denied (non-interactive run): set `State: waiting for approval`, print the plan summary and the command `/devflow:ship-change resume <slug> approve`, and end the turn.

## Step 5 — Implement with unit tests

Create the work branch ([git-ship.md §1](references/git-ship.md#1-work-branch)). Brief `pattern-coder` with the approved plan, the user's answers, `included_files` and the test command. It writes tests first and returns an Implementation Report; save it as `05-implement.md`. Add every path it lists (new, changed, deleted, and both paths of a rename) to `run_files`, which starts as `included_files`.

- Open questions in its report that change behaviour: the plan was wrong. Stop and re-open step 4.
- Then run [§2](references/git-ship.md#2-make-new-files-visible-to-reviewers) so reviewers see new files in `git diff HEAD`. Run §2 again after every fix round.

For the trivial tier you may make the edit yourself instead of using pattern-coder, but still add or update a test when behaviour is pinned by one.

## Step 6 — Run the tests

Run the project's test command yourself: the targeted tests for the changed code first, then the full suite whenever it can run here, unless the project's instructions forbid it. Respect the never-run list: no deploys, real migrations, real external services or package installs. Save the commands and the tail of the output in `06-test.md`.

- Pass: go to step 7.
- Fail: resume `pattern-coder` with the fix-round brief and the failing output, then re-run. After 2 failing fix rounds, stop and go to step 9.
- The suite cannot run here: write `Tests: UNVERIFIED (<reason>)`, run what can run (syntax, lint, type check), and tell the reviewers.

## Step 7 — Code review

Run the reviewers the tier names, in parallel, on the uncommitted diff (`git diff HEAD`), with the code-review briefs, the implementation report and the test results. Merge findings into `07-code-review.md` with IDs (C1, C2, …), read with **Reading reviewer results**.

- Not blocking: go to step 8.
- Blocking: one fix round = resume `pattern-coder` with the finding IDs, run §2, re-run the targeted tests, then re-review the fix delta (re-review brief). After 2 fix rounds, if any reviewer is still blocking, stop and go to step 9, whatever the severity.

## Step 8 — Commit, gate, push, PR

1. **Final test run.** Run the full suite once more on the final tree (or record UNVERIFIED). A failure here counts as a code-review fix round.
2. **One commit:** [git-ship.md §3](references/git-ship.md#3-one-commit). Write the message to `commit-msg.txt` in the run folder. Match the project's commit style and add the session's attribution trailer.
3. **pr-gate:** brief `pr-gate` (pre-push brief). Save its reply as `08-pr-gate.md`.
   - Blocking: one fix round (resume `pattern-coder`, run §2, re-run the full suite, redo §3), then pr-gate again. Blocking a second time: stop and go to step 9.
4. **Verify the verdict** with [§4](references/git-ship.md#4-verify-the-pr-gate-verdict) before any push. The devflow plugin's push-gate hook checks the same files in the same order (`.devflow/pr-gate-verdict`, then the old git-directory file) and blocks the push if the verdict does not match; never try to get around it. Only pr-gate writes `.devflow/pr-gate-verdict`; never create, edit or delete it yourself.
5. **Push and open the PR** with [§5](references/git-ship.md#5-push-and-open-the-pr). Without `origin`, stop after the commit and give the user the branch name. Write the PR body to `pr-body.md` in the run folder: the brief's goal, the plan summary, tests run (verbatim commands and results), review verdicts, UNVERIFIED items and deploy needs from the implementation report. Never merge.

## Step 9 — Retrospective (only when something went wrong)

Run it when a loop limit was hit (steps 3, 6, 7, 8), when a CRITICAL finding appeared after the plan was approved (the plan missed it), or when the user says something in this run went wrong.

Brief `retrospective` with the incident summary (retrospective brief). Save its report as `09-retrospective.md`. Do not commit its edits as part of this run. Show the user every place it changed, using the report's **Where** lines (this includes files outside the repo, such as `~/.claude/…`), and ask whether to keep them. To undo one, revert only the lines it quotes, never the whole file.

## Finish

Set `State:` to exactly one of: `done` (PR open or local commit made, no retrospective), `done, retrospective run` (PR open, retrospective after a CRITICAL), or `stopped at step N — <reason>`. Then give a short summary in chat: PR URL (or why there is none), tier, rounds used, tests run and their result, UNVERIFIED items, deploy needs, and the run-report path.
