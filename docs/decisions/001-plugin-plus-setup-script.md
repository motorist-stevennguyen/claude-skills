# 001 — Ship as a Claude Code plugin, plus a setup script

Status: accepted (2026-12-02)

## Context
The goal is to clone one repo and run one command, and then have the same workflow in any project, on any machine, kept up to date. The user already had the 6 agents and the router skill as loose files in `~/.claude/`.

## Options
1. **Loose files** copied or symlinked into `~/.claude/`. Simple. But there's no versioning, no team rollout, and updates mean re-copying.
2. **Plugin only** (`claude plugin install`). Versioned, can be enabled per project, ships hooks. But it can't clean up old loose copies that conflict with it, or rename the agents in the user's CLAUDE.md.
3. **Plugin + `setup.sh`**. The plugin is the product. The script installs it and handles the machine-specific migration.

## Decision
Option 3. The repo is a marketplace (`devflow-tools`) with one plugin (`devflow`). `setup.sh` defaults to plugin mode and keeps a link mode (symlinks, bare names) for contributors. Every change it makes is backed up and recorded in a manifest, which `--uninstall` replays in reverse.

## Consequences
- Names are namespaced (`devflow:pr-gate`, `/devflow:ship-change`). Docs and skills use that form, and setup renames bare names in `~/.claude/CLAUDE.md`.
- Old copies with the same names load next to the plugin's agents and get picked for bare names. So setup offers to move them, and `--check` reports them.
- Teams commit `.claude/settings.json` (project scope) instead of each person running setup.
- Link mode is user scope only: symlinks to one person's clone can't be committed.
