#!/usr/bin/env bash
# Runs the devflow eval suite (plugins/devflow/evals) with `claude plugin eval`.
#
#   tests/run-evals.sh                 cheap cases (tag: cheap) — under $0.10, ~1 minute
#   tests/run-evals.sh --all           every case, including the ship-change pipeline cases
#                                      (they start opus reviewer agents: more cost, 10–40 minutes)
#   tests/run-evals.sh --all --runs 1  any extra flags go to `claude plugin eval`
#   tests/run-evals.sh --case 'push-gate-*'   a --case (name glob) or --tag you pass replaces the
#   tests/run-evals.sh --tag pipeline         default tag filter, so the cases you name are the ones that run
#
# macOS: /usr/bin/git is an xcrun shim, and the eval's OS sandbox stops it from
# working (it must write a cache file outside the sandbox). Cases tagged
# needs-git therefore only pass on Linux, such as CI. On macOS this script runs
# the sandbox-safe cases only by default, refuses --all, and exits 1 when a --case or --tag
# selects a needs-git case (or a --case pattern it cannot check) instead of running nothing.
#
# Runs count against your Claude usage. Reports stay local (--no-publish).
# --scaffold runs each case's fixture.sh, which builds a small git repo in the run's empty workspace.
# DEVFLOW_EVALS_MAC_SHIM=0|1 overrides the macOS shim detection (used by tests/run-evals.test.sh).

here=$(cd "$(dirname "$0")" && pwd)
plugin="$here/../plugins/devflow"

mac_shim=0
[ "$(uname)" = Darwin ] && [ "$(command -v git)" = /usr/bin/git ] && mac_shim=1
case "${DEVFLOW_EVALS_MAC_SHIM:-}" in 0|1) mac_shim=$DEVFLOW_EVALS_MAC_SHIM ;; esac

filter=(--tag cheap)
[ "$mac_shim" = 1 ] && filter=(--tag sandbox-safe)
all=0
if [ "${1:-}" = --all ]; then
  if [ "$mac_shim" = 1 ]; then
    echo "--all needs git inside the eval sandbox, which the macOS xcrun shim breaks. Run it on Linux (CI)." >&2
    exit 1
  fi
  filter=(); all=1; shift
fi

# trim <string>: strip leading and trailing whitespace.
trim() {
  local s=$1
  s=${s#"${s%%[![:space:]]*}"}
  s=${s%"${s##*[![:space:]]}"}
  printf '%s' "$s"
}

# split_commas <string>: sets split_out to the trimmed, non-empty comma parts. Never pathname-expands.
split_commas() {
  local rest=$1 part
  split_out=()
  while :; do
    part=$(trim "${rest%%,*}")
    if [ -n "$part" ]; then split_out+=("$part"); fi
    case "$rest" in *,*) rest=${rest#*,} ;; *) break ;; esac
  done
}

# glob_match <name> <glob>: success if the name matches the glob (*, ?, [...], [!...]).
glob_match() {
  # The glob is the user's --case value; it must stay unquoted to act as a pattern.
  # shellcheck disable=SC2254
  case "$1" in $2) return 0 ;; esac
  return 1
}

# has_tag <",a,b," tag string> <tag>: whole-word tag match (the tag is quoted, so never a glob).
has_tag() {
  case "$1" in *",$2,"*) return 0 ;; esac
  return 1
}

# uncheckable <--case value>: brace, extglob or leading-! syntax that bash `case` does not evaluate the way the CLI may.
uncheckable() {
  case "$1" in
    *'{'*|*'}'*|*'('*|*')'*|'!'*) return 0 ;;
  esac
  return 1
}

