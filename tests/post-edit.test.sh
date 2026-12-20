#!/bin/bash
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tests/lib/assert.sh"
HOOK="$ROOT/hooks/post-edit.sh"

run_split() {
  OUT_FILE=$(mktemp); ERR_FILE=$(mktemp)
  "$@" >"$OUT_FILE" 2>"$ERR_FILE"; RC=$?
  STDOUT=$(cat "$OUT_FILE"); STDERR=$(cat "$ERR_FILE")
  command rm -f "$OUT_FILE" "$ERR_FILE"
}

tmp=$(mktemp -d)
mkdir -p "$tmp/.git" "$tmp/src"
seq 1 10 > "$tmp/src/ok.ts"
payload "$tmp/src/ok.ts" > "$tmp/in.json"
run_split bash -c "bash '$HOOK' < '$tmp/in.json'"
assert_eq 0 "$RC" "clean file exits 0"
assert_eq "" "$STDOUT" "clean file prints nothing"
assert_eq "" "$STDERR" "clean file prints no stderr"

seq 1 250 > "$tmp/src/warn.ts"
payload "$tmp/src/warn.ts" > "$tmp/in.json"
run_split bash -c "bash '$HOOK' < '$tmp/in.json'"
assert_eq 0 "$RC" "warning exits 0"
assert_eq "" "$STDERR" "warning prints no stderr"
assert_eq PostToolUse "$(printf '%s' "$STDOUT" | jq -r '.hookSpecificOutput.hookEventName')" "warning is one JSON object for PostToolUse"
assert_eq 1 "$(printf '%s' "$STDOUT" | jq -r '.hookSpecificOutput.additionalContext' | grep -c 'FILE GETTING LARGE')" "warning carried as additionalContext"

seq 1 301 > "$tmp/src/big.ts"
payload "$tmp/src/big.ts" > "$tmp/in.json"
run_split bash -c "bash '$HOOK' < '$tmp/in.json'"
assert_eq 2 "$RC" "a sub-hook exit 2 makes post-edit exit 2"
assert_eq 1 "$(printf '%s' "$STDERR" | grep -c 'FILE TOO LARGE')" "sub-hook stderr is passed through"

printf 'try:\n    x = 1\nexcept:\n    pass\n' > "$tmp/src/silent.py"
payload "$tmp/src/silent.py" > "$tmp/in.json"
run_split bash -c "bash '$HOOK' < '$tmp/in.json'"
assert_eq 2 "$RC" "silent-error sub-hook is reached"
assert_eq 1 "$(printf '%s' "$STDERR" | grep -c 'silent error handling')" "silent-error stderr is passed through"

mkdir -p "$tmp/proj/src" "$tmp/proj/node_modules/.bin"
printf '{}\n' > "$tmp/proj/package.json"
printf '{}\n' > "$tmp/proj/eslint.config.js"
printf '#!/bin/sh\nfor last; do :; done\necho "// fixed" >> "$last"\nexit 0\n' > "$tmp/proj/node_modules/.bin/eslint"
chmod +x "$tmp/proj/node_modules/.bin/eslint"
seq 1 300 > "$tmp/proj/src/edge.ts"
payload "$tmp/proj/src/edge.ts" > "$tmp/in.json"
run_split bash -c "bash '$HOOK' < '$tmp/in.json'"
assert_eq 2 "$RC" "lint rewrites the file before the size check reads it"
assert_eq 1 "$(printf '%s' "$STDERR" | grep -c 'FILE TOO LARGE')" "size check saw the linted file"

printf '' | bash "$HOOK"; assert_eq 0 $? "empty stdin exits 0"
bash "$HOOK" "$tmp/src/big.ts" >/dev/null 2>&1; assert_eq 2 $? "bare path argument is forwarded to the sub-hooks"
command rm -rf "$tmp"

exit $ASSERT_FAILED
