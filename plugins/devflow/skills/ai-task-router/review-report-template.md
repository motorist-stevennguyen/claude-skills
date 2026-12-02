# Post-Task Review Report Template

Fill this in after a code-changing task is finished. Fill only what applies; delete empty sections. Target: one screen, under ~40 lines. Write for the user, plain language.

## Output location (always write a file, then summarise in chat)

- Save the report in the **current project**, not the global folder: `.claude/reports/review-YYYY-MM-DD-<short-slug>.md` (create `.claude/reports/` if missing; use the date from the session).
- Default format is **Markdown**: cheapest in tokens, readable in the IDE, diffable in git. Write **HTML** (`.html`, same name) only when the user asks for it; keep it a single self-contained file with inline CSS, no external assets.
- Do not overwrite: a second report the same day for the same slug gets a `-2` suffix.
- In chat, give only the verdict, the top findings and the file link `[name](.claude/reports/name.md)`. Do not paste the whole report again.
- Do not commit the report unless the user asks. Mention once that `.claude/reports/` can be added to `.gitignore` if they don't want it tracked.
- Never put secrets, tokens, connection strings or `.env` contents in a report.

## Principles (from research, keep in mind while filling)

- **Overall health over perfection** (Google eng-practices): the bar is "does this change improve code health", not "is it flawless". Check design first, then details.
- **Every finding needs evidence**: file:line, what you saw, what you ran. Anything not verified is marked `unverified`. Re-check a suspicion by reading the code before you report it; a retracted finding is worse than a missing one.
- **Severity and blocking status are explicit** (Conventional Comments): the reader must know what to fix now versus later.
- **Small reviews work better** (SmartBear/Cisco study, vendor-reported): detection drops past ~300-400 changed lines or ~60 minutes. If the diff is bigger, say so and list what got only a light pass.
- **Likelihood x impact for security findings** (OWASP risk rating): rate Low/Medium/High for each, then state the overall risk.
- **Critique the code, not the author**; include one sincere praise only if it is true.

## Severity scale

| Level | Meaning | Blocking? |
|---|---|---|
| Blocker | Breaks behaviour, data loss, security hole, migration or deploy failure | Yes |
| Major | Likely bug, missing authorization or validation, missing test for risky logic | Yes, unless user accepts |
| Minor | Maintainability, small inefficiency, unclear naming | No |
| Nit | Style, preference | No |

Label each finding with a Conventional Comments label: `issue`, `suggestion`, `question`, `todo`, `praise`, `note`.

## Template

```markdown
## Review Report: <task in 6 words>

**Verdict:** Ready | Ready with follow-ups | Needs changes
**Scope:** <N files, ~M lines changed; new / modified list or "see git status">
**Risk:** Low | Medium | High  (one clause why)
**Verification:** <what was run and result, e.g. "migration applied, runner script passed, rspec NOT run: test DB credentials">

### Summary
<2-3 sentences: what changed and why, in the user's terms.>

### Findings
| # | Sev | Label | Where | Finding and fix | Status |
|---|---|---|---|---|---|
| 1 | Major | issue | app/x.rb:42 | <what is wrong> -> <proposed fix> | Fixed / Open / Unverified |

### Checklist (Pass / Fail / N/A, one clause each)
- Design: fits existing patterns (policies, serializers, paginator)?
- Correctness: edge cases, nil handling, idempotency, race conditions?
- Security: authorization on every action, params permitted, no secrets logged?
- Data: migration reversible, indexes, constraints, backfill, schema.rb clean?
- Tests: new logic covered, existing tests still pass?
- Performance: N+1, unbounded queries, missing index?
- Consistency: naming, line endings, style, no debug leftovers?

### Not done / follow-ups
- <item, owner or suggested next prompt>

### Notable good
- <one genuine positive, optional>
```

## Rules for filling it

1. Order findings by severity, then by file. Max ~10 rows; summarise the rest as "N further nits in <file>".
2. Separate **what I changed** from **what I only observed**. Pre-existing problems get the label `note` and are never mixed into blockers for this change.
3. State what was NOT verified (tests not run, endpoints not hit, env limits). Never imply a pass you did not observe.
4. Security findings add: `Likelihood: L/M/H, Impact: L/M/H -> Risk: L/M/H`.
5. If the diff exceeds ~400 lines, add one line: "Large change: deep pass on <files>, light pass on <files>".
6. Do not paste diffs or long code; link `[file.rb:42](path#L42)` instead.
7. Skip the report for trivial changes (one-line edits, docs, config tweaks); give a one-line summary instead.
8. Finish with the next step the user must decide, as one question or one sentence.

## Sources

- Google Engineering Practices, reviewer guide: https://google.github.io/eng-practices/review/reviewer/looking-for
- Conventional Comments: https://conventionalcomments.org/
- SmartBear, Best Practices for Peer Code Review (Cisco study, vendor-reported figures): https://smartbear.com/resources/white-papers/11-best-practices-for-peer-code-review/
- OWASP Risk Rating Methodology: https://owasp.org/www-community/OWASP_Risk_Rating_Methodology
- OWASP, How to write an application security finding: https://wiki.owasp.org/index.php/How_to_write_an_application_security_finding
