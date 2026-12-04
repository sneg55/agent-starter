#!/bin/bash
# Tests for install.sh - idempotent hook copy + settings.json merge.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tests/lib/assert.sh"
INSTALL="$ROOT/install.sh"

# Case 1: fresh install into an empty dir
tmp=$(mktemp -d)
bash "$INSTALL" --claude-dir "$tmp/.claude" >/dev/null; rc=$?
assert_eq 0 "$rc" "fresh install exits 0"
assert_eq 0 "$([ -x "$tmp/.claude/hooks/check-file-size.sh" ]; echo $?)" "hooks copied executable"
assert_eq 0 "$([ -x "$tmp/.claude/hooks/lib/log-event.sh" ]; echo $?)" "lib helper copied"
assert_eq 0 "$([ -x "$tmp/.claude/hooks/rm-scope-guard.py" ]; echo $?)" "python hooks copied executable"
n=$(jq '[.hooks.PostToolUse[].hooks[].command] | length' "$tmp/.claude/settings.json")
assert_eq 3 "$n" "three PostToolUse hooks wired"
pre=$(jq '[.hooks.PreToolUse[].hooks[].command] | length' "$tmp/.claude/settings.json")
assert_eq 2 "$pre" "dangerous-commands and rm-scope-guard wired in PreToolUse"
sess=$(jq '[.hooks.SessionStart[].hooks[].command] | length' "$tmp/.claude/settings.json")
assert_eq 2 "$sess" "codebase-health and worktree-session-prompt wired in SessionStart"
stop=$(jq '[.hooks.Stop[].hooks[].command] | length' "$tmp/.claude/settings.json")
assert_eq 1 "$stop" "worktree-exit-offer wired in Stop"
guard=$(jq '[.hooks.PreToolUse[].hooks[].command | select(test("require-read-before-edit"))] | length' "$tmp/.claude/settings.json")
assert_eq 0 "$guard" "read guard not wired by default"
style=$(jq '[.. | strings | select(test("check-new-comments|check-em-dash"))] | length' "$tmp/.claude/settings.json")
assert_eq 0 "$style" "style guards not wired by default"
depvuln=$(jq '[.. | strings | select(test("dep-vuln-scan"))] | length' "$tmp/.claude/settings.json")
assert_eq 0 "$depvuln" "dep-vuln gate not wired by default"
assert_eq 1 "$([ -e "$tmp/.claude/hooks/dep-vuln-scan.py" ]; echo $?)" "dep-vuln scanner not copied by default"
nudge=$(jq '[.. | strings | select(test("suggest-claude-md-update"))] | length' "$tmp/.claude/settings.json")
assert_eq 0 "$nudge" "CLAUDE.md nudge not wired by default"
ver=$(cat "$tmp/.claude/hooks/.agent-starter-version" 2>/dev/null)
assert_eq "$(cat "$ROOT/VERSION")" "$ver" "version stamped"

# Case 2: re-running adds no duplicates
bash "$INSTALL" --claude-dir "$tmp/.claude" >/dev/null
n=$(jq '[.hooks.PostToolUse[].hooks[].command] | length' "$tmp/.claude/settings.json")
assert_eq 3 "$n" "re-run is idempotent"
rm -rf "$tmp"

# Case 3: preserves unrelated settings and custom hook entries
tmp=$(mktemp -d)
mkdir -p "$tmp/.claude"
cat > "$tmp/.claude/settings.json" <<'EOF'
{"model":"opus","hooks":{"PostToolUse":[{"matcher":"Write","hooks":[{"type":"command","command":"/custom/hook.sh"}]}]}}
EOF
bash "$INSTALL" --claude-dir "$tmp/.claude" >/dev/null
model=$(jq -r '.model' "$tmp/.claude/settings.json")
assert_eq opus "$model" "unrelated keys preserved"
custom=$(jq '[.hooks.PostToolUse[].hooks[].command | select(. == "/custom/hook.sh")] | length' "$tmp/.claude/settings.json")
assert_eq 1 "$custom" "existing custom hook preserved"
n=$(jq '[.hooks.PostToolUse[].hooks[].command] | length' "$tmp/.claude/settings.json")
assert_eq 4 "$n" "3 new entries + 1 existing"
rm -rf "$tmp"

