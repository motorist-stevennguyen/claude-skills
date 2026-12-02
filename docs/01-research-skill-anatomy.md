# 01 — Research: anatomy of Claude Code skills, agents and plugins

Checked: 2026-12-02, against the official docs (sources at the end) and the official `skill-creator` plugin installed locally. **UNVERIFIED** marks anything the docs did not confirm. Re-check before relying on it.

---

## 1. Skill skeleton

```
<skill-name>/
├── SKILL.md            # required: YAML frontmatter + instructions (< 500 lines)
├── references/         # convention: docs read only when needed (one level deep)
├── scripts/            # executed, not loaded into context
└── assets/ | templates/  # convention: files used in output
```

Only `SKILL.md` is required. The docs use `reference.md`, `examples.md` and `scripts/`. `references/` and `assets/` are a convention, from the official skill-creator.

### Frontmatter

| Field | Purpose | Notes |
|---|---|---|
| `name` | Slash-command name | Defaults to the folder name. Max 64 chars, `a-z0-9-`. Must not contain `claude` or `anthropic` (platform rule). |
| `description` | **What it does + when to use it.** This is the trigger. | Third person, 1,024 chars or less (stricter of the two limits in the docs) |
| `when_to_use` | Extra trigger phrases | Appended to `description`. Combined cap of 1,536 chars in the listing. |
| `argument-hint`, `arguments` | Arguments shown in the `/` menu and named args | `$ARGUMENTS`, `$0`, `$name`, `${CLAUDE_SKILL_DIR}` |
| `disable-model-invocation` | Only the user can start it | Use for side-effectful flows (deploy, push) |
| `user-invocable: false` | Hidden from the `/` menu, model-only | Use for background knowledge skills |
| `allowed-tools` / `disallowed-tools` | Pre-approve or remove tools while the skill is active | |
| `model`, `effort` | Override for the turn | low, medium, high, xhigh, max |
| `context: fork` + `agent` | Run the whole skill in a subagent | Not right for a multi-step orchestrator that needs the user |
| `hooks` | Hooks active only while the skill runs | |
| `paths` | Glob-based activation | |
| `license`, `compatibility`, `metadata` | Informational | Claude Code ignores them |

### Progressive disclosure: three levels

1. **Metadata** (name + description) is always in context. Every installed skill costs tokens every turn, so keep descriptions tight.
2. **SKILL.md body** loads when the skill triggers. Keep it to a navigation layer under 500 lines.
3. **Bundled files** load only when Claude reads them, and scripts run without loading. Link them from SKILL.md with *when* to read each one. Keep links one level deep, and add a table of contents to files over about 100 lines.

### How triggering works
Claude sees only name + description and decides whether to consult the skill. Simple one-step asks often don't trigger a skill even when the description matches. Multi-step and specialised asks do. Claude tends to **under-trigger**, so official guidance says to write descriptions "a little pushy". List the user phrasings and contexts.

## 2. Load locations and precedence

| Thing | Locations (highest priority first) | Name in use |
|---|---|---|
| Skills | managed > `~/.claude/skills/` > project `.claude/skills/`. Plugins load alongside under a namespace. Nested `<dir>/.claude/skills` loads when working in that subtree. | `/name`; plugin: `/plugin:name` |
| Agents | managed > `--agents` flag > project `.claude/agents/` > `~/.claude/agents/` > plugin `agents/` | `name` |

**Plugin agents are namespaced too.** `claude plugin validate` lists them as `devflow:pr-gate` and so on (checked 2026-12-02, Claude Code 2.1.329). Docs and skill bodies must use that form. The global `~/.claude/CLAUDE.md` currently uses bare names, so it needs updating when switching to the plugin (M4).

**Consequence for this repo:** if the 6 agents are both in `~/.claude/agents/` and in the plugin, the user copy wins silently. Use one copy only. See plan Q6.

Agent frontmatter: `name`, `description` (required); `tools`, `disallowedTools`, `model`, `effort`, `color`, `permissionMode`, `maxTurns`, `skills`, `mcpServers`, `hooks`, `memory`, `background`, `isolation: worktree`, `initialPrompt`. **Plugin agents ignore `permissionMode`, `mcpServers`, `hooks` and `initialPrompt`.** The current 6 agents use none of these, so they are plugin-safe. Subagents can nest 3 levels deep by default.

## 3. Plugins and marketplaces

```
<repo>/
├── .claude-plugin/marketplace.json     # name, owner, plugins[{name, source:"./plugins/x"}]
└── plugins/<plugin>/
    ├── .claude-plugin/plugin.json      # only "name" required (kebab-case)
    ├── skills/<skill>/SKILL.md
    ├── agents/*.md
    ├── commands/
    ├── hooks/hooks.json                # use ${CLAUDE_PLUGIN_ROOT} for script paths
    ├── .mcp.json
    └── scripts/  bin/
```

