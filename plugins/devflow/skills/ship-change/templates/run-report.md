# devflow run: <slug>

State: <step 0 preflight | waiting for approval | step N <name> | stopped at step N — <reason> | stopped by user | done | done, retrospective run>
Started: <YYYY-MM-DD HH:MM>   Request: "<verbatim request>"

## Run facts
- Tier: <trivial | standard | high-risk> — <reason>
- Repo: <worktree path>   Default branch: <default_branch>   has_origin: <yes | no>
- current_branch at start: <branch>   preflight_head: <sha>
- base_ref: <origin/main | origin/<branch> | local branch>   pr_base: <branch or "none">
- Work branch: <work_branch or "not created yet">   start_sha: <sha>
- run_commit: <sha or "none">   pushed_sha: <sha or "none">
- included_files: <paths already changed before the run that belong to it, or "none">
- run_files: <every path the run created, changed or deleted, both paths for renames>
- Approved: <YYYY-MM-DD HH:MM by the user, or "not yet">
- Test command: <command> (source: <CLAUDE.md | inferred and confirmed by user>)
- Never-run list: <list or "none stated">

## Rounds used
| Loop | Used / max |
|---|---|
| Plan revise | 0 / 2 |
| Test fix | 0 / 2 |
| Code-review fix | 0 / 2 |
| pr-gate fix | 0 / 1 |
| pr-gate verdict re-run | 0 / 1 |

## Timeline
| Step | Result | File |
|---|---|---|
| 1 Intake | | 00-brief.md |
| 2 Plan | | 02-plan.md |
| 3 Plan review | | 03-plan-review.md |
| 4 Approval | <approved by user at … / waiting / stopped> | — |
| 5 Implement | | 05-implement.md |
| 6 Test | | 06-test.md |
| 7 Code review | | 07-code-review.md |
| 8 pr-gate | | 08-pr-gate.md |
| 8 PR | <url or compare link> | — |
| 9 Retrospective | <not needed / done> | 09-retrospective.md |

## UNVERIFIED
- <item — reason — post-deploy check>

## Deploy needs
- <migrations, flags, config keys, order — or "none">