# Case 4: --with-read-guard wires the pair
tmp=$(mktemp -d)
bash "$INSTALL" --claude-dir "$tmp/.claude" --with-read-guard >/dev/null
guard=$(jq '[.hooks.PreToolUse[].hooks[].command | select(test("require-read-before-edit"))] | length' "$tmp/.claude/settings.json")
assert_eq 1 "$guard" "read guard wired with flag"
track=$(jq '[.hooks.PostToolUse[].hooks[].command | select(test("track-reads"))] | length' "$tmp/.claude/settings.json")
assert_eq 1 "$track" "track-reads wired with flag"
rm -rf "$tmp"

tmp=$(mktemp -d)
bash "$INSTALL" --claude-dir "$tmp/.claude" --with-comment-guard --with-em-dash-guard >/dev/null
comments=$(jq '[.hooks.PreToolUse[].hooks[].command | select(test("check-new-comments"))] | length' "$tmp/.claude/settings.json")
assert_eq 1 "$comments" "comment guard wired with flag"
emdash=$(jq '[.hooks.PostToolUse[].hooks[].command | select(test("check-em-dash"))] | length' "$tmp/.claude/settings.json")
assert_eq 1 "$emdash" "em-dash guard wired with flag"
bash "$INSTALL" --claude-dir "$tmp/.claude" --with-comment-guard --with-em-dash-guard >/dev/null
comments=$(jq '[.hooks.PreToolUse[].hooks[].command | select(test("check-new-comments"))] | length' "$tmp/.claude/settings.json")
assert_eq 1 "$comments" "opt-in guards are idempotent too"
rm -rf "$tmp"

tmp=$(mktemp -d)
HOME_BACKUP="$HOME"
HOME="$tmp" bash "$INSTALL" --claude-dir "$tmp/.claude" --with-comment-guard --with-em-dash-guard --with-dep-vuln-gate >/dev/null
HOME="$HOME_BACKUP"
tildes=$(jq '[.. | strings | select(startswith("python3") and contains("\"~/"))] | length' "$tmp/.claude/settings.json")
assert_eq 0 "$tildes" "no python3 command quotes a tilde, which the shell would not expand"
for cmd in $(jq -r '.. | strings | select(startswith("python3"))' "$tmp/.claude/settings.json" | sed 's/^python3 "\([^"]*\)".*/\1/'); do
  resolved=$(HOME="$tmp" bash -c "printf '%s' \"$cmd\"")
  assert_eq 0 "$([ -f "$resolved" ]; echo $?)" "wired python hook path resolves to a real file: $cmd"
done
rm -rf "$tmp"

tmp=$(mktemp -d)
bash "$INSTALL" --claude-dir "$tmp/.claude" --with-dep-vuln-gate >/dev/null
bash "$INSTALL" --claude-dir "$tmp/.claude" --with-dep-vuln-gate >/dev/null
gate=$(jq '[.hooks.PreToolUse[].hooks[].command | select(test("dep-vuln-scan.py\" --hook$"))] | length' "$tmp/.claude/settings.json")
assert_eq 1 "$gate" "dep-vuln gate wired once with flag, idempotent on re-run"
assert_eq 0 "$([ -x "$tmp/.claude/hooks/dep-vuln-scan.py" ]; echo $?)" "dep-vuln scanner copied executable with flag"
rm -rf "$tmp"

tmp=$(mktemp -d)
bash "$INSTALL" --claude-dir "$tmp/.claude" --with-claude-md-nudge >/dev/null
bash "$INSTALL" --claude-dir "$tmp/.claude" --with-claude-md-nudge >/dev/null
nudge=$(jq '[.hooks.Stop[].hooks[].command | select(test("suggest-claude-md-update.sh$"))] | length' "$tmp/.claude/settings.json")
assert_eq 1 "$nudge" "CLAUDE.md nudge wired once in Stop with flag, idempotent on re-run"
assert_eq 0 "$([ -x "$tmp/.claude/hooks/suggest-claude-md-update.sh" ]; echo $?)" "nudge hook copied executable"
rm -rf "$tmp"

# Case 5: refuses to touch invalid settings.json
tmp=$(mktemp -d)
mkdir -p "$tmp/.claude"
echo '{not json' > "$tmp/.claude/settings.json"
bash "$INSTALL" --claude-dir "$tmp/.claude" >/dev/null 2>&1; rc=$?
assert_eq 1 "$rc" "invalid settings.json refused"
assert_eq "{not json" "$(cat "$tmp/.claude/settings.json")" "invalid file left untouched"
rm -rf "$tmp"

exit $ASSERT_FAILED
