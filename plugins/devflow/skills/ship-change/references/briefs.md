# Agent briefs for ship-change

Agents cannot see the conversation, so every brief must stand alone. Fill each `<…>`; paste content (plan text, findings, test output) in full rather than summarising it. Always include the worktree path and the report folder.

Contents: Common header · feature-architect · Plan review (tech-lead P1, regression) · pattern-coder · Fix round · Code review (tech-lead P2, regression) · Re-review · pr-gate · retrospective

## Common header (start every brief with this)

```
Worktree: <absolute path>          Branch: <work_branch, or current_branch before step 5>      Base: <start_sha, or base_ref before step 5>
Run report folder: <path>/.devflow/runs/<date>-<slug>/
Request (user's words): "<verbatim request>"
Risk tier: <tier> — <one-line reason>
Project rules: read CLAUDE.md / CLAUDE.local.md / AGENTS.md / CONTRIBUTING.md if present; they override defaults.
Test command: <command> (never-run list: <list or "none stated">)
```

## feature-architect (step 2, high-risk)

```
<common header>
Brief: <Goal / Context / Limits / Done when / Out of scope from 00-brief.md>
Decisions already made by the user: <list or "none">
Files, routes or areas involved: <list>
Return the plan in your standard output format. Put anything you cannot decide under Open Questions.
```

## Plan review (step 3)

tech-lead-reviewer:
```
<common header>
Phase: 1 (design and test plan review)
Brief (check that the plan proves every "Done when" item):
<full text of 00-brief.md>
Plan:
<full text of 02-plan.md>
Return your Phase 1 output. Verdict APPROVE / APPROVE WITH CHANGES / REJECT.
```

regression-reviewer (high-risk only):
```
<common header>
Review this PLAN before any code exists: list the contracts it would change, find every current caller and consumer, and say which would break.
Brief:
<full text of 00-brief.md>
Plan:
<full text of 02-plan.md>
Return your standard Regression Review; "before" is the current HEAD.
```

## pattern-coder (step 5)

```
<common header>
Approved plan (approved by the user on <date>):
<full text of 02-plan.md including revisions>
User's answers to open questions: <list or "none">
Files already changed in the working tree that belong to this change (included_files): <list or "none">; build on them, do not redo them.
Plan-review findings to honour: <IDs and text, or "none">
Do not commit, push, stash, reset or check out; the orchestrator handles git.
Return your Implementation Report. List NEW files separately from changed files.
```

## Fix round (steps 6, 7, 8): resume the same pattern-coder

```
Fix round <n> of <max> — <tests failed | code review | pr-gate>.
Fix only these, nothing else:
<for tests: the command and the failing output, verbatim (last ~80 lines)>
<for reviews: finding IDs with file:line, severity and the reviewer's text>
Re-run the checks on each file you touch and report only what changed. List every file you created, changed or deleted (both paths for a rename).
```

If the original pattern-coder can no longer be resumed, start a new one with the pattern-coder brief plus this fix-round block and the current `git diff HEAD --stat`.

## Code review (step 7)

tech-lead-reviewer:
```
<common header>
Phase: 2 (code review)
The change is uncommitted in the worktree: review `git diff HEAD` (new files are intent-to-add, so they appear there).
Approved plan: <path to 02-plan.md>
Implementation report:
<full text of 05-implement.md>
Test results (run by the orchestrator):
<command, pass/fail, and the output tail from 06-test.md, or "UNVERIFIED (<reason>)">
Return your Phase 2 output with finding IDs.
```

regression-reviewer (high-risk only):
```
<common header>
Diff baseline: dirty tree, use `git diff HEAD`.
Changed contracts the plan names: <list from 02-plan.md>
Return your standard Regression Review.
```

## Re-review (after a fix round)

```
<common header>
Re-review. Earlier findings: <IDs with text>.
Fix delta: <`git diff` of the files the fix round touched, or the file list>
Mark each ID CLOSED or OPEN with evidence, then review only the fix delta.
```

## pr-gate (step 8)

```
Worktree: <absolute path>
Request (user's words): "<verbatim request>"
Risk tier: <tier>
Branch: <work_branch> (one commit on top of <start_sha>; default branch <default_branch>)
Review the committed change: `git diff <start_sha>...HEAD`.
Earlier findings already fixed (verify they stay fixed): <code-review IDs and text, or "none">
Tests run: <command and result, or UNVERIFIED with reason>
Record your verdict file as your instructions say (`<worktree>/.devflow/pr-gate-verdict`), then reply.
```

## retrospective (step 9)

```
Worktree: <absolute path>
Incident: <what went wrong, in the user's words if they reported it>
Trigger: <loop limit at step N | CRITICAL finding after approval | user report>
What was asked: "<verbatim request>"   Tier: <tier>
What happened: <step-by-step summary with round counts>
Evidence: run report folder <path> (00-brief … 08-pr-gate), branch <work_branch>, commit <run_commit or "none">
The devflow agents in this run come from the devflow plugin (source repo: plugins/devflow/agents/<name>.md). Do not edit ~/.claude/agents/ copies for a lesson about a devflow agent: quote the proposed change to the devflow repo file in your report instead.
Find the PROCESS failure and encode one lesson as your instructions say. Do not commit.
```
