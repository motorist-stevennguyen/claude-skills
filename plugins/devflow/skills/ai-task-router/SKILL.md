---
name: ai-task-router
description: Run on EVERY user prompt, before implementing anything (a UserPromptSubmit hook reminds you). Classifies the task against the routing table and checks the right tool, model and effort so tokens are not wasted. Also use when someone asks "which model should I use", "Sonnet or Opus", "what effort level", or how to set up Claude for their role (developer, QA, designer, product, BA).
---

# AI Task Router

## Overview

Match a person's role and task to one Claude setup: tool, model, effort. The table below is the single source of truth. Never answer from memory.

## Routing Table

| Role | Task | Tool | Model | Effort |
|---|---|---|---|---|
| Developer | Fix a small bug with a clear cause | Claude Code | Sonnet | Default |
| Developer | Plan a new feature across many files | Claude Code, plan mode | Opus | Higher |
| QA | Draft test cases from an FRD | Claude app, Project | Sonnet | Default |
| Designer | Research how competitors do a flow | Claude app, research | Sonnet | Default |
| Designer | Turn a sketch into a clickable prototype | Claude Design | Default | Default |
| Product, BA | Review an FRD for gaps and risks | Claude app, Project | Opus | Higher |
| Anyone | Turn meeting notes into actions | Claude app | Haiku or Sonnet | Lower |

FRD = feature requirements document.

## Auto-Check (every prompt, before implementing)

A UserPromptSubmit hook (from the devflow plugin, or in `~/.claude/settings.json` when installed with `setup.sh --mode link`) reminds you to do this on each prompt. Keep it fast and cheap:

1. Classify the prompt silently: role + task shape, matched to the closest row below.
2. Compare with the current session (model in use, plan mode or not). You cannot switch models yourself.
3. If the current setup matches the row, say nothing about routing and just do the work.
4. If it clearly mismatches, print ONE line before starting, then continue:
   - Overkill: `Routing: small/clear task, Sonnet + Default is enough (current: Opus/High). Consider /model sonnet to save tokens.`
   - Underpowered: `Routing: multi-file planning/review fits Opus + Higher + plan mode (current: Sonnet). Consider /model opus and plan mode.`
5. Token habits that follow from the table:
   - Small clear fix: no plan mode, no subagents, read only the files needed.
   - Planning/review across many files: use plan mode and Explore/Plan agents; spend effort up front.
   - Simple extraction or summarising: lowest effort, short output.
6. Never block or delay the task to ask about routing. One line at most. Skip entirely for trivial prompts (greetings, yes/no, one-word replies).

## Subagents (model and effort per agent)

Each Claude Code agent sets its own model and effort in the frontmatter of its `<name>.md` (`model:` and `effort:`). The devflow agents ship in the plugin's `agents/` folder, or in `~/.claude/agents/` when installed with `setup.sh --mode link`. Plugin agents are namespaced (`devflow:pr-gate`), so a copy at `~/.claude/agents/pr-gate.md` or in a project's `.claude/agents/` does not replace the plugin's agent: it loads next to it under the bare name and is used whenever something asks for `pr-gate`. Keep only one copy of each agent so no stale copy is picked. When to pick each agent is in the agent's own `description`.

- When spawning one of these agents, do not pass a `model` or `effort` override. The frontmatter is the routing decision for that agent.
- Pick the agent by task shape: planning and review (Opus, high) vs implementing and gates (Sonnet, medium or high), as each file sets.
- To change an agent's model or effort, edit its frontmatter: in the devflow repo's `plugins/devflow/agents/` for every project (then update or re-run setup), or in the project's `.claude/agents/` (committed) for that project and its teammates.
- Map the table's effort words onto the settings like this: Lower = `low`, Default = `medium`, Higher = `high`.

## Post-Task Review Report (after a code-changing prompt is finished)

When a prompt changed code (more than a trivial one-line or docs edit), finish with a short review report using `review-report-template.md` in this skill's folder. Read that file only at this point, not at prompt start, to save tokens. Verify every finding against the code before reporting, say what was not verified, and keep it to one screen.

Write the report as a file in the current project at `.claude/reports/review-YYYY-MM-DD-<slug>.md` (Markdown by default, HTML only if the user asks). In chat, give just the verdict, top findings and the file link.

## How to Answer (when the user explicitly asks which setup to use)

1. Get the role and the task. If either is missing, ask one short question.
2. Find the row with the same role (or "Anyone") and the closest task.
3. Reply in this shape, nothing more:
   - **Tool:** value from the row
   - **Model:** value from the row
   - **Effort:** value from the row
   - **Why:** one sentence naming the matching row
4. If a row says "Haiku or Sonnet", give both and say: Haiku is cheaper and faster; Sonnet is safer when notes are long or messy.

## When No Row Matches

Pick the row with the closest task shape, then state it: "No exact row. Closest match: <task>." Use these patterns taken from the table:

- Small, clear, one-step work → Sonnet, Default effort.
- Planning or reviewing across many files or documents → Opus, Higher effort.
- Simple conversion or extraction → Haiku or Sonnet, Lower effort.

These patterns are inferred from the rows. Label them as inferred, not as official guidance.

## Adding Rows

Add one row to the table in the same five columns. Keep the task to one short phrase. Do not add new columns without updating "How to Answer".
