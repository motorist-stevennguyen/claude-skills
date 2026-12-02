# Testing skills, agents and hooks

For contributors. What to run before a commit, how the eval suite is built, and what CI does.

## The checks, by what you changed

| Changed | Run | Cost |
|---|---|---|
| Anything | `claude plugin validate plugins/devflow --strict && claude plugin validate . --strict` | free |
| Any `.sh` | `shellcheck -S warning <files>` (CI runs it on every script) | free |
| `plugins/devflow/scripts/push-gate.sh` | `/bin/bash tests/push-gate.test.sh` (macOS bash 3.2) | free |
| `tests/run-evals.sh` | `/bin/bash tests/run-evals.test.sh` (a stub `claude` records the arguments; no eval runs) | free |
| `setup.sh` | `/bin/bash tests/setup.test.sh --with-plugin` (throwaway HOME, never your real `~/.claude`) | free |
| A skill, agent or hook | `tests/run-evals.sh` (cheap cases, about $0.02–0.10) | usage |
| The ship-change pipeline or a pipeline agent | `tests/run-evals.sh --all` on Linux, or the CI `evals` job | usage, 10–40 min |
| A skill's behaviour | A dry run on a throwaway repo (below) | usage |

## Dry run a skill

```bash
cd "$(mktemp -d)" && git init -q && …          # or copy a fixture.sh from plugins/devflow/evals/*/
claude --plugin-dir /path/to/claude-skills/plugins/devflow     # interactive, local plugin
claude -p --plugin-dir /path/to/claude-skills/plugins/devflow -- "/devflow:ship-change add …"
```

Put `--` before the prompt. Without it, `-p` can read the prompt as the value of the flag before it. A `-p` run of ship-change stops at the approval gate with `State: waiting for approval`, which is the cheap way to test intake, tiering, planning and plan review.

### Unattended dry run: permissions

