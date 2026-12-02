#!/usr/bin/env bash
# setup.sh — install, check or remove the devflow plugin for Claude Code.
#
#   ./setup.sh                                   plugin mode, user scope (default)
#   ./setup.sh --scope project --project <dir>   plugin mode for a team repo (commit its .claude/settings.json)
#   ./setup.sh --mode link                       symlink skills and agents into ~/.claude (edits show at once)
#   ./setup.sh --check                           show what is installed and any conflicts
#   ./setup.sh --uninstall [same --mode/--scope/--project as the install]
#   add --dry-run to print the actions without changing anything, --yes to accept every prompt
#
# Everything this script moves or edits is backed up to ~/.claude/backups/devflow-<time>/
# and recorded in a manifest, which --uninstall replays in reverse.
# Runs on macOS bash 3.2 and Linux. Needs git; plugin mode needs the claude CLI;
# editing settings.json or CLAUDE.md needs python3.

set -u

REPO_DIR=$(cd "$(dirname "$0")" && pwd)
PLUGIN_DIR="$REPO_DIR/plugins/devflow"
PLUGIN=devflow
MARKET=devflow-tools
CLAUDE_HOME="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
STATE_DIR="$CLAUDE_HOME/devflow/installs"
TS="$(date +%Y%m%d-%H%M%S)-$$"   # the PID keeps two runs in the same second apart

mode=plugin scope=user project="" source=auto action=install dry=0 yes=0

usage() { sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }
say()  { printf '%s\n' "$*"; }
note() { printf '  - %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --mode) mode=${2:-}; shift 2 ;;
    --scope) scope=${2:-}; shift 2 ;;
    --project) project=${2:-}; shift 2 ;;
    --source) source=${2:-}; shift 2 ;;
    --uninstall) action=uninstall; shift ;;
    --check) action=check; shift ;;
    --dry-run) dry=1; shift ;;
    -y|--yes) yes=1; shift ;;
    -h|--help) usage 0 ;;
    *) warn "unknown option: $1"; usage 1 ;;
  esac
done

case "$mode" in plugin|link) ;; *) die "--mode must be plugin or link" ;; esac
case "$scope" in user|project|local) ;; *) die "--scope must be user, project or local" ;; esac
case "$source" in auto|github|local) ;; *) die "--source must be github or local" ;; esac
[ "$mode" = link ] && [ "$scope" != user ] && die "link mode installs for your user only. For a team repo use: ./setup.sh --scope project --project <dir>"
if [ "$scope" != user ]; then
  [ -n "$project" ] || project=$PWD
  if [ -d "$project" ]; then project=$(cd "$project" && pwd)
  elif [ "$action" = uninstall ]; then project=${project%/}   # the folder may be gone; the record still matches its path
  else die "project folder not found: $project"; fi
fi

AGENTS=""; for f in "$PLUGIN_DIR"/agents/*.md; do AGENTS="$AGENTS $(basename "$f" .md)"; done
SKILLS=""; for d in "$PLUGIN_DIR"/skills/*/; do SKILLS="$SKILLS $(basename "$d")"; done
GATE_CMD="bash \"$PLUGIN_DIR/scripts/push-gate.sh\""
REMINDER_CMD="echo 'Before implementing: apply the ai-task-router skill. Classify this prompt against its routing table (tool/model/effort); if the current session mismatches, add ONE short routing line, then proceed. Skip for trivial prompts.'"

if [ "$scope" = user ]; then
  TARGET=$CLAUDE_HOME
  install_id="user"
else
  TARGET="$project/.claude"
  install_id="$scope-$(printf '%s' "$project" | cksum | cut -d' ' -f1)"
fi
SETTINGS="$CLAUDE_HOME/settings.json"
MANIFEST="$STATE_DIR/$install_id.tsv"

# ---------------------------------------------------------------- helpers ----

