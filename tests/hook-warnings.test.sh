#!/bin/bash
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tests/lib/assert.sh"

run_split() {
  OUT_FILE=$(mktemp); ERR_FILE=$(mktemp)
  "$@" >"$OUT_FILE" 2>"$ERR_FILE"; RC=$?
  STDOUT=$(cat "$OUT_FILE"); STDERR=$(cat "$ERR_FILE")
  command rm -f "$OUT_FILE" "$ERR_FILE"
}

tmp=$(mktemp -d)
mkdir -p "$tmp/.git" "$tmp/src"
seq 1 250 > "$tmp/src/warn.ts"
payload "$tmp/src/warn.ts" > "$tmp/in.json"
run_split bash -c "bash '$ROOT/hooks/check-file-size.sh' < '$tmp/in.json'"
assert_eq 0 "$RC" "file-size warn exits 0"
assert_eq "" "$STDERR" "file-size warn writes nothing to stderr"
assert_eq PostToolUse "$(printf '%s' "$STDOUT" | jq -r '.hookSpecificOutput.hookEventName')" "file-size warn names the event"
assert_eq 1 "$(printf '%s' "$STDOUT" | jq -r '.hookSpecificOutput.additionalContext' | grep -c 'FILE GETTING LARGE')" "file-size warn reaches Claude as additionalContext"
command rm -rf "$tmp"

if ! command -v mypy >/dev/null 2>&1; then
  tmp=$(mktemp -d)
  mkdir -p "$tmp/.git" "$tmp/src" "$tmp/.claude" "$tmp/bin"
  touch "$tmp/.claude/enable-typecheck-on-edit"
  printf 'x = 1\n' > "$tmp/src/a.py"
  printf '#!/bin/sh\nexit 1\n' > "$tmp/bin/pip3"; chmod +x "$tmp/bin/pip3"
  payload "$tmp/src/a.py" > "$tmp/in.json"
  run_split bash -c "PATH='$tmp/bin':\$PATH bash '$ROOT/hooks/lint-on-edit.sh' < '$tmp/in.json'"
  assert_eq 0 "$RC" "lint mypy-missing warn exits 0"
  assert_eq "" "$STDERR" "lint warn writes nothing to stderr"
  assert_eq 1 "$(printf '%s' "$STDOUT" | jq -r '.hookSpecificOutput.additionalContext' | grep -c 'mypy not installed')" "lint warn reaches Claude as additionalContext"
  assert_eq PostToolUse "$(printf '%s' "$STDOUT" | jq -r '.hookSpecificOutput.hookEventName')" "lint warn names the event"
  command rm -rf "$tmp"
else
  echo "  (mypy installed - skipping mypy-missing warning case)"
fi

tmp=$(mktemp -d)
mkdir -p "$tmp/.git" "$tmp/src" "$tmp/session"
printf 'x\n' > "$tmp/src/a.ts"
payload "$tmp/src/a.ts" > "$tmp/in.json"
run_split bash -c "CLAUDE_SESSION_DIR='$tmp/session' bash '$ROOT/hooks/require-read-before-edit.sh' < '$tmp/in.json'"
assert_eq 0 "$RC" "read-guard missing-log warn exits 0"
assert_eq "" "$STDERR" "read-guard warn writes nothing to stderr"
assert_eq PreToolUse "$(printf '%s' "$STDOUT" | jq -r '.hookSpecificOutput.hookEventName')" "read-guard warn names PreToolUse"
assert_eq 1 "$(printf '%s' "$STDOUT" | jq -r '.hookSpecificOutput.additionalContext' | grep -c 'track-reads')" "read-guard warn reaches Claude as additionalContext"
command rm -rf "$tmp"

tmp=$(mktemp -d)
mkdir -p "$tmp/src"
seq 1 600 > "$tmp/src/huge.ts"
run_split bash "$ROOT/hooks/check-codebase-health.sh" "$tmp"
assert_eq 0 "$RC" "codebase-health exits 0"
assert_eq "" "$STDERR" "codebase-health writes nothing to stderr"
assert_eq 1 "$(printf '%s' "$STDOUT" | grep -c 'Codebase Health Report')" "codebase-health report is on stdout, which SessionStart adds to context"
assert_eq 1 "$(printf '%s' "$STDOUT" | grep -c 'huge.ts')" "codebase-health names the oversized file"
command rm -rf "$tmp"

exit $ASSERT_FAILED
