# Install, update, uninstall

For developers installing devflow for themselves, and team leads rolling it out to a repo.

**Needs:** git and Claude Code. To edit `settings.json` or `CLAUDE.md`, setup also needs python3. To open PRs from the workflow, you need `gh` (`brew install gh && gh auth login`); without it, the run prints a compare URL instead.

## Pick a mode

| You want | Run | Skill names |
|---|---|---|
| devflow in every project you open (most people) | `./setup.sh` | `/devflow:ship-change` |
| devflow for everyone working in one repo | `./setup.sh --scope project --project <repo>` | `/devflow:ship-change` |
| To edit the skills and see changes at once (contributors) | `./setup.sh --mode link` | `/ship-change` |

Plugin mode installs through Claude Code's plugin system, which handles updates. Link mode symlinks the clone's skills and agents into `~/.claude` and adds the hooks to `~/.claude/settings.json`. It is user scope only. Don't move or delete the clone while linked.

## Install for yourself

```bash
git clone https://github.com/motorist-stevennguyen/claude-skills && cd claude-skills
./setup.sh --dry-run    # prints every action, changes nothing
./setup.sh              # asks before each change; --yes accepts all
./setup.sh --check      # confirm: plugin installed, no conflicting copies
```

Then restart Claude Code, or run `/reload-plugins`, and type `/devflow:` to see the skills.

Without cloning (no conflict checks, no CLAUDE.md rename):
```bash
claude plugin marketplace add motorist-stevennguyen/claude-skills
claude plugin install devflow@devflow-tools
```

`--source local` installs from your clone instead of GitHub. Use it to test unpushed changes in plugin mode.

### What setup asks before changing

Each step needs a yes (or `--yes`). Each change is backed up to `~/.claude/backups/devflow-<time>-<pid>/` and recorded in `~/.claude/devflow/installs/<id>.tsv`, which uninstall replays in reverse.

1. **Move conflicting copies.** If `~/.claude/agents/pr-gate.md` (or any devflow agent or skill name) exists, it loads next to the plugin's version under the bare name, and anything that asks for `pr-gate` gets the old copy. Setup moves it to the backup.
2. **Remove a duplicate reminder hook.** If `~/.claude/settings.json` already has an ai-task-router reminder, setup removes it, because the plugin ships its own.
3. **Rename agents in `~/.claude/CLAUDE.md`** (plugin mode only). `` `pr-gate` `` becomes `` `devflow:pr-gate` ``, because plugin agents are namespaced.

## Roll out to a team repo

```bash
./setup.sh --scope project --project ~/code/our-service
cd ~/code/our-service && git add .claude/settings.json && git commit -m "Enable the devflow plugin"
```

This writes the marketplace and `enabledPlugins` into the repo's `.claude/settings.json`. When teammates trust the folder, Claude Code offers to install the plugin. Each teammate can also run this once:
```bash
claude plugin install devflow@devflow-tools --scope project
```
Next, add the project facts the workflow needs to the repo's `CLAUDE.md`: see [project-setup.md](project-setup.md).

`--scope local` does the same, but in `.claude/settings.local.json`, which isn't committed. Use it to try devflow in a repo without affecting teammates.

## Update

| Mode | Command |
|---|---|
| Plugin | `git pull && claude plugin marketplace update devflow-tools && claude plugin update devflow@devflow-tools` |
| Link | `git pull` |

Then restart Claude Code or run `/reload-plugins` before the next push: a session that started before the update keeps the old push hook, which does not read `.devflow/pr-gate-verdict`. Check [CHANGELOG.md](../CHANGELOG.md) for breaking changes.

## Uninstall

Pass the same mode, scope and project you installed with:
```bash
./setup.sh --uninstall
./setup.sh --uninstall --mode link
./setup.sh --uninstall --scope project --project ~/code/our-service
```
This removes the plugin or the links, restores what setup moved or removed (hooks go back to their original position), and undoes the CLAUDE.md rename. If the project folder no longer exists, it skips the CLI calls and clears the record.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `/devflow:ship-change` missing | Restart Claude Code or run `/reload-plugins`. Run `./setup.sh --check`. `claude plugin list` should show `devflow@devflow-tools`. |
| An agent behaves like an old version | An old copy in `~/.claude/agents/` is being used under its bare name instead of `devflow:<name>`. `./setup.sh --check` lists such copies, and `./setup.sh` offers to move them. Use the `devflow:` names in your CLAUDE.md. |
| `git push` blocked: "no pr-gate verdict" | Working as designed. Run pr-gate (`devflow:pr-gate`) on the committed branch, then push. You can always push yourself from a terminal. |
| `git push` blocked: "verdict is for <sha>, but … is <sha>" | A commit was added after the review. Run pr-gate again. |
| `git push` blocked: "verdict is for <sha>, but … is <sha>" right after pr-gate approved | A stale `.devflow/pr-gate-verdict` from an earlier run wins over the old git-directory file that an older copy of pr-gate just wrote. Run the current `devflow:pr-gate`, which overwrites the new file. Update or remove project and user copies of pr-gate. If the SHA is the same instead, there is no denial: an earlier `devflow:pr-gate` approve for this HEAD outranks a later `request-changes` that an old copy wrote under `.git/`, and the push is allowed. Update the copy, or delete `.devflow/pr-gate-verdict` before using it. |
| pr-gate's write was refused as a sensitive file | An older pr-gate (or a copy of one) is writing under `.git/`. Update the plugin, or update your copy so it writes `.devflow/pr-gate-verdict` ([decision 005](decisions/005-verdict-outside-git-dir.md)). |
| Push still asks for permission after pr-gate approves | Your own `ask` rule for `Bash(git push *)` applies on top of the hook. That's expected. |
| Setup skipped a step | Without a terminal and without `--yes`, setup declines every prompt. Re-run in a terminal, or with `--yes`. |
| Two installs (user + project) | Both work. The project scope wins in that repo. `./setup.sh --check` from the repo shows them. |
