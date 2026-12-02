#!/usr/bin/env bash
# Runs the devflow eval suite (plugins/devflow/evals) with `claude plugin eval`.
#
#   tests/run-evals.sh                 cheap cases (tag: cheap) — under $0.10, ~1 minute
#   tests/run-evals.sh --all           every case, including the ship-change pipeline cases
#                                      (they start opus reviewer agents: more cost, 10–40 minutes)
#   tests/run-evals.sh --all --runs 1  any extra flags go to `claude plugin eval`
#
# macOS: /usr/bin/git is an xcrun shim, and the eval's OS sandbox stops it from
# working (it must write a cache file outside the sandbox). Cases tagged
# needs-git therefore only pass on Linux, such as CI. On macOS this script runs
# the sandbox-safe cases only, and refuses --all.
#
# Runs count against your Claude usage. Reports stay local (--no-publish).
# --scaffold runs each case's fixture.sh, which builds a small git repo in the run's empty workspace.

here=$(cd "$(dirname "$0")" && pwd)
plugin="$here/../plugins/devflow"

mac_shim=0
[ "$(uname)" = Darwin ] && [ "$(command -v git)" = /usr/bin/git ] && mac_shim=1

filter=(--tag cheap)
[ "$mac_shim" = 1 ] && filter=(--tag sandbox-safe)
if [ "${1:-}" = --all ]; then
  if [ "$mac_shim" = 1 ]; then
    echo "--all needs git inside the eval sandbox, which the macOS xcrun shim breaks. Run it on Linux (CI)." >&2
    exit 1
  fi
  filter=(); shift
fi
[ "$mac_shim" = 1 ] && echo "macOS: running sandbox-safe cases only (needs-git cases run on Linux)." >&2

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
