#!/usr/bin/env bash
# devflow push gate — PreToolUse hook for the Bash tool.
#
# Blocks a `git push` that Claude runs unless the pr-gate agent approved the
# exact commit being pushed. pr-gate records "<sha> <verdict>" in
# <worktree top level>/.devflow/pr-gate-verdict. That file is read first and, when
# it exists, alone decides. When it does not exist, the older location
# $(git rev-parse --git-path pr-gate-verdict) is read, so older installs keep
# working. Verdicts approve and approve-with-comments allow the push, anything
# else blocks it.
#
# Exit 0 = allow. Exit 2 = block; stderr is shown to Claude as the reason.
# Only pushes Claude runs are gated: the user can always push from a terminal.
# This is a guardrail against forgetting the review, not a security boundary:
# shell aliases, functions, eval and scripts that push are not seen.
# Must run on macOS bash 3.2 and Linux. No GNU-only flags.

input=$(cat)

# Fast path: anything without "push" in it is not a push. Never fail here.
case "$input" in
  *push*) ;;
  *) exit 0 ;;
esac

deny() {
  printf 'devflow push gate: %s\n' "$1" >&2
  printf 'Run the pr-gate agent on the committed branch first; it records its verdict for this exact commit. The user can push manually from a terminal if they choose.\n' >&2
  exit 2
}

# --- Read tool_input.command and cwd from the hook JSON -----------------------
parser="${DEVFLOW_PUSH_GATE_PARSER:-auto}"   # test override: jq | python | sed
json_get() {   # $1 = jq path, $2 = python expression on d
  if { [ "$parser" = auto ] || [ "$parser" = jq ]; } && command -v jq >/dev/null 2>&1; then
    printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null
    return
  fi
  if { [ "$parser" = auto ] || [ "$parser" = python ]; } && command -v python3 >/dev/null 2>&1; then
    printf '%s' "$input" | python3 -I -c "import json,sys
d=json.load(sys.stdin)
v=$2
print(v if isinstance(v,str) else '')" 2>/dev/null
    return
  fi
  return 1
}

cmd=$(json_get '.tool_input.command' 'd.get("tool_input",{}).get("command","")')
cwd=$(json_get '.cwd' 'd.get("cwd","")')
if [ -z "$cmd" ]; then
  # Last resort: pull the string out with sed and turn escaped newlines into separators.
  cmd=$(printf '%s' "$input" | sed -nE 's/.*"command"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p' | sed -e 's/\\n/;/g' -e 's/\\"/"/g' -e 's/\\\\/\\/g')
  cwd=$(printf '%s' "$input" | sed -nE 's/.*"cwd"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p')
fi
[ -n "$cmd" ] || deny "could not read the Bash command from the hook input, so this push cannot be checked."
[ -n "$cwd" ] || cwd=$PWD