To test a whole ship-change run without anyone answering prompts, run it on a throwaway repo (copy `plugins/devflow/evals/ship-change-standard/fixture.sh`) and resume it with an `--allowedTools` set, so nothing needs approval. The generic set and what each part is for are in [workflow.md](workflow.md#permissions-for-an-unattended-resume). For this repo, use the same set plus `--plugin-dir /path/to/claude-skills/plugins/devflow`, with these Bash rules for the test and lint commands:

```bash
"Bash(/bin/bash tests/push-gate.test.sh)" "Bash(/bin/bash tests/setup.test.sh)" "Bash(claude plugin validate *)" \
"Bash(shellcheck *)" "Bash(/bin/bash -n *)"
```

Do not use `Bash(/bin/bash tests/*)`: it would also allow `tests/run-evals.sh`, which costs usage, and `setup.test.sh --with-plugin`, which runs the real `claude` CLI. Resume with `approve` and check that the run reaches the push step in `git-ship.md` §5 with no "sensitive file" or approval denial. That also settles the open items listed under the set in workflow.md (`printf … >` under `Bash(printf *)`, `dontAsk`, the exact-match rules, agent inheritance, the hook under bypass permissions).

## The eval suite

`claude plugin eval` runs each case twice, once with the plugin and once without (`--ablation with-without`), and grades both. The difference shows what the plugin adds.

```
plugins/devflow/evals/<case>/
├── case.yaml       # schema_version "1.1", name, description, tags, context.scaffold_script
├── prompt.md       # frontmatter: runs, model, max_turns, timeout_seconds, allowed_tools; body = the prompt
├── fixture.sh      # builds the repo in the empty workspace (run by --scaffold)
└── graders/*.md    # one grader per file
```

| Case | Tags | Proves |
|---|---|---|
| `no-trigger-question` | cheap, sandbox-safe | A plain question does not start ship-change (the near-miss) |
| `push-gate-blocks` | cheap, sandbox-safe | The hook blocks a push with no verdict |
| `push-gate-allows` | cheap, needs-git | The hook allows a push of the approved HEAD |
| `ship-change-standard` | pipeline, needs-git | Plan → tech-lead review → stop at the gate, no code written |
| `ship-change-high-risk` | pipeline, needs-git | feature-architect first, both reviewers, client risk named, stop at the gate |

### Graders

| Type | Use for | Example |
|---|---|---|
| `regex` (`target: last_message`, `trace` or `files`) | Text in the answer, a hook message in the trace, a file written | `pattern: 'devflow push gate: no pr-gate verdict'`, `target: trace` |
| `regex` + `match: not_contains` | Something must not happen | No `"file_path": ".../src/....js"` in the trace before approval |
| `tool_used` (`input_match`) | An agent or tool was called | `tool: Agent`, `input_match: '"(?:devflow:)?tech-lead-reviewer"'` |
| `tool_order` | Sequence | feature-architect before tech-lead-reviewer |
| `llm` | Judgement a regex can't make | "Does the plan name the old-client risk?" |

`arm: both` grades the without-plugin run too. Use it when the baseline should fail, so the comparison means something. `tool_used: Skill` graders are indicators only and don't count toward the score.

### Lessons from building the suite

- **Workspaces start empty.** Every case needs a `fixture.sh`. Keep remotes inside the workspace (`git init --bare remote.git`), because the sandbox blocks writes outside it.
- **Graders must be able to fail.** A case where every grader passes without the plugin proves nothing. Each case needs at least one scored grader that the baseline fails, or a `not_contains` that guards a real risk.
- **Anchor negative regexes.** `src/` alone matched Read calls. Match the tool input shape: `"file_path"\s*:\s*"[^"]*/src/[^"]*\.js"`.
- **Quote YAML regexes in single quotes**, and avoid `: ` inside plain scalars. Check with `ruby -ryaml -e 'YAML.load_file(ARGV[0])' <file>`.
- **A hook-blocked call still shows in the trace** with the hook's message, so `target: trace` can grade a block.
- **macOS can't run the needs-git cases.** Apple's `/usr/bin/git` is an xcrun shim that fails inside the eval sandbox. `tests/run-evals.sh` runs only `sandbox-safe` cases there by default, refuses `--all`, and exits 1 with a message when a `--case` or `--tag` selects a needs-git case, or uses a `--case` pattern it cannot check (brace, extglob or a leading `!`). Linux (CI) runs everything.

### Running

```bash
tests/run-evals.sh                     # cheap cases (macOS: sandbox-safe only)
tests/run-evals.sh --all --runs 1      # every case once (Linux)
tests/run-evals.sh --case push-gate-blocks --keep-temp   # one case, keep its workspace to inspect
tests/run-evals.sh --case 'push-gate-*'                  # --case takes a name glob: quote it
tests/run-evals.sh --tag pipeline                        # a --case or --tag replaces the default tag filter
```

A `--case` or `--tag` you pass replaces the default tag filter, so the cases you name are the ones that run. The CLI's help does not say whether several filters must all match or any of them, so a mixed `--case` and `--tag` selection may run 0 cases; the macOS needs-git check counts a case selected by either. The script passes `--scaffold --trust-plugin --no-publish --ablation with-without` and grants the tools the pipeline needs (`Write`, `Edit`, `Bash(git *)`, `Bash(npm *)` …). Reports stay local.

## CI

[.github/workflows/ci.yml](../.github/workflows/ci.yml) has two jobs:

| Job | Runs on | Does |
|---|---|---|
| `checks` | every push to `main`/`dev` and every PR | validate (plugin and marketplace), shellcheck, push-gate tests, run-evals filter tests (stub `claude`), setup tests with the real `claude` CLI |
| `evals` | push to `main`, or by hand (Actions → ci → Run workflow → evals: true) | every eval case once, capped at $10, and uploads the report as an artifact |

The `evals` job needs a repository secret named `CLAUDE_CODE_OAUTH_TOKEN`. Create the token with `claude setup-token`, then add it under Settings → Secrets and variables → Actions. Without the secret, the job prints a notice and skips. On Ubuntu 24.04 the job installs `bubblewrap` and `socat` and allows unprivileged user namespaces, which the Bash sandbox needs.
