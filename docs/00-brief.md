# 00 — Brief: a reusable "dev workflow" skill repo

Status: approved · Date: 2026-12-02 · Owner: Steven Nguyen

This file turns the original 9-line idea (a screenshot of a prompt) into a complete brief. It has these sections: goal, context, limits, output, done, open questions. The research is in [01-research-skill-anatomy.md](01-research-skill-anatomy.md). The build plan is in [02-plan.md](02-plan.md).

---

## 1. The original idea (from the screenshot)

```
tell what
claude come out plan
2 reviewer will review the plan
approve
claude change thing and write unit test
claude test
2 reviewer will review the plan
pr-gate will start to review PR before create (combine to 1 commit)
if something wrong retrospective will understand and improve the session to prevent same problem again
```

### What each line means, and who already does it

Every step except "approve" and "claude test" already has an agent in `~/.claude/agents/`. The repo's real job is to **chain them**, **gate them** and **ship them**.

| # | Line in the image | Meaning | Done by (exists today) | Gap |
|---|---|---|---|---|
| 1 | tell what | The user describes the task | User | No structure: goal, limits and done-criteria are often missing |
| 2 | claude come out plan | Write an implementation plan, no code | `feature-architect` (opus, high) | Built for high-risk changes only. Small tasks would overpay. |
| 3 | 2 reviewer will review the plan | Two independent plan reviews | `tech-lead-reviewer` Phase 1 + `regression-reviewer` (on the plan) | No rule for merging their findings or capping the revise loop |
| 4 | approve | A human approves the reviewed plan | User | No mechanism: needs plan mode or AskUserQuestion |
| 5 | claude change thing and write unit test | Implement with tests first | `pattern-coder` (sonnet, high, TDD) | None |
| 6 | claude test | Run the project's tests | Main session | **Not defined.** pattern-coder runs targeted checks only. Who runs the full suite, and with which command? |
| 7 | 2 reviewer will review the plan | **Typo in the image: this is the CODE review** (decided) | `tech-lead-reviewer` Phase 2 + `regression-reviewer` on the diff | No fix-loop limit |
| 8 | pr-gate … (combine to 1 commit) | Squash to one commit, run the pre-push review, push, open the PR | `pr-gate` (sonnet, medium) | Squash, push and PR steps are not written down. The gate is advisory and nothing blocks a push. |
| 9 | if something wrong retrospective … | Root-cause the process failure and encode one lesson | `retrospective` (sonnet, medium) | Trigger undefined: only when the user reports a problem? |

### Problems the image does not address

1. **Cost.** Running a 6-agent pipeline on a one-line fix wastes tokens. The pipeline needs risk tiers.
2. **Failure paths.** It doesn't say what happens when tests fail at step 6, reviewers reject at step 7, or pr-gate blocks at step 8.
3. **Loops.** The revise and fix loops have no limit, so a pipeline can cycle forever.
4. **Background agents.** Subagents start in the background by default. Each step needs the previous result, so the skill must make Claude wait.
5. **Enforcement.** Text in a skill cannot stop `git push`. Only a PreToolUse hook can.
6. **Source of truth.** The 6 agents live only in `~/.claude/agents/` on one machine. They need to move into the repo.

---

## 2. Completed prompt

> Use this as the canonical request when building the repo with Claude.

**Goal**
Build a git repo, `claude-skills`, that packages a reviewed, test-first development workflow. The workflow runs plan, plan review, approval, implement plus tests, test, code review, squash, pre-push gate, PR, and retrospective. Any project can install it with one command and run it with one slash command.

**Context**
- 6 agents already exist and work: `feature-architect`, `tech-lead-reviewer`, `regression-reviewer`, `pattern-coder`, `pr-gate`, `retrospective`. Each sets its own `model` and `effort` in frontmatter.
- The `ai-task-router` skill and a UserPromptSubmit hook already exist in `~/.claude/`.
- `pr-gate` already writes its verdict to `$(git rev-parse --git-path pr-gate-verdict)`, so a hook can read it.
- Projects vary (Ruby, JS and others). Each project's `CLAUDE.md` or `AGENTS.md` overrides the generic agents.

