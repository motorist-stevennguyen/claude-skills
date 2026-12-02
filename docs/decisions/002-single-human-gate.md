# 002 — One human gate, after plan review

Status: accepted (2026-12-02)

## Context
The workflow has 9 steps. Asking the user at every step makes it slow, and people stop reading the prompts. Asking never makes it unsafe. Most expensive mistakes are decided in the plan: which contracts change, which tests prove it, what the rollout is.

## Decision
The user decides once: **step 4, after the plan has been reviewed**. Before it, Claude may ask up to 3 questions at intake. After it, the run goes on alone until the PR is open or a loop limit stops it.

What keeps the unattended part safe:
- Loop limits for every fix loop, with counters that survive `resume`.
- A **re-opened gate** for anything that would change what the user approved: a tier raise, a behaviour-changing open question from the implementer, or a file outside the plan.
- pr-gate before every push, enforced by a hook ([004](004-push-gate-hook.md)).
- The PR is the second human checkpoint. The run never merges.

## Consequences
- Non-interactive runs (`claude -p`, CI) stop at step 4 with `State: waiting for approval` and continue with `resume <slug> approve`.
- The test command must be known before the gate. If it was inferred, Claude confirms it at intake.
- Project facts the agents would otherwise ask about belong in the project's `CLAUDE.md` ([project-setup.md](../project-setup.md)).
