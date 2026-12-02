---
name: retro
description: Runs a retrospective after Claude made a mistake in this session — a bug it introduced, a broken contract, a check it claimed but did not run, a wrong assumption — and encodes one durable lesson so the same class of mistake does not happen again. Use when the user says something went wrong, "do a retro", "why did this happen", "make sure this never happens again", or after a devflow ship-change run stopped on a loop limit.
argument-hint: <what went wrong>
---

# Retrospective

1. **Collect the incident**, without asking the user for what you can find yourself:
   - What the user asked for (verbatim if it is in this conversation).
   - What Claude did: files, commits (`git log --oneline -20`, `git show <sha> --stat`) and the claims it made.
   - What went wrong, in the user's words: `$ARGUMENTS`, or their last complaint. If it is still unclear what went wrong, ask one question.
   - If a devflow run was involved: its folder `.devflow/runs/<date>-<slug>/` and `run-report.md`.
2. **Brief the retrospective agent** (`devflow:retrospective`, or `retrospective` when installed by setup.sh link mode). Do not override its model or effort. It cannot see this conversation, so pass everything above in full:
   ```
   Worktree: <absolute path>
   Incident: <what went wrong>
   What was asked: "<verbatim request>"
   What Claude did: <step-by-step, with files and commit SHAs>
   Evidence: <commits, diffs, run report folder, error output>
   If the lesson is about a devflow agent: its source is the devflow repo, plugins/devflow/agents/<name>.md. Quote the proposed change in your report instead of editing ~/.claude/agents/.
   Find the PROCESS failure and encode one lesson as your instructions say. Do not commit.
   ```
3. **Wait for its report.** Then show the user, in chat: the root-cause class, where the lesson was encoded (file and quoted text), any "For memory" items, and what was not encoded.
4. **Do not commit** its edits. List every place it changed from the report's **Where** lines, including files outside the repo such as `~/.claude/…`, and ask whether to keep each. To undo one, revert only the lines it quotes, never the whole file, because the user may have their own unsaved edits there. For a "For memory" item, save it to memory only if the user agrees.
