#!/bin/bash
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tests/lib/assert.sh"

HOOK="$ROOT/hooks/rm-scope-guard.py"
WORK=$(mktemp -d)
mkdir -p "$WORK/sub"
trap 'rm -rf "$WORK"' EXIT

RM=$(printf 'r%s' m)

run_guard() { # command -> prints exit code
  jq -nc --arg c "$1" --arg d "$WORK" \
    '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:$d,tool_input:{command:$c}}' \
    | env -u CLAUDE_PROJECT_DIR CLAUDE_ALLOW_DANGEROUS=0 python3 "$HOOK" >/dev/null 2>&1
  echo $?
}

assert_eq 0 "$(run_guard "$RM -rf build")" "relative target inside cwd is allowed"
assert_eq 0 "$(run_guard "$RM -rf ./dist/bundle.js")" "dot-slash target inside cwd is allowed"
assert_eq 0 "$(run_guard "cd sub && $RM -rf tmp")" "target inside cwd after cd is allowed"
assert_eq 0 "$(run_guard "$RM -rf $WORK/sub")" "absolute target inside cwd is allowed"

assert_eq 2 "$(run_guard "$RM -rf ../sibling")" "parent escape is blocked"
assert_eq 2 "$(run_guard "$RM -rf /etc/hosts")" "absolute target outside cwd is blocked"
assert_eq 2 "$(run_guard "sudo $RM -rf /var/log/app")" "sudo form is blocked"
assert_eq 2 "$(run_guard "$RM -rf \$HOME/Documents")" "tilde-equivalent home escape is blocked"
assert_eq 2 "$(run_guard "$RM -rf ~/Documents")" "tilde escape is blocked"

assert_eq 0 "$(run_guard "ssh host 'cd /opt/app && $RM -rf cache'")" \
  "remote payload inside quotes is not judged against the local cwd"
assert_eq 0 "$(run_guard "git commit -m 'drop the old parser'")" "unrelated command passes"
assert_eq 0 "$(run_guard "ls | xargs $RM")" "dynamically built rm passes through unchecked"
assert_eq 0 "$(run_guard "$RM -rf $WORK")" "cwd itself is allowed"

assert_eq 0 "$(jq -nc --arg c "$RM -rf /etc/hosts" --arg d "$WORK" \
  '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}' \
  | CLAUDE_ALLOW_DANGEROUS=1 python3 "$HOOK" >/dev/null 2>&1; echo $?)" \
  "CLAUDE_ALLOW_DANGEROUS=1 disables the guard"

assert_eq 2 "$(run_guard "cd .. && $RM -rf sibling")" \
  "cd out of the tree before rm is blocked"
assert_eq 2 "$(run_guard "cd /etc && $RM -rf hosts")" \
  "cd to an absolute path before rm is blocked"
assert_eq 0 "$(run_guard "cd sub && $RM -rf ../sub")" \
  "cd then a relative target still inside the boundary is allowed"

assert_eq 2 "$(run_guard "sudo -n $RM -rf /var/lib/app")" "sudo with flags is blocked"
assert_eq 2 "$(run_guard "command $RM -rf ../sibling")" "command wrapper is blocked"
assert_eq 2 "$(run_guard "env $RM -rf ../sibling")" "env wrapper is blocked"
assert_eq 2 "$(run_guard "\\\\$RM -rf ../sibling")" "backslash-escaped rm is blocked"
assert_eq 2 "$(run_guard "/bin/$RM -rf ../sibling")" "absolute rm path is blocked"

assert_eq 2 "$(run_guard "cd - && $RM -rf sibling")" \
  "an unknowable cd makes a relative target escaping"
assert_eq 2 "$(run_guard "cd - x && $RM -rf /etc/hosts")" \
  "an unknowable cd does not let an absolute target through"

assert_eq 0 "$(run_guard "$RM -f build.log >/dev/null")" \
  "a redirection operand is not an rm target"
assert_eq 0 "$(run_guard "$RM -f build.log 2>/dev/null")" \
  "a numbered redirection operand is not an rm target"
assert_eq 2 "$(run_guard "$RM -rf ../sibling >/dev/null")" \
  "redirection does not hide a real escape"

