#!/usr/bin/env bash
# Tests for plugins/devflow/scripts/push-gate.sh.
# Usage: tests/push-gate.test.sh [jq|python|sed]   (default: run every parser that is available)
# Builds throwaway repos in a temp dir; touches nothing else. Runs on macOS bash 3.2 and Linux.

here=$(cd "$(dirname "$0")" && pwd)
gate="$here/../plugins/devflow/scripts/push-gate.sh"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/push-gate-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

repo="$tmp/repo"; other="$tmp/elsewhere"
mkdir -p "$repo" "$other"
git -C "$repo" init -q -b main
echo a > "$repo/a"; git -C "$repo" add a; git -C "$repo" commit -qm one
git -C "$repo" branch other
echo b >> "$repo/a"; git -C "$repo" commit -qam two
git -C "$repo" tag v1
head=$(git -C "$repo" rev-parse HEAD)
verdict="$repo/.git/pr-gate-verdict"

esc() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }
pass=0; fail=0
# expect <0|2> <cwd> <command> <description>
expect() {
  local want=$1 cwd=$2 cmd=$3 desc=$4 got
  printf '{"session_id":"t","hook_event_name":"PreToolUse","tool_name":"Bash","cwd":"%s","tool_input":{"command":"%s","description":"x"}}' \
    "$(esc "$cwd")" "$(esc "$cmd")" | DEVFLOW_PUSH_GATE_PARSER=$parser bash "$gate" >/dev/null 2>"$tmp/err"
  got=$?
  if [ "$got" = "$want" ]; then pass=$((pass+1)); else fail=$((fail+1)); printf '  FAIL [%s] %s: want %s got %s (%s)\n' "$parser" "$desc" "$want" "$got" "$(head -1 "$tmp/err")"; fi
}

run_suite() {
  rm -f "$verdict"
  expect 0 "$repo" 'ls -la'                                  'non-git command'
  expect 0 "$repo" 'git status'                              'git without push'
  expect 0 "$repo" 'echo "git push"'                         'push only inside echo'
  expect 2 "$repo" 'git push'                                'no verdict file'
  expect 2 "$repo" 'git push origin HEAD'                    'no verdict, explicit HEAD'
  expect 0 "$repo" 'git push --dry-run'                      'dry run'
  expect 0 "$repo" 'git push origin --delete old'            'delete remote branch'
  expect 0 "$repo" 'git push origin :old'                    'delete via empty src'
  expect 0 "$repo" 'git push origin v1'                      'tag push'
  expect 2 "$repo" 'git push --all'                          '--all cannot be checked'
  expect 2 "$other" "(cd $repo && git push)"                 'subshell, unapproved'
  expect 2 "$repo" '{ git push; }'                           'brace group, unapproved'
  expect 2 "$repo" 'if true; then git push; fi'              'if/then, unapproved'
  expect 2 "$repo" 'x=$(git push)'                           'command substitution, unapproved'
  expect 2 "$repo" 'echo `git push`'                         'backticks, unapproved'
  expect 2 "$repo" 'sh -c "git push"'                        'sh -c, unapproved'
  expect 2 "$other" "bash -lc 'cd $repo && git push'"        'bash -lc with cd, unapproved'
  expect 2 "$repo" 'echo main | xargs git push origin'       'xargs, unapproved'
  expect 2 "$repo" '! git push'                              'negation, unapproved'
  expect 0 "$repo" 'echo $(date) && (ls) && { pwd; }'        'grouping without push'
  expect 0 "$repo" 'git commit -m "push the fix"'            'push only inside a commit message'
  expect 0 "$repo" 'git log --grep=push'                     'push inside a git log flag'
  expect 2 "$repo" 'sudo git push'                           'sudo, unapproved'
  expect 2 "$repo" 'nice -n 10 git push'                     'nice -n 10, unapproved'
  expect 2 "$repo" 'timeout 30s git push'                    'timeout 30s, unapproved'
  expect 2 "$repo" '\git push'                               'backslash git, unapproved'

  echo "$head approve" > "$verdict"
  expect 0 "$repo" 'git push'                                'approved HEAD'
  expect 0 "$repo" 'git push -u origin main'                 'approved, branch named'
  expect 0 "$repo" 'git push 2>&1 | tail -2'                 'approved, with redirection and pipe'
  expect 0 "$repo" 'git add a && git commit -m "x" && git push' 'approved, compound command'
  expect 2 "$repo" 'git push origin other'                   'other branch is a different commit'
  expect 2 "$repo" 'git push origin main && git push origin other' 'second push in one command unapproved'
  expect 0 "$other" "cd $repo && git push"                   'cd into the repo first'
  expect 0 "$other" "git -C $repo push"                      'git -C repo'
  expect 2 "$other" 'git push'                               'cwd is not a repo'
  expect 0 "$repo" 'GIT_TRACE=0 git push'                    'env assignment prefix'

  echo "$head approve-with-comments" > "$verdict"
  expect 0 "$repo" 'git push'                                'approve-with-comments'
  echo "$head request-changes" > "$verdict"
  expect 2 "$repo" 'git push'                                'request-changes'
  echo "0000000000000000000000000000000000000000 approve" > "$verdict"
  expect 2 "$repo" 'git push'                                'verdict for another sha'
  : > "$verdict"
  expect 2 "$repo" 'git push'                                'empty verdict file'
  echo "$head approve" > "$verdict"
  expect 0 "$other" "(cd $repo && git push)"                 'subshell, approved'
  expect 0 "$repo" 'sh -c "git push origin main"'            'sh -c, approved'
}

parsers=${1:-"jq python sed"}
for parser in $parsers; do
  case "$parser" in
    jq) command -v jq >/dev/null 2>&1 || { echo "skip jq (not installed)"; continue; } ;;
    python) command -v python3 >/dev/null 2>&1 || { echo "skip python (python3 not installed)"; continue; } ;;
  esac
  echo "parser: $parser"
  run_suite
done
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
