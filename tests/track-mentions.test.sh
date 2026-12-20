#!/bin/bash
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tests/lib/assert.sh"
TRACK="$ROOT/hooks/track-reads.sh"
GUARD="$ROOT/hooks/require-read-before-edit.sh"

tmp=$(mktemp -d)
mkdir -p "$tmp/.git" "$tmp/src" "$tmp/session"
printf 'a\n' > "$tmp/src/a.ts"
printf 'b\n' > "$tmp/src/b.ts"
printf 'c\n' > "$tmp/src/c.ts"
export CLAUDE_SESSION_DIR="$tmp/session"

prompt_payload() {
  jq -nc --arg p "$1" --arg c "$tmp" '{hook_event_name:"UserPromptSubmit",cwd:$c,prompt:$p}'
}

edit_exit() {
  payload "$1" | bash "$GUARD" >/dev/null 2>&1
  echo $?
}

prompt_payload "please refactor @src/a.ts and also @src/b.ts, thanks" | bash "$TRACK"
assert_eq 0 $? "track-reads accepts a UserPromptSubmit payload"
assert_eq 0 "$(edit_exit "$tmp/src/a.ts")" "an @-mentioned file counts as read"
assert_eq 0 "$(edit_exit "$tmp/src/b.ts")" "a mention followed by a comma counts as read"
assert_eq 2 "$(edit_exit "$tmp/src/c.ts")" "a file that was never mentioned or read is still blocked"

prompt_payload "look at @$tmp/src/c.ts." | bash "$TRACK"
assert_eq 0 "$(edit_exit "$tmp/src/c.ts")" "an absolute @-mention counts as read"

prompt_payload "mail me at someone@example.com or see @src/missing.ts" | bash "$TRACK"
assert_eq 0 "$([ ! -e "$tmp/session/read-files.txt" ] || ! grep -q 'example.com\|missing' "$tmp/session/read-files.txt"; echo $?)" "non-file mentions are not recorded"

prompt_payload "no mentions here" | bash "$TRACK"
assert_eq 0 $? "a prompt without mentions exits 0"

payload "$tmp/src/a.ts" Read | bash "$TRACK"
assert_eq 1 "$(grep -c "$tmp/src/a.ts" "$tmp/session/read-files.txt")" "a Read payload is still recorded once"

command rm -rf "$tmp"
exit $ASSERT_FAILED