have() { command -v "$1" >/dev/null 2>&1; }
have_python() { have python3 && python3 -c 'pass' >/dev/null 2>&1; }

confirm() {   # $1 = question. --yes accepts; no terminal and no --yes declines.
  [ "$yes" = 1 ] && return 0
  if [ -t 0 ]; then
    printf '%s [y/N] ' "$1"; read -r reply
    case "$reply" in y|Y|yes|YES) return 0 ;; esac
    return 1
  fi
  note "skipped (no terminal; re-run with --yes to accept): $1"
  return 1
}

act() {   # print and run a command, or only print it in --dry-run
  if [ "$dry" = 1 ]; then say "  would run: $*"; return 0; fi
  "$@"
}

BACKUP=""
backup_dir() {
  if [ -z "$BACKUP" ]; then
    BACKUP="$CLAUDE_HOME/backups/devflow-$TS"
    [ "$dry" = 1 ] || mkdir -p "$BACKUP"
  fi
  printf '%s' "$BACKUP"
}

record() {   # append one manifest line: action, path, extra
  [ "$dry" = 1 ] && return 0
  mkdir -p "$STATE_DIR"
  printf '%s\t%s\t%s\n' "$1" "$2" "${3:-}" >> "$MANIFEST"
}

move_to_backup() {   # $1 = path to move out of the way
  local src=$1 dest
  dest="$(backup_dir)/files${src}"
  if [ "$dry" = 1 ]; then say "  would move $src to $dest"; return 0; fi
  mkdir -p "$(dirname "$dest")" && mv "$src" "$dest" && record moved "$src" "$dest"
  note "moved $src to $dest"
}