# --- Helpers ------------------------------------------------------------------
resolve_dir() {   # $1 = base dir, $2 = path (absolute, ~, or relative)
  case "$2" in
    /*) printf '%s' "$2" ;;
    "~") printf '%s' "$HOME" ;;
    "~/"*) printf '%s/%s' "$HOME" "${2#\~/}" ;;
    *) printf '%s/%s' "$1" "$2" ;;
  esac
}

strip_quotes() { local s=$1; s=${s#\"}; s=${s%\"}; s=${s#\'}; s=${s%\'}; printf '%s' "$s"; }

check_sha() {   # $1 = repo dir, $2 = commit sha, $3 = label for messages
  local dir=$1 sha=$2 label=$3 vf top new v_sha v_verdict
  vf=$(git -C "$dir" rev-parse --git-path pr-gate-verdict 2>/dev/null) || deny "$dir is not a git repository."
  case "$vf" in /*) ;; *) vf="$dir/$vf" ;; esac
  # New location first. Anything there (even empty or broken) decides: no fallback.
  # No work tree (bare repo, cwd inside .git): only the old location applies.
  top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || top=""
  if [ -n "$top" ]; then
    new="$top/.devflow/pr-gate-verdict"
    if [ -e "$new" ] || [ -L "$new" ]; then
      vf=$new
      [ -f "$vf" ] || deny "the pr-gate verdict file $vf is empty or malformed."
    fi
  fi
  [ -f "$vf" ] || deny "no pr-gate verdict found for $label (${sha:0:12})."
  v_sha=""; v_verdict=""
  read -r v_sha v_verdict < "$vf"
  [ -n "$v_sha" ] || deny "the pr-gate verdict file $vf is empty or malformed."
  [ "$v_sha" = "$sha" ] || deny "the pr-gate verdict is for ${v_sha:0:12}, but $label is ${sha:0:12}. The commit changed after the review."
  case "$v_verdict" in
    approve|approve-with-comments) return 0 ;;
    *) deny "pr-gate's verdict for ${sha:0:12} is '$v_verdict'." ;;
  esac
}

check_push() {   # $1 = repo dir, then the arguments after "push"
  local dir=$1 remote="" refspecs="" a src sha
  shift
  while [ $# -gt 0 ]; do
    a=$1; shift
    case "$a" in
      -n|--dry-run) return 0 ;;
      -d|--delete) return 0 ;;
      --all|--mirror|--branches) deny "'git push $a' pushes many refs at once and cannot be checked; push one branch." ;;
      -o|--push-option|--repo|--receive-pack|--exec) shift ;;
      -*) ;;
      [0-9]\>*|\>*|[0-9]\<*|\<*) ;;   # redirections such as 2>&1
      *)
        a=$(strip_quotes "$a")
        if [ -z "$remote" ]; then remote=$a; else refspecs="$refspecs $a"; fi
        ;;
    esac
  done
  [ -n "$refspecs" ] || refspecs="HEAD"
  for a in $refspecs; do
    a=${a#+}
    src=${a%%:*}
    [ -n "$src" ] || continue                                   # ":branch" deletes a remote branch
    case "$src" in refs/tags/*) continue ;; esac
    git -C "$dir" rev-parse -q --verify "refs/tags/$src" >/dev/null 2>&1 && continue   # tag push
    sha=$(git -C "$dir" rev-parse -q --verify "$src^{commit}" 2>/dev/null) \
      || deny "cannot resolve '$src' in $dir to a commit, so this push cannot be checked."
    check_sha "$dir" "$sha" "'$src'"
  done
  return 0
}

# --- Walk the command segment by segment ---------------------------------------
# Separators: ; | & plus ( ) ` { } so that subshells, $(…), backticks and
# brace groups become their own segments. Quotes are dropped so that
# sh -c "git push" reads as sh -c git push.
dir=$cwd
segments=$(printf '%s\n' "$cmd" | tr ';|&()`{}' '\n\n\n\n\n\n\n\n' | tr -d "\"'")
set -f
while IFS= read -r seg; do
  # shellcheck disable=SC2086  # word splitting is intended; globbing is off
  set -- $seg
  [ $# -gt 0 ] || continue
  # Skip what can stand before the real command: VAR=x, wrappers, shell
  # keywords, "sh -c" and xargs, and their -options (no command starts with -).
  while [ $# -gt 0 ]; do
    case "$1" in
      *=*|-*) shift ;;
      env|command|exec|time|nohup|xargs|sudo|nice|timeout|then|do|else|if|elif|while|until|'!') shift ;;
      sh|bash|zsh|*/sh|*/bash|*/zsh) shift ;;
      *[!0-9.smhd]*) break ;;      # a real word: the command
      *) shift ;;                  # a bare number or duration (nice -n 10, timeout 30s)
    esac
  done
  [ $# -gt 0 ] || continue
  if [ "$1" = cd ]; then
    [ $# -ge 2 ] && dir=$(resolve_dir "$dir" "$2")
    continue
  fi
  case "$1" in git|*/git|\\git) ;; *) continue ;; esac
  shift
  gdir=$dir
  while [ $# -gt 0 ]; do
    case "$1" in
      -C) [ $# -ge 2 ] && gdir=$(resolve_dir "$dir" "$(strip_quotes "$2")"); shift 2 ;;
      -c) shift 2 ;;
      -*) shift ;;
      *) break ;;
    esac
  done
  [ "${1:-}" = push ] || continue
  shift
  check_push "$gdir" "$@"
done <<EOF
$segments
EOF
set +f
exit 0