- **Naming:** plugin names must not start with `claude-`, `anthropic-`, `anthropics-` or `cc-plugin-`. Marketplace names must not imitate official ones. A *repo* named `claude-skills` is fine, but the plugin inside it is not.
- A plugin-root `CLAUDE.md` is **not** loaded, and validation warns about it. Put the plugin in `plugins/<name>/` so the repo root can hold a contributor `CLAUDE.md`.
- **Install:** `claude plugin marketplace add owner/repo`, then `claude plugin install <plugin>@<marketplace> --scope user|project|local`. Validate with `claude plugin validate <path> --strict`. For local dev, use `--plugin-dir`.
- **Team rollout:** committing `extraKnownMarketplaces` + `enabledPlugins` in a project's `.claude/settings.json` *enables* the plugin, but each teammate still runs the install once. Whether the trusted-folder prompt automates this is **UNVERIFIED**.
- **Versioning:** set `version` in `plugin.json` (not also in marketplace.json) and users update only when it changes. Omit it and updates track commit SHAs. Auto-update is off by default for third-party marketplaces.

### Plugin vs setup.sh

| | Plugin | setup.sh (symlink into `~/.claude` or `.claude/`) |
|---|---|---|
| Names | Namespaced, e.g. `/devflow:ship-change` | Bare names, e.g. `/ship-change` |
| Updates | `claude plugin update`, or auto-update | `git pull` (symlinks take effect immediately) |
| Hooks | `hooks/hooks.json` in the plugin | Script must merge into `settings.json` (jq) |
| Offline / no marketplace | No | Yes |
| Risk | Little | Clobbering existing files, so back up first |

Decision: **ship both** (00-brief). The plugin is the primary path, and setup.sh is the fallback for clone-and-run.

## 4. Authoring best practices (official + skill-creator)

1. **Be concise.** Claude is already smart. Write only what it lacks: project facts, order of steps, gotchas.
2. **Match freedom to fragility.** Use high freedom (heuristics) for judgement calls, medium (templates) for reports, and **low (exact commands)** for git, squash and push.
3. **Description = trigger.** Say what it does and when, in the third person, with real trigger phrases. Avoid "Helps with X".
4. **Imperative voice, numbered steps, checklists.** Add validate → fix → re-validate loops.
5. **Scripts for deterministic work.** They handle errors explicitly, use forward slashes, and never assume a package is installed.
6. **Don't** include time-sensitive facts, too many options, deep reference nesting, or Windows paths.
7. **Evaluation-driven.** Run the task *without* the skill first, write 3 or more evals, keep a baseline, and iterate.
8. **Principle of least surprise.** The skill does what its description says, and nothing hidden.

## 5. Testing skills

- **Structure:** `claude plugin validate <path> --strict` (use it in CI).
- **Behaviour:** `claude plugin eval`. Needs Claude Code v2.1.269 or later. Runs bill against usage.
  - `evals/<case>/prompt.md` (frontmatter: `runs`, `max_turns`, `timeout_seconds`, `allowed_tools`, `model`) + `evals/<case>/graders/*.md`
  - Graders: `regex`, `tool_used`, **`tool_order`** (fits checking agent order), `file_exists`, `llm`, `baseline`
  - `--ablation with-without` gives a baseline without the plugin. `--json` and `--threshold` suit CI.
- `/skill-doctor`: shows usage and context-cost stats, not lint. No public docs page; details are **UNVERIFIED**.
- The skill-creator plugin has a fuller eval loop (grader, comparator, viewer) plus description tuning.

## 6. Orchestration: can one skill run the whole pipeline?

- **Yes, as a playbook.** The skill body tells the main session to call agents in order and pass each result on. Each subagent gets a fresh context and sees only the brief. The docs describe chaining but not a formal "pipeline" feature (**UNVERIFIED** as an official pattern).
- **Don't use `context: fork`** for the orchestrator. The plan-approval step needs the user, and nesting is limited.
- **Background trap:** Claude-spawned subagents start in the background by default. The skill must say "wait for each agent's result before the next step".
- **Human gate:** plan mode or AskUserQuestion. AskUserQuestion always prompts, even under allow rules. It is denied in `dontAsk` mode, so the skill must stop there.
- **Hard gate:** use a PreToolUse hook with `matcher: "Bash"` + `"if": "Bash(git push *)"`. Exit 2 or `permissionDecision: "deny"` blocks. A hook can deny but never approve. Set `"onFailure": "block"` (v2.1.295+) so a crashing hook doesn't let the push through. `if` is best-effort, so the hook script itself must re-check the command.

## Sources
- https://code.claude.com/docs/en/skills.md
- https://code.claude.com/docs/en/sub-agents.md
- https://code.claude.com/docs/en/plugins/overview.md · manifest-reference.md · marketplace-reference.md · create-marketplace.md · install.md · host-marketplace.md
- https://code.claude.com/docs/en/hooks.md · permission-modes.md · plugin-evals.md · best-practices.md
- https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices
- Local: `~/.claude/plugins/marketplaces/claude-plugins-official/plugins/skill-creator/` and `plugin-dev/`
