#!/bin/bash
set -u

. "$(dirname "$0")/lib/hook-input.sh"
hook_input_init "${1:-}"

SESSION_DIR="${CLAUDE_SESSION_DIR:-$HOME/.claude/session}"
READ_LOG="$SESSION_DIR/read-files.txt"

record() {
  local abs
  abs=$(cd "$(dirname "$1")" 2>/dev/null && echo "$(pwd)/$(basename "$1")")
  [ -z "$abs" ] && abs="$1"
  mkdir -p "$SESSION_DIR"
  grep -Fxq "$abs" "$READ_LOG" 2>/dev/null || echo "$abs" >> "$READ_LOG"
}

PROMPT=""
[ -z "$HOOK_BARE" ] && PROMPT=$(hook_input_field '.prompt')

if [ -n "$PROMPT" ]; then
  BASE_DIR=$(hook_input_field '.cwd')
  BASE_DIR="${BASE_DIR:-${CLAUDE_PROJECT_DIR:-$PWD}}"
  for token in $(printf '%s' "$PROMPT" | grep -oE '@[^[:space:]]+'); do
    mention="${token#@}"
    while :; do
      case "$mention" in
        *[.,\;:\!\?\)\]\"\'\`]) mention="${mention%?}" ;;
        *) break ;;
      esac
    done
    [ -z "$mention" ] && continue
    case "$mention" in
      /*) candidate="$mention" ;;
      *) candidate="$BASE_DIR/$mention" ;;
    esac
    [ -f "$candidate" ] && record "$candidate"
  done
  exit 0
fi

FILE_PATH=$(hook_input_file)
[ -z "$FILE_PATH" ] && exit 0
record "$FILE_PATH"
exit 0
