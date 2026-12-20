#!/bin/bash
set -u

DIR=$(cd "$(dirname "$0")" && pwd)
. "$DIR/lib/hook-input.sh"

INPUT=""
if [ -z "${1:-}" ] && [ ! -t 0 ]; then
  INPUT=$(cat 2>/dev/null)
fi

BLOCKED=0
FAILED=0
STDERR_ALL=""
CONTEXT_ALL=""

for sub in lint-on-edit.sh check-file-size.sh check-silent-errors.sh; do
  OUT_FILE=$(mktemp)
  ERR_FILE=$(mktemp)
  printf '%s' "$INPUT" | "$DIR/$sub" "$@" >"$OUT_FILE" 2>"$ERR_FILE"
  RC=$?
  OUT=$(cat "$OUT_FILE")
  ERR=$(cat "$ERR_FILE")
  command rm -f "$OUT_FILE" "$ERR_FILE"

  [ -n "$ERR" ] && STDERR_ALL="${STDERR_ALL}${ERR}
"
  [ "$RC" -eq 2 ] && BLOCKED=1
  [ "$RC" -ne 0 ] && [ "$RC" -ne 2 ] && FAILED=1

  CTX=$(printf '%s' "$OUT" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null)
  [ -z "$CTX" ] && CTX="$OUT"
  if [ -n "$CTX" ]; then
    CONTEXT_ALL="${CONTEXT_ALL}${CTX}

"
  fi
done

if [ "$BLOCKED" -eq 1 ]; then
  printf '%s' "$STDERR_ALL" >&2
  exit 2
fi

if [ "$FAILED" -eq 1 ]; then
  printf '%s' "$STDERR_ALL" >&2
  exit 1
fi

[ -n "$CONTEXT_ALL" ] && hook_emit_context PostToolUse "$(printf '%s' "$CONTEXT_ALL")"
exit 0
