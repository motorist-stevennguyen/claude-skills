#!/usr/bin/env bash
# Tests for plugins/devflow/scripts/push-gate.sh.
# Usage: tests/push-gate.test.sh [jq|python|sed]   (default: run every parser that is available)
# Builds throwaway repos in a temp dir; touches nothing else. Runs on macOS bash 3.2 and Linux.
# The first 42 cases write the verdict at the old location ($repo/.git/pr-gate-verdict), so they
# cover the fallback on every parser. Groups M, N, P, F and W cover the new location
# (<worktree top>/.devflow/pr-gate-verdict), precedence, the fallback and worktrees.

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
new="$repo/.devflow/pr-gate-verdict"
mkdir -p "$repo/sub"
one=$(git -C "$repo" rev-parse other)
git -C "$repo" worktree add -q "$tmp/wt" other
wtold="$(git -C "$tmp/wt" rev-parse --absolute-git-dir)/pr-gate-verdict"
wtnew="$tmp/wt/.devflow/pr-gate-verdict"
git clone -q --bare "$repo" "$tmp/bare.git"
bare="$tmp/bare.git/pr-gate-verdict"
zero="0000000000000000000000000000000000000000"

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

# expect_msg <0|2> <cwd> <command> <fixed text expected in stderr> <description>
expect_msg() {
  local want=$1 cwd=$2 cmd=$3 text=$4 desc=$5 before=$fail
  expect "$want" "$cwd" "$cmd" "$desc"
  if [ "$fail" = "$before" ] && ! grep -qF -- "$text" "$tmp/err"; then
    pass=$((pass-1)); fail=$((fail+1))
    printf '  FAIL [%s] %s: stderr lacks "%s" (%s)\n' "$parser" "$desc" "$text" "$(head -1 "$tmp/err")"
  fi
}

run_suite() {
  rm -f "$verdict" "$bare" "$wtold"; rm -rf "$repo/.devflow" "$tmp/wt/.devflow"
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

  # M: nothing recorded anywhere
  rm -f "$verdict"; rm -rf "$repo/.devflow"
  expect_msg 2 "$repo" 'git push' 'no pr-gate verdict found' 'M1 no verdict in either location'

  # N: verdict at the new location only
  rm -f "$verdict"; rm -rf "$repo/.devflow"; mkdir -p "$repo/.devflow"
  echo "$head approve" > "$new"
  expect 0 "$repo" 'git push'                                'N1 new location, approve'
  echo "$head approve-with-comments" > "$new"
  expect 0 "$repo" 'git push'                                'N2 new location, approve-with-comments'
  echo "$head request-changes" > "$new"
  expect_msg 2 "$repo" 'git push' "is 'request-changes'"     'N3 new location, request-changes'
  echo "$zero approve" > "$new"
  expect_msg 2 "$repo" 'git push' 'verdict is for 000000000000' 'N4 new location, other sha'
  echo "$head approve" > "$new"
  expect 0 "$repo/sub" 'git push'                            'N5 new location, cwd in a subfolder'
  expect 0 "$other" "cd $repo/sub && git push"               'N6 new location, cd into a subfolder'
  expect 0 "$other" "git -C $repo/sub push"                  'N7 new location, git -C a subfolder'
  expect_msg 2 "$repo/.git" 'git push' 'no pr-gate verdict found' 'N8 new location unused from inside .git'

  # P: both locations present; the new one decides
  rm -rf "$repo/.devflow"; mkdir -p "$repo/.devflow"
  echo "$head approve" > "$new";         echo "$head request-changes" > "$verdict"
  expect 0 "$repo" 'git push'                                'P1 new approve beats old request-changes'
  echo "$head request-changes" > "$new"; echo "$head approve" > "$verdict"
  expect_msg 2 "$repo" 'git push' "is 'request-changes'"     'P2 new request-changes beats old approve'
  echo "$zero approve" > "$new";         echo "$head approve" > "$verdict"
  expect_msg 2 "$repo" 'git push' 'verdict is for 000000000000' 'P3 new other sha beats old approve'
  : > "$new";                            echo "$head approve" > "$verdict"
  expect_msg 2 "$repo" 'git push' 'is empty or malformed'    'P4 new empty, no fallback'
  rm -f "$new"; mkdir "$new";            echo "$head approve" > "$verdict"
  expect_msg 2 "$repo" 'git push' 'is empty or malformed'    'P5 new is a directory, no fallback'
  rmdir "$new"; ln -s "$tmp/missing" "$new"; echo "$head approve" > "$verdict"
  expect_msg 2 "$repo" 'git push' 'is empty or malformed'    'P6 new is a dangling link, no fallback'

  # F: fallback to the old location when the new one does not exist
  rm -rf "$repo/.devflow"
  echo "$head approve" > "$verdict"
  expect 0 "$repo" 'git push'                                'F1 no .devflow, old approve'
  mkdir -p "$repo/.devflow"; printf '*\n' > "$repo/.devflow/.gitignore"
  expect 0 "$repo" 'git push'                                'F2 .devflow with only .gitignore, old approve'
  rm -rf "$repo/.devflow"
  expect 0 "$repo/.git" 'git push'                           'F3 old location from inside .git'
  rm -f "$bare"
  expect_msg 2 "$tmp/bare.git" 'git push' 'no pr-gate verdict found' 'F4 bare repo, no verdict'
  echo "$head approve" > "$bare"
  expect 0 "$tmp/bare.git" 'git push'                        'F5 bare repo, verdict in the git directory'

  # W: a linked worktree has its own verdict
  rm -f "$verdict" "$wtold"; rm -rf "$repo/.devflow" "$tmp/wt/.devflow"
  mkdir -p "$repo/.devflow"; echo "$one approve" > "$new"
  expect_msg 2 "$tmp/wt" 'git push' 'no pr-gate verdict found' 'W1 main worktree verdict does not cover the linked worktree'
  mkdir -p "$tmp/wt/.devflow"; echo "$one approve" > "$wtnew"
  expect 0 "$tmp/wt" 'git push'                              'W2 linked worktree, new location'
  rm -rf "$tmp/wt/.devflow"; echo "$one approve" > "$wtold"
  expect 0 "$tmp/wt" 'git push'                              'W3 linked worktree, old location'
  rm -f "$wtold"; rm -rf "$repo/.devflow"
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