is_our_link() {   # $1 = path; true if it is a symlink into this repo
  [ -L "$1" ] || return 1
  case "$(readlink "$1")" in "$REPO_DIR"/*) return 0 ;; esac
  return 1
}

# JSON and text edits, in one python helper (python3 -I: ignores the cwd and env).
PY=$(cat <<'PYEOF'
import json, os, re, sys, tempfile
cmd, args = sys.argv[1], sys.argv[2:]

def load(p):
    if not os.path.exists(p): return {}
    with open(p, encoding="utf-8") as f:
        t = f.read()
    return json.loads(t) if t.strip() else {}

def save(p, d):
    p = os.path.realpath(p)          # a symlinked settings.json (dotfiles) stays a symlink
    os.makedirs(os.path.dirname(p) or ".", exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(p) or ".")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(d, f, indent=2, ensure_ascii=False); f.write("\n")
    if os.path.exists(p): os.chmod(tmp, os.stat(p).st_mode & 0o777)
    os.replace(tmp, p)

def read_text(p):
    with open(p, encoding="utf-8") as f: return f.read()

def write_text(p, t):
    with open(os.path.realpath(p), "w", encoding="utf-8") as f: f.write(t)

def groups(d, event):
    return d.setdefault("hooks", {}).setdefault(event, [])

def prune(d, emptied):
    # drop only the groups this run emptied (ids in emptied), then empty events and "hooks"
    hooks = d.get("hooks", {})
    for ev in list(hooks):
        hooks[ev] = [g for g in hooks[ev] if g.get("hooks") or id(g) not in emptied]
        if not hooks[ev]: del hooks[ev]
    if "hooks" in d and not d["hooks"]: del d["hooks"]

if cmd == "find":            # settings, substring[, exact command to skip] -> print matching commands
    d = load(args[0]); spare = args[2] if len(args) > 2 else None
    for ev, gs in d.get("hooks", {}).items():
        for g in gs:
            for h in g.get("hooks", []):
                if args[1] in h.get("command", "") and h.get("command") != spare: print(ev + "\t" + h["command"])

elif cmd == "remove":        # settings, substring, outfile[, exact command to keep] -> remove matching handlers, save them
    p, sub, out = args[:3]; spare = args[3] if len(args) > 3 else None
    d = load(p); removed = []; emptied = set()
    for ev, gs in d.get("hooks", {}).items():
        for gi, g in enumerate(gs):
            keep = []
            for hi, h in enumerate(g.get("hooks", [])):
                if sub in h.get("command", "") and h.get("command") != spare:
                    removed.append({"event": ev, "matcher": g.get("matcher"), "group": gi, "index": hi, "handler": h})
                else:
                    keep.append(h)
            if g.get("hooks") and not keep: emptied.add(id(g))
            g["hooks"] = keep
    prune(d, emptied)
    if removed:
        save(p, d)
        with open(out, "w", encoding="utf-8") as f: json.dump(removed, f, indent=2, ensure_ascii=False)
    print(len(removed))

elif cmd == "add":           # settings, event, matcher ('' = none), command, onFailure ('' = none)
    p, ev, matcher, command, onfail = args
    d = load(p); gs = groups(d, ev)
    if any(h.get("command") == command for g in gs for h in g.get("hooks", [])):
        print("present"); sys.exit(0)
    h = {"type": "command", "command": command}
    if onfail: h["onFailure"] = onfail; h["timeout"] = 15
    g = next((g for g in gs if g.get("matcher") == (matcher or None)), None)
    if g is None:
        g = {"matcher": matcher, "hooks": []} if matcher else {"hooks": []}
        gs.append(g)
    g["hooks"].append(h); save(p, d); print("added")

elif cmd == "drop":          # settings, exact command -> remove that handler
    p, command = args
    d = load(p); n = 0; emptied = set()
    for gs in d.get("hooks", {}).values():
        for g in gs:
            before = len(g.get("hooks", []))
            g["hooks"] = [h for h in g.get("hooks", []) if h.get("command") != command]
            n += before - len(g["hooks"])
            if before and not g["hooks"]: emptied.add(id(g))
    prune(d, emptied)
    if n: save(p, d)
    print(n)

elif cmd == "restore":       # settings, file written by "remove" -> put the handlers back
    p, src = args
    d = load(p); n = 0
    for r in json.loads(read_text(src)):      # put each handler back where it was when possible
        gs = groups(d, r["event"])
        if any(h.get("command") == r["handler"].get("command") for g in gs for h in g.get("hooks", [])): continue
        gi = r.get("group", -1)
        if 0 <= gi < len(gs) and gs[gi].get("matcher") == r["matcher"]: g = gs[gi]
        else: g = next((g for g in gs if g.get("matcher") == r["matcher"]), None)
        if g is None:
            g = {"matcher": r["matcher"], "hooks": []} if r["matcher"] else {"hooks": []}
            gs.insert(max(0, min(gi, len(gs))) if gi >= 0 else len(gs), g)
        g["hooks"].insert(min(r.get("index", len(g["hooks"])), len(g["hooks"])), r["handler"]); n += 1
    if n: save(p, d)
    print(n)

elif cmd in ("rename", "unrename"):   # file, names... -> `name` <-> `devflow:name` in backticks
    p, names = args[0], args[1:]
    t = read_text(p); alt = "|".join(re.escape(n) for n in names)
    if cmd == "rename": new, n = re.subn(r"`(" + alt + r")`", r"`devflow:\1`", t)
    else:               new, n = re.subn(r"`devflow:(" + alt + r")`", r"`\1`", t)
    if n:
        write_text(p, new)
    print(n)

elif cmd == "count":         # file, names... -> how many bare `name` mentions
    p, names = args[0], args[1:]
    alt = "|".join(re.escape(n) for n in names)
    print(len(re.findall(r"`(" + alt + r")`", read_text(p))))

elif cmd == "installed":     # plugin id, scope, project ('' for user); stdin = claude plugin list --json
    pid, scope, proj = args
    try: entries = json.load(sys.stdin)
    except Exception: sys.exit(1)
    real = lambda x: os.path.realpath(x) if x else ""
    for e in entries:
        if e.get("id") == pid and e.get("scope") == scope and (scope == "user" or real(e.get("projectPath")) == real(proj)):
            sys.exit(0)
    sys.exit(1)

elif cmd == "declared":      # settings file, marketplace name -> exit 0 if extraKnownMarketplaces has it
    sys.exit(0 if args[1] in load(args[0]).get("extraKnownMarketplaces", {}) else 1)
PYEOF
)
py() { python3 -I -c "$PY" "$@"; }

need_python() {
  have_python && return 0
  warn "python3 is needed to edit $1; skipping that step. Edit it by hand (see README)."
  return 1
}

claude_json_has() {   # $1 = subcommand words, $2 = text to look for in its --json output
  # shellcheck disable=SC2086
  claude plugin $1 --json 2>/dev/null | grep -q "$2"
}

# Is the marketplace declared for this scope? User scope: the CLI's list.
# Project/local scope: that scope's settings file, since a user-scope
# marketplace does not reach teammates.
marketplace_declared() {
  case "$scope" in
    user) claude_json_has "marketplace list" "\"$MARKET\"" ;;
    project) have_python && py declared "$project/.claude/settings.json" "$MARKET" ;;
    local) have_python && py declared "$project/.claude/settings.local.json" "$MARKET" ;;
  esac
}

# Is the plugin installed in exactly this scope (and project)?
plugin_installed_here() {
  have_python || { claude_json_has list "\"$PLUGIN@$MARKET\""; return; }
  (cd "${project:-.}" && claude plugin list --json 2>/dev/null) | py installed "$PLUGIN@$MARKET" "$scope" "$project"
}

in_project() {   # run a command from the project folder (plugin scope project/local)
  if [ "$scope" = user ]; then act "$@"; else (cd "$project" && act "$@"); fi
}

# ------------------------------------------------------- conflict handling ----

# Agents or skills with the plugin's names in the target folder win over the
# plugin (or duplicate it), so offer to move them to the backup.
resolve_name_conflicts() {
  local kind=$1 dir n path
  [ "$kind" = agents ] && dir="$TARGET/agents" || dir="$TARGET/skills"
  for n in $( [ "$kind" = agents ] && echo "$AGENTS" || echo "$SKILLS" ); do
    [ "$kind" = agents ] && path="$dir/$n.md" || path="$dir/$n"
    [ -e "$path" ] || [ -L "$path" ] || continue
    if is_our_link "$path"; then
      if [ "$mode" = plugin ]; then
        if [ "$dry" = 1 ]; then say "  would remove link $path (link mode leftover)"
        else local was; was=$(readlink "$path"); rm "$path" && record unlinked "$path" "$was" && note "removed link-mode leftover $path"; fi
      fi
      continue
    fi
    if confirm "$path has the same name as a devflow $kind entry and would $( [ "$kind" = agents ] && echo 'override' || echo 'duplicate' ) it. Move it to the backup?"; then
      move_to_backup "$path"
    else
      warn "kept $path; it will $( [ "$kind" = agents ] && echo 'override the devflow copy' || echo 'show next to the devflow copy' )."
    fi
  done
}

# Hooks in settings.json that duplicate the plugin's (the old router reminder,
# or a link-mode push gate) are removed; the removed JSON is kept for --uninstall.
remove_duplicate_hooks() {   # $1 = substring, $2 = reason, $3 = exact command to keep (optional)
  local sub=$1 why=$2 spare=${3:-} found out n
  [ -f "$SETTINGS" ] || return 0
  need_python "$SETTINGS" || return 0
  found=$(py find "$SETTINGS" "$sub" "$spare")
  [ -n "$found" ] || return 0
  say "  $SETTINGS has hook(s) $why:"; printf '%s\n' "$found" | sed 's/^/      /'
  confirm "Remove them (they are saved for --uninstall)?" || { warn "kept; you may see them twice."; return 0; }
  if [ "$dry" = 1 ]; then say "  would remove them"; return 0; fi
  [ -f "$(backup_dir)/settings.json" ] || cp "$SETTINGS" "$(backup_dir)/settings.json"
  out="$(backup_dir)/hooks-removed-$(printf '%s' "$sub" | tr -c 'a-z0-9' '-').json"
  n=$(py remove "$SETTINGS" "$sub" "$out" "$spare")
  [ "$n" -gt 0 ] && record hook-removed "$SETTINGS" "$out" && note "removed $n hook(s) from $SETTINGS"
}

rename_agents_in_claude_md() {
  local md="$CLAUDE_HOME/CLAUDE.md" n
  [ -f "$md" ] || return 0
  need_python "$md" || return 0
  # shellcheck disable=SC2086
  n=$(py count "$md" $AGENTS)
  [ "$n" -gt 0 ] || return 0
  confirm "$md names devflow agents without the plugin prefix ($n place(s)). Rename \`x\` to \`devflow:x\`?" || return 0
  if [ "$dry" = 1 ]; then say "  would rename $n mention(s) in $md"; return 0; fi
  cp "$md" "$(backup_dir)/CLAUDE.md"
  # shellcheck disable=SC2086
  py rename "$md" $AGENTS >/dev/null && record renamed "$md" && note "renamed $n agent mention(s) in $md"
  note "review the prose in $md too: it may still say agents live in ~/.claude/agents/"
}

# ---------------------------------------------------------------- install ----

github_source() {
  local url
  url=$(git -C "$REPO_DIR" remote get-url origin 2>/dev/null) || return 1
  url=${url%.git}
  case "$url" in
    git@github.com:*) printf '%s' "${url#git@github.com:}" ;;
    https://github.com/*) printf '%s' "${url#https://github.com/}" ;;
    *) return 1 ;;
  esac
}

install_plugin() {
  have claude || die "the claude CLI is not on PATH. Install Claude Code first, or use --mode link."
  local src
  if [ "$source" = local ] || { [ "$source" = auto ] && ! src=$(github_source); }; then
    src=$REPO_DIR
    [ "$scope" = user ] || warn "a local marketplace path only works on this machine; teammates need --source github."
  elif [ "$source" = github ]; then
    src=$(github_source) || die "origin is not a GitHub URL; use --source local."
  fi
  say "Installing $PLUGIN@$MARKET (plugin mode, $scope scope${project:+, project $project}) from $src"

  resolve_name_conflicts agents
  resolve_name_conflicts skills
  if [ "$scope" = user ]; then
    remove_duplicate_hooks "ai-task-router" "that repeat the plugin's ai-task-router reminder"
    remove_duplicate_hooks "push-gate.sh" "from a link-mode install"
    rename_agents_in_claude_md
  fi

  if marketplace_declared; then
    in_project claude plugin marketplace update "$MARKET" || warn "marketplace update failed; continuing with the cached copy."
  else
    in_project claude plugin marketplace add "$src" --scope "$scope" || die "could not add the marketplace from $src"
    record marketplace-added "$scope" "$project"
  fi
  if plugin_installed_here; then
    note "$PLUGIN@$MARKET is already installed; updating it"
    in_project claude plugin update "$PLUGIN@$MARKET" --scope "$scope" || warn "plugin update failed"
  else
    in_project claude plugin install "$PLUGIN@$MARKET" --scope "$scope" || die "plugin install failed"
    record plugin-installed "$scope" "$project"
  fi

  say ""
  say "Done. Restart Claude Code (or run /reload-plugins), then check with /plugin or: claude plugin list"
  say "Use: /devflow:ship-change <what to change>    /devflow:retro <what went wrong>"
  if [ "$scope" = project ]; then
    say "Commit $project/.claude/settings.json. Each teammate then runs once: claude plugin install $PLUGIN@$MARKET --scope project"
  fi
  say "Update later with: git -C \"$REPO_DIR\" pull && claude plugin marketplace update $MARKET && claude plugin update $PLUGIN@$MARKET"
}

link_one() {   # $1 = link path, $2 = target
  local link=$1 target=$2
  if is_our_link "$link" && [ "$(readlink "$link")" = "$target" ]; then return 0; fi
  if [ -e "$link" ] || [ -L "$link" ]; then
    confirm "$link exists. Move it to the backup and link the devflow copy instead?" || { warn "kept $link; devflow's copy is not linked."; return 0; }
    move_to_backup "$link"
  fi
  if [ "$dry" = 1 ]; then say "  would link $link -> $target"; return 0; fi
  mkdir -p "$(dirname "$link")" && ln -s "$target" "$link" && record linked "$link" "$target" && note "linked $link"
}

install_link() {
  say "Installing devflow (link mode) into $CLAUDE_HOME from $REPO_DIR"
  have claude && claude_json_has list "\"$PLUGIN@" && warn "the $PLUGIN plugin is also installed; you will see each skill and agent twice. Remove it with: ./setup.sh --uninstall"
  local n
  for n in $AGENTS; do link_one "$CLAUDE_HOME/agents/$n.md" "$PLUGIN_DIR/agents/$n.md"; done
  for n in $SKILLS; do link_one "$CLAUDE_HOME/skills/$n" "$PLUGIN_DIR/skills/$n"; done
  remove_duplicate_hooks "ai-task-router" "that repeat the devflow ai-task-router reminder" "$REMINDER_CMD"
  if need_python "$SETTINGS"; then
    if [ "$dry" = 1 ]; then say "  would add the push-gate and reminder hooks to $SETTINGS"
    else
      [ -f "$SETTINGS" ] && [ ! -f "$(backup_dir)/settings.json" ] && cp "$SETTINGS" "$(backup_dir)/settings.json"
      [ "$(py add "$SETTINGS" PreToolUse Bash "$GATE_CMD" block)" = added ] && record hook-added "$SETTINGS" "$GATE_CMD" && note "added the push-gate hook"
      [ "$(py add "$SETTINGS" UserPromptSubmit '' "$REMINDER_CMD" '')" = added ] && record hook-added "$SETTINGS" "$REMINDER_CMD" && note "added the ai-task-router reminder hook"
    fi
  fi
  say ""
  say "Done. Restart Claude Code. Use: /ship-change <what to change>    /retro <what went wrong>"
  say "Edits in $PLUGIN_DIR take effect at once. Do not move this clone: the links and the hook point into it."
}

# -------------------------------------------------------------- uninstall ----

uninstall() {
  [ -f "$MANIFEST" ] || die "no install record at $MANIFEST for this scope${project:+ and project}. Nothing to undo."
  say "Undoing the install recorded in $MANIFEST"
  local lines i line kind path extra
  lines=$(sed '1!G;h;$!d' "$MANIFEST")   # reverse order (BSD and GNU sed)
  while IFS="$(printf '\t')" read -r kind path extra; do
    [ -n "$kind" ] || continue
    case "$kind" in
      linked)
        if is_our_link "$path"; then act rm "$path" && note "removed link $path"; fi ;;
      unlinked)
        [ -e "$path" ] || [ -z "$extra" ] || { act ln -s "$extra" "$path" && note "re-linked $path"; } ;;
      moved)
        if [ -e "$path" ] || [ -L "$path" ]; then warn "$path exists again; left the backup at $extra"
        elif [ -e "$extra" ] || [ -L "$extra" ]; then act mkdir -p "$(dirname "$path")"; act mv "$extra" "$path" && note "restored $path"
        else warn "backup missing: $extra"; fi ;;
      hook-added)
        need_python "$path" && { [ "$dry" = 1 ] && say "  would drop hook from $path" || { py drop "$path" "$extra" >/dev/null; note "removed hook from $path"; }; } ;;
      hook-removed)
        need_python "$path" && { [ "$dry" = 1 ] && say "  would restore hook(s) in $path" || { py restore "$path" "$extra" >/dev/null; note "restored hook(s) in $path"; }; } ;;
      renamed)
        # shellcheck disable=SC2086
        need_python "$path" && { [ "$dry" = 1 ] && say "  would undo agent renames in $path" || { py unrename "$path" $AGENTS >/dev/null; note "undid agent renames in $path"; }; } ;;
      plugin-installed)
        if [ -n "$extra" ] && [ ! -d "$extra" ]; then warn "project $extra is gone; skipped: claude plugin uninstall $PLUGIN@$MARKET --scope $path"
        else ( cd "${extra:-.}" && act claude plugin uninstall "$PLUGIN@$MARKET" --scope "$path" ) || warn "plugin uninstall failed"; fi ;;
      marketplace-added)
        if [ -n "$extra" ] && [ ! -d "$extra" ]; then warn "project $extra is gone; skipped: claude plugin marketplace remove $MARKET --scope $path"
        else ( cd "${extra:-.}" && act claude plugin marketplace remove "$MARKET" --scope "$path" ) || warn "marketplace remove failed"; fi ;;
    esac
  done <<EOF
$lines
EOF
  if [ "$dry" = 0 ]; then
    mkdir -p "$(backup_dir)" && mv "$MANIFEST" "$(backup_dir)/uninstalled-manifest.tsv"
  fi
  say "Done. Restart Claude Code."
}

# ------------------------------------------------------------------ check ----

check() {
  say "devflow check (config dir: $CLAUDE_HOME)"
  if have claude; then
    note "claude: $(claude --version 2>/dev/null | head -1)"
    if claude_json_has list "\"$PLUGIN@"; then note "plugin $PLUGIN: installed"; else note "plugin $PLUGIN: not installed (for this folder's scopes)"; fi
  else
    note "claude: not on PATH"
  fi
  local n p links=0 dups=0
  for n in $AGENTS; do
    p="$CLAUDE_HOME/agents/$n.md"
    if is_our_link "$p"; then links=$((links+1)); elif [ -e "$p" ]; then dups=$((dups+1)); note "agent copy outside devflow: $p (overrides the plugin's $n)"; fi
  done
  for n in $SKILLS; do
    p="$CLAUDE_HOME/skills/$n"
    if is_our_link "$p"; then links=$((links+1)); elif [ -e "$p" ]; then dups=$((dups+1)); note "skill copy outside devflow: $p"; fi
  done
  note "link-mode links into this clone: $links"
  if [ -f "$SETTINGS" ] && have_python; then
    py find "$SETTINGS" "push-gate.sh" | sed 's/^/  - settings hook: /'
    py find "$SETTINGS" "ai-task-router" | sed 's/^/  - settings hook: /'
  fi
  for t in git python3 gh jq; do have "$t" && note "$t: found" || note "$t: missing"; done
  ls "$STATE_DIR"/*.tsv >/dev/null 2>&1 && note "install records: $(ls "$STATE_DIR"/*.tsv | tr '\n' ' ')"
  [ "$dups" = 0 ] || say "Fix duplicates with: ./setup.sh (it offers to move them to a backup)"
}

# ------------------------------------------------------------------- main ----

[ -d "$PLUGIN_DIR/.claude-plugin" ] || die "run setup.sh from a devflow clone (missing $PLUGIN_DIR)"
have git || die "git is required"
[ "$dry" = 1 ] && say "(dry run: nothing will be changed)"

case "$action" in
  check) check ;;
  uninstall) uninstall ;;
  install)
    if [ -f "$MANIFEST" ] && [ "$dry" = 0 ]; then
      say "Note: an earlier install is recorded in $MANIFEST; this run adds to it."
    fi
    if [ "$mode" = plugin ]; then install_plugin; else install_link; fi ;;
esac
