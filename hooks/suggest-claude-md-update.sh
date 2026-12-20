#!/usr/bin/env bash
set -uo pipefail

. "$(dirname "$0")/lib/hook-input.sh"
hook_input_init ""

[ "$(hook_input_field '.stop_hook_active')" = "true" ] && exit 0
SESSION=$(hook_input_field '.session_id')
[ -n "$SESSION" ] || exit 0

PROJECT_DIR="$(hook_input_field '.cwd')"
PROJECT_DIR="${PROJECT_DIR:-${CLAUDE_PROJECT_DIR:-}}"
cd "${PROJECT_DIR:-$PWD}" 2>/dev/null || exit 0
TOP=$(git rev-parse --show-toplevel 2>/dev/null) || exit 0
LEDGER="$TOP/.harness/ledger.jsonl"
[ -f "$LEDGER" ] || exit 0

STATE_DIR="${CLAUDE_SESSION_DIR:-$HOME/.claude/session}"
MARKER="$STATE_DIR/claude-md-nudge-$(printf '%s' "$SESSION" | tr -c 'A-Za-z0-9._-' '_')"
[ -e "$MARKER" ] && exit 0

MIN_EVENTS="${HARNESS_NUDGE_MIN_EVENTS:-3}"
SUMMARY=$(jq -nrR --arg s "$SESSION" '
  [inputs | fromjson? | select(type == "object" and .session == $s) | .rule]
  | group_by(.) | map({rule: .[0], n: length}) | sort_by(-.n)
  | "\(map(.n) | add // 0)\t\(map("\(.rule) x\(.n)") | join(", "))"
' < "$LEDGER" 2>/dev/null) || exit 0
TOTAL=$(printf '%s' "$SUMMARY" | cut -f1)
RULES=$(printf '%s' "$SUMMARY" | cut -f2)
[ "$TOTAL" -ge "$MIN_EVENTS" ] 2>/dev/null || exit 0

mkdir -p "$STATE_DIR" 2>/dev/null && : > "$MARKER" || exit 0

REASON="This session tripped the project's guardrails $TOTAL times ($RULES). Before stopping, check whether any of them points to a convention a future session should know up front. If one does, propose it as a short addition to the nearest CLAUDE.md: the root file for repo-wide rules, or the CLAUDE.md of the subdirectory where it happened for local conventions and that area's test or lint commands. Show the proposed lines and wait for approval; do not write them. If nothing generalizes, say so in one line."
jq -nc --arg r "$REASON" '{decision: "block", reason: $r}'
