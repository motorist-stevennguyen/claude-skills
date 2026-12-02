# 003 — Three risk tiers decide how much review a change gets

Status: accepted (2026-12-02)

## Context
Running the full 5-agent pipeline (3 on opus) for a typo wastes money and time. Skipping review for a "small" change that alters an API response is how clients break.

## Decision
Claude sizes the change at intake:

| Tier | When | Plan | Reviews |
|---|---|---|---|
| trivial | ≤ 2 files, no behaviour change for any caller | 3–5 lines by Claude | none; pr-gate still runs |
| standard | Any other behaviour change | Claude | tech-lead-reviewer on plan and code |
| high-risk | Client- or service-visible change, migration, auth, jobs, money, cross-repo contract | feature-architect | tech-lead-reviewer ∥ regression-reviewer on plan and code |

Rules that keep it honest:
- A list of things that are **never trivial**: dependencies, CI/deploy, infra, env keys and flags, migrations, auth config, strings that clients may match on.
- When unsure, take the higher tier.
- Any reviewer can raise the tier. After approval, a raise re-opens the gate ([002](002-single-human-gate.md)).
- Approval and pr-gate are never skipped, whatever the tier.

## Consequences
- Cost scales with risk. Agents' model and effort stay fixed in their frontmatter.
- A wrong "trivial" call is the main residual risk. The exclusion list and pr-gate are the backstops.
