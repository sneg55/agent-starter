#!/bin/bash
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tests/lib/assert.sh"

HOOK="$ROOT/hooks/suggest-claude-md-update.sh"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

REPO="$WORK/repo"
STATE="$WORK/session"
mkdir -p "$REPO" "$STATE"
git init -q "$REPO"

stop() {
  jq -nc --arg s "$1" --arg c "$REPO" --argjson a "${2:-false}" \
    '{session_id:$s,cwd:$c,hook_event_name:"Stop",stop_hook_active:$a}' \
    | env CLAUDE_PROJECT_DIR="$WORK/original-tree" CLAUDE_SESSION_DIR="$STATE" bash "$HOOK"
}
event() {
  mkdir -p "$REPO/.harness"
  jq -nc --arg s "$1" --arg r "$2" '{ts:"t",rule:$r,severity:"block",file:"src/a.ts",detail:"",session:$s}' \
    >> "$REPO/.harness/ledger.jsonl"
}

assert_eq "" "$(stop s1)" "no ledger, no nudge"

event s1 lint
event s1 file-size
event other lint
event other lint
assert_eq "" "$(stop s1)" "two events this session stay under the floor"

event s1 lint
OUT=$(stop s1)
assert_eq block "$(printf '%s' "$OUT" | jq -r '.decision')" "three events this session block the stop once"
assert_eq 1 "$(printf '%s' "$OUT" | jq -r '.reason' | grep -c 'lint x2')" "reason names the recurring rule with its count"
assert_eq "" "$(stop s1)" "a session is nudged at most once"

event s2 lint
event s2 lint
event s2 lint
assert_eq "" "$(stop s2 true)" "no nudge while already continuing from a stop hook"

assert_eq "" "$(HARNESS_NUDGE_MIN_EVENTS=4 stop s2)" "a raised floor holds back three events"
event s2 lint
assert_eq block "$(HARNESS_NUDGE_MIN_EVENTS=4 stop s2 | jq -r '.decision')" "the floor is configurable"

exit $ASSERT_FAILED
