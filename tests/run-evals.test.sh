#!/usr/bin/env bash
# Tests for tests/run-evals.sh: which --tag/--case filter reaches `claude plugin eval`,
# and when the macOS shim refuses a selection. Free: a stub `claude` on PATH records its
# arguments, so no eval runs and no usage is spent. Runs on macOS bash 3.2 and Linux.
# Usage: /bin/bash tests/run-evals.test.sh
# Every argument and name assertion is a fixed-string grep, so globs such as push-gate-* are
# compared literally.

here=$(cd "$(dirname "$0")" && pwd)
script="$here/run-evals.sh"
plugin="$here/../plugins/devflow"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/run-evals-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin" "$tmp/work"
cat > "$tmp/bin/claude" <<'EOF'
#!/bin/sh
# Stub: record each argument on its own line, run nothing.
for a in "$@"; do printf '%s\n' "$a"; done > "$STUB_ARGS"
exit 0
EOF
chmod +x "$tmp/bin/claude"

# The stub must be the only `claude` the script can find.
found=$(PATH="$tmp/bin:/usr/bin:/bin"; command -v claude)
if [ "$found" != "$tmp/bin/claude" ]; then
  echo "preflight failed: claude resolves to '$found', not the stub" >&2
  exit 1
fi

pass=0; fail=0; t=""; run_cwd="$tmp/work"; rc=""

# run <shim 0|1> [args...]: runs the script; sets rc; stderr in $tmp/err; stub args in $tmp/args (absent if the stub did not run)
run() {
  local shim=$1; shift
  rm -f "$tmp/args"
  ( cd "$run_cwd" && PATH="$tmp/bin:/usr/bin:/bin" DEVFLOW_EVALS_MAC_SHIM=$shim STUB_ARGS="$tmp/args" \
      /bin/bash "$script" "$@" ) >"$tmp/out" 2>"$tmp/err"
  rc=$?
}

# check <description> <command...>: the command is one of the predicates below
check() {
  local desc=$1; shift
  if "$@"; then pass=$((pass+1)); else fail=$((fail+1)); printf '  FAIL [%s] %s\n' "$t" "$desc"; fi
}

rc_is()      { [ "$rc" = "$1" ]; }
ran()        { [ -f "$tmp/args" ]; }
not_ran()    { [ ! -f "$tmp/args" ]; }
has_arg()    { grep -qxF -- "$1" "$tmp/args"; }
lacks_arg()  { ran && ! grep -qxF -- "$1" "$tmp/args"; }
count_arg()  { [ "$(grep -cxF -- "$1" "$tmp/args" 2>/dev/null)" = "$2" ]; }
has_pair()   { grep -xF -A1 -- "$1" "$tmp/args" 2>/dev/null | grep -qxF -- "$2"; }
err_has()    { grep -qF -- "$1" "$tmp/err"; }
err_lacks()  { ! grep -qF -- "$1" "$tmp/err"; }
tail_is()    { local n=$1; shift; printf '%s\n' "$@" > "$tmp/want"; tail -n "$n" "$tmp/args" 2>/dev/null | cmp -s - "$tmp/want"; }
all_args_are() { printf '%s\n' "$@" > "$tmp/want"; cmp -s "$tmp/args" "$tmp/want"; }

