#!/bin/bash
# Integration: the silent-error and read-before-edit hooks log the right rule on block.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tests/lib/assert.sh"

# --- check-silent-errors.sh: empty catch block → exit 2 + silent-error event ---
tmp=$(mktemp -d)
mkdir -p "$tmp/.git" "$tmp/src"
printf 'try {\n  doThing();\n} catch (e) {}\n' > "$tmp/src/bad.ts"
jq -nc --arg f "$tmp/src/bad.ts" \
  '{hook_event_name:"PostToolUse",tool_name:"Edit",tool_input:{file_path:$f}}' \
  | bash "$ROOT/hooks/check-silent-errors.sh"; rc=$?
assert_eq 2 "$rc" "silent-error hook blocks empty catch"
rule=$(jq -r '.rule' "$tmp/.harness/ledger.jsonl" | head -1)
assert_eq silent-error "$rule" "silent-error hook logs rule=silent-error"
rm -rf "$tmp"

# --- require-read-before-edit.sh: editing an unread existing file → exit 2 + event ---
tmp=$(mktemp -d)
mkdir -p "$tmp/.git" "$tmp/src" "$tmp/session"
: > "$tmp/session/read-files.txt"          # read-log exists but does NOT list our file
echo "existing content" > "$tmp/src/edit.ts"
payload=$(jq -nc --arg f "$tmp/src/edit.ts" \
  '{hook_event_name:"PreToolUse",tool_name:"Edit",tool_input:{file_path:$f}}')
echo "$payload" | CLAUDE_SKIP_READ_CHECK=0 CLAUDE_SESSION_DIR="$tmp/session" \
  bash "$ROOT/hooks/require-read-before-edit.sh"; rc=$?
assert_eq 2 "$rc" "read-before-edit hook blocks unread file"
rule=$(jq -r '.rule' "$tmp/.harness/ledger.jsonl" | head -1)
assert_eq read-before-edit "$rule" "read-before-edit hook logs rule=read-before-edit"

# --- the pair works end to end: track-reads logs the Read, the guard then allows.
# Both hooks read stdin, so a break in either one silently disarms the guard.
jq -nc --arg f "$tmp/src/edit.ts" \
  '{hook_event_name:"PostToolUse",tool_name:"Read",tool_input:{file_path:$f}}' \
  | CLAUDE_SESSION_DIR="$tmp/session" bash "$ROOT/hooks/track-reads.sh"
grep -Fq "$tmp/src/edit.ts" "$tmp/session/read-files.txt" 2>/dev/null; rc=$?
assert_eq 0 "$rc" "track-reads records the read from the stdin payload"
echo "$payload" | CLAUDE_SKIP_READ_CHECK=0 CLAUDE_SESSION_DIR="$tmp/session" \
  bash "$ROOT/hooks/require-read-before-edit.sh" 2>/dev/null; rc=$?
assert_eq 0 "$rc" "read-before-edit allows the file once track-reads logged it"
rm -rf "$tmp"

tmp=$(mktemp -d)
mkdir -p "$tmp/.git" "$tmp/src"
printf 'try {\n  doThing();\n} catch (e) {}\n' > "$tmp/src/bad.ts"
jq -nc --arg f "$tmp/src/bad.ts" \
  '{session_id:"sess-shell",hook_event_name:"PostToolUse",tool_name:"Edit",tool_input:{file_path:$f}}' \
  | env -u CLAUDE_SESSION_ID bash "$ROOT/hooks/check-silent-errors.sh" 2>/dev/null
assert_eq sess-shell "$(jq -r '.session' "$tmp/.harness/ledger.jsonl" | head -1)" \
  "a shell hook records the payload's session_id in the ledger"
rm -rf "$tmp"

tmp=$(mktemp -d)
mkdir -p "$tmp/.git"
printf 'a \xe2\x80\x94 b\n' > "$tmp/note.md"
jq -nc --arg f "$tmp/note.md" \
  '{session_id:"sess-py",hook_event_name:"PostToolUse",tool_name:"Write",tool_input:{file_path:$f}}' \
  | env -u CLAUDE_SESSION_ID -u CLAUDE_PROJECT_DIR python3 "$ROOT/hooks/check-em-dash.py" >/dev/null 2>&1
assert_eq sess-py "$(jq -r '.session' "$tmp/.harness/ledger.jsonl" 2>/dev/null | head -1)" \
  "a python hook records the payload's session_id in the ledger"
rm -rf "$tmp"

exit $ASSERT_FAILED
