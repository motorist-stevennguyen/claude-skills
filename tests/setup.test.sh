#!/usr/bin/env bash
# Tests for setup.sh against a throwaway HOME. Never touches the real ~/.claude.
# Usage: tests/setup.test.sh [--with-plugin]   (--with-plugin also runs plugin mode via the claude CLI)

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/.." && pwd)
setup="$repo/setup.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/setup-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home"; unset CLAUDE_CONFIG_DIR
C="$HOME/.claude"
pass=0; fail=0
ok()   { pass=$((pass+1)); }
bad()  { fail=$((fail+1)); printf '  FAIL: %s\n' "$*"; }
check(){ if eval "$1"; then ok; else bad "$2"; fi; }

seed() {
  rm -rf "$HOME"; mkdir -p "$C/agents" "$C/skills"
  for f in "$repo"/plugins/devflow/agents/*.md; do printf 'old copy of %s\n' "$(basename "$f")" > "$C/agents/$(basename "$f")"; done
  printf 'my own agent\n' > "$C/agents/mine.md"
  mkdir -p "$C/skills/ai-task-router"; printf 'old router\n' > "$C/skills/ai-task-router/SKILL.md"
  cat > "$C/CLAUDE.md" <<'EOF'
- Plan a high-risk change: `feature-architect` (opus, high)
- Run the pre-push review: `pr-gate` (sonnet, medium)
- Unrelated: `other-agent`
EOF
  cat > "$C/settings.json" <<'EOF'
{
  "permissions": { "allow": ["Bash(git status *)"], "ask": ["Bash(git push *)"] },
  "hooks": {
    "UserPromptSubmit": [ { "hooks": [
      { "type": "command", "command": "echo 'Before implementing: apply the ai-task-router skill (~/.claude/skills/ai-task-router/SKILL.md).'" },
      { "type": "command", "command": "echo keep-me" } ] } ]
  },
  "model": "opus"
}
EOF
  rm -rf "$tmp/seed"; cp -R "$C" "$tmp/seed"
}
snapshot() { (cd "$C" && find . -path ./backups -prune -o -path ./devflow -prune -o -print | sort | while read -r p; do if [ -L "$p" ]; then echo "L $p -> $(readlink "$p")"; elif [ -f "$p" ]; then echo "F $p $(cksum < "$p")"; else echo "D $p"; fi; done); }
# equal JSON, ignoring empty top-level keys the claude CLI leaves behind (enabledPlugins: {} and the like)
same_json() { python3 -I -c 'import json,sys
n=lambda d: {k:v for k,v in d.items() if v not in ({},[])}
sys.exit(0 if n(json.load(open(sys.argv[1])))==n(json.load(open(sys.argv[2]))) else 1)' "$1" "$2"; }
hooks_with() { python3 -I -c 'import json,sys
d=json.load(open(sys.argv[1])); print(sum(sys.argv[2] in h.get("command","") for gs in d.get("hooks",{}).values() for g in gs for h in g.get("hooks",[])))' "$C/settings.json" "$1"; }

echo "link mode"
seed
before=$(snapshot)
bash "$setup" --mode link --dry-run --yes > "$tmp/out" 2>&1
check '[ "$(snapshot)" = "$before" ]' "dry run changed files"
check '! ls -d "$C"/backups/devflow-* >/dev/null 2>&1' "dry run created a devflow backup folder"

bash "$setup" --mode link --yes > "$tmp/out" 2>&1 || bad "link install exited non-zero: $(tail -3 "$tmp/out")"
for f in "$repo"/plugins/devflow/agents/*.md; do n=$(basename "$f"); check '[ "$(readlink "$C/agents/$n")" = "$f" ]' "agent $n not linked"; done
check '[ "$(readlink "$C/skills/ship-change")" = "$repo/plugins/devflow/skills/ship-change" ]' "ship-change skill not linked"
check '[ "$(readlink "$C/skills/ai-task-router")" = "$repo/plugins/devflow/skills/ai-task-router" ]' "router skill not linked"
check '[ -f "$C/agents/mine.md" ] && [ ! -L "$C/agents/mine.md" ]' "unrelated agent touched"
check 'ls "$C"/backups/devflow-*/files"$C"/agents/pr-gate.md >/dev/null 2>&1' "old pr-gate not in backup"
check '[ "$(hooks_with push-gate.sh)" = 1 ]' "push-gate hook not added exactly once"
check '[ "$(hooks_with "ai-task-router")" = 1 ]' "old reminder not replaced by exactly one"
check '[ "$(hooks_with keep-me)" = 1 ]' "unrelated hook lost"
check 'python3 -I -c "import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d[\"permissions\"][\"ask\"]==[\"Bash(git push *)\"] and d[\"model\"]==\"opus\" else 1)" "$C/settings.json"' "other settings changed"
check 'grep -q "\`feature-architect\`" "$C/CLAUDE.md"' "link mode should keep bare agent names"

lines=$(wc -l < "$C/devflow/installs/user.tsv")
bash "$setup" --mode link --yes > "$tmp/out2" 2>&1 || bad "second link install failed"
check '[ "$(wc -l < "$C/devflow/installs/user.tsv")" = "$lines" ]' "second run was not idempotent"
check '[ "$(hooks_with push-gate.sh)" = 1 ] && [ "$(hooks_with ai-task-router)" = 1 ]' "second run duplicated hooks"

bash "$setup" --check > "$tmp/check" 2>&1
check 'grep -q "link-mode links into this clone: 9" "$tmp/check"' "check did not count 9 links: $(grep links "$tmp/check")"

bash "$setup" --uninstall --mode link > "$tmp/out3" 2>&1 || bad "link uninstall failed: $(tail -3 "$tmp/out3")"
check 'diff -r -x settings.json "$tmp/seed" "$C" -x backups -x devflow >/dev/null' "files not restored: $(diff -r -x settings.json -x backups -x devflow "$tmp/seed" "$C" | head -3)"
check 'same_json "$tmp/seed/settings.json" "$C/settings.json"' "settings.json not restored"

echo "settings.json edge cases"
seed
python3 -I - "$C/settings.json" <<'PYEOF'
import json, sys
p = sys.argv[1]; d = json.load(open(p))
d["statusLine"] = {"type": "command", "command": "echo 'Tiếng Việt ✓'"}
d["hooks"]["Stop"] = [{"hooks": []}]          # an unrelated, already-empty group
json.dump(d, open(p, "w"), indent=2, ensure_ascii=False)
PYEOF
mkdir -p "$HOME/dotfiles"; mv "$C/settings.json" "$HOME/dotfiles/settings.json"; ln -s "$HOME/dotfiles/settings.json" "$C/settings.json"
cp "$HOME/dotfiles/settings.json" "$tmp/edge-orig.json"
bash "$setup" --mode link --yes > "$tmp/e1" 2>&1 || bad "link install with symlinked settings failed"
check '[ -L "$C/settings.json" ]' "symlinked settings.json was replaced by a file"
check '[ "$(hooks_with push-gate.sh)" = 1 ]' "hook not written through the symlink"
check 'grep -q "Tiếng Việt ✓" "$HOME/dotfiles/settings.json"' "non-ASCII text was escaped"
check 'python3 -I -c "import json,sys; sys.exit(0 if json.load(open(sys.argv[1]))[\"hooks\"][\"Stop\"]==[{\"hooks\": []}] else 1)" "$C/settings.json"' "unrelated empty hook group was pruned"
bash "$setup" --uninstall --mode link > "$tmp/e2" 2>&1 || bad "uninstall with symlinked settings failed"
check '[ -L "$C/settings.json" ]' "uninstall replaced the symlink"
check 'same_json "$tmp/edge-orig.json" "$C/settings.json"' "edge-case settings not restored"

if [ "${1:-}" = --with-plugin ]; then
  echo "plugin mode (claude CLI, local source)"
  seed
  bash "$setup" --source local --yes > "$tmp/p1" 2>&1 || bad "plugin install failed: $(tail -5 "$tmp/p1")"
  check 'claude plugin list --json 2>/dev/null | grep -q "\"devflow@devflow-tools\""' "plugin not listed as installed"
  check '[ ! -e "$C/agents/pr-gate.md" ]' "old pr-gate still shadows the plugin"
  check 'grep -q "\`devflow:feature-architect\`" "$C/CLAUDE.md" && grep -q "\`other-agent\`" "$C/CLAUDE.md"' "CLAUDE.md rename wrong"
  check '[ "$(hooks_with ai-task-router)" = 0 ] && [ "$(hooks_with keep-me)" = 1 ]' "duplicate reminder not removed, or unrelated hook lost"
  bash "$setup" --uninstall > "$tmp/p2" 2>&1 || bad "plugin uninstall failed: $(tail -5 "$tmp/p2")"
  check '! claude plugin list --json 2>/dev/null | grep -q "\"devflow@devflow-tools\""' "plugin still installed"
  check '! claude plugin marketplace list --json 2>/dev/null | grep -q "\"devflow-tools\""' "marketplace still added"
  check 'diff -r -x settings.json -x backups -x devflow -x plugins -x .claude.json "$tmp/seed" "$C" >/dev/null' "files not restored: $(diff -r -x settings.json -x backups -x devflow -x plugins "$tmp/seed" "$C" | head -3)"
  check 'same_json "$tmp/seed/settings.json" "$C/settings.json"' "settings.json not restored: $(python3 -I -c "import json,sys; print(json.dumps(json.load(open(sys.argv[1]))))" "$C/settings.json")"

  echo "plugin mode, project scope"
  seed
  proj="$tmp/proj"; mkdir -p "$proj"; git -C "$proj" init -q
  bash "$setup" --scope project --project "$proj" --source local --yes > "$tmp/p3" 2>&1 || bad "project install failed: $(tail -5 "$tmp/p3")"
  check 'grep -q "devflow@devflow-tools" "$proj/.claude/settings.json"' "project settings.json does not enable the plugin"
  check '[ -e "$C/agents/pr-gate.md" ]' "project install must not touch user agents"
  bash "$setup" --uninstall --scope project --project "$proj" > "$tmp/p4" 2>&1 || bad "project uninstall failed: $(tail -5 "$tmp/p4")"
  check '! grep -q "\"devflow@devflow-tools\": *true" "$proj/.claude/settings.json" 2>/dev/null' "plugin still enabled in project"

  echo "plugin mode, project scope while also installed for the user"
  seed
  bash "$setup" --source local --yes > "$tmp/p5" 2>&1 || bad "user install failed: $(tail -3 "$tmp/p5")"
  proj2="$tmp/proj2"; mkdir -p "$proj2"; git -C "$proj2" init -q; proj2=$(cd "$proj2" && pwd)
  bash "$setup" --scope project --project "$proj2" --source local --yes > "$tmp/p6" 2>&1 || bad "project install failed: $(tail -3 "$tmp/p6")"
  check '! grep -q "already installed" "$tmp/p6"' "user-scope install was mistaken for a project install"
  check 'grep -q "devflow@devflow-tools" "$proj2/.claude/settings.json" && grep -q "extraKnownMarketplaces" "$proj2/.claude/settings.json"' "project settings miss the plugin or the marketplace"
  rm -rf "$proj2"
  bash "$setup" --uninstall --scope project --project "$proj2" > "$tmp/p7" 2>&1 || bad "uninstall for a deleted project failed: $(tail -3 "$tmp/p7")"
  check 'grep -q "is gone; skipped" "$tmp/p7"' "uninstall for a deleted project did not skip the CLI calls"
  check 'claude plugin list --json 2>/dev/null | grep -q "\"scope\": \"user\""' "user-scope install was removed by the project uninstall"
  bash "$setup" --uninstall > "$tmp/p8" 2>&1 || bad "user uninstall failed: $(tail -3 "$tmp/p8")"
  check '! claude plugin list --json 2>/dev/null | grep -q "\"devflow@devflow-tools\""' "plugin still installed after the user uninstall"
fi

echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