assert_eq 0 "$(printf 'not json' | python3 "$HOOK" >/dev/null 2>&1; echo $?)" \
  "malformed payload fails open"

TAB=$(printf '\t')
NL=$'\n'
assert_eq 0 "$(run_guard "cat <<'EOF' > notes.txt${NL}run $RM -rf /tmp/x later${NL}EOF")" \
  "a quoted heredoc body is text, not a command"
assert_eq 0 "$(run_guard "git commit -F - <<EOF${NL}fix: $RM -rf /etc no longer${NL}EOF")" \
  "an unquoted heredoc body is text, not a command"
assert_eq 0 "$(run_guard "cat <<-EOF${NL}${TAB}$RM -rf /etc${NL}${TAB}EOF")" \
  "a tab-stripped heredoc body is text, not a command"
assert_eq 0 "$(run_guard "cat <<A <<B${NL}$RM /etc/a${NL}A${NL}$RM /etc/b${NL}B")" \
  "two heredocs on one line are both skipped"
assert_eq 2 "$(run_guard "cat <<EOF${NL}hi${NL}EOF${NL}$RM -rf /etc/hosts")" \
  "rm after a heredoc ends is still judged"
assert_eq 2 "$(run_guard "echo \"<<EOF\"${NL}$RM -rf /etc/hosts")" \
  "a heredoc marker inside quotes does not hide the next line"
assert_eq 2 "$(run_guard "cat <<EOF${NL}$RM -rf /etc/hosts")" \
  "an unterminated heredoc does not hide the rest of the command"
assert_eq 2 "$(run_guard "cd /etc${NL}$RM -rf hosts")" \
  "a newline separates commands for cd tracking"
assert_eq 2 "$(run_guard "$RM -rf \\${NL}  /etc/hosts")" \
  "a line continuation keeps the target with its rm"

PROJ="$WORK/proj"
mkdir -p "$PROJ/sub" "$WORK/other"
git init -q "$PROJ"
git -C "$PROJ" config user.email t@example.com
git -C "$PROJ" config user.name test
git -C "$PROJ" commit -q --allow-empty -m seed

run_in() { # project_dir cwd command -> prints exit code
  jq -nc --arg c "$3" --arg d "$2" \
    '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:$d,tool_input:{command:$c}}' \
    | env CLAUDE_PROJECT_DIR="$1" CLAUDE_ALLOW_DANGEROUS=0 python3 "$HOOK" >/dev/null 2>&1
  echo $?
}

assert_eq 0 "$(run_in "$PROJ" "$PROJ/sub" "$RM -rf build")" \
  "project dir boundary allows a target in a subdirectory cwd"
assert_eq 2 "$(run_in "$PROJ" "$WORK" "$RM -rf $WORK/other")" \
  "a payload cwd that followed cd .. does not widen the boundary"
assert_eq 2 "$(run_in "$PROJ" "$WORK" "$RM -rf other")" \
  "a relative target resolved from a widened cwd is still outside the project"
assert_eq 2 "$(run_in "$PROJ" "$PROJ" "cd .. && $RM -rf other")" \
  "cd .. inside the command is still blocked with a project dir"

LINKED="$WORK/linked"
git -C "$PROJ" worktree add -q -b linked "$LINKED"
assert_eq 0 "$(run_in "$PROJ" "$LINKED" "$RM -rf build")" \
  "a worktree of the same repo is inside the boundary"
assert_eq 0 "$(run_in "$PROJ" "$LINKED/." "$RM -rf $LINKED/dist")" \
  "an absolute target in a worktree of the same repo is allowed"
assert_eq 2 "$(run_in "$PROJ" "$LINKED" "$RM -rf $WORK/other")" \
  "a worktree does not open the rest of the parent directory"

STRANGER="$WORK/stranger"
mkdir -p "$STRANGER"
git init -q "$STRANGER"
assert_eq 2 "$(run_in "$PROJ" "$STRANGER" "$RM -rf build")" \
  "an unrelated repo as cwd is not an allowed boundary"
assert_eq 2 "$(run_in "$PROJ" "$STRANGER" "$RM -rf $STRANGER/build")" \
  "an absolute target in an unrelated repo is blocked"

exit $ASSERT_FAILED
