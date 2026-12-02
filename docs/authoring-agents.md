# Authoring agents

For anyone adding or changing an agent in `plugins/devflow/agents/`. Skills are covered in [authoring-skills.md](authoring-skills.md).

## Frontmatter

```yaml
---
name: regression-reviewer          # kebab-case; used as devflow:regression-reviewer
description: Use after a change … to detect regressions … Read-only; reports only "did this break something that worked".
model: sonnet                      # sonnet | opus | haiku | fable | full id | inherit
effort: high                       # low | medium | high | xhigh | max
color: red
tools: Read, Grep, Glob, Bash      # or disallowedTools: Agent
---
```

- **`description` decides when Claude picks the agent.** State the task shape and the boundary ("Read-only", "never code").
- **`model` + `effort` is the routing decision.** Skills and the main session never override it. Change it here, and every caller follows.

  | Agent shape | model / effort |
  |---|---|
  | Planning and design review (expensive mistakes) | opus / high |
  | Tracing, implementing | sonnet / high |
  | Gates and retros | sonnet / medium |

- **Limit tools to the job.** Reviewers get `Read, Grep, Glob, Bash` and no edit tools. Implementers get `disallowedTools: Agent`, so they can't fan out.
- **Plugin agents ignore `permissionMode`, `mcpServers`, `hooks` and `initialPrompt`.** Don't rely on them.
- **Name clash.** An old copy at `~/.claude/agents/pr-gate.md` loads next to the plugin's `devflow:pr-gate` under the bare name. Anything that asks for `pr-gate` (a CLAUDE.md rule, or Claude's own pick) then gets the stale copy. `setup.sh` offers to move such copies out of the way, and `./setup.sh --check` lists them. In link mode the names are bare, so a project's `.claude/agents/<name>.md` takes precedence over the user-level link.

## Body structure that works

Every devflow agent follows the same order:
1. **Role and boundary** in two or three sentences: what it does, what it never does (edit, commit, deploy, read secrets).
2. **Input:** "You cannot see the conversation. Expect: …". List what the caller must pass. Say what to do when something is missing (stop and return a question; never guess).
3. **Learn the project first:** read `CLAUDE.md`, `AGENTS.md`, `CONTRIBUTING.md`. Their rules override the agent.
4. **Procedure:** numbered steps.
5. **Output format:** a fixed template. Callers parse it, so treat it as a contract.
6. **Principles:** three to five short lines.

## Output is a contract

The ship-change skill decides from these outputs. If you change one, update the "Reading reviewer results" table in `skills/ship-change/SKILL.md` and the briefs in `references/briefs.md` in the same PR.

| Agent | What callers read |
|---|---|
| feature-architect | Sections 0–10, especially **Risk tier** and **Open Questions** |
| tech-lead-reviewer | `### Verdict: APPROVE / APPROVE WITH CHANGES / REJECT / REQUEST CHANGES`, and findings tagged `[CRITICAL]`, `[HIGH]` and so on |
| regression-reviewer | `[BREAKING]` / `[SILENT BREAK]` with `confidence`, and `Regression Risk: …` |
| pattern-coder | The `## Implementation Report` sections. NEW files are listed separately. |
| pr-gate | The last line, `PUSH: allowed` or `PUSH: blocked (…)`, and the verdict file `<sha> <verdict>` at `<worktree top>/.devflow/pr-gate-verdict`, which the push-gate hook and ship-change read (the older `.git` location still works when the new file does not exist) |
| retrospective | The `### Lesson Encoded` → `Where:` lines, which list every file it changed, including outside the repo |

## Evidence rules (shared by all reviewers)

- Report only checks actually run. Anything else is `UNVERIFIED (<reason>)`.
- Each finding gives `file:line`, a concrete failure scenario, a severity, and `VERIFIED` or `SUSPECTED`.
- Read the consumer, schema or library before claiming anything about it.
- "No issues found" is a valid result. Say it plainly.

## Checklist before a PR

- [ ] The description states the task shape and the boundary
- [ ] model/effort chosen on purpose; tools narrowed
- [ ] The Input section lists everything the caller must pass
- [ ] The output template is unchanged, or the SKILL.md table and briefs are updated with it
- [ ] `claude plugin validate plugins/devflow --strict` passes; the eval suite is re-run if a pipeline agent changed
