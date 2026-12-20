#!/bin/bash
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tests/lib/assert.sh"
CONF="$ROOT/hooks/hooks.json"

assert_eq 1 "$(jq '.hooks.PostToolUse | length' "$CONF")" "one PostToolUse group"
assert_eq "Write|Edit" "$(jq -r '.hooks.PostToolUse[0].matcher' "$CONF")" "post-edit matches Write|Edit"
assert_eq 'post-edit.sh' "$(jq -r '.hooks.PostToolUse[0].hooks[0].command' "$CONF" | xargs basename)" "only the post-edit dispatcher is wired on PostToolUse"
assert_eq 1 "$(jq '[.hooks.PostToolUse[].hooks[]] | length' "$CONF")" "PostToolUse has no parallel siblings"

assert_eq 2 "$(jq '[.hooks.PreToolUse[] | select(.matcher == "Bash|PowerShell")] | length' "$CONF")" "both guards match Bash and PowerShell"
assert_eq 2 "$(jq '[.hooks.PreToolUse[].hooks[] | select(.onFailure == "block")] | length' "$CONF")" "both guards fail closed"
assert_eq 0 "$(jq '[.hooks.PreToolUse[].hooks[] | select(has("if"))] | length' "$CONF")" "no if filter on the guards"

assert_eq 1 "$(jq '[.hooks.SessionStart[] | select(.matcher == "startup")] | length' "$CONF")" "one SessionStart group is startup only"
assert_eq check-codebase-health.sh "$(jq -r '.hooks.SessionStart[] | select(.matcher == "startup") | .hooks[0].command' "$CONF" | xargs basename)" "codebase health is the startup hook"
assert_eq 1 "$(jq '[.hooks.SessionStart[] | select(.matcher == null)] | length' "$CONF")" "worktree prompt has no matcher"

assert_eq loop "$(jq -r '.hooks.UserPromptExpansion[0].matcher' "$CONF")" "loop review on UserPromptExpansion matcher loop"
assert_eq null "$(jq -r '.hooks.UserPromptSubmit' "$CONF")" "nothing left on UserPromptSubmit"

assert_eq 0 "$(jq '[.. | objects | select(.type == "command") | select((.command | startswith("${CLAUDE_PLUGIN_ROOT}/") or . == "python3") | not)] | length' "$CONF")" "every command is a plugin-root path or python3 in exec form"
assert_eq 0 "$(jq '[.. | objects | select(.type == "command") | select(has("args") | not)] | length' "$CONF")" "every command uses exec form"
assert_eq 0 "$(jq '[.. | objects | select(.type == "command") | .command, (.args // [])[] | strings | select(test("CLAUDE_PLUGIN_ROOT")) | select(startswith("${CLAUDE_PLUGIN_ROOT}/") | not)] | length' "$CONF")" "plugin root placeholder is never embedded mid-string"

for f in $(jq -r '.. | objects | select(.type == "command") | .command, (.args // [])[] | select(startswith("${CLAUDE_PLUGIN_ROOT}/"))' "$CONF" | sed 's#^${CLAUDE_PLUGIN_ROOT}/##'); do
  assert_eq 0 "$([ -x "$ROOT/$f" ]; echo $?)" "wired script exists and is executable: $f"
done

LOOP="$ROOT/hooks/suggest-loop-improvements.sh"
expansion=$(jq -nc '{hook_event_name:"UserPromptExpansion",expansion_type:"slash_command",command_name:"loop",command_args:"5m echo hi",prompt:"/loop 5m echo hi"}')
assert_eq 1 "$(printf '%s' "$expansion" | bash "$LOOP" | grep -c '<loop-review>')" "UserPromptExpansion payload for /loop injects the review"
other=$(jq -nc '{hook_event_name:"UserPromptExpansion",command_name:"commit",prompt:"/commit"}')
assert_eq "" "$(printf '%s' "$other" | bash "$LOOP")" "other commands pass through"

exit $ASSERT_FAILED