**Decisions already made**
- Repo: a new GitHub repo, `claude-skills`. The current `origin` (`ruby-best-practice.git`) gets repointed.
- Install: **plugin marketplace + `setup.sh`** (both).
- Step 7 reviews the **code diff**: tech-lead Phase 2 plus regression-reviewer, with a fix-and-re-review loop.
- Human gate: **after plan review only.** Everything after approval runs unattended until the PR is open or the pipeline stops on a failure.

**Limits (constraints)**
- Follow the official skill spec. Details are in [01-research](01-research-skill-anatomy.md).
- SKILL.md under 500 lines. Descriptions of 1,024 characters or less.
- Plugin and marketplace names must not start with `claude-`, `anthropic-` or `cc-plugin-`.
- Agents keep their own model and effort. The workflow never overrides them.
- No secrets in the repo. Hooks and scripts never read `.env*`.
- Never force-push a shared branch. Never merge the PR. A human merges.
- Max 2 revise rounds for the plan and 2 fix rounds for the code. After that, stop and ask the user.
- Must work on macOS (bash 3.2, BSD sed) and Linux.

**Output**
1. Repo with marketplace + plugin + `setup.sh` (layout in [02-plan](02-plan.md#2-repo-layout)).
2. Orchestrator skill (`/devflow:ship-change` or the chosen name) that runs the 9 steps.
3. The 6 agents and `ai-task-router`, moved into the repo as the single source.
4. PreToolUse hook that blocks `git push` unless pr-gate approved the current HEAD.
5. Docs: README, workflow, authoring guides, install and update, testing. See the doc plan in 02-plan §6.
6. Eval suite (`claude plugin eval`) that proves the skill triggers and calls agents in order.

**Done when**
- [ ] `claude plugin validate plugins/<name> --strict` passes.
- [ ] Fresh clone + `./setup.sh` on a second machine or user → `/devflow:ship-change` is listed and the 6 agents appear in `/agents`.
- [ ] `claude plugin marketplace add motorist-stevennguyen/claude-skills` + `claude plugin install …` works.
- [ ] Pushing without a pr-gate approval of HEAD is blocked by the hook. Pushing with one passes.
- [ ] Eval suite passes with `--ablation with-without`, showing the skill beats the no-skill baseline.
- [ ] Dry run on one real project: plan → approval → PR opened, with the review reports saved.
- [ ] README lets a teammate install it in under 5 minutes without asking anyone.

**Out of scope (v1)**
- Auto-merging PRs, CI integration, and Claude Approvals policies.
- Non-code workflows such as QA test-case drafting and FRD review.
- Windows support.

---

## 3. Decisions on the former open questions

All recommendations below were **accepted on 2026-12-02**.

| # | Question | Decision |
|---|---|---|
| Q1 | Plugin name (must not start with `claude-`) | `devflow`, which gives commands like `/devflow:ship-change` |
| Q2 | Risk tiers: does every task run the full pipeline? | **trivial**: main session plans and edits, user approves, tests, pr-gate. **standard**: main session plans, then 1 reviewer (tech-lead) for the plan and for the code. **high-risk**: feature-architect plus the full 2+2 reviews. The main session sizes the tier at intake (criteria in the ship-change skill), and any agent may raise it. |
| Q3 | Test command per project (step 6) | Read a `Test command:` line from the project's `CLAUDE.md` or `AGENTS.md`. Otherwise use the project's documented test script (package.json, Makefile, Rakefile, bin/, CI config), and confirm an inferred one with the user at intake, before the approval gate. |
| Q4 | Retrospective trigger | (a) The user reports a problem, (b) a CRITICAL finding appears after approval, or (c) the pr-gate request-changes count exceeds 1. Its edits are never committed by the run: the user sees each change (including files outside the repo) and decides. |
| Q5 | Branch and squash | The run always creates a new `feat/<slug>`, from `origin/<default>`, or stacked on the current branch if the user picks that. It never commits to an existing branch. Before pr-gate, all work becomes one commit on top of the branch start (`start_sha`). Never on `main`. |
| Q6 | Move the current `~/.claude/agents/*.md` into the repo and symlink back? | Yes. `setup.sh --user` backs up the originals, then symlinks them, so there is one source and no drift. |
| Q7 | Where review reports go | `.devflow/runs/<date>-<slug>/` in the project, ignored by its own `.gitignore`. Changed after the M2 dry run: `.claude/` writes are protected. |
