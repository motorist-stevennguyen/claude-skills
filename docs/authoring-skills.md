# Authoring skills: best practice

For anyone adding or changing a skill in this repo, or building a new one for another project. It condenses the official guidance ([01-research](01-research-skill-anatomy.md), with sources) and the lessons we paid for while building devflow (the "Findings" sections in [02-plan](02-plan.md)).

Contents: 1 Decide if it should be a skill · 2 Skeleton · 3 Frontmatter · 4 The description · 5 The body · 6 Orchestrating agents · 7 State, files and git · 8 Testing · 9 Checklist before a PR

## 1. Decide if it should be a skill

| You want | Build |
|---|---|
| Knowledge or a procedure Claude should follow when a task matches | **Skill** (`skills/<name>/SKILL.md`) |
| A specialist with its own context, model, effort and tool limits | **Agent** ([authoring-agents.md](authoring-agents.md)) |
| Something that must happen, or must be blocked, whatever Claude decides | **Hook** (`hooks/hooks.json` + a script). Text in a skill can't enforce anything. |
| A fixed checklist a person runs | A doc, not a skill |

If a skill needs a guarantee, pair it with a hook. Example: `ship-change` says "verify the pr-gate verdict before pushing", and `push-gate.sh` enforces it.

## 2. Skeleton

```
plugins/devflow/skills/<name>/
├── SKILL.md            # required: frontmatter + instructions, < 500 lines (aim < 200)
├── references/         # read only when a step says so, one level deep
├── templates/          # files the skill copies or fills in
└── scripts/            # run, not read: deterministic work
```

- Name it in kebab-case, `[a-z0-9-]`, at most 64 characters. It must not contain `claude` or `anthropic`. Prefer verbs: `ship-change`, not `helper`, `utils` or `tools`.
- In a plugin, the skill is invoked as `/devflow:<name>`. After `setup.sh --mode link` it's `/<name>`. When a skill refers to its own agents, name them as they appear in the agent list, and say both forms once.
- Refer to bundled files with relative links from SKILL.md. In commands, use `${CLAUDE_SKILL_DIR}/scripts/x.sh`.

## 3. Frontmatter

```yaml
---
name: ship-change
description: <what it does + when to use it — see §4>
argument-hint: <what to change> | resume <slug> [approve]
---
```

| Field | Use when |
|---|---|
| `description` | Always. It's the trigger. |
| `argument-hint` | The skill takes arguments. Show the shapes. |
| `disable-model-invocation: true` | Only a person should start it: deploys, destructive actions. |
| `user-invocable: false` | Background knowledge Claude loads by itself and never needs in the `/` menu. |
| `allowed-tools` | It needs tools pre-approved for its turn. Keep the list narrow. |
| `model` / `effort` | Rarely. Prefer putting model and effort on agents. |
| `context: fork` | The whole skill can run in a subagent with no user interaction. Never use it for an orchestrator that needs approval. |

Unknown keys are ignored. Don't invent fields.

## 4. The description

Claude sees only the name and description when it decides whether to use a skill, and it tends to **under-trigger**. Use this formula:

> **What it does** (third person, concrete) + **when to use it** (the user's own phrases) + **when not to** (if a near-miss is likely).

From `ship-change`: "Runs one code change from request to pull request through a reviewed, test-first pipeline … Use when the user asks to "ship", "plan, review and PR", "run the full workflow" … Not for questions, explanations or edits the user wants made directly without review."

- Keep it to 1,024 characters or less (the stricter of the two documented limits). Every installed skill's description costs tokens on every turn.
- No time-sensitive facts, and no "Helps with X".
- Prove it with evals: one case that must trigger, and one near-miss that must not (`no-trigger-question`).

## 5. The body

1. **Concise.** Claude is already capable. Write only what it lacks: the order of steps, project facts, limits and traps.
2. **Imperative, numbered steps.** Give each step an exit rule: "Pass: go to step 7. Fail: … After 2 rounds, stop."
3. **Match freedom to fragility.**
   - High freedom (heuristics) for judgement: plan shape, review emphasis.
   - Medium freedom (templates) for reports and briefs.
   - **Low freedom (exact commands)** for anything that can lose work: git, file moves, pushes. `ship-change` keeps every git command in `references/git-ship.md`.
4. **Progressive disclosure.** SKILL.md is the map. Put long material in `references/` and say *when* to read each file. Give files over 100 lines a contents line. Never chain references (A links to B links to C).
5. **Tables for decisions.** Use them for risk tiers, loop limits, and how to read each reviewer's verdict. Prose is ambiguous where a table isn't.
6. **Write out every limit.** Loop limits, what never to do (`never git add -A`, `never force-push a branch this run did not create`), and where a human must decide.
7. **Say what "done" looks like.** End with the exact summary the user gets.

## 6. Orchestrating agents

When a skill drives subagents:

- **Agents can't see the conversation.** Every brief must stand alone. Paste the plan, findings and test output in full; don't summarise. Keep brief templates in `references/briefs.md`.
- **Wait for results.** Subagents start in the background by default. Say "do not start the next step until the agents return; run parallel reviewers in one message and wait for both."
- **Never override an agent's `model` or `effort`.** Its frontmatter is the routing decision.
- **Map every agent's output to a decision.** Agents speak different dialects. tech-lead-reviewer gives `APPROVE`/`REJECT`; regression-reviewer gives `[BREAKING] (confidence 85)` and `Regression Risk: HIGH`; pr-gate gives `PUSH: allowed`. A missing mapping makes Claude improvise. That was a HIGH finding in M2.
- **Cap every loop.** Keep the counters in the run state so `resume` can't reset them.
- **One human gate, placed early.** After it, anything that would change what the human approved (a tier raise, a new file, a behaviour question) must re-open the gate, not continue.

## 7. State, files and git

- **Don't keep state under `.claude/` or `.git/`.** Claude Code protects those folders, so writes prompt or fail. We learned this in the M2 dry run. Use a folder that ignores itself: `.devflow/.gitignore` containing `*`. That includes files you hand to git, such as a commit message or a PR body. Use one plain command per Bash call: compound commands and shell variables are refused in unattended runs.
- **Make every run resumable.** Keep a run report with `State:`, counters and the facts needed to re-check the world, and re-check before continuing (`git-ship.md` §6).
- **Git safety rules that held up in review:**
  - Always work on a new branch the run creates.
  - Stage named files only, never `-A`.
  - Check `git status --porcelain` after committing, to catch a file that was left out.
  - Push with `--force-with-lease=<branch>:<sha>`, never a bare lease.
  - Find open PRs with `gh pr list --state open`.
- **Respect the project.** The project's `CLAUDE.md` and `AGENTS.md` override the skill, so say that in the skill.

## 8. Testing

See [testing-skills.md](testing-skills.md). The minimum for a skill change:
1. `claude plugin validate plugins/devflow --strict`
2. A dry run: `claude -p --plugin-dir plugins/devflow -- "/devflow:<skill> …"` in a throwaway repo.
3. An eval case for the trigger, and one for the main behaviour (`tests/run-evals.sh`).
4. A reviewer pass (tech-lead-reviewer) for anything that runs git or edits user files.

## 9. Checklist before a PR

- [ ] Description: what + when + when not, third person, ≤ 1,024 chars
- [ ] SKILL.md < 500 lines; references one level deep, each with "when to read"
- [ ] Exact commands for anything destructive; loop limits written down
- [ ] Every agent's output mapped to a decision; briefs stand alone
- [ ] No state under `.claude/` or `.git/`
- [ ] `claude plugin validate … --strict` passes; dry run done; eval cases added or updated
- [ ] CHANGELOG entry; README updated if the user-facing behaviour changed