# 0. Every real case.yaml has a name and at least one tag (the script's parser relies on it).
t=0
n=0
for f in "$plugin"/evals/*/case.yaml; do
  [ -f "$f" ] || continue
  n=$((n+1))
  check "$f has a name" grep -q '^name: .' "$f"
  check "$f has tags" grep -q '^tags: \[.' "$f"
done
check "at least one case.yaml found" [ "$n" -ge 1 ]

# 1. Linux default: full argument list pinned.
t=1; run 0
check "exit 0" rc_is 0
check "argument list" all_args_are plugin eval "$plugin" --scaffold --trust-plugin --no-publish \
  --allow-tools Write Edit "Bash(git *)" "Bash(ls *)" "Bash(cat *)" "Bash(mkdir *)" "Bash(date *)" "Bash(npm *)" "Bash(node *)" \
  --ablation with-without --concurrency 2 --tag cheap

# 2. --all on Linux: no filter, the rest passed in order.
t=2; run 0 --all --runs 1 --max-cost-usd 10 --json eval-result.json --report eval-report.html
check "exit 0" rc_is 0
check "no --tag" lacks_arg --tag
check "no --all" lacks_arg --all
check "rest passed in order" tail_is 8 --runs 1 --max-cost-usd 10 --json eval-result.json --report eval-report.html

# 3. --case replaces the default (Linux).
t=3; run 0 --case push-gate-allows
check "exit 0" rc_is 0
check "pair --case push-gate-allows" has_pair --case push-gate-allows
check "no --tag" lacks_arg --tag
check "no warning" err_lacks "warning"

# 4. --tag replaces the default.
t=4; run 0 --tag pipeline
check "exit 0" rc_is 0
check "one --tag" count_arg --tag 1
check "pair --tag pipeline" has_pair --tag pipeline
check "no cheap" lacks_arg cheap

# 5. --case=X form.
t=5; run 0 --case=push-gate-allows
check "exit 0" rc_is 0
check "arg passed unchanged" has_arg --case=push-gate-allows
check "no --tag" lacks_arg --tag
t=5b; run 0 --tag=pipeline
check "exit 0" rc_is 0
check "arg passed unchanged" has_arg --tag=pipeline
check "no cheap" lacks_arg cheap
check "no --tag flag added" lacks_arg --tag

# 6. macOS default unchanged, with its notice.
t=6; run 1
check "exit 0" rc_is 0
check "pair --tag sandbox-safe" has_pair --tag sandbox-safe
check "notice" err_has "macOS: running sandbox-safe cases only"

# 7. macOS --all refused as before.
t=7; run 1 --all
check "exit 1" rc_is 1
check "claude not run" not_ran
check "message" err_has "--all needs git inside the eval sandbox"

# 8. macOS, a sandbox-safe case: replaces the default, no notice.
t=8; run 1 --case push-gate-blocks
check "exit 0" rc_is 0
check "pair passed" has_pair --case push-gate-blocks
check "no sandbox-safe" lacks_arg sandbox-safe
check "no notice" err_lacks "running sandbox-safe"
check "no warning" err_lacks "warning"

# 9, 10. macOS, a needs-git case: refused.
t=9; run 1 --case push-gate-allows
check "exit 1" rc_is 1
check "claude not run" not_ran
check "names the case" err_has "push-gate-allows"
check "says needs git" err_has "need git inside the eval sandbox"
t=10; run 1 --case=push-gate-allows
check "exit 1" rc_is 1
check "claude not run" not_ran
check "names the case" err_has "push-gate-allows"
check "says needs git" err_has "need git inside the eval sandbox"
t=10b; run 1 --tag=pipeline
check "exit 1" rc_is 1
check "claude not run" not_ran
check "names ship-change-standard" err_has "ship-change-standard"
check "names ship-change-high-risk" err_has "ship-change-high-risk"

# 11. Comma list holding a needs-git case.
t=11; run 1 --case push-gate-blocks,push-gate-allows
check "exit 1" rc_is 1
check "claude not run" not_ran
check "names push-gate-allows" err_has "push-gate-allows"
check "does not name push-gate-blocks" err_lacks "push-gate-blocks"

# 12, 13. Tags.
t=12; run 1 --tag pipeline
check "exit 1" rc_is 1
check "claude not run" not_ran
check "names ship-change-standard" err_has "ship-change-standard"
check "names ship-change-high-risk" err_has "ship-change-high-risk"
t=13; run 1 --tag cheap
check "exit 1" rc_is 1
check "claude not run" not_ran
check "names push-gate-allows" err_has "push-gate-allows"
check "does not name push-gate-blocks" err_lacks "push-gate-blocks"
t=13b; run 1 --tag sandbox-safe,pipeline
check "exit 1" rc_is 1
check "claude not run" not_ran
t=13c; run 1 --case push-gate-blocks --tag pipeline
check "exit 1 (union across flags)" rc_is 1
check "claude not run" not_ran
t=13d; run 1 --tag needs
check "exit 0 (whole-word tag match)" rc_is 0
check "claude ran" ran
check "one --tag" count_arg --tag 1
check "pair --tag needs" has_pair --tag needs
check "no default tag" lacks_arg sandbox-safe
t=13e; run 1 --case push-gate-blocks,no-trigger-question
check "exit 0" rc_is 0
check "claude ran" ran
check "no default tag" lacks_arg sandbox-safe
check "warning names the whole value" err_has "--case 'push-gate-blocks,no-trigger-question' matches no eval case"

# 14. A flag ends the variadic tag values.
t=14; run 1 --tag sandbox-safe --runs 1
check "exit 0" rc_is 0
check "--tag exactly once" count_arg --tag 1
check "--runs 1 passed" has_pair --runs 1
t=14b; run 1 --tag sandbox-safe --json cheap
check "exit 0 (cheap follows --json, so is not a tag)" rc_is 0
check "claude ran" ran

# 15. A --case that matches nothing: warning, pass-through.
t=15; run 1 --case no-such-case
check "exit 0" rc_is 0
check "passed through" has_pair --case no-such-case
check "warning names it" err_has "--case 'no-such-case' matches no eval case"

# 16. Missing value.
t=16; run 0 --case=
check "exit 2" rc_is 2
check "claude not run" not_ran
check "message" err_has "--case needs a value"

# G. Globs.
t=G1; run 1 --case 'push-gate-*'
check "exit 1" rc_is 1
check "claude not run" not_ran
check "names push-gate-allows" err_has "push-gate-allows"
check "does not name push-gate-blocks" err_lacks "push-gate-blocks"
t=G2; run 1 --case '*-blocks'
check "exit 0" rc_is 0
check "glob passed literally" has_pair --case '*-blocks'
check "no warning" err_lacks "warning"
check "no sandbox-safe" lacks_arg sandbox-safe
t=G3; mkdir -p "$tmp/cwd3" && : > "$tmp/cwd3/push-gate-x"; run_cwd="$tmp/cwd3"; run 0 --case 'push-gate-*'; run_cwd="$tmp/work"
check "exit 0" rc_is 0
check "glob reaches claude literally" has_pair --case 'push-gate-*'
check "glob not expanded to the file" lacks_arg push-gate-x
check "no --tag" lacks_arg --tag
check "no warning" err_lacks "warning"
t=G3b; mkdir -p "$tmp/cwd3b" && : > "$tmp/cwd3b/push-gate-axe"; run_cwd="$tmp/cwd3b"; run 1 --case 'push-gate-blocks,push-gate-a*'; run_cwd="$tmp/work"
check "exit 1" rc_is 1
check "claude not run" not_ran
check "names push-gate-allows (the part is not pathname-expanded)" err_has "push-gate-allows"
t=G4; run 1 --case='push-gate-[a]*'
check "exit 1" rc_is 1
check "names push-gate-allows" err_has "push-gate-allows"
t=G5; run 1 --case 'ship-change-?tandard'
check "exit 1" rc_is 1
check "names ship-change-standard" err_has "ship-change-standard"
check "does not name ship-change-high-risk" err_lacks "ship-change-high-risk"
t=G6; run 1 --case '*'
check "exit 1" rc_is 1
check "names push-gate-allows" err_has "push-gate-allows"
check "names ship-change-standard" err_has "ship-change-standard"
check "names ship-change-high-risk" err_has "ship-change-high-risk"
t=G7; run 0 --case 'nomatch-*'
check "exit 0" rc_is 0
check "passed through" has_pair --case 'nomatch-*'
check "warning names it" err_has "--case 'nomatch-*' matches no eval case"
t=G8; run 1 --case 'push-gate-{allows,blocks}'
check "exit 1" rc_is 1
check "claude not run" not_ran
check "cannot-check message names the value" err_has "cannot check --case 'push-gate-{allows,blocks}'"
t=G9; run 0 --case 'push-gate-{allows,blocks}'
check "exit 0" rc_is 0
check "passed through" has_pair --case 'push-gate-{allows,blocks}'
check "no warning" err_lacks "warning"
check "no --tag" lacks_arg --tag
t=G10; run 1 --tag sandbox-safe cheap
check "exit 1 (variadic cheap counted)" rc_is 1
check "claude not run" not_ran
check "names push-gate-allows" err_has "push-gate-allows"
t=G11; run 1 --case '!push-gate-blocks'
check "exit 1" rc_is 1
check "claude not run" not_ran
check "cannot-check message names the value" err_has "cannot check --case '!push-gate-blocks'"
t=G12; run 0 --case '!push-gate-blocks'
check "exit 0" rc_is 0
check "passed through" has_pair --case '!push-gate-blocks'
check "no warning" err_lacks "warning"
check "no --tag" lacks_arg --tag

echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