# A --case or --tag the user passes replaces the default tag filter.
# --case takes a name glob. --tag takes exact tag names and is variadic: every following
# argument that does not start with - is another tag value.
case_all=()    # checkable --case values, whole
case_pats=()   # the same values plus their comma-split parts
unchecked=()   # --case values the script cannot check
tag_vals=()    # --tag values, comma-split
selected=0
if [ "$all" = 0 ]; then
  args=("$@")
  n=${#args[@]}; i=0; in_tag=0
  while [ "$i" -lt "$n" ]; do
    a=${args[$i]}; i=$((i+1))
    case "$a" in
      --case|--tag)
        flag=$a
        if [ "$i" -ge "$n" ] || [ -z "${args[$i]}" ]; then echo "$flag needs a value" >&2; exit 2; fi
        v=${args[$i]}; i=$((i+1))
        ;;
      --case=*|--tag=*)
        flag=${a%%=*}; v=${a#*=}
        if [ -z "$v" ]; then echo "$flag needs a value" >&2; exit 2; fi
        ;;
      -*) in_tag=0; continue ;;
      *)
        if [ "$in_tag" = 1 ]; then
          split_commas "$a"
          if [ "${#split_out[@]}" -gt 0 ]; then tag_vals+=("${split_out[@]}"); fi
        fi
        continue
        ;;
    esac
    selected=1
    if [ "$flag" = --case ]; then
      in_tag=0
      if uncheckable "$v"; then
        unchecked+=("$v")
      else
        case_all+=("$v"); case_pats+=("$v")
        split_commas "$v"
        if [ "${#split_out[@]}" -gt 0 ]; then case_pats+=("${split_out[@]}"); fi
      fi
    else
      in_tag=1
      split_commas "$v"
      if [ "${#split_out[@]}" -gt 0 ]; then tag_vals+=("${split_out[@]}"); fi
    fi
  done
  if [ "$selected" = 1 ]; then filter=(); fi
fi

if [ "$selected" = 1 ]; then
  if [ "$mac_shim" = 1 ] && [ "${#unchecked[@]}" -gt 0 ]; then
    for v in "${unchecked[@]}"; do
      echo "macOS: cannot check --case '$v' for needs-git cases (only *, ? and [...] are supported here). Use a simpler pattern, or run on Linux (CI)." >&2
    done
    exit 1
  fi

  # One scan of the cases: names and tags, from their name: and tags: [..] lines.
  if [ "$mac_shim" = 1 ] || [ "${#case_all[@]}" -gt 0 ]; then
    names=(); tagstrs=()
    for f in "$plugin"/evals/*/case.yaml; do
      [ -f "$f" ] || continue
      nm=$(sed -n 's/^name:[[:space:]]*//p' "$f" | head -1 | tr -d "\"'")
      nm=$(trim "$nm")
      tg=$(sed -n 's/^tags:[[:space:]]*\[\(.*\)\].*/\1/p' "$f" | head -1 | tr -d "\"' \t")
      if [ -z "$nm" ] || [ -z "$tg" ]; then
        if [ "$mac_shim" = 1 ]; then
          echo "macOS: cannot read the name and tags from $f, so cannot tell which cases need git." >&2
          exit 1
        fi
        continue
      fi
      names+=("$nm"); tagstrs+=(",$tg,")
    done
  fi

  if [ "$mac_shim" = 1 ]; then
    needs=(); idx=0
    while [ "$idx" -lt "${#names[@]}" ]; do
      hit=0
      for p in "${case_pats[@]}"; do
        if glob_match "${names[$idx]}" "$p"; then hit=1; fi
      done
      for t in "${tag_vals[@]}"; do
        if has_tag "${tagstrs[$idx]}" "$t"; then hit=1; fi
      done
      if [ "$hit" = 1 ] && has_tag "${tagstrs[$idx]}" needs-git; then needs+=("${names[$idx]}"); fi
      idx=$((idx+1))
    done
    if [ "${#needs[@]}" -gt 0 ]; then
      list=""
      for nm in "${needs[@]}"; do list=${list:+$list, }$nm; done
      echo "macOS: $list need git inside the eval sandbox, which the macOS xcrun shim breaks. Run them on Linux (CI)." >&2
      exit 1
    fi
  fi

  # A --case that matches no case name: warn, and pass it on as is.
  for v in "${case_all[@]}"; do
    found=0
    for nm in "${names[@]}"; do
      if glob_match "$nm" "$v"; then found=1; fi
    done
    if [ "$found" = 0 ]; then
      echo "warning: --case '$v' matches no eval case in plugins/devflow/evals; passing it to claude plugin eval as is" >&2
    fi
  done
elif [ "$mac_shim" = 1 ] && [ "$all" = 0 ]; then
  echo "macOS: running sandbox-safe cases only (needs-git cases run on Linux)." >&2
fi

# Grants are global to the run: what the ship-change pipeline and the push cases need.
# Bash always runs inside Claude Code's OS sandbox during evals.
grants=(Write Edit "Bash(git *)" "Bash(ls *)" "Bash(cat *)" "Bash(mkdir *)" "Bash(date *)" "Bash(npm *)" "Bash(node *)")

exec claude plugin eval "$plugin" \
  --scaffold \
  --trust-plugin \
  --no-publish \
  --allow-tools "${grants[@]}" \
  --ablation with-without \
  --concurrency 2 \
  ${filter[@]+"${filter[@]}"} \
  "$@"
